import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/proveedores_service.dart';
import '../services/reportes_service.dart';
import '../utils/formatos.dart';
import '../utils/validaciones.dart';
import 'compra_detalle_screen.dart';

typedef _Fila = Map<String, dynamic>;

enum _Accion { historial, editar, estado, eliminar }

num _num(Object? v) => v is num ? v : 0;

DateTime? _dt(Object? v) => v is Timestamp ? v.toDate() : null;

String _txt(_Fila p, String campo) => '${p[campo] ?? ''}';

class ProveedoresScreen extends StatefulWidget {
  const ProveedoresScreen({super.key});

  @override
  State<ProveedoresScreen> createState() => _ProveedoresScreenState();
}

class _ProveedoresScreenState extends State<ProveedoresScreen> {
  late final _service = ProveedoresService(FirebaseFirestore.instance);
  late final _reportes = ReportesService(FirebaseFirestore.instance);
  late final _lista = _service.listar();

  final _busqueda = TextEditingController();
  String _texto = '';
  bool? _activo;
  final _enProceso = <String>{};

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  bool _coincide(_Fila p) {
    final t = _texto.trim().toLowerCase();
    if (t.isNotEmpty &&
        !['nombreEmpresa', 'codigo', 'rtn']
            .any((c) => _txt(p, c).toLowerCase().contains(t))) {
      return false;
    }
    return _activo == null || (p['activo'] == true) == _activo;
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

  Future<void> _formulario([_Fila? proveedor]) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProveedorDialog(service: _service, proveedor: proveedor),
    );
    if (ok == true && mounted) {
      _aviso(proveedor == null ? 'Proveedor registrado.' : 'Proveedor actualizado.');
    }
  }

  Future<void> _historial(_Fila p) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _ProveedorDetallePage(proveedor: p, reportes: _reportes),
        ),
      );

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

  Future<void> _ejecutar(_Accion accion, _Fila p) async {
    final id = '${p['id']}';
    final nombre = _txt(p, 'nombreEmpresa');
    switch (accion) {
      case _Accion.historial:
        await _historial(p);
      case _Accion.editar:
        await _formulario(p);
      case _Accion.estado:
        final activar = p['activo'] != true;
        final ok = await _confirmar(
          activar ? 'Activar proveedor' : 'Desactivar proveedor',
          activar
              ? '«$nombre» podrá recibir nuevas compras.'
              : '«$nombre» no podrá recibir nuevas compras. Su historial se conserva.',
          activar ? 'Activar' : 'Desactivar',
        );
        if (!ok) return;
        await _operar(
          id,
          () => _service.cambiarEstado(id, activar),
          activar ? 'Proveedor activado.' : 'Proveedor desactivado.',
        );
      case _Accion.eliminar:
        final ok = await _confirmar(
          'Eliminar proveedor',
          '¿Eliminar «$nombre»? Esta acción no se puede deshacer.',
          'Eliminar',
        );
        if (!ok) return;
        await _operar(id, () => _service.eliminar(id), 'Proveedor eliminado.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Proveedores')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _formulario(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo proveedor'),
      ),
      body: StreamBuilder<List<_Fila>>(
        stream: _lista,
        builder: (context, snap) {
          if (snap.hasError) {
            return const _Mensaje(
              icono: Icons.error_outline,
              titulo: 'No se pudieron cargar los proveedores',
              detalle: 'Revisa tu conexión e inténtalo de nuevo.',
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final todos = snap.data!;
          final filtrados = todos.where(_coincide).toList();

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                children: [
                  _filtros(),
                  if (todos.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${filtrados.length} de ${todos.length} proveedores',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                  Expanded(child: _cuerpoLista(todos, filtrados)),
                ],
              ),
            ),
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
              hintText: 'Buscar por nombre, código o RTN',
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
                  ('Todos', null),
                  ('Activos', true),
                  ('Inactivos', false),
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

  Widget _cuerpoLista(List<_Fila> todos, List<_Fila> filtrados) {
    if (todos.isEmpty) {
      return const _Mensaje(
        icono: Icons.local_shipping_outlined,
        titulo: 'Aún no hay proveedores',
        detalle: 'Registra el primero con el botón «Nuevo proveedor».',
      );
    }
    if (filtrados.isEmpty) {
      return _Mensaje(
        icono: Icons.search_off,
        titulo: 'Sin resultados',
        detalle: 'Ningún proveedor coincide con la búsqueda o el filtro.',
        accion: TextButton(onPressed: _limpiar, child: const Text('Limpiar filtros')),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      itemCount: filtrados.length,
      itemBuilder: (_, i) => _tarjeta(filtrados[i]),
    );
  }

  Widget _tarjeta(_Fila p) {
    final tema = Theme.of(context);
    final activo = p['activo'] == true;
    final enProceso = _enProceso.contains('${p['id']}');

    return Opacity(
      opacity: activo ? 1 : 0.7,
      child: Card(
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          onTap: enProceso ? null : () => _historial(p),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.local_shipping_outlined,
                    color: activo ? tema.colorScheme.primary : tema.colorScheme.outline),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_txt(p, 'nombreEmpresa'),
                          style: tema.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      Text('${_txt(p, 'codigo')} · RTN ${_txt(p, 'rtn')}',
                          style: tema.textTheme.bodySmall),
                      Text('Contacto: ${_txt(p, 'contacto')}'),
                      Text('${_txt(p, 'telefono')} · ${_txt(p, 'correo')}'),
                      const SizedBox(height: 6),
                      _EstadoChip(activo: activo),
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
                        onSelected: (a) => _ejecutar(a, p),
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: _Accion.historial,
                            child: ListTile(
                              leading: Icon(Icons.history),
                              title: Text('Ver compras'),
                            ),
                          ),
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
                              leading: Icon(activo
                                  ? Icons.toggle_off_outlined
                                  : Icons.toggle_on_outlined),
                              title: Text(activo ? 'Desactivar' : 'Activar'),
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
      ),
    );
  }
}

class _ProveedorDialog extends StatefulWidget {
  const _ProveedorDialog({required this.service, required this.proveedor});

  final ProveedoresService service;
  final _Fila? proveedor;

  @override
  State<_ProveedorDialog> createState() => _ProveedorDialogState();
}

class _ProveedorDialogState extends State<_ProveedorDialog> {
  static const _campos = [
    'codigo',
    'nombreEmpresa',
    'rtn',
    'contacto',
    'telefono',
    'correo',
    'direccion',
  ];

  final _formKey = GlobalKey<FormState>();
  late final _c = {
    for (final campo in _campos)
      campo: TextEditingController(
        text: widget.proveedor == null ? '' : _txt(widget.proveedor!, campo),
      ),
  };
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final datos = {for (final e in _c.entries) e.key: e.value.text.trim()};
    try {
      final p = widget.proveedor;
      if (p == null) {
        await widget.service.crear(datos);
      } else {
        await widget.service.actualizar('${p['id']}', datos);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StateError catch (e) {
      _fallar(e.message);
    } on ArgumentError catch (e) {
      _fallar('${e.message}');
    } catch (_) {
      _fallar('No se pudo guardar el proveedor. Revisa tu conexión e inténtalo de nuevo.');
    }
  }

  void _fallar(String mensaje) {
    if (!mounted) return;
    setState(() {
      _guardando = false;
      _error = mensaje;
    });
  }

  Widget _campo(
    String campo,
    String etiqueta, {
    String? Function(String?)? validador,
    TextInputType? teclado,
    TextCapitalization capitalizacion = TextCapitalization.words,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: _c[campo],
        enabled: !_guardando,
        keyboardType: teclado,
        textCapitalization: capitalizacion,
        decoration: InputDecoration(labelText: etiqueta, border: const OutlineInputBorder()),
        validator: validador ??
            (v) => Validaciones.obligatorio(v, campo: 'el campo ${etiqueta.toLowerCase()}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return PopScope(
      canPop: !_guardando,
      child: AlertDialog(
        title: Text(widget.proveedor == null ? 'Nuevo proveedor' : 'Editar proveedor'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _campo('codigo', 'Código',
                      capitalizacion: TextCapitalization.characters),
                  _campo('nombreEmpresa', 'Nombre de la empresa'),
                  _campo('rtn', 'RTN',
                      teclado: TextInputType.number,
                      capitalizacion: TextCapitalization.none),
                  _campo('contacto', 'Contacto'),
                  _campo('telefono', 'Teléfono',
                      teclado: TextInputType.phone,
                      capitalizacion: TextCapitalization.none),
                  _campo('correo', 'Correo electrónico',
                      validador: Validaciones.correo,
                      teclado: TextInputType.emailAddress,
                      capitalizacion: TextCapitalization.none),
                  _campo('direccion', 'Dirección',
                      capitalizacion: TextCapitalization.sentences),
                  if (_error != null)
                    Text(_error!, style: TextStyle(color: tema.colorScheme.error)),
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

class _ProveedorDetallePage extends StatefulWidget {
  const _ProveedorDetallePage({required this.proveedor, required this.reportes});

  final _Fila proveedor;
  final ReportesService reportes;

  @override
  State<_ProveedorDetallePage> createState() => _ProveedorDetallePageState();
}

class _ProveedorDetallePageState extends State<_ProveedorDetallePage> {
  late Future<_Fila> _datos = _cargar();

  Future<_Fila> _cargar() =>
      widget.reportes.comprasPorProveedor('${widget.proveedor['id']}');

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_txt(widget.proveedor, 'nombreEmpresa')),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Resumen'),
              Tab(text: 'Compras'),
              Tab(text: 'Productos'),
            ],
          ),
        ),
        body: FutureBuilder<_Fila>(
          future: _datos,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError || !snap.hasData) {
              return _Mensaje(
                icono: Icons.error_outline,
                titulo: 'No se pudo cargar el historial',
                detalle: 'Revisa tu conexión e inténtalo de nuevo.',
                accion: FilledButton(
                  onPressed: () => setState(() => _datos = _cargar()),
                  child: const Text('Reintentar'),
                ),
              );
            }
            final d = snap.data!;
            final compras = (d['compras'] as List).cast<_Fila>();
            final productos = ((d['productosAdquiridos'] as List).cast<_Fila>())
              ..sort((a, b) => _num(b['monto']).compareTo(_num(a['monto'])));
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: TabBarView(
                  children: [
                    _resumen(d),
                    _tabCompras(compras),
                    _tabProductos(productos),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _resumen(_Fila d) {
    final p = widget.proveedor;
    final ultima = _dt(d['ultimaCompraConfirmada']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Seccion(titulo: 'Información', hijos: [
          _Dato('Código', _txt(p, 'codigo')),
          _Dato('RTN', _txt(p, 'rtn')),
          _Dato('Contacto', _txt(p, 'contacto')),
          _Dato('Teléfono', _txt(p, 'telefono')),
          _Dato('Correo', _txt(p, 'correo')),
          _Dato('Dirección', _txt(p, 'direccion')),
          _Dato('Estado', p['activo'] == true ? 'Activo' : 'Inactivo'),
        ]),
        _Seccion(titulo: 'Compras confirmadas', hijos: [
          _Dato('Compras', '${_num(d['comprasConfirmadas']).toInt()}'),
          _Dato('Unidades adquiridas', Formatos.unidades(_num(d['unidadesConfirmadas']).toInt())),
          _Dato('Monto acumulado', Formatos.moneda(_num(d['montoConfirmado'])), destacado: true),
          _Dato('Última compra', ultima == null ? 'Sin compras confirmadas' : Formatos.fecha(ultima)),
        ]),
        _Seccion(titulo: 'Compras anuladas (no incluidas arriba)', hijos: [
          _Dato('Compras', '${_num(d['comprasAnuladas']).toInt()}'),
          _Dato('Monto anulado', Formatos.moneda(_num(d['montoAnulado']))),
        ]),
      ],
    );
  }

  Widget _tabCompras(List<_Fila> compras) {
    if (compras.isEmpty) {
      return const _Mensaje(
        icono: Icons.shopping_cart_outlined,
        titulo: 'Sin compras registradas',
        detalle: 'Aún no se han hecho compras a este proveedor.',
      );
    }
    final tema = Theme.of(context);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: compras.length,
      itemBuilder: (_, i) {
        final c = compras[i];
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
                            style: tema.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold)),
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
                        Formatos.moneda(_num(c['total'])),
                        style: tema.textTheme.titleSmall?.copyWith(
                          decoration: anulada ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      const SizedBox(height: 4),
                      _EstadoChip(
                        activo: !anulada,
                        activa: 'Confirmada',
                        inactiva: 'Anulada',
                        error: anulada,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _tabProductos(List<_Fila> productos) {
    if (productos.isEmpty) {
      return const _Mensaje(
        icono: Icons.inventory_2_outlined,
        titulo: 'Sin productos adquiridos',
        detalle: 'Aparecerán aquí al confirmar compras a este proveedor.',
      );
    }
    final tema = Theme.of(context);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: productos.length,
      itemBuilder: (_, i) {
        final p = productos[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_txt(p, 'nombreProducto'),
                          style: tema.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      Text(_txt(p, 'codigoProducto'), style: tema.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(Formatos.unidades(_num(p['cantidad']).toInt())),
                    Text(Formatos.moneda(_num(p['monto'])),
                        style: tema.textTheme.titleSmall),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, required this.hijos});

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
              style: tema.textTheme.bodyMedium
                  ?.copyWith(color: tema.colorScheme.onSurfaceVariant),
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

class _EstadoChip extends StatelessWidget {
  const _EstadoChip({
    required this.activo,
    this.activa = 'Activo',
    this.inactiva = 'Inactivo',
    this.error = false,
  });

  final bool activo;
  final String activa;
  final String inactiva;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    return Chip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: BorderSide.none,
      avatar: Icon(
        error
            ? Icons.cancel_outlined
            : (activo ? Icons.check_circle_outline : Icons.pause_circle_outline),
        size: 16,
      ),
      label: Text(activo ? activa : inactiva),
      backgroundColor: error
          ? colores.errorContainer
          : (activo ? colores.primaryContainer : colores.surfaceContainerHighest),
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