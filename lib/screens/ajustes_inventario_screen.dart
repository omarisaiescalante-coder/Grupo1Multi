import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/inventario_service.dart';
import '../services/productos_service.dart';
import '../utils/formatos.dart';
import '../utils/validaciones.dart';
import '../widgets/estado_stock_badge.dart';

typedef _Fila = Map<String, dynamic>;

enum _Tipo {
  salida('Salida'),
  ajustePositivo('Ajuste positivo'),
  ajusteNegativo('Ajuste negativo');

  const _Tipo(this.etiqueta);
  final String etiqueta;
}

enum _Filtro { todos, agotados, bajas, disponibles }

num _num(Object? v) => v is num ? v : 0;

double _parse(String s) => double.parse(s.trim().replaceAll(',', '.'));

class AjustesInventarioScreen extends StatefulWidget {
  const AjustesInventarioScreen({super.key});

  @override
  State<AjustesInventarioScreen> createState() => _AjustesInventarioScreenState();
}

class _AjustesInventarioScreenState extends State<AjustesInventarioScreen>
    with SingleTickerProviderStateMixin {
  final _inventario = InventarioService();
  late final _productos = ProductosService().listar();
  late final _tab = TabController(length: 2, vsync: this);

  final _formKey = GlobalKey<FormState>();
  final _cantidad = TextEditingController();
  final _costo = TextEditingController();
  final _motivo = TextEditingController();
  final _busqueda = TextEditingController();

  _Tipo _tipo = _Tipo.salida;
  String? _productoId;
  _Filtro _filtro = _Filtro.todos;
  String _texto = '';
  bool _guardando = false;

  @override
  void dispose() {
    _tab.dispose();
    _cantidad.dispose();
    _costo.dispose();
    _motivo.dispose();
    _busqueda.dispose();
    super.dispose();
  }

  void _aviso(String mensaje, {bool error = false}) {
    final tema = Theme.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(mensaje),
        backgroundColor: error ? tema.colorScheme.error : null,
      ));
  }

  Future<void> _registrar(_Fila p) async {
    if (_guardando) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final cantidad = int.parse(_cantidad.text.trim());
    final stock = _num(p['stock']).toInt();
    if (_tipo != _Tipo.ajustePositivo && cantidad > stock) {
      _aviso('Existencias insuficientes: solo hay $stock.', error: true);
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Confirmar ${_tipo.etiqueta.toLowerCase()}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${p['codigo'] ?? ''} · ${p['nombre'] ?? ''}'),
            const SizedBox(height: 8),
            Text('Cantidad: ${Formatos.unidades(cantidad)}'),
            Text('Stock: $stock → ${_posterior(stock, cantidad)}'),
            if (_tipo == _Tipo.ajustePositivo)
              Text('Costo unitario: ${Formatos.moneda(_parse(_costo.text))}'),
            Text('Motivo: ${_motivo.text.trim()}'),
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
    _Fila? resultado;
    try {
      final id = _productoId!;
      final motivo = _motivo.text.trim();
      if (_tipo == _Tipo.salida) {
        resultado = await _inventario.registrarSalida(
          productoId: id,
          cantidad: cantidad,
          motivo: motivo,
        );
      } else {
        resultado = await _inventario.registrarAjuste(
          productoId: id,
          positivo: _tipo == _Tipo.ajustePositivo,
          cantidad: cantidad,
          motivo: motivo,
          costoUnitario: _tipo == _Tipo.ajustePositivo ? _parse(_costo.text) : null,
        );
      }
    } on StateError catch (e) {
      error = e.message;
    } on ArgumentError catch (e) {
      error = '${e.message}';
    } catch (_) {
      error = 'No se pudo registrar el movimiento. Revisa tu conexión e inténtalo de nuevo.';
    }

    if (!mounted) return;
    setState(() => _guardando = false);
    if (error != null) {
      _aviso(error, error: true);
      return;
    }
    final anterior = resultado?['stockAnterior'] ?? stock;
    final posterior = resultado?['stockPosterior'] ?? _posterior(stock, cantidad);
    _aviso('${_tipo.etiqueta} registrada. Stock: $anterior → $posterior');
    _cantidad.clear();
    _costo.clear();
    _motivo.clear();
    _formKey.currentState?.reset();
  }

  int _posterior(int stock, int cantidad) =>
      _tipo == _Tipo.ajustePositivo ? stock + cantidad : stock - cantidad;

  bool _agotado(_Fila p) => p['activo'] != false && _num(p['stock']) == 0;

  bool _bajo(_Fila p) =>
      p['activo'] != false &&
      _num(p['stock']) > 0 &&
      _num(p['stock']) <= _num(p['stockMinimo']);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Salidas y ajustes de inventario'),
        bottom: TabBar(
          controller: _tab,
          tabs: const [Tab(text: 'Registrar movimiento'), Tab(text: 'Existencias')],
        ),
      ),
      body: StreamBuilder<QuerySnapshot<_Fila>>(
        stream: _productos,
        builder: (context, snap) {
          if (snap.hasError) {
            return const _Mensaje(
              icono: Icons.error_outline,
              titulo: 'No se pudieron cargar los productos',
              detalle: 'Revisa tu conexión e inténtalo de nuevo.',
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final todos = [for (final d in snap.data!.docs) {...d.data(), 'id': d.id}];
          return TabBarView(
            controller: _tab,
            children: [_formulario(todos), _existencias(todos)],
          );
        },
      ),
    );
  }

  Widget _formulario(List<_Fila> todos) {
    final tema = Theme.of(context);
    final activos = todos.where((p) => p['activo'] != false).toList();
    _Fila? p;
    for (final x in activos) {
      if (x['id'] == _productoId) p = x;
    }
    final stock = p == null ? 0 : _num(p['stock']).toInt();
    final costoProm = p == null ? 0.0 : _num(p['costoPromedio']).toDouble();
    final cantidad = int.tryParse(_cantidad.text.trim());
    final positivo = _tipo == _Tipo.ajustePositivo;
    final insuficiente = p != null && cantidad != null && !positivo && cantidad > stock;
    final costoIngresado = double.tryParse(_costo.text.trim().replaceAll(',', '.'));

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
                Wrap(
                  spacing: 8,
                  children: [
                    for (final t in _Tipo.values)
                      ChoiceChip(
                        label: Text(t.etiqueta),
                        selected: _tipo == t,
                        onSelected: _guardando ? null : (_) => setState(() => _tipo = t),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: activos.any((x) => x['id'] == _productoId) ? _productoId : null,
                  decoration: const InputDecoration(
                    labelText: 'Producto',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final x in activos)
                      DropdownMenuItem(
                        value: '${x['id']}',
                        child: Text('${x['codigo'] ?? ''} · ${x['nombre'] ?? ''}',
                            overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: _guardando ? null : (v) => setState(() => _productoId = v),
                  validator: (v) => v == null ? 'Selecciona un producto.' : null,
                ),
                if (p != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      EstadoStockBadge(
                        stock: stock,
                        stockMinimo: _num(p['stockMinimo']).toInt(),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Stock: $stock · Costo promedio: ${Formatos.moneda(costoProm)}',
                          style: tema.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  controller: _cantidad,
                  enabled: !_guardando,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: 'Cantidad',
                    border: const OutlineInputBorder(),
                    errorText: insuficiente ? 'Existencias insuficientes: solo hay $stock.' : null,
                  ),
                  validator: (v) => Validaciones.entero(v, minimo: 1),
                  onChanged: (_) => setState(() {}),
                ),
                if (positivo) ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _costo,
                    enabled: !_guardando,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    decoration: const InputDecoration(
                      labelText: 'Costo unitario (L)',
                      border: OutlineInputBorder(),
                    ),
                    validator: Validaciones.decimalPositivo,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  controller: _motivo,
                  enabled: !_guardando,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Motivo (obligatorio)',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => Validaciones.obligatorio(v, campo: 'el motivo'),
                ),
                if (p != null && cantidad != null && cantidad > 0 && !insuficiente) ...[
                  const SizedBox(height: 16),
                  Card(
                    color: tema.colorScheme.surfaceContainerHighest,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Stock actual: $stock'),
                          Text('Stock posterior: ${_posterior(stock, cantidad)}',
                              style: tema.textTheme.titleSmall),
                          if (positivo && costoIngresado != null && costoIngresado > 0)
                            Text(
                              'Costo promedio estimado: ${Formatos.moneda(_costoEstimado(stock, costoProm, cantidad, costoIngresado))}',
                              style: tema.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: (_guardando || p == null || insuficiente) ? null : () => _registrar(p!),
                  icon: _guardando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_guardando ? 'Registrando…' : 'Registrar ${_tipo.etiqueta.toLowerCase()}'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double _costoEstimado(int stock, double costoProm, int cantidad, double costoUnit) {
    final posterior = stock + cantidad;
    if (stock <= 0) return costoUnit;
    return ((stock * costoProm) + (cantidad * costoUnit)) / posterior;
  }

  // ----------------------------------------------------------- Existencias

  Widget _existencias(List<_Fila> todos) {
    final t = _texto.trim().toLowerCase();
    final filtrados = todos.where((p) {
      if (t.isNotEmpty &&
          !['nombre', 'codigo', 'marca'].any((c) => '${p[c] ?? ''}'.toLowerCase().contains(t))) {
        return false;
      }
      return switch (_filtro) {
        _Filtro.todos => true,
        _Filtro.agotados => _agotado(p),
        _Filtro.bajas => _bajo(p),
        _Filtro.disponibles => p['activo'] != false && !_agotado(p) && !_bajo(p),
      };
    }).toList();
    final nAgotados = todos.where(_agotado).length;
    final nBajos = todos.where(_bajo).length;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Column(
          children: [
            Padding(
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
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final (f, e) in [
                          (_Filtro.todos, 'Todos'),
                          (_Filtro.agotados, 'Agotados ($nAgotados)'),
                          (_Filtro.bajas, 'Existencias bajas ($nBajos)'),
                          (_Filtro.disponibles, 'Disponibles'),
                        ])
                          ChoiceChip(
                            label: Text(e),
                            selected: _filtro == f,
                            onSelected: (_) => setState(() => _filtro = f),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: todos.isEmpty
                  ? const _Mensaje(
                      icono: Icons.inventory_2_outlined,
                      titulo: 'Aún no hay productos',
                      detalle: 'Registra productos para controlar sus existencias.',
                    )
                  : filtrados.isEmpty
                      ? const _Mensaje(
                          icono: Icons.search_off,
                          titulo: 'Sin resultados',
                          detalle: 'Ningún producto coincide con la búsqueda o el filtro.',
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: filtrados.length,
                          itemBuilder: (_, i) => _tarjetaProducto(filtrados[i]),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjetaProducto(_Fila p) {
    final tema = Theme.of(context);
    final activo = p['activo'] != false;
    final stock = _num(p['stock']).toInt();
    return Card(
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
                  Text('${p['nombre'] ?? ''}',
                      style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                  Text('${p['codigo'] ?? ''} · ${p['marca'] ?? ''}', style: tema.textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text('Stock: $stock · Mínimo: ${_num(p['stockMinimo']).toInt()}'),
                  const SizedBox(height: 4),
                  EstadoStockBadge(
                    stock: stock,
                    stockMinimo: _num(p['stockMinimo']).toInt(),
                    activo: activo,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: activo
                  ? () {
                      setState(() => _productoId = '${p['id']}');
                      _tab.animateTo(0);
                    }
                  : null,
              child: const Text('Registrar'),
            ),
          ],
        ),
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