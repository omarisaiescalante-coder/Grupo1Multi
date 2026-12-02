import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/compras_service.dart';
import '../services/productos_service.dart';
import '../services/proveedores_service.dart';
import '../utils/formatos.dart';
import '../utils/validaciones.dart';

typedef _Fila = Map<String, dynamic>;

const _maxProductos = 20;

num _num(Object? v) => v is num ? v : 0;

double _parse(String s) => double.parse(s.trim().replaceAll(',', '.'));

class _Linea {
  _Linea({
    required this.productoId,
    required this.codigo,
    required this.nombre,
    required this.cantidad,
    required this.costo,
  });

  final String productoId;
  final String codigo;
  final String nombre;
  int cantidad;
  double costo;

  double get subtotal => cantidad * costo;
}

class NuevaCompraScreen extends StatefulWidget {
  const NuevaCompraScreen({super.key});

  @override
  State<NuevaCompraScreen> createState() => _NuevaCompraScreenState();
}

class _NuevaCompraScreenState extends State<NuevaCompraScreen> {
  final _service = ComprasService();
  final _productosService = ProductosService();
  late final _proveedores = ProveedoresService(FirebaseFirestore.instance).listar(activo: true);
  late final _productos = _productosService.listar();
  late final _categorias = _productosService.categorias();

  final _cabeceraKey = GlobalKey<FormState>();
  final _lineaKey = GlobalKey<FormState>();
  final _factura = TextEditingController();
  final _observaciones = TextEditingController();
  final _cantidad = TextEditingController();
  final _costo = TextEditingController();

  String? _proveedorId;
  String? _productoId;
  late DateTime _fecha = _hoy();
  final _lineas = <_Linea>[];
  bool _guardando = false;

  // Se actualizan en cada build para resolver nombres al agregar y confirmar.
  final _catalogo = <String, _Fila>{};
  final _nombresProveedor = <String, String>{};

  static DateTime _hoy() {
    final h = DateTime.now();
    return DateTime(h.year, h.month, h.day);
  }

  @override
  void dispose() {
    _factura.dispose();
    _observaciones.dispose();
    _cantidad.dispose();
    _costo.dispose();
    super.dispose();
  }

  int get _unidades => _lineas.fold(0, (t, l) => t + l.cantidad);

  double get _total => _lineas.fold(0.0, (t, l) => t + l.subtotal);

  void _aviso(String mensaje, {bool error = false}) {
    final tema = Theme.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(mensaje),
        backgroundColor: error ? tema.colorScheme.error : null,
      ));
  }

  Future<void> _elegirFecha() async {
    final r = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2020),
      lastDate: _hoy(),
      helpText: 'Fecha de la compra',
    );
    if (r != null) setState(() => _fecha = r);
  }

  void _agregar() {
    if (_guardando) return;
    final id = _productoId;
    if (id == null) {
      _aviso('Selecciona un producto.');
      return;
    }
    if (!(_lineaKey.currentState?.validate() ?? false)) return;
    final p = _catalogo[id];
    if (p == null) {
      _aviso('El producto ya no está disponible.', error: true);
      return;
    }
    final cantidad = int.parse(_cantidad.text.trim());
    final costo = _parse(_costo.text);

    final i = _lineas.indexWhere((l) => l.productoId == id);
    if (i >= 0) {
      final l = _lineas[i];
      if ((l.costo - costo).abs() > 0.004) {
        _aviso('«${l.nombre}» ya está en la compra con otro costo '
            '(${Formatos.moneda(l.costo)}). Edita esa línea.', error: true);
        return;
      }
      setState(() => l.cantidad += cantidad);
    } else {
      if (_lineas.length >= _maxProductos) {
        _aviso('Máximo $_maxProductos productos diferentes por compra.', error: true);
        return;
      }
      setState(() => _lineas.add(_Linea(
            productoId: id,
            codigo: '${p['codigo'] ?? ''}',
            nombre: '${p['nombre'] ?? ''}',
            cantidad: cantidad,
            costo: costo,
          )));
    }
    _cantidad.clear();
    _costo.clear();
    setState(() => _productoId = null);
  }

  Future<void> _editar(_Linea l) async {
    final r = await showDialog<(int, double)>(
      context: context,
      builder: (_) => _EditarLineaDialog(linea: l),
    );
    if (r != null) {
      setState(() {
        l.cantidad = r.$1;
        l.costo = r.$2;
      });
    }
  }

  Future<void> _confirmar() async {
    if (_guardando) return;
    if (!(_cabeceraKey.currentState?.validate() ?? false)) return;
    final errorFecha = Validaciones.fechaNoFutura(_fecha);
    if (errorFecha != null) {
      _aviso(errorFecha, error: true);
      return;
    }
    if (_lineas.isEmpty) {
      _aviso('Agrega al menos un producto a la compra.', error: true);
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar compra'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Proveedor: ${_nombresProveedor[_proveedorId] ?? '—'}'),
            Text('Factura: ${_factura.text.trim()}'),
            Text('Fecha: ${Formatos.fecha(_fecha)}'),
            Text('Productos: ${_lineas.length} · ${Formatos.unidades(_unidades)}'),
            const SizedBox(height: 8),
            Text('Total: ${Formatos.moneda(_total)}',
                style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('Se actualizarán las existencias y los costos promedio. '
                'Una compra confirmada no se puede editar.'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Revisar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _guardando = true);
    String? error;
    try {
      await _service.registrar(
        proveedorId: _proveedorId!,
        numeroFactura: _factura.text.trim(),
        fechaCompra: _fecha,
        observaciones: _observaciones.text.trim(),
        lineas: [
          for (final l in _lineas)
            {'productoId': l.productoId, 'cantidad': l.cantidad, 'costoUnitario': l.costo},
        ],
      );
    } on StateError catch (e) {
      error = e.message;
    } on ArgumentError catch (e) {
      error = '${e.message}';
    } catch (_) {
      error = 'No se pudo registrar la compra. Revisa tu conexión e inténtalo de nuevo.';
    }

    if (!mounted) return;
    if (error != null) {
      setState(() => _guardando = false);
      _aviso(error, error: true);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop(true);
    messenger.showSnackBar(const SnackBar(content: Text('Compra registrada correctamente.')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva compra')),
      bottomNavigationBar: _resumen(),
      body: StreamBuilder<QuerySnapshot<_Fila>>(
        stream: _categorias,
        builder: (context, catSnap) {
          return StreamBuilder<QuerySnapshot<_Fila>>(
            stream: _productos,
            builder: (context, prodSnap) {
              if (prodSnap.hasError || catSnap.hasError) {
                return const _Mensaje(
                  icono: Icons.error_outline,
                  titulo: 'No se pudo cargar el catálogo',
                  detalle: 'Revisa tu conexión e inténtalo de nuevo.',
                );
              }
              if (!prodSnap.hasData || !catSnap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final activas = {
                for (final d in catSnap.data!.docs)
                  if (d.data()['activo'] == true) d.id,
              };
              final disponibles = <_Fila>[
                for (final d in prodSnap.data!.docs)
                  if (d.data()['activo'] != false &&
                      activas.contains('${d.data()['categoriaId']}'))
                    {...d.data(), 'id': d.id},
              ];
              _catalogo
                ..clear()
                ..addEntries(disponibles.map((p) => MapEntry('${p['id']}', p)));

              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _cabecera(),
                      const SizedBox(height: 16),
                      _agregarProducto(disponibles),
                      const SizedBox(height: 16),
                      _listaLineas(),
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

  Widget _cabecera() {
    final tema = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _cabeceraKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Datos de la compra', style: tema.textTheme.titleMedium),
              const SizedBox(height: 12),
              StreamBuilder<List<_Fila>>(
                stream: _proveedores,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return const Text('No se pudieron cargar los proveedores.');
                  }
                  if (!snap.hasData) return const LinearProgressIndicator();
                  final lista = snap.data!;
                  _nombresProveedor
                    ..clear()
                    ..addEntries(lista.map((p) => MapEntry('${p['id']}', '${p['nombreEmpresa']}')));
                  return DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: lista.any((p) => p['id'] == _proveedorId) ? _proveedorId : null,
                    decoration: InputDecoration(
                      labelText: 'Proveedor',
                      border: const OutlineInputBorder(),
                      helperText:
                          lista.isEmpty ? 'No hay proveedores activos. Registra o activa uno.' : null,
                    ),
                    items: [
                      for (final p in lista)
                        DropdownMenuItem(
                          value: '${p['id']}',
                          child: Text('${p['nombreEmpresa']}', overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: _guardando ? null : (v) => setState(() => _proveedorId = v),
                    validator: (v) => v == null ? 'Selecciona un proveedor.' : null,
                  );
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _factura,
                enabled: !_guardando,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Número de factura',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => Validaciones.obligatorio(v, campo: 'el número de factura'),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _guardando ? null : _elegirFecha,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Fecha de compra',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  child: Text(Formatos.fecha(_fecha)),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _observaciones,
                enabled: !_guardando,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Observaciones (opcional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _agregarProducto(List<_Fila> disponibles) {
    final tema = Theme.of(context);
    final p = _productoId == null ? null : _catalogo[_productoId];
    final lleno = _lineas.length >= _maxProductos;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _lineaKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Agregar producto', style: tema.textTheme.titleMedium),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: disponibles.any((d) => d['id'] == _productoId) ? _productoId : null,
                decoration: InputDecoration(
                  labelText: 'Producto',
                  border: const OutlineInputBorder(),
                  helperText: disponibles.isEmpty
                      ? 'No hay productos activos en categorías activas.'
                      : null,
                ),
                items: [
                  for (final d in disponibles)
                    DropdownMenuItem(
                      value: '${d['id']}',
                      child: Text('${d['codigo'] ?? ''} · ${d['nombre'] ?? ''}',
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (_guardando || lleno) ? null : (v) => setState(() => _productoId = v),
              ),
              if (p != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Existencias: ${_num(p['stock']).toInt()} · '
                    'Costo promedio: ${Formatos.moneda(_num(p['costoPromedio']))}',
                    style: tema.textTheme.bodySmall,
                  ),
                ),
              if (lleno)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Alcanzaste el máximo de $_maxProductos productos diferentes.',
                      style: TextStyle(color: tema.colorScheme.error)),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.start,
                children: [
                  SizedBox(
                    width: 150,
                    child: TextFormField(
                      controller: _cantidad,
                      enabled: !_guardando && !lleno,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Cantidad',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => Validaciones.entero(v, minimo: 1),
                    ),
                  ),
                  SizedBox(
                    width: 180,
                    child: TextFormField(
                      controller: _costo,
                      enabled: !_guardando && !lleno,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                      decoration: const InputDecoration(
                        labelText: 'Costo unitario (L)',
                        border: OutlineInputBorder(),
                      ),
                      validator: Validaciones.decimalPositivo,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: FilledButton.icon(
                      onPressed: (_guardando || lleno) ? null : _agregar,
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar'),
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

  Widget _listaLineas() {
    final tema = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Productos de la compra (${_lineas.length}/$_maxProductos)',
            style: tema.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (_lineas.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text('Aún no has agregado productos.', style: tema.textTheme.bodyMedium),
              ),
            ),
          )
        else
          for (final l in _lineas)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.nombre,
                              style: tema.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          Text(l.codigo, style: tema.textTheme.bodySmall),
                          const SizedBox(height: 4),
                          Text('${Formatos.unidades(l.cantidad)} × ${Formatos.moneda(l.costo)}'),
                          Text('Subtotal: ${Formatos.moneda(l.subtotal)}',
                              style: tema.textTheme.titleSmall),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Editar',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: _guardando ? null : () => _editar(l),
                    ),
                    IconButton(
                      tooltip: 'Quitar',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: _guardando ? null : () => setState(() => _lineas.remove(l)),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _resumen() {
    final tema = Theme.of(context);
    return Material(
      elevation: 8,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_lineas.length} productos · ${Formatos.unidades(_unidades)}',
                        style: tema.textTheme.bodySmall),
                    Text('Total: ${Formatos.moneda(_total)}', style: tema.textTheme.titleLarge),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _guardando ? null : _confirmar,
                icon: _guardando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: Text(_guardando ? 'Registrando…' : 'Confirmar compra'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditarLineaDialog extends StatefulWidget {
  const _EditarLineaDialog({required this.linea});

  final _Linea linea;

  @override
  State<_EditarLineaDialog> createState() => _EditarLineaDialogState();
}

class _EditarLineaDialogState extends State<_EditarLineaDialog> {
  final _key = GlobalKey<FormState>();
  late final _cantidad = TextEditingController(text: '${widget.linea.cantidad}');
  late final _costo = TextEditingController(text: widget.linea.costo.toStringAsFixed(2));

  @override
  void dispose() {
    _cantidad.dispose();
    _costo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.linea.nombre),
      content: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _cantidad,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Cantidad',
                border: OutlineInputBorder(),
              ),
              validator: (v) => Validaciones.entero(v, minimo: 1),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _costo,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: const InputDecoration(
                labelText: 'Costo unitario (L)',
                border: OutlineInputBorder(),
              ),
              validator: Validaciones.decimalPositivo,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (!(_key.currentState?.validate() ?? false)) return;
            Navigator.pop(context, (int.parse(_cantidad.text.trim()), _parse(_costo.text)));
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _Mensaje extends StatelessWidget {
  const _Mensaje({required this.icono, required this.titulo, required this.detalle});

  final IconData icono;
  final String titulo;
  final String detalle;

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
          ],
        ),
      ),
    );
  }
}