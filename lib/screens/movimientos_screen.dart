import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/movimientos_service.dart';
import '../services/productos_service.dart';
import '../utils/formatos.dart';
import 'compra_detalle_screen.dart';

typedef _Fila = Map<String, dynamic>;

const _tipos = {
  'entrada_compra': 'Entrada por compra',
  'salida': 'Salida',
  'ajuste_positivo': 'Ajuste positivo',
  'ajuste_negativo': 'Ajuste negativo',
  'anulacion_compra': 'Anulación de compra',
};

num _num(Object? v) => v is num ? v : 0;

DateTime? _dt(Object? v) => v is Timestamp ? v.toDate() : null;

String _fechaHora(DateTime? v) {
  if (v == null) return '—';
  final l = v.toLocal();
  final h = l.hour.toString().padLeft(2, '0');
  final m = l.minute.toString().padLeft(2, '0');
  return '${Formatos.fecha(l)} $h:$m';
}

class MovimientosScreen extends StatefulWidget {
  const MovimientosScreen({super.key, this.productoId});

  /// Filtro inicial opcional para ver el Kardex individual de un producto.
  final String? productoId;

  @override
  State<MovimientosScreen> createState() => _MovimientosScreenState();
}

class _MovimientosScreenState extends State<MovimientosScreen> {
  late final _movimientos = MovimientosService().listar();
  late final _productos = ProductosService().listar();

  late String? _productoId = widget.productoId;
  String? _tipo;
  DateTimeRange? _rango;
  bool _recientesPrimero = false;

  bool _coincide(_Fila m) {
    if (_productoId != null && m['productoId'] != _productoId) return false;
    if (_tipo != null && m['tipo'] != _tipo) return false;
    final r = _rango;
    if (r != null) {
      final f = _dt(m['fecha']);
      if (f == null) return false;
      final dia = DateTime(f.year, f.month, f.day);
      if (dia.isBefore(r.start) || dia.isAfter(r.end)) return false;
    }
    return true;
  }

  void _limpiar() => setState(() {
        _productoId = null;
        _tipo = null;
        _rango = null;
      });

  Future<void> _elegirRango() async {
    final hoy = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(hoy.year + 1, 12, 31),
      initialDateRange: _rango,
      saveText: 'Aplicar',
    );
    if (r != null) setState(() => _rango = r);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Movimientos (Kardex)'),
        actions: [
          IconButton(
            tooltip: _recientesPrimero ? 'Más antiguos primero' : 'Más recientes primero',
            icon: Icon(_recientesPrimero ? Icons.arrow_downward : Icons.arrow_upward),
            onPressed: () => setState(() => _recientesPrimero = !_recientesPrimero),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<_Fila>>(
        stream: _productos,
        builder: (context, prodSnap) {
          final docs = prodSnap.data?.docs ?? const <QueryDocumentSnapshot<_Fila>>[];
          final productos = {for (final d in docs) d.id: d.data()};
          return StreamBuilder<List<_Fila>>(
            stream: _movimientos,
            builder: (context, snap) {
              if (snap.hasError) {
                return const _Mensaje(
                  icono: Icons.error_outline,
                  titulo: 'No se pudieron cargar los movimientos',
                  detalle: 'Revisa tu conexión e inténtalo de nuevo.',
                );
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final todos = snap.data!;
              var filtrados = todos.where(_coincide).toList();
              if (_recientesPrimero) filtrados = filtrados.reversed.toList();
              final entradas = filtrados
                  .where((m) => _num(m['variacionStock']) > 0)
                  .fold<int>(0, (t, m) => t + _num(m['cantidad']).toInt());
              final salidas = filtrados
                  .where((m) => _num(m['variacionStock']) < 0)
                  .fold<int>(0, (t, m) => t + _num(m['cantidad']).toInt());

              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    children: [
                      _filtros(productos),
                      if (todos.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${filtrados.length} de ${todos.length} movimientos · '
                              'Entradas: $entradas u · Salidas: $salidas u',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      Expanded(child: _lista(todos, filtrados, productos)),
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

  Widget _filtros(Map<String, _Fila> productos) {
    final activos = [_productoId, _tipo, _rango].where((f) => f != null).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: ExpansionTile(
        title: Text(activos == 0 ? 'Filtros' : 'Filtros ($activos)'),
        leading: const Icon(Icons.filter_list),
        initiallyExpanded: widget.productoId == null,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top:8,bottom: 8),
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
                SizedBox(
                  width: 300,
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: productos.containsKey(_productoId) ? _productoId : null,
                    decoration: const InputDecoration(
                      labelText: 'Producto',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
                      for (final e in productos.entries)
                        DropdownMenuItem<String?>(
                          value: e.key,
                          child: Text('${e.value['codigo'] ?? ''} · ${e.value['nombre'] ?? ''}',
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => _productoId = v),
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _tipo,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de movimiento',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
                      for (final e in _tipos.entries)
                        DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) => setState(() => _tipo = v),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _elegirRango,
                  icon: const Icon(Icons.date_range),
                  label: Text(_rango == null
                      ? 'Rango de fechas'
                      : '${Formatos.fecha(_rango!.start)} – ${Formatos.fecha(_rango!.end)}'),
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
    );
  }

  Widget _lista(List<_Fila> todos, List<_Fila> filtrados, Map<String, _Fila> productos) {
    if (todos.isEmpty) {
      return const _Mensaje(
        icono: Icons.swap_vert,
        titulo: 'Aún no hay movimientos',
        detalle: 'Las entradas, salidas y ajustes aparecerán aquí.',
      );
    }
    if (filtrados.isEmpty) {
      return _Mensaje(
        icono: Icons.search_off,
        titulo: 'Sin resultados',
        detalle: 'Ningún movimiento coincide con los filtros.',
        accion: TextButton(onPressed: _limpiar, child: const Text('Limpiar filtros')),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: filtrados.length,
      itemBuilder: (_, i) => _tarjeta(filtrados[i], productos),
    );
  }

  Widget _tarjeta(_Fila m, Map<String, _Fila> productos) {
    final tema = Theme.of(context);
    final variacion = _num(m['variacionStock']).toInt();
    final entrada = variacion > 0;
    final color = entrada ? tema.colorScheme.primary : tema.colorScheme.error;
    final tipo = '${m['tipo'] ?? ''}';
    final p = productos['${m['productoId']}'];
    final compraId = m['compraId'];
    final motivo = '${m['motivo'] ?? ''}'.trim();

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: compraId is String
            ? () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => CompraDetalleScreen(compraId: compraId),
                ))
            : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(entrada ? Icons.arrow_circle_down : Icons.arrow_circle_up, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_tipos[tipo] ?? tipo,
                        style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                    Text(
                      p == null
                          ? 'Producto no disponible'
                          : '${p['codigo'] ?? ''} · ${p['nombre'] ?? ''}',
                    ),
                    Text(_fechaHora(_dt(m['fecha'])), style: tema.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text('Stock: ${_num(m['stockAnterior']).toInt()} → '
                        '${_num(m['stockPosterior']).toInt()}'),
                    Text('Costo unitario: ${Formatos.moneda(_num(m['costoUnitario']))}'),
                    Text('Costo promedio: ${Formatos.moneda(_num(m['costoPromedioAnterior']))} → '
                        '${Formatos.moneda(_num(m['costoPromedioPosterior']))}'),
                    if (motivo.isNotEmpty) Text('Motivo: $motivo'),
                    if (compraId is String)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          tipo == 'anulacion_compra'
                              ? 'Generado por la anulación de una compra'
                              : 'Compra de origen: ver detalle',
                          style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.primary),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${entrada ? '+' : ''}$variacion',
                    style: tema.textTheme.titleMedium
                        ?.copyWith(color: color, fontWeight: FontWeight.bold),
                  ),
                  Text(entrada ? 'Entrada' : 'Salida', style: tema.textTheme.bodySmall),
                ],
              ),
            ],
          ),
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