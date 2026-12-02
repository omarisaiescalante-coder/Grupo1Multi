import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/reportes_service.dart';
import '../utils/formatos.dart';
import '../widgets/indicador_card.dart';
import 'ajustes_inventario_screen.dart';
import 'categorias_screen.dart';
import 'compras_screen.dart';
import 'movimientos_screen.dart';
import 'nueva_compra_screen.dart';
import 'productos_screen.dart';
import 'proveedores_screen.dart';
import 'reportes_screen.dart';

typedef _Fila = Map<String, dynamic>;

num _num(Object? v) => v is num ? v : 0;

DateTime _mesInicio() {
  final h = DateTime.now();
  return DateTime(h.year, h.month);
}

DateTime _mesFin() {
  final h = DateTime.now();
  return DateTime(h.year, h.month + 1, 0);
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _reportes = ReportesService(FirebaseFirestore.instance);
  late DateTime _desde = _mesInicio();
  late DateTime _hasta = _mesFin();
  late Stream<_Fila> _stream = _reportes.dashboard(desde: _desde, hasta: _hasta);

  bool get _esMesActual => _desde == _mesInicio() && _hasta == _mesFin();

  void _aplicar(DateTime desde, DateTime hasta) {
    setState(() {
      _desde = desde;
      _hasta = hasta;
      _stream = _reportes.dashboard(desde: desde, hasta: hasta);
    });
  }

  Future<void> _elegirPeriodo() async {
    final hoy = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(hoy.year + 1, 12, 31),
      initialDateRange: DateTimeRange(start: _desde, end: _hasta),
      helpText: 'Período de compras',
      saveText: 'Aplicar',
    );
    if (r != null) _aplicar(r.start, r.end);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard')),
      drawer: _menu(),
      body: StreamBuilder<_Fila>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return _Mensaje(
              icono: Icons.error_outline,
              titulo: 'No se pudieron cargar los indicadores',
              detalle: 'Revisa tu conexión e inténtalo de nuevo.',
              accion: FilledButton(
                onPressed: () => _aplicar(_desde, _hasta),
                child: const Text('Reintentar'),
              ),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = snap.data!;

          return LayoutBuilder(
            builder: (context, c) {
              final ancho = math.min(c.maxWidth, 1100.0) - 32;
              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _titulo('Inventario actual'),
                      _grid(ancho, [
                        IndicadorCard(
                          titulo: 'Productos activos',
                          valor: '${_num(d['productosActivos']).toInt()}',
                          icono: Icons.inventory_2_outlined,
                        ),
                        IndicadorCard(
                          titulo: 'Categorías activas',
                          valor: '${_num(d['categoriasActivas']).toInt()}',
                          icono: Icons.category_outlined,
                        ),
                        IndicadorCard(
                          titulo: 'Proveedores activos',
                          valor: '${_num(d['proveedoresActivos']).toInt()}',
                          icono: Icons.local_shipping_outlined,
                        ),
                        IndicadorCard(
                          titulo: 'Unidades disponibles',
                          valor: '${_num(d['unidadesDisponibles']).toInt()}',
                          icono: Icons.layers_outlined,
                        ),
                        IndicadorCard(
                          titulo: 'Existencias bajas',
                          valor: '${_num(d['productosConExistenciasBajas']).toInt()}',
                          icono: Icons.warning_amber_rounded,
                        ),
                        IndicadorCard(
                          titulo: 'Productos agotados',
                          valor: '${_num(d['productosAgotados']).toInt()}',
                          icono: Icons.remove_shopping_cart_outlined,
                        ),
                        IndicadorCard(
                          titulo: 'Valor al costo',
                          valor: Formatos.moneda(_num(d['valorAlCosto'])),
                          icono: Icons.payments_outlined,
                        ),
                        IndicadorCard(
                          titulo: 'Valor potencial de venta (estimado)',
                          valor: Formatos.moneda(_num(d['valorPotencialVenta'])),
                          icono: Icons.trending_up,
                        ),
                      ]),
                      const SizedBox(height: 24),
                      _titulo('Alertas de inventario'),
                      _AlertasCriticas(
                        key: ValueKey(
                          '${d['productosConExistenciasBajas']}-${d['productosAgotados']}',
                        ),
                        reportes: _reportes,
                        bajas: _num(d['productosConExistenciasBajas']).toInt(),
                        agotados: _num(d['productosAgotados']).toInt(),
                      ),
                      const SizedBox(height: 24),
                      _titulo('Compras del período'),
                      _selectorPeriodo(),
                      const SizedBox(height: 12),
                      _grid(ancho, [
                        IndicadorCard(
                          titulo: 'Compras confirmadas',
                          valor: '${_num(d['comprasConfirmadas']).toInt()}',
                          icono: Icons.receipt_long_outlined,
                        ),
                        IndicadorCard(
                          titulo: 'Monto confirmado',
                          valor: Formatos.moneda(_num(d['montoConfirmado'])),
                          icono: Icons.request_quote_outlined,
                        ),
                      ]),
                      const SizedBox(height: 8),
                      Text(
                        'Las compras anuladas no se incluyen. Los indicadores de '
                        'existencias y valoración no dependen del período.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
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

  Widget _titulo(String texto) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(texto, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _grid(double ancho, List<Widget> hijos) {
    const sep = 12.0;
    final cols = ancho >= 1000
        ? 4
        : ancho >= 700
            ? 3
            : ancho >= 380
                ? 2
                : 1;
    final w = (ancho - sep * (cols - 1)) / cols;
    return Wrap(
      spacing: sep,
      runSpacing: sep,
      children: [for (final h in hijos) SizedBox(width: w, child: h)],
    );
  }

  Widget _selectorPeriodo() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(
          onPressed: _elegirPeriodo,
          icon: const Icon(Icons.date_range),
          label: Text('${Formatos.fecha(_desde)} – ${Formatos.fecha(_hasta)}'),
        ),
        if (!_esMesActual)
          TextButton(
            onPressed: () => _aplicar(_mesInicio(), _mesFin()),
            child: const Text('Mes actual'),
          ),
      ],
    );
  }

  Widget _menu() {
    Widget seccion(String texto) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(texto, style: Theme.of(context).textTheme.labelLarge),
        );

    Widget item(IconData icono, String texto, Widget pantalla) => ListTile(
          leading: Icon(icono),
          title: Text(texto),
          onTap: () {
            Navigator.of(context).pop();
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => pantalla));
          },
        );

    return Drawer(
      child: SafeArea(
        child: ListView(
          children: [
            ListTile(
              title: Text('Sistema de inventarios',
                  style: Theme.of(context).textTheme.titleLarge),
              subtitle: const Text('Inventario, compras y proveedores'),
            ),
            ListTile(
              leading: const Icon(Icons.dashboard_outlined),
              title: const Text('Dashboard'),
              selected: true,
              onTap: () => Navigator.of(context).pop(),
            ),
            seccion('Inventario'),
            item(Icons.inventory_2_outlined, 'Productos', const ProductosScreen()),
            item(Icons.category_outlined, 'Categorías', const CategoriasScreen()),
            item(Icons.tune, 'Salidas y ajustes', const AjustesInventarioScreen()),
            item(Icons.swap_vert, 'Movimientos (Kardex)', const MovimientosScreen()),
            seccion('Abastecimiento'),
            item(Icons.local_shipping_outlined, 'Proveedores', const ProveedoresScreen()),
            item(Icons.add_shopping_cart, 'Nueva compra', const NuevaCompraScreen()),
            item(Icons.receipt_long_outlined, 'Historial de compras', const ComprasScreen()),
            seccion('Análisis'),
            item(Icons.bar_chart, 'Reportes', const ReportesScreen()),
          ],
        ),
      ),
    );
  }
}

class _AlertasCriticas extends StatefulWidget {
  const _AlertasCriticas({
    super.key,
    required this.reportes,
    required this.bajas,
    required this.agotados,
  });

  final ReportesService reportes;
  final int bajas;
  final int agotados;

  @override
  State<_AlertasCriticas> createState() => _AlertasCriticasState();
}

class _AlertasCriticasState extends State<_AlertasCriticas> {
  late final Future<List<_Fila>> _criticas = widget.reportes.existenciasCriticas();

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    if (widget.bajas == 0 && widget.agotados == 0) {
      return Card(
        child: ListTile(
          leading: Icon(Icons.check_circle_outline, color: tema.colorScheme.primary),
          title: const Text('Sin alertas'),
          subtitle: const Text('Todas las existencias están por encima del mínimo.'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.agotados > 0)
                  Chip(
                    avatar: Icon(Icons.remove_circle_outline,
                        color: tema.colorScheme.onErrorContainer, size: 18),
                    label: Text('${widget.agotados} agotados'),
                    backgroundColor: tema.colorScheme.errorContainer,
                    side: BorderSide.none,
                  ),
                if (widget.bajas > 0)
                  Chip(
                    avatar: Icon(Icons.warning_amber_rounded,
                        color: tema.colorScheme.onTertiaryContainer, size: 18),
                    label: Text('${widget.bajas} con existencias bajas'),
                    backgroundColor: tema.colorScheme.tertiaryContainer,
                    side: BorderSide.none,
                  ),
              ],
            ),
            FutureBuilder<List<_Fila>>(
              future: _criticas,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: LinearProgressIndicator(),
                  );
                }
                final filas = [...?snap.data]..sort((a, b) {
                    final ea = a['estadoStock'] == 'agotado' ? 0 : 1;
                    final eb = b['estadoStock'] == 'agotado' ? 0 : 1;
                    if (ea != eb) return ea.compareTo(eb);
                    return _num(b['cantidadParaMinimo']).compareTo(_num(a['cantidadParaMinimo']));
                  });
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    for (final f in filas.take(5))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${f['nombre'] ?? ''}'),
                        subtitle: Text(
                          'Stock: ${_num(f['stock']).toInt()} · Mínimo: ${_num(f['stockMinimo']).toInt()}',
                        ),
                        trailing: Text(
                          '${f['estadoStock'] ?? ''}',
                          style: tema.textTheme.labelMedium?.copyWith(
                            color: f['estadoStock'] == 'agotado'
                                ? tema.colorScheme.error
                                : tema.colorScheme.tertiary,
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ReportesScreen(reporteInicial: 2),
                          ),
                        ),
                        child: const Text('Ver reporte completo'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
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