import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/categorias_service.dart';
import '../services/productos_service.dart';
import '../utils/validaciones.dart';

enum _Accion { editar, estado, eliminar }

class _Cat {
  _Cat(this.id, Map<String, dynamic> d)
      : codigo = '${d['codigo'] ?? ''}',
        nombre = '${d['nombre'] ?? ''}',
        descripcion = '${d['descripcion'] ?? ''}',
        activo = d['activo'] == true;

  final String id;
  final String codigo;
  final String nombre;
  final String descripcion;
  final bool activo;
}

class _Conteo {
  const _Conteo(this.total, this.activos);
  final int total;
  final int activos;
}

class CategoriasScreen extends StatefulWidget {
  const CategoriasScreen({super.key});

  @override
  State<CategoriasScreen> createState() => _CategoriasScreenState();
}

class _CategoriasScreenState extends State<CategoriasScreen> {
  final _service = CategoriaService();
  late final _categorias = _service.obtenerCategorias();
  // Los conteos salen de un solo stream de productos, no de una consulta por categoría.
  late final _productos = ProductosService().listar();

  final _busqueda = TextEditingController();
  String _texto = '';
  bool? _activo;
  final _enProceso = <String>{};

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Map<String, _Conteo>? _contar(QuerySnapshot<Map<String, dynamic>>? s) {
    if (s == null) return null;
    final r = <String, _Conteo>{};
    for (final d in s.docs) {
      final id = '${d.data()['categoriaId'] ?? ''}';
      final c = r[id] ?? const _Conteo(0, 0);
      r[id] = _Conteo(c.total + 1, c.activos + (d.data()['activo'] != false ? 1 : 0));
    }
    return r;
  }

  bool _coincide(_Cat c) {
    final t = _texto.trim().toLowerCase();
    if (t.isNotEmpty &&
        !c.nombre.toLowerCase().contains(t) &&
        !c.codigo.toLowerCase().contains(t)) {
      return false;
    }
    return _activo == null || c.activo == _activo;
  }

  void _limpiar() {
    _busqueda.clear();
    setState(() {
      _texto = '';
      _activo = null;
    });
  }

  void _aviso(String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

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

  Future<void> _formulario([_Cat? categoria, _Conteo? conteo]) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CategoriaDialog(
        service: _service,
        categoria: categoria,
        productosActivos: conteo?.activos ?? 0,
      ),
    );
    if (ok == true && mounted) {
      _aviso(categoria == null ? 'Categoría registrada.' : 'Categoría actualizada.');
    }
  }

  Future<void> _operar(String id, Future<void> Function() accion, String exito) async {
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
    _aviso(mensaje);
  }

  Future<void> _ejecutar(_Accion accion, _Cat c, _Conteo? conteo) async {
    switch (accion) {
      case _Accion.editar:
        await _formulario(c, conteo);
      case _Accion.estado:
        final activar = !c.activo;
        if (!activar && (conteo?.activos ?? 0) > 0) {
          _aviso('No se puede desactivar: tiene ${conteo!.activos} producto(s) activo(s) asociado(s).');
          return;
        }
        final ok = await _confirmar(
          activar ? 'Activar categoría' : 'Desactivar categoría',
          activar
              ? '«${c.nombre}» podrá asignarse a nuevos productos.'
              : '«${c.nombre}» ya no podrá asignarse a nuevos productos.',
          activar ? 'Activar' : 'Desactivar',
        );
        if (!ok) return;
        await _operar(
          c.id,
          () => _service.cambiarEstado(c.id, activar),
          activar ? 'Categoría activada.' : 'Categoría desactivada.',
        );
      case _Accion.eliminar:
        if (conteo == null) {
          _aviso('No se pudieron verificar los productos asociados. Inténtalo de nuevo.');
          return;
        }
        if (conteo.total > 0) {
          _aviso('No se puede eliminar: tiene ${conteo.total} producto(s) asociado(s).');
          return;
        }
        final ok = await _confirmar(
          'Eliminar categoría',
          '¿Eliminar «${c.nombre}»? Esta acción no se puede deshacer.',
          'Eliminar',
        );
        if (!ok) return;
        await _operar(
          c.id,
          () => _service.eliminarCategoria(c.id),
          'Categoría eliminada.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Categorías')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _formulario(),
        icon: const Icon(Icons.add),
        label: const Text('Nueva categoría'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _categorias,
        builder: (context, snap) {
          if (snap.hasError) {
            return const _Mensaje(
              icono: Icons.error_outline,
              titulo: 'No se pudieron cargar las categorías',
              detalle: 'Revisa tu conexión e inténtalo de nuevo.',
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final cats = snap.data!.docs.map((d) => _Cat(d.id, d.data())).toList();
          final filtradas = cats.where(_coincide).toList();

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _productos,
            builder: (context, psnap) {
              final conteos = _contar(psnap.data);
              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    children: [
                      _filtros(),
                      if (cats.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${filtradas.length} de ${cats.length} categorías',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      Expanded(child: _lista(cats, filtradas, conteos)),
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

  Widget _filtros() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          TextField(
            controller: _busqueda,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Buscar por nombre o código',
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
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              children: [
                for (final (etiqueta, valor) in [
                  ('Todas', null),
                  ('Activas', true),
                  ('Inactivas', false),
                ])
                  ChoiceChip(
                    label: Text(etiqueta),
                    selected: _activo == valor,
                    onSelected: (_) => setState(() => _activo = valor),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _lista(List<_Cat> todas, List<_Cat> filtradas, Map<String, _Conteo>? conteos) {
    if (todas.isEmpty) {
      return const _Mensaje(
        icono: Icons.category_outlined,
        titulo: 'Aún no hay categorías',
        detalle: 'Registra la primera con el botón «Nueva categoría».',
      );
    }
    if (filtradas.isEmpty) {
      return _Mensaje(
        icono: Icons.search_off,
        titulo: 'Sin resultados',
        detalle: 'Ninguna categoría coincide con la búsqueda o el filtro.',
        accion: TextButton(onPressed: _limpiar, child: const Text('Limpiar filtros')),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      itemCount: filtradas.length,
      itemBuilder: (_, i) {
        final c = filtradas[i];
        return _tarjeta(c, conteos == null ? null : (conteos[c.id] ?? const _Conteo(0, 0)));
      },
    );
  }

  Widget _tarjeta(_Cat c, _Conteo? conteo) {
    final tema = Theme.of(context);
    final enProceso = _enProceso.contains(c.id);
    final productos = conteo == null
        ? 'Productos asociados: …'
        : 'Productos asociados: ${conteo.total} (${conteo.activos} activos)';

    return Opacity(
      opacity: c.activo ? 1 : 0.7,
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.category_outlined,
                  color: c.activo ? tema.colorScheme.primary : tema.colorScheme.outline),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.nombre,
                        style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                    Text(c.codigo, style: tema.textTheme.bodySmall),
                    if (c.descripcion.trim().isNotEmpty) Text(c.descripcion),
                    const SizedBox(height: 4),
                    Text(productos),
                    const SizedBox(height: 6),
                    _EstadoChip(activo: c.activo, activa: 'Activa', inactiva: 'Inactiva'),
                  ],
                ),
              ),
              enProceso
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
                      onSelected: (a) => _ejecutar(a, c, conteo),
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
                            leading: Icon(c.activo
                                ? Icons.toggle_off_outlined
                                : Icons.toggle_on_outlined),
                            title: Text(c.activo ? 'Desactivar' : 'Activar'),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoriaDialog extends StatefulWidget {
  const _CategoriaDialog({
    required this.service,
    required this.categoria,
    required this.productosActivos,
  });

  final CategoriaService service;
  final _Cat? categoria;
  final int productosActivos;

  @override
  State<_CategoriaDialog> createState() => _CategoriaDialogState();
}

class _CategoriaDialogState extends State<_CategoriaDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _codigo = TextEditingController(text: widget.categoria?.codigo);
  late final _nombre = TextEditingController(text: widget.categoria?.nombre);
  late final _descripcion = TextEditingController(text: widget.categoria?.descripcion);
  late bool _activo = widget.categoria?.activo ?? true;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _codigo.dispose();
    _nombre.dispose();
    _descripcion.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final c = widget.categoria;
    if (c != null && c.activo && !_activo && widget.productosActivos > 0) {
      setState(() => _error =
          'No se puede desactivar: tiene ${widget.productosActivos} producto(s) activo(s) asociado(s).');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      if (c == null) {
        await widget.service.agregarCategoria(
          codigo: _codigo.text,
          nombre: _nombre.text,
          descripcion: _descripcion.text,
          activo: _activo,
        );
      } else {
        await widget.service.actualizarCategoria(
          id: c.id,
          codigo: _codigo.text,
          nombre: _nombre.text,
          descripcion: _descripcion.text,
          activo: _activo,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StateError catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = 'No se pudo guardar la categoría. Revisa tu conexión e inténtalo de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return PopScope(
      canPop: !_guardando,
      child: AlertDialog(
        title: Text(widget.categoria == null ? 'Nueva categoría' : 'Editar categoría'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _codigo,
                    enabled: !_guardando,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Código',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => Validaciones.obligatorio(v, campo: 'el código'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nombre,
                    enabled: !_guardando,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nombre',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => Validaciones.obligatorio(v, campo: 'el nombre'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _descripcion,
                    enabled: !_guardando,
                    minLines: 2,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Descripción (opcional)',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Categoría activa'),
                    value: _activo,
                    onChanged: _guardando ? null : (v) => setState(() => _activo = v),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(_error!, style: TextStyle(color: tema.colorScheme.error)),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _guardando ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: _guardando ? null : _guardar,
            child: _guardando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}

class _EstadoChip extends StatelessWidget {
  const _EstadoChip({required this.activo, required this.activa, required this.inactiva});

  final bool activo;
  final String activa;
  final String inactiva;

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    return Chip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: BorderSide.none,
      avatar: Icon(activo ? Icons.check_circle_outline : Icons.pause_circle_outline, size: 16),
      label: Text(activo ? activa : inactiva),
      backgroundColor: activo ? colores.primaryContainer : colores.surfaceContainerHighest,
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
            Text(titulo, style: tema.textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(detalle, style: tema.textTheme.bodyMedium, textAlign: TextAlign.center),
            if (accion != null) ...[const SizedBox(height: 8), accion!],
          ],
        ),
      ),
    );
  }
}