import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/productos_service.dart';
import '../widgets/producto_card.dart';
import 'producto_detalle_screen.dart';
import 'producto_form_screen.dart';

enum _Disponibilidad {
  disponible('Disponible'),
  bajas('Existencias bajas'),
  agotado('Agotado'),
  inactivo('Inactivo');

  const _Disponibilidad(this.etiqueta);
  final String etiqueta;
}

enum _Accion { editar, estado, eliminar }

num _aNum(Object? valor) => valor is num ? valor : 0;

/// Vista de un documento de `productos`. Lee el mapa directamente para no
/// depender de la conversión de fechas del modelo.
class _Item {
  _Item(this.id, Map<String, dynamic> d)
    : codigo = '${d['codigo'] ?? ''}',
      nombre = '${d['nombre'] ?? ''}',
      descripcion = '${d['descripcion'] ?? ''}',
      categoriaId = '${d['categoriaId'] ?? ''}',
      marca = '${d['marca'] ?? ''}',
      precio = _aNum(d['precioVenta'] ?? d['precio']).toDouble(),
      stock = _aNum(d['stock']).toInt(),
      stockMinimo = _aNum(d['stockMinimo']).toInt(),
      activo = d['activo'] != false;

  final String id;
  final String codigo;
  final String nombre;
  final String descripcion;
  final String categoriaId;
  final String marca;
  final double precio;
  final int stock;
  final int stockMinimo;
  final bool activo;

  _Disponibilidad get disponibilidad {
    if (!activo) return _Disponibilidad.inactivo;
    if (stock <= 0) return _Disponibilidad.agotado;
    if (stock <= stockMinimo) return _Disponibilidad.bajas;
    return _Disponibilidad.disponible;
  }
}

class ProductosScreen extends StatefulWidget {
  const ProductosScreen({super.key});

  @override
  State<ProductosScreen> createState() => _ProductosScreenState();
}

class _ProductosScreenState extends State<ProductosScreen> {
  final _service = ProductosService();
  late final _productos = _service.listar();
  late final _categorias = _service.categorias();

  final _busqueda = TextEditingController();
  String _texto = '';
  String? _categoriaId;
  bool? _activo;
  _Disponibilidad? _disponibilidad;
  final _enProceso = <String>{};

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  bool _coincide(_Item p) {
    final t = _texto.trim().toLowerCase();
    if (t.isNotEmpty &&
        ![
          p.nombre,
          p.codigo,
          p.marca,
        ].any((c) => c.toLowerCase().contains(t))) {
      return false;
    }
    if (_categoriaId != null && p.categoriaId != _categoriaId) return false;
    if (_activo != null && p.activo != _activo) return false;
    if (_disponibilidad != null && p.disponibilidad != _disponibilidad) {
      return false;
    }
    return true;
  }

  void _limpiar() {
    _busqueda.clear();
    setState(() {
      _texto = '';
      _categoriaId = null;
      _activo = null;
      _disponibilidad = null;
    });
  }

  Future<void> _abrir(Widget pantalla) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => pantalla));

  Future<bool> _confirmar(String titulo, String mensaje, String accion) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(accion),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  // Bloquea la tarjeta mientras corre la operación para evitar doble envío.
  Future<void> _operar(
    String id,
    Future<void> Function() accion,
    String exito,
  ) async {
    if (!_enProceso.add(id)) return;
    setState(() {});
    var mensaje = exito;
    try {
      await accion();
    } on StateError catch (e) {
      mensaje = e.message;
    } catch (_) {
      mensaje = 'No se pudo completar la operación. Inténtalo de nuevo.';
    }
    if (!mounted) return;
    setState(() => _enProceso.remove(id));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Future<void> _ejecutar(_Accion accion, _Item p) async {
    switch (accion) {
      case _Accion.editar:
        await _abrir(ProductoFormScreen(productoId: p.id));
      case _Accion.estado:
        final activar = !p.activo;
        final ok = await _confirmar(
          activar ? 'Activar producto' : 'Desactivar producto',
          activar
              ? '«${p.nombre}» volverá a estar disponible en el sistema.'
              : '«${p.nombre}» dejará de estar disponible para nuevas operaciones.',
          activar ? 'Activar' : 'Desactivar',
        );
        if (!ok) return;
        await _operar(
          p.id,
          () => _service.cambiarEstado(p.id, activar),
          activar ? 'Producto activado.' : 'Producto desactivado.',
        );
      case _Accion.eliminar:
        final ok = await _confirmar(
          'Eliminar producto',
          '¿Eliminar «${p.nombre}»? Esta acción no se puede deshacer.',
          'Eliminar',
        );
        if (!ok) return;
        await _operar(
          p.id,
          () => _service.eliminar(p.id),
          'Producto eliminado.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Productos')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrir(const ProductoFormScreen()),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo producto'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _categorias,
        builder: (context, catSnap) {
          final docs = catSnap.data?.docs;
          final categorias = <String, Map<String, dynamic>>{
            if (docs != null)
              for (final d in docs) d.id: d.data(),
          };
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _productos,
            builder: (context, snap) {
              if (snap.hasError) {
                return const _Mensaje(
                  icono: Icons.error_outline,
                  titulo: 'No se pudieron cargar los productos',
                  detalle: 'Revisa tu conexión e inténtalo de nuevo.',
                );
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final items = snap.data!.docs
                  .map((d) => _Item(d.id, d.data()))
                  .toList();
              final filtrados = items.where(_coincide).toList();

              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    children: [
                      _filtros(categorias),
                      if (items.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${filtrados.length} de ${items.length} productos',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      Expanded(child: _lista(items, filtrados, categorias)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _filtros(Map<String, Map<String, dynamic>> categorias) {
    final activos = [
      _categoriaId,
      _activo,
      _disponibilidad,
    ].where((f) => f != null).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          TextField(
            controller: _busqueda,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Buscar por nombre, código o marca',
              border: const OutlineInputBorder(),
              suffixIcon: _texto.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Borrar búsqueda',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _busqueda.clear();
                        setState(() => _texto = '');
                      },
                    ),
            ),
            onChanged: (v) => setState(() => _texto = v),
          ),
          ExpansionTile(
            title: Text(activos == 0 ? 'Filtros' : 'Filtros ($activos)'),
            leading: const Icon(Icons.filter_list),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(top: 8, bottom: 8),
            shape: const Border(),
            collapsedShape: const Border(),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _filtro<String>(
                      'Categoría',
                      categorias.containsKey(_categoriaId)
                          ? _categoriaId
                          : null,
                      {
                        for (final e in categorias.entries)
                          e.key:
                              '${e.value['nombre'] ?? 'Sin nombre'}'
                              '${e.value['activo'] == false ? ' (inactiva)' : ''}',
                      },
                      (v) => setState(() => _categoriaId = v),
                    ),
                    _filtro<bool>('Estado', _activo, const {
                      true: 'Activos',
                      false: 'Inactivos',
                    }, (v) => setState(() => _activo = v)),
                    _filtro<_Disponibilidad>(
                      'Disponibilidad',
                      _disponibilidad,
                      {for (final d in _Disponibilidad.values) d: d.etiqueta},
                      (v) => setState(() => _disponibilidad = v),
                    ),
                    if (activos > 0)
                      TextButton.icon(
                        onPressed: _limpiar,
                        icon: const Icon(Icons.filter_alt_off),
                        label: const Text('Limpiar filtros'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _filtro<T>(
    String etiqueta,
    T? valor,
    Map<T, String> opciones,
    ValueChanged<T?> alCambiar,
  ) {
    return SizedBox(
      width: 260,
      child: DropdownButtonFormField<T?>(
        isExpanded: true,
        initialValue: valor,
        decoration: InputDecoration(
          labelText: etiqueta,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          DropdownMenuItem<T?>(value: null, child: const Text('Todos')),
          for (final e in opciones.entries)
            DropdownMenuItem<T?>(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: alCambiar,
      ),
    );
  }

  Widget _lista(
    List<_Item> items,
    List<_Item> filtrados,
    Map<String, Map<String, dynamic>> categorias,
  ) {
    if (items.isEmpty) {
      return const _Mensaje(
        icono: Icons.inventory_2_outlined,
        titulo: 'Aún no hay productos',
        detalle: 'Registra el primero con el botón «Nuevo producto».',
      );
    }
    if (filtrados.isEmpty) {
      return _Mensaje(
        icono: Icons.search_off,
        titulo: 'Sin resultados',
        detalle: 'Ningún producto coincide con la búsqueda o los filtros.',
        accion: TextButton(
          onPressed: _limpiar,
          child: const Text('Limpiar filtros'),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      itemCount: filtrados.length,
      itemBuilder: (_, i) => _tarjeta(filtrados[i], categorias),
    );
  }

  Widget _tarjeta(_Item p, Map<String, Map<String, dynamic>> categorias) {
    final enProceso = _enProceso.contains(p.id);
    final categoria =
        '${categorias[p.categoriaId]?['nombre'] ?? 'Sin categoría'}';
    final detalle = [
      '${p.codigo} · ${p.marca} · $categoria',
      if (p.descripcion.isNotEmpty) p.descripcion,
    ].join('\n');

    return Stack(
      children: [
        Opacity(
          opacity: p.activo ? 1 : 0.7,
          child: ProductoCard(
            id: p.id,
            nombre: p.nombre,
            descripcion: detalle,
            precio: p.precio,
            stock: p.stock,
            stockMinimo: p.stockMinimo,
            activo: p.activo,
            onTap: enProceso
                ? null
                : () => _abrir(ProductoDetalleScreen(productoId: p.id)),
          ),
        ),
        Positioned(
          right: 4,
          bottom: 16,
          child: enProceso
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : PopupMenuButton<_Accion>(
                  tooltip: 'Acciones',
                  onSelected: (a) => _ejecutar(a, p),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: _Accion.editar,
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Editar'),
                      ),
                    ),
                    PopupMenuItem(
                      value: _Accion.estado,
                      child: ListTile(
                        leading: Icon(
                          p.activo
                              ? Icons.toggle_off_outlined
                              : Icons.toggle_on_outlined,
                        ),
                        title: Text(p.activo ? 'Desactivar' : 'Activar'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: _Accion.eliminar,
                      child: ListTile(
                        leading: Icon(Icons.delete_outline),
                        title: Text('Eliminar'),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Mensaje extends StatelessWidget {
  const _Mensaje({
    required this.icono,
    required this.titulo,
    required this.detalle,
    this.accion,
  });

  final IconData icono;
  final String titulo;
  final String detalle;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 56, color: tema.colorScheme.outline),
            const SizedBox(height: 12),
            Text(
              titulo,
              style: tema.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              detalle,
              style: tema.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (accion != null) ...[const SizedBox(height: 8), accion!],
          ],
        ),
      ),
    );
  }
}
