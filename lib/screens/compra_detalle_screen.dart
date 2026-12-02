import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/compras_service.dart';
import '../services/detalle_compras_service.dart';
import '../services/proveedores_service.dart';
import '../utils/formatos.dart';
import '../utils/validaciones.dart';
import 'producto_detalle_screen.dart';

typedef _Fila = Map<String, dynamic>;

num _num(Object? v) => v is num ? v : 0;

DateTime? _dt(Object? v) => v is Timestamp ? v.toDate() : null;

String _txt(_Fila f, String c) => '${f[c] ?? ''}';

String _fechaHora(DateTime? v) {
  if (v == null) return '—';
  final l = v.toLocal();
  final h = l.hour.toString().padLeft(2, '0');
  final m = l.minute.toString().padLeft(2, '0');
  return '${Formatos.fecha(l)} $h:$m';
}

class CompraDetalleScreen extends StatefulWidget {
  const CompraDetalleScreen({super.key, required this.compraId});

  final String compraId;

  @override
  State<CompraDetalleScreen> createState() => _CompraDetalleScreenState();
}

class _CompraDetalleScreenState extends State<CompraDetalleScreen> {
  final _service = ComprasService();
  late final _compra = _service.observar(widget.compraId);
  late final _detalle = DetalleComprasService().porCompra(widget.compraId);
  late final _proveedores = ProveedoresService(FirebaseFirestore.instance).listar();

  Future<void> _anular(_Fila compra) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AnularDialog(
        service: _service,
        compraId: widget.compraId,
        codigo: _txt(compra, 'codigoCompra'),
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('Compra anulada. Existencias y costos restaurados.'),
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_Fila?>(
      stream: _compra,
      builder: (context, snap) {
        if (snap.hasError) {
          return _pantalla(const _Mensaje(
            icono: Icons.error_outline,
            titulo: 'No se pudo cargar la compra',
            detalle: 'Revisa tu conexión e inténtalo de nuevo.',
          ));
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return _pantalla(const Center(child: CircularProgressIndicator()));
        }
        final c = snap.data;
        if (c == null) {
          return _pantalla(const _Mensaje(
            icono: Icons.search_off,
            titulo: 'La compra no existe',
            detalle: 'No se encontró el documento solicitado.',
          ));
        }
        return Scaffold(
          appBar: AppBar(title: Text(_txt(c, 'codigoCompra'))),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _encabezado(c),
                  if (c['estado'] == 'anulada') _bannerAnulacion(c),
                  _informacion(c),
                  _productos(),
                  if (c['estado'] == 'confirmada') ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => _anular(c),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Anular compra'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _pantalla(Widget cuerpo) =>
      Scaffold(appBar: AppBar(title: const Text('Detalle de compra')), body: cuerpo);

  Widget _encabezado(_Fila c) {
    final tema = Theme.of(context);
    final anulada = c['estado'] == 'anulada';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_txt(c, 'codigoCompra'), style: tema.textTheme.headlineSmall),
                  const SizedBox(height: 4),
                  Text(
                    Formatos.moneda(_num(c['total'])),
                    style: tema.textTheme.titleLarge?.copyWith(
                      decoration: anulada ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ],
              ),
            ),
            Chip(
              side: BorderSide.none,
              avatar: Icon(anulada ? Icons.cancel_outlined : Icons.check_circle_outline, size: 18),
              label: Text(anulada ? 'Anulada' : 'Confirmada'),
              backgroundColor:
                  anulada ? tema.colorScheme.errorContainer : tema.colorScheme.primaryContainer,
            ),
          ],
        ),
      ),
    );
  }

  Widget _bannerAnulacion(_Fila c) {
    final tema = Theme.of(context);
    return Card(
      color: tema.colorScheme.errorContainer,
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Compra anulada',
                style: tema.textTheme.titleSmall
                    ?.copyWith(color: tema.colorScheme.onErrorContainer)),
            const SizedBox(height: 4),
            Text(
              'Fecha: ${_fechaHora(_dt(c['fechaAnulacion']))}\n'
              'Motivo: ${_txt(c, 'motivoAnulacion').isEmpty ? '—' : _txt(c, 'motivoAnulacion')}',
              style: TextStyle(color: tema.colorScheme.onErrorContainer),
            ),
          ],
        ),
      ),
    );
  }

  Widget _informacion(_Fila c) {
    final obs = _txt(c, 'observaciones').trim();
    return _Seccion('Información', [
      StreamBuilder<List<_Fila>>(
        stream: _proveedores,
        builder: (context, snap) {
          var nombre = '—';
          final lista = snap.data;
          if (lista != null) {
            nombre = 'Proveedor no disponible';
            for (final p in lista) {
              if (p['id'] == c['proveedorId']) {
                nombre = '${_txt(p, 'nombreEmpresa')} (${_txt(p, 'codigo')})';
              }
            }
          }
          return _Dato('Proveedor', nombre);
        },
      ),
      _Dato('Factura', _txt(c, 'numeroFactura')),
      _Dato('Fecha de compra', Formatos.fecha(_dt(c['fechaCompra']))),
      _Dato('Registrada', _fechaHora(_dt(c['fechaRegistro']))),
      _Dato('Productos diferentes', '${_num(c['cantidadProductos']).toInt()}'),
      _Dato('Unidades adquiridas', Formatos.unidades(_num(c['cantidadUnidades']).toInt())),
      _Dato('Total', Formatos.moneda(_num(c['total'])), destacado: true),
      _Dato('Observaciones', obs.isEmpty ? '—' : obs),
    ]);
  }

  Widget _productos() {
    final tema = Theme.of(context);
    return StreamBuilder<List<_Fila>>(
      stream: _detalle,
      builder: (context, snap) {
        Widget cuerpo;
        if (snap.hasError) {
          cuerpo = const Text('No se pudieron cargar los productos de la compra.');
        } else if (!snap.hasData) {
          cuerpo = const Padding(
            padding: EdgeInsets.all(8),
            child: LinearProgressIndicator(),
          );
        } else if (snap.data!.isEmpty) {
          cuerpo = const Text('Esta compra no tiene detalles registrados.');
        } else {
          cuerpo = Column(
            children: [
              for (final d in snap.data!)
                Card(
                  clipBehavior: Clip.antiAlias,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => ProductoDetalleScreen(productoId: _txt(d, 'productoId')),
                    )),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_txt(d, 'nombreProducto'),
                                    style: tema.textTheme.titleSmall
                                        ?.copyWith(fontWeight: FontWeight.bold)),
                                Text(_txt(d, 'codigoProducto'), style: tema.textTheme.bodySmall),
                                const SizedBox(height: 4),
                                Text('${Formatos.unidades(_num(d['cantidad']).toInt())} × '
                                    '${Formatos.moneda(_num(d['costoUnitario']))}'),
                                Text('Stock: ${_num(d['stockAnterior']).toInt()} → '
                                    '${_num(d['stockPosterior']).toInt()}'),
                                Text('Costo promedio: ${Formatos.moneda(_num(d['costoPromedioAnterior']))} → '
                                    '${Formatos.moneda(_num(d['costoPromedioPosterior']))}'),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(Formatos.moneda(_num(d['subtotal'])),
                              style: tema.textTheme.titleSmall),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        }
        return _Seccion('Productos adquiridos', [cuerpo]);
      },
    );
  }
}

class _AnularDialog extends StatefulWidget {
  const _AnularDialog({required this.service, required this.compraId, required this.codigo});

  final ComprasService service;
  final String compraId;
  final String codigo;

  @override
  State<_AnularDialog> createState() => _AnularDialogState();
}

class _AnularDialogState extends State<_AnularDialog> {
  final _key = GlobalKey<FormState>();
  final _motivo = TextEditingController();
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (_guardando) return;
    if (!(_key.currentState?.validate() ?? false)) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.service.anular(compraId: widget.compraId, motivo: _motivo.text.trim());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StateError catch (e) {
      _fallar(e.message);
    } on ArgumentError catch (e) {
      _fallar('${e.message}');
    } catch (_) {
      _fallar('No se pudo anular la compra. Revisa tu conexión e inténtalo de nuevo.');
    }
  }

  void _fallar(String mensaje) {
    if (!mounted) return;
    setState(() {
      _guardando = false;
      _error = mensaje;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return PopScope(
      canPop: !_guardando,
      child: AlertDialog(
        title: Text('Anular ${widget.codigo}'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: _key,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Se revertirán las existencias y los costos promedio de todos los '
                    'productos. Solo es posible si ninguno tuvo movimientos posteriores a '
                    'esta compra. La compra y sus detalles se conservan en el historial.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _motivo,
                    enabled: !_guardando,
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Motivo de la anulación',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                    validator: (v) => Validaciones.obligatorio(v, campo: 'el motivo'),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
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
            style: FilledButton.styleFrom(backgroundColor: tema.colorScheme.error),
            onPressed: _guardando ? null : _confirmar,
            child: _guardando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Anular compra'),
          ),
        ],
      ),
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion(this.titulo, this.hijos);

  final String titulo;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titulo, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...hijos,
          ],
        ),
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato(this.etiqueta, this.valor, {this.destacado = false});

  final String etiqueta;
  final String valor;
  final bool destacado;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              etiqueta,
              style: tema.textTheme.bodyMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: Text(
              valor.isEmpty ? '—' : valor,
              textAlign: TextAlign.end,
              style: (destacado ? tema.textTheme.titleSmall : tema.textTheme.bodyMedium)
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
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