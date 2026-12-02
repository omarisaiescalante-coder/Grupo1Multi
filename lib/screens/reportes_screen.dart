import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/productos_service.dart';
import '../services/proveedores_service.dart';
import '../services/reportes_service.dart';
import '../utils/formatos.dart';
import 'compra_detalle_screen.dart';

typedef _Fila = Map<String, dynamic>;

num _num(Object? v) => v is num ? v : 0;

DateTime? _dt(Object? v) => v is Timestamp ? v.toDate() : null;

String _txt(_Fila f, String c) => '${f[c] ?? ''}';

String _money(Object? v) => Formatos.moneda(_num(v));

String _int(Object? v) => '${_num(v).toInt()}';

const _tipos = {
  'entrada_compra': 'Entrada por compra',
  'salida': 'Salida',
  'ajuste_positivo': 'Ajuste positivo',
  'ajuste_negativo': 'Ajuste negativo',
  'anulacion_compra': 'Anulación de compra',
};

DateTimeRange _mesActual() {
  final h = DateTime.now();
  return DateTimeRange(start: DateTime(h.year, h.month), end: DateTime(h.year, h.month + 1, 0));
}

class ReportesScreen extends StatefulWidget {
  const ReportesScreen({super.key, this.reporteInicial = 0});

  /// 0 general, 1 por categoría, 2 críticas, 3 compras por período,
  /// 4 compras por proveedor, 5 Kardex.
  final int reporteInicial;

  @override
  State<ReportesScreen> createState() => _ReportesScreenState();
}

class _ReportesScreenState extends State<ReportesScreen> {
  final _r = ReportesService(FirebaseFirestore.instance);

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 6,
      initialIndex: widget.reporteInicial.clamp(0, 5).toInt(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Reportes de inventario'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Inventario general'),
              Tab(text: 'Por categoría'),
              Tab(text: 'Existencias críticas'),
              Tab(text: 'Compras por período'),
              Tab(text: 'Compras por proveedor'),
              Tab(text: 'Kardex por producto'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _KeepAlive(child: _InventarioGeneral(_r)),
            _KeepAlive(child: _PorCategoria(_r)),
            _KeepAlive(child: _Criticas(_r)),
            _KeepAlive(child: _ComprasPeriodo(_r)),
            _KeepAlive(child: _ComprasProveedor(_r)),
            _KeepAlive(child: _Kardex(_r)),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ 1. General

class _InventarioGeneral extends StatelessWidget {
  const _InventarioGeneral(this.r);

  final ReportesService r;

  @override
  Widget build(BuildContext context) {
    return _Carga<List<_Fila>>(
      cargar: r.inventarioGeneral,
      builder: (context, filas) {
        if (filas.isEmpty) {
          return const _Mensaje(
            icono: Icons.inventory_2_outlined,
            titulo: 'Sin productos',
            detalle: 'Aún no hay productos registrados.',
          );
        }
        num suma(String c) => filas.fold<num>(0, (t, f) => t + _num(f[c]));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Seccion('Totales del inventario', [
              _Dato('Valor al costo', Formatos.moneda(suma('valorAlCosto'))),
              _Dato('Valor potencial de venta', Formatos.moneda(suma('valorPotencialVenta'))),
              _Dato('Utilidad potencial (estimada)', Formatos.moneda(suma('utilidadPotencial')),
                  destacado: true),
            ]),
            _Tabla(
              columnas: const [
                'Código',
                'Producto',
                'Categoría',
                'Stock',
                'Costo promedio',
                'Precio de venta',
                'Valor al costo',
                'Valor de venta',
                'Margen unit. (est.)',
                'Margen % (est.)',
                'Utilidad (est.)',
              ],
              numericas: const {3, 4, 5, 6, 7, 8, 9, 10},
              filas: [
                for (final f in filas) _filaGeneral(f),
              ],
            ),
            const _Nota(
              'Márgenes y utilidades son estimaciones comerciales con las existencias '
              'actuales; no representan ventas realizadas ni utilidades contables.',
            ),
          ],
        );
      },
    );
  }

  List<String> _filaGeneral(_Fila f) {
    final costo = _num(f['costoPromedio']);
    final sinCosto = costo <= 0;
    final pct = f['margenPotencialPorcentaje'];
    return [
      _txt(f, 'codigo'),
      '${_txt(f, 'nombre')}${f['activo'] == false ? ' (inactivo)' : ''}',
      f['categoria'] == null ? 'Sin categoría' : _txt(f, 'categoria'),
      _int(f['stock']),
      _money(costo),
      _money(f['precioVenta']),
      _money(f['valorAlCosto']),
      _money(f['valorPotencialVenta']),
      sinCosto ? '—' : _money(_num(f['precioVenta']) - costo),
      (sinCosto || pct == null) ? '—' : '${_num(pct).toStringAsFixed(2)}%',
      sinCosto ? '—' : _money(f['utilidadPotencial']),
    ];
  }
}

// ----------------------------------------------------------- 2. Categoría

class _PorCategoria extends StatelessWidget {
  const _PorCategoria(this.r);

  final ReportesService r;

  @override
  Widget build(BuildContext context) {
    return _Carga<List<_Fila>>(
      cargar: r.inventarioPorCategoria,
      builder: (context, filas) {
        if (filas.isEmpty) {
          return const _Mensaje(
            icono: Icons.category_outlined,
            titulo: 'Sin categorías',
            detalle: 'Aún no hay categorías registradas.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final f in filas) _tarjeta(context, f),
            const _Nota('El valor de venta es una estimación comercial.'),
          ],
        );
      },
    );
  }

  Widget _tarjeta(BuildContext context, _Fila f) {
    final criticos = (f['productosCriticos'] as List).cast<_Fila>();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(_txt(f, 'categoria')),
        subtitle: Text(
          '${_int(f['cantidadProductos'])} productos · '
          '${Formatos.unidades(_num(f['unidadesDisponibles']).toInt())}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          _Dato('Valor al costo', _money(f['valorAlCosto'])),
          _Dato('Valor potencial de venta', _money(f['valorPotencialVenta'])),
          _Dato('Agotados o con existencias bajas', '${criticos.length}'),
          for (final p in criticos)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${_txt(p, 'nombre')}${p['activo'] == false ? ' (inactivo)' : ''}'),
              subtitle: Text('Stock ${_int(p['stock'])} · Mínimo ${_int(p['stockMinimo'])}'),
              trailing: Text(_num(p['stock']) == 0 ? 'Agotado' : 'Existencias bajas'),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- 3. Críticas

class _Criticas extends StatelessWidget {
  const _Criticas(this.r);

  final ReportesService r;

  @override
  Widget build(BuildContext context) {
    return _Carga<List<_Fila>>(
      cargar: r.existenciasCriticas,
      builder: (context, datos) {
        if (datos.isEmpty) {
          return const _Mensaje(
            icono: Icons.check_circle_outline,
            titulo: 'Sin existencias críticas',
            detalle: 'Todos los productos activos están por encima del mínimo.',
          );
        }
        final filas = [...datos]..sort((a, b) {
            final ea = a['estadoStock'] == 'agotado' ? 0 : 1;
            final eb = b['estadoStock'] == 'agotado' ? 0 : 1;
            if (ea != eb) return ea.compareTo(eb);
            return _num(b['cantidadParaMinimo']).compareTo(_num(a['cantidadParaMinimo']));
          });
        final agotados = filas.where((f) => f['estadoStock'] == 'agotado').length;
        final tema = Theme.of(context);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Agotados: $agotados · Existencias bajas: ${filas.length - agotados}',
                style: tema.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final f in filas)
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
                            Text(_txt(f, 'nombre'),
                                style: tema.textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.bold)),
                            Text(
                                '${_txt(f, 'codigo')} · ${f['categoria'] ?? 'Sin categoría'}',
                                style: tema.textTheme.bodySmall),
                            const SizedBox(height: 4),
                            Text('Stock: ${_int(f['stock'])} · Mínimo: ${_int(f['stockMinimo'])}'),
                            Text('Faltan ${_int(f['cantidadParaMinimo'])} para alcanzar el mínimo'),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        side: BorderSide.none,
                        label: Text(f['estadoStock'] == 'agotado' ? 'Agotado' : 'Existencias bajas'),
                        backgroundColor: f['estadoStock'] == 'agotado'
                            ? tema.colorScheme.errorContainer
                            : tema.colorScheme.tertiaryContainer,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ------------------------------------------------- 4. Compras por período

class _ComprasPeriodo extends StatefulWidget {
  const _ComprasPeriodo(this.r);

  final ReportesService r;

  @override
  State<_ComprasPeriodo> createState() => _ComprasPeriodoState();
}

class _ComprasPeriodoState extends State<_ComprasPeriodo> {
  DateTimeRange _rango = _mesActual();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _RangoFechas(rango: _rango, alCambiar: (v) => setState(() => _rango = v)),
          ),
        ),
        Expanded(
          child: _Carga<_Fila>(
            key: ValueKey(_rango),
            cargar: () => widget.r.comprasPorPeriodo(desde: _rango.start, hasta: _rango.end),
            builder: (context, d) {
              final compras = (d['compras'] as List).cast<_Fila>();
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  _Seccion('Compras confirmadas', [
                    _Dato('Desde', Formatos.fecha(d['desde'] as DateTime)),
                    _Dato('Hasta', Formatos.fecha(d['hasta'] as DateTime)),
                    _Dato('Compras confirmadas', _int(d['comprasConfirmadas'])),
                    _Dato('Unidades adquiridas',
                        Formatos.unidades(_num(d['unidadesConfirmadas']).toInt())),
                    _Dato('Monto acumulado', _money(d['montoConfirmado']), destacado: true),
                  ]),
                  _Seccion('Compras anuladas (separadas)', [
                    _Dato('Compras anuladas', _int(d['comprasAnuladas'])),
                    _Dato('Monto anulado', _money(d['montoAnulado'])),
                  ]),
                  if (compras.isEmpty)
                    const _Nota('No hay compras en el período seleccionado.')
                  else
                    for (final c in compras) _CompraTile(c),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------ 5. Compras por proveedor

class _ComprasProveedor extends StatefulWidget {
  const _ComprasProveedor(this.r);

  final ReportesService r;

  @override
  State<_ComprasProveedor> createState() => _ComprasProveedorState();
}

class _ComprasProveedorState extends State<_ComprasProveedor> {
  late final _proveedores = ProveedoresService(FirebaseFirestore.instance).listar();
  String? _id;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: StreamBuilder<List<_Fila>>(
            stream: _proveedores,
            builder: (context, snap) {
              if (snap.hasError) {
                return const Text('No se pudieron cargar los proveedores.');
              }
              if (!snap.hasData) return const LinearProgressIndicator();
              final lista = snap.data!;
              return DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: lista.any((p) => p['id'] == _id) ? _id : null,
                decoration: const InputDecoration(
                  labelText: 'Proveedor',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final p in lista)
                    DropdownMenuItem(
                      value: '${p['id']}',
                      child: Text(
                        '${_txt(p, 'nombreEmpresa')}${p['activo'] == true ? '' : ' (inactivo)'}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _id = v),
              );
            },
          ),
        ),
        Expanded(
          child: _id == null
              ? const _Mensaje(
                  icono: Icons.local_shipping_outlined,
                  titulo: 'Selecciona un proveedor',
                  detalle: 'El reporte se genera al elegir uno.',
                )
              : _Carga<_Fila>(
                  key: ValueKey(_id),
                  cargar: () => widget.r.comprasPorProveedor(_id!),
                  builder: _contenido,
                ),
        ),
      ],
    );
  }

  Widget _contenido(BuildContext context, _Fila d) {
    final prov = d['proveedor'] as _Fila;
    final productos = (d['productosAdquiridos'] as List).cast<_Fila>();
    final compras = (d['compras'] as List).cast<_Fila>();
    final ultima = _dt(d['ultimaCompraConfirmada']);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        _Seccion('Proveedor', [
          _Dato('Nombre', _txt(prov, 'nombreEmpresa')),
          _Dato('Código', _txt(prov, 'codigo')),
          _Dato('RTN', _txt(prov, 'rtn')),
          _Dato('Contacto', _txt(prov, 'contacto')),
          _Dato('Teléfono', _txt(prov, 'telefono')),
          _Dato('Correo', _txt(prov, 'correo')),
        ]),
        _Seccion('Compras confirmadas', [
          _Dato('Compras', _int(d['comprasConfirmadas'])),
          _Dato('Unidades adquiridas', Formatos.unidades(_num(d['unidadesConfirmadas']).toInt())),
          _Dato('Monto acumulado', _money(d['montoConfirmado']), destacado: true),
          _Dato('Última compra', ultima == null ? 'Sin compras confirmadas' : Formatos.fecha(ultima)),
        ]),
        if (_num(d['comprasAnuladas']) > 0)
          _Seccion('Compras anuladas (separadas)', [
            _Dato('Compras anuladas', _int(d['comprasAnuladas'])),
            _Dato('Monto anulado', _money(d['montoAnulado'])),
          ]),
        if (productos.isNotEmpty) ...[
          Text('Productos adquiridos', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          _Tabla(
            columnas: const ['Código', 'Producto', 'Unidades', 'Monto'],
            numericas: const {2, 3},
            filas: [
              for (final p in productos)
                [
                  _txt(p, 'codigoProducto'),
                  _txt(p, 'nombreProducto'),
                  _int(p['cantidad']),
                  _money(p['monto']),
                ],
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (compras.isEmpty)
          const _Nota('Este proveedor no tiene compras registradas.')
        else ...[
          Text('Compras', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final c in compras) _CompraTile(c),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------- 6. Kardex

class _Kardex extends StatefulWidget {
  const _Kardex(this.r);

  final ReportesService r;

  @override
  State<_Kardex> createState() => _KardexState();
}

class _KardexState extends State<_Kardex> {
  late final _productos = ProductosService().listar();
  String? _id;
  DateTimeRange _rango = () {
    final h = DateTime.now();
    return DateTimeRange(start: DateTime(h.year), end: DateTime(h.year, h.month, h.day));
  }();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StreamBuilder<QuerySnapshot<_Fila>>(
                stream: _productos,
                builder: (context, snap) {
                  if (snap.hasError) return const Text('No se pudieron cargar los productos.');
                  if (!snap.hasData) return const LinearProgressIndicator();
                  final docs = snap.data!.docs;
                  return DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: docs.any((d) => d.id == _id) ? _id : null,
                    decoration: const InputDecoration(
                      labelText: 'Producto',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final d in docs)
                        DropdownMenuItem(
                          value: d.id,
                          child: Text(
                            '${d.data()['codigo'] ?? ''} · ${d.data()['nombre'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _id = v),
                  );
                },
              ),
              const SizedBox(height: 8),
              _RangoFechas(rango: _rango, alCambiar: (v) => setState(() => _rango = v)),
            ],
          ),
        ),
        Expanded(
          child: _id == null
              ? const _Mensaje(
                  icono: Icons.swap_vert,
                  titulo: 'Selecciona un producto',
                  detalle: 'El Kardex se genera al elegir uno.',
                )
              : _Carga<_Fila>(
                  key: ValueKey('$_id-$_rango'),
                  cargar: () => widget.r.kardexPorProducto(
                    productoId: _id!,
                    desde: _rango.start,
                    hasta: _rango.end,
                  ),
                  builder: _contenido,
                ),
        ),
      ],
    );
  }

  Widget _contenido(BuildContext context, _Fila d) {
    final p = d['producto'] as _Fila;
    final movs = (d['movimientos'] as List).cast<_Fila>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        _Seccion('Producto', [
          _Dato('Código', _txt(p, 'codigo')),
          _Dato('Nombre', _txt(p, 'nombre')),
          _Dato('Existencias actuales', Formatos.unidades(_num(p['stock']).toInt())),
        ]),
        _Seccion(
          'Período ${Formatos.fecha(d['desde'] as DateTime)} – ${Formatos.fecha(d['hasta'] as DateTime)}',
          [
            _Dato('Saldo inicial', Formatos.unidades(_num(d['saldoInicial']).toInt())),
            _Dato('Saldo final', Formatos.unidades(_num(d['saldoFinal']).toInt()),
                destacado: true),
          ],
        ),
        if (movs.isEmpty)
          const _Nota('Sin movimientos en el período seleccionado.')
        else
          _Tabla(
            columnas: const [
              'Fecha',
              'Tipo',
              'Entrada',
              'Salida',
              'Saldo',
              'Costo unitario',
              'Costo promedio',
              'Motivo',
            ],
            numericas: const {2, 3, 4, 5, 6},
            filas: [
              for (final m in movs)
                [
                  _fechaHora(_dt(m['fecha'])),
                  _tipos[_txt(m, 'tipo')] ?? _txt(m, 'tipo'),
                  _num(m['entrada']) > 0 ? _int(m['entrada']) : '—',
                  _num(m['salida']) > 0 ? _int(m['salida']) : '—',
                  _int(m['stockPosterior']),
                  _money(m['costoUnitario']),
                  _money(m['costoPromedioPosterior']),
                  _txt(m, 'motivo'),
                ],
            ],
          ),
      ],
    );
  }
}

String _fechaHora(DateTime? v) {
  if (v == null) return '—';
  final l = v.toLocal();
  final h = l.hour.toString().padLeft(2, '0');
  final m = l.minute.toString().padLeft(2, '0');
  return '${Formatos.fecha(l)} $h:$m';
}

// ------------------------------------------------------------ Componentes

class _Carga<T> extends StatefulWidget {
  const _Carga({super.key, required this.cargar, required this.builder});

  final Future<T> Function() cargar;
  final Widget Function(BuildContext, T) builder;

  @override
  State<_Carga<T>> createState() => _CargaState<T>();
}

class _CargaState<T> extends State<_Carga<T>> {
  late Future<T> _futuro = widget.cargar();

  String _mensaje(Object e) {
    if (e is FirebaseException && e.code == 'failed-precondition') {
      return 'Falta un índice de Firestore para esta consulta. Crea el índice '
          'desde el enlace que aparece en la consola de depuración.';
    }
    if (e is StateError) return e.message;
    if (e is ArgumentError) return '${e.message}';
    return 'Revisa tu conexión e inténtalo de nuevo.';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _futuro,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return _Mensaje(
            icono: Icons.error_outline,
            titulo: 'No se pudo generar el reporte',
            detalle: _mensaje(snap.error!),
            accion: FilledButton(
              onPressed: () => setState(() => _futuro = widget.cargar()),
              child: const Text('Reintentar'),
            ),
          );
        }
        return widget.builder(context, snap.data as T);
      },
    );
  }
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _RangoFechas extends StatelessWidget {
  const _RangoFechas({required this.rango, required this.alCambiar});

  final DateTimeRange rango;
  final ValueChanged<DateTimeRange> alCambiar;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      icon: const Icon(Icons.date_range),
      label: Text('${Formatos.fecha(rango.start)} – ${Formatos.fecha(rango.end)}'),
      onPressed: () async {
        final r = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2020),
          lastDate: DateTime(DateTime.now().year + 1, 12, 31),
          initialDateRange: rango,
          saveText: 'Aplicar',
        );
        if (r != null) alCambiar(r);
      },
    );
  }
}

class _CompraTile extends StatelessWidget {
  const _CompraTile(this.c);

  final _Fila c;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final anulada = c['estado'] == 'anulada';
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => CompraDetalleScreen(compraId: '${c['id']}'),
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
                    Text(_txt(c, 'codigoCompra'),
                        style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                    Text('Factura ${_txt(c, 'numeroFactura')}'),
                    Text(Formatos.fecha(_dt(c['fechaCompra']))),
                    Text(Formatos.unidades(_num(c['cantidadUnidades']).toInt())),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _money(c['total']),
                    style: tema.textTheme.titleSmall?.copyWith(
                      decoration: anulada ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: BorderSide.none,
                    avatar: Icon(
                      anulada ? Icons.cancel_outlined : Icons.check_circle_outline,
                      size: 16,
                    ),
                    label: Text(anulada ? 'Anulada' : 'Confirmada'),
                    backgroundColor: anulada
                        ? tema.colorScheme.errorContainer
                        : tema.colorScheme.primaryContainer,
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

class _Tabla extends StatelessWidget {
  const _Tabla({required this.columnas, required this.filas, this.numericas = const {}});

  final List<String> columnas;
  final List<List<String>> filas;
  final Set<int> numericas;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 20,
          dataRowMinHeight: 40,
          dataRowMaxHeight: double.infinity,
          columns: [
            for (var i = 0; i < columnas.length; i++)
              DataColumn(label: Text(columnas[i]), numeric: numericas.contains(i)),
          ],
          rows: [
            for (final f in filas)
              DataRow(
                cells: [
                  for (final celda in f)
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 240),
                        child: Text(celda),
                      ),
                    ),
                ],
              ),
          ],
        ),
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
      margin: const EdgeInsets.only(bottom: 12),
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

class _Nota extends StatelessWidget {
  const _Nota(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(texto, style: Theme.of(context).textTheme.bodySmall),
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