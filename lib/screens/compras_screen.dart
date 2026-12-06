import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/compras_service.dart';
import '../services/proveedores_service.dart';
import '../utils/formatos.dart';
import 'compra_detalle_screen.dart';
import 'nueva_compra_screen.dart';

typedef _Fila = Map<String, dynamic>;

num _num(Object? v) => v is num ? v : 0;

DateTime? _dt(Object? v) => v is Timestamp ? v.toDate() : null;

String _txt(_Fila f, String c) => '${f[c] ?? ''}';

class ComprasScreen extends StatefulWidget {
  const ComprasScreen({super.key});

  @override
  State<ComprasScreen> createState() => _ComprasScreenState();
}

class _ComprasScreenState extends State<ComprasScreen> {
  late final _compras = ComprasService().listar();
  late final _proveedores = ProveedoresService(FirebaseFirestore.instance).listar();

  final _busqueda = TextEditingController();
  String _texto = '';
  String? _proveedorId;
  String? _estado;
  DateTimeRange? _rango;

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  bool _coincide(_Fila c, Map<String, String> proveedores) {
    final t = _texto.trim().toLowerCase();
    if (t.isNotEmpty) {
      final campos = [
        _txt(c, 'codigoCompra'),
        _txt(c, 'numeroFactura'),
        proveedores[c['proveedorId']] ?? '',
      ];
      if (!campos.any((x) => x.toLowerCase().contains(t))) return false;
    }
    if (_proveedorId != null && c['proveedorId'] != _proveedorId) return false;
    if (_estado != null && c['estado'] != _estado) return false;
    final r = _rango;
    if (r != null) {
      final f = _dt(c['fechaCompra']);
      if (f == null) return false;
      final dia = DateTime(f.year, f.month, f.day);
      if (dia.isBefore(r.start) || dia.isAfter(r.end)) return false;
    }
    return true;
  }

  void _limpiar() {
    _busqueda.clear();
    setState(() {
      _texto = '';
      _proveedorId = null;
      _estado = null;
      _rango = null;
    });
  }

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
      appBar: AppBar(title: const Text('Historial de compras')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const NuevaCompraScreen()),
        ),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Nueva compra'),
      ),
      body: StreamBuilder<List<_Fila>>(
        stream: _proveedores,
        builder: (context, provSnap) {
          final listaProv = provSnap.data ?? const <_Fila>[];
          final nombres = {for (final p in listaProv) '${p['id']}': _txt(p, 'nombreEmpresa')};
          return StreamBuilder<List<_Fila>>(
            stream: _compras,
            builder: (context, snap) {
              if (snap.hasError) {
                return const _Mensaje(
                  icono: Icons.error_outline,
                  titulo: 'No se pudo cargar el historial',
                  detalle: 'Revisa tu conexión e inténtalo de nuevo.',
                );
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final todas = snap.data!;
              final filtradas = todas.where((c) => _coincide(c, nombres)).toList();
              final confirmadas = filtradas.where((c) => c['estado'] == 'confirmada');
              final monto = confirmadas.fold<num>(0, (t, c) => t + _num(c['total']));

              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    children: [
                      _filtros(listaProv),
                      if (todas.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${filtradas.length} de ${todas.length} compras · '
                              'Confirmadas: ${confirmadas.length} · ${Formatos.moneda(monto)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      Expanded(child: _lista(todas, filtradas, nombres)),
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

  Widget _filtros(List<_Fila> proveedores) {
    final activos = [_proveedorId, _estado, _rango].where((f) => f != null).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          TextField(
            controller: _busqueda,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Buscar por código, factura o proveedor',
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
                      width: 260,
                      child: DropdownButtonFormField<String?>(
                        isExpanded: true,
                       initialValue: proveedores.any((p) => p['id'] == _proveedorId) ? _proveedorId : null,
                        decoration: const InputDecoration(
                          labelText: 'Proveedor',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
                          for (final p in proveedores)
                            DropdownMenuItem<String?>(
                              value: '${p['id']}',
                              child: Text(_txt(p, 'nombreEmpresa'), overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) => setState(() => _proveedorId = v),
                      ),
                    ),
                    SizedBox(
                      width: 260,
                      child: DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: _estado,
                        decoration: const InputDecoration(
                          labelText: 'Estado',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem<String?>(value: null, child: Text('Todos')),
                          DropdownMenuItem<String?>(value: 'confirmada', child: Text('Confirmadas')),
                          DropdownMenuItem<String?>(value: 'anulada', child: Text('Anuladas')),
                        ],
                        onChanged: (v) => setState(() => _estado = v),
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
        ],
      ),
    );
  }

  Widget _lista(List<_Fila> todas, List<_Fila> filtradas, Map<String, String> nombres) {
    if (todas.isEmpty) {
      return const _Mensaje(
        icono: Icons.receipt_long_outlined,
        titulo: 'Aún no hay compras',
        detalle: 'Registra la primera con el botón «Nueva compra».',
      );
    }
    if (filtradas.isEmpty) {
      return _Mensaje(
        icono: Icons.search_off,
        titulo: 'Sin resultados',
        detalle: 'Ninguna compra coincide con la búsqueda o los filtros.',
        accion: TextButton(onPressed: _limpiar, child: const Text('Limpiar filtros')),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      itemCount: filtradas.length,
      itemBuilder: (_, i) => _tarjeta(filtradas[i], nombres),
    );
  }

  Widget _tarjeta(_Fila c, Map<String, String> nombres) {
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
                    Text(nombres[c['proveedorId']] ?? 'Proveedor no disponible'),
                    Text('Factura ${_txt(c, 'numeroFactura')} · ${Formatos.fecha(_dt(c['fechaCompra']))}'),
                    Text('${_num(c['cantidadProductos']).toInt()} productos · '
                        '${Formatos.unidades(_num(c['cantidadUnidades']).toInt())}'),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Formatos.moneda(_num(c['total'])),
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