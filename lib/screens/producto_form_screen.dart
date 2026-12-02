import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/productos_service.dart';
import '../utils/formatos.dart';
import '../utils/validaciones.dart';

const _unidadesBase = [
  'Unidad',
  'Caja',
  'Paquete',
  'Docena',
  'Par',
  'Libra',
  'Litro',
  'Metro',
];

class ProductoFormScreen extends StatefulWidget {
  const ProductoFormScreen({super.key, this.productoId});

  /// Null para registrar; con valor para editar.
  final String? productoId;

  @override
  State<ProductoFormScreen> createState() => _ProductoFormScreenState();
}

class _ProductoFormScreenState extends State<ProductoFormScreen> {
  final _service = ProductosService();
  late final _categorias = _service.categorias();

  final _formKey = GlobalKey<FormState>();
  final _codigo = TextEditingController();
  final _nombre = TextEditingController();
  final _descripcion = TextEditingController();
  final _marca = TextEditingController();
  final _precio = TextEditingController();
  final _stockMinimo = TextEditingController();

  String? _categoriaId;
  String? _categoriaOriginal;
  String? _unidad;
  String? _unidadOriginal;

  bool _cargando = false;
  String? _errorCarga;
  bool _guardando = false;
  bool _unidadBloqueada = false;
  int _stock = 0;
  double _costoPromedio = 0;

  bool get _edicion => widget.productoId != null;

  @override
  void initState() {
    super.initState();
    if (_edicion) _cargar();
  }

  @override
  void dispose() {
    for (final c in [_codigo, _nombre, _descripcion, _marca, _precio, _stockMinimo]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    try {
      final id = widget.productoId!;
      final datos = await _service.obtener(id);
      final historial = await _service.tieneHistorial(id);
      if (!mounted) return;
      if (datos == null) {
        setState(() {
          _cargando = false;
          _errorCarga = 'El producto ya no existe.';
        });
        return;
      }
      num n(Object? v) => v is num ? v : 0;
      _codigo.text = '${datos['codigo'] ?? ''}';
      _nombre.text = '${datos['nombre'] ?? ''}';
      _descripcion.text = '${datos['descripcion'] ?? ''}';
      _marca.text = '${datos['marca'] ?? ''}';
      _precio.text = n(datos['precioVenta'] ?? datos['precio']).toStringAsFixed(2);
      _stockMinimo.text = '${n(datos['stockMinimo']).toInt()}';
      setState(() {
        _categoriaId = _categoriaOriginal = '${datos['categoriaId'] ?? ''}';
        _unidad = _unidadOriginal = '${datos['unidadMedida'] ?? ''}';
        _stock = n(datos['stock']).toInt();
        _costoPromedio = n(datos['costoPromedio']).toDouble();
        _unidadBloqueada = historial;
        _cargando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _errorCarga = 'No se pudo cargar el producto. Revisa tu conexión.';
      });
    }
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _guardando = true);

    final datos = <String, dynamic>{
      'codigo': _codigo.text.trim().toUpperCase(),
      'nombre': _nombre.text.trim(),
      'descripcion': _descripcion.text.trim(),
      'categoriaId': _categoriaId,
      'marca': _marca.text.trim(),
      'unidadMedida': _unidad,
      'precioVenta': double.parse(_precio.text.trim().replaceAll(',', '.')),
      'stockMinimo': int.parse(_stockMinimo.text.trim()),
    };

    String? error;
    try {
      if (_edicion) {
        await _service.actualizar(widget.productoId!, datos);
      } else {
        await _service.crear(datos);
      }
    } on StateError catch (e) {
      error = e.message;
    } on ArgumentError catch (e) {
      error = '${e.message}';
    } catch (_) {
      error = 'No se pudo guardar el producto. Revisa tu conexión e inténtalo de nuevo.';
    }

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (error != null) {
      setState(() => _guardando = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(error),
          backgroundColor: Theme.of(context).colorScheme.error,
        ));
      return;
    }
    Navigator.of(context).pop(true);
    messenger.showSnackBar(SnackBar(
      content: Text(_edicion ? 'Producto actualizado.' : 'Producto registrado.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_edicion ? 'Editar producto' : 'Nuevo producto')),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_errorCarga != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 56),
              const SizedBox(height: 12),
              Text(_errorCarga!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    }

    final precio = double.tryParse(_precio.text.trim().replaceAll(',', '.'));
    final advertirPrecio =
        precio != null && _costoPromedio > 0 && precio < _costoPromedio;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _infoInventario(),
                const SizedBox(height: 16),
                _texto(_codigo, 'Código', 'el código',
                    capitalizacion: TextCapitalization.characters),
                const SizedBox(height: 16),
                _texto(_nombre, 'Nombre', 'el nombre'),
                const SizedBox(height: 16),
                _campoCategoria(),
                const SizedBox(height: 16),
                _dos(
                  _texto(_marca, 'Marca', 'la marca'),
                  _campoUnidad(),
                ),
                const SizedBox(height: 16),
                _dos(
                  TextFormField(
                    controller: _precio,
                    enabled: !_guardando,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Precio de venta (L)',
                      border: OutlineInputBorder(),
                    ),
                    validator: Validaciones.decimalPositivo,
                    onChanged: (_) => setState(() {}),
                  ),
                  TextFormField(
                    controller: _stockMinimo,
                    enabled: !_guardando,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Stock mínimo',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => Validaciones.entero(v, minimo: 0),
                  ),
                ),
                if (advertirPrecio) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          color: Theme.of(context).colorScheme.tertiary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'El precio de venta es inferior al costo promedio '
                          '(${Formatos.moneda(_costoPromedio)}).',
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  controller: _descripcion,
                  enabled: !_guardando,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Descripción (opcional)',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _guardando ? null : _guardar,
                  icon: _guardando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_guardando
                      ? 'Guardando…'
                      : (_edicion ? 'Guardar cambios' : 'Registrar producto')),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _guardando ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoInventario() {
    final tema = Theme.of(context);
    final texto = _edicion
        ? 'Existencias: ${Formatos.unidades(_stock)} · Costo promedio: '
            '${Formatos.moneda(_costoPromedio)}\nEstos valores solo cambian '
            'con compras o ajustes de inventario.'
        : 'El producto se registra con existencias y costo promedio en 0. '
            'Las existencias se incorporan con compras o ajustes de entrada.';
    return Card(
      color: tema.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline),
            const SizedBox(width: 12),
            Expanded(child: Text(texto)),
          ],
        ),
      ),
    );
  }

  Widget _texto(
    TextEditingController controlador,
    String etiqueta,
    String campo, {
    TextCapitalization capitalizacion = TextCapitalization.words,
  }) {
    return TextFormField(
      controller: controlador,
      enabled: !_guardando,
      textCapitalization: capitalizacion,
      decoration: InputDecoration(
        labelText: etiqueta,
        border: const OutlineInputBorder(),
      ),
      validator: (v) => Validaciones.obligatorio(v, campo: campo),
    );
  }

  Widget _campoCategoria() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _categorias,
      builder: (context, snap) {
        if (snap.hasError) {
          return const InputDecorator(
            decoration: InputDecoration(
              labelText: 'Categoría',
              border: OutlineInputBorder(),
              errorText: 'No se pudieron cargar las categorías.',
            ),
            child: SizedBox(height: 20),
          );
        }
        if (!snap.hasData) {
          return const InputDecorator(
            decoration: InputDecoration(
              labelText: 'Categoría',
              border: OutlineInputBorder(),
              helperText: 'Cargando categorías…',
            ),
            child: SizedBox(height: 20, child: LinearProgressIndicator()),
          );
        }
        final docs = snap.data!.docs.where((d) =>
            d.data()['activo'] == true || d.id == _categoriaOriginal);
        final items = [
          for (final d in docs)
            DropdownMenuItem<String>(
              value: d.id,
              child: Text(
                '${d.data()['nombre'] ?? 'Sin nombre'}'
                '${d.data()['activo'] == true ? '' : ' (inactiva)'}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ];
        return DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: items.any((i) => i.value == _categoriaId) ? _categoriaId : null,
          items: items,
          onChanged: _guardando ? null : (v) => setState(() => _categoriaId = v),
          decoration: InputDecoration(
            labelText: 'Categoría',
            border: const OutlineInputBorder(),
            helperText: items.isEmpty
                ? 'No hay categorías activas. Crea o activa una primero.'
                : null,
          ),
          validator: (v) => v == null ? 'Selecciona una categoría.' : null,
        );
      },
    );
  }

  Widget _campoUnidad() {
    final opciones = [
      ..._unidadesBase,
      if (_unidadOriginal != null &&
          _unidadOriginal!.isNotEmpty &&
          !_unidadesBase.contains(_unidadOriginal))
        _unidadOriginal!,
    ];
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: opciones.contains(_unidad) ? _unidad : null,
      items: [
        for (final u in opciones) DropdownMenuItem(value: u, child: Text(u)),
      ],
      onChanged:
          (_guardando || _unidadBloqueada) ? null : (v) => setState(() => _unidad = v),
      decoration: InputDecoration(
        labelText: 'Unidad de medida',
        border: const OutlineInputBorder(),
        helperText: _unidadBloqueada ? 'Bloqueada: el producto tiene historial.' : null,
        helperMaxLines: 2,
      ),
      validator: (v) => v == null ? 'Selecciona una unidad.' : null,
    );
  }

  Widget _dos(Widget a, Widget b) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 520) {
          return Column(children: [a, const SizedBox(height: 16), b]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: a),
            const SizedBox(width: 16),
            Expanded(child: b),
          ],
        );
      },
    );
  }
}