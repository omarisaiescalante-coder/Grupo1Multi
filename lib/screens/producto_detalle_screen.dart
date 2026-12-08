import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/detalle_compras_service.dart';
import '../services/movimientos_service.dart';
import '../services/productos_service.dart';
import '../utils/formatos.dart';
import '../widgets/estado_stock_badge.dart';
import 'compra_detalle_screen.dart';
import 'producto_form_screen.dart';

typedef _Fila = Map<String, dynamic>;

num _num(Object? v) => v is num ? v : 0;

DateTime? _dt(Object? v) => v is Timestamp ? v.toDate() : null;

String _fechaHora(DateTime? v) {
  if (v == null) return '—';
  final l = v.toLocal();
  final h = l.hour.toString().padLeft(2, '0');
  final m = l.minute.toString().padLeft(2, '0');
  return '${Formatos.fecha(l)} $h:$m';
}

const _tiposMovimiento = {
  'entrada_compra': 'Entrada por compra',
  'salida': 'Salida',
  'ajuste_positivo': 'Ajuste positivo',
  'ajuste_negativo': 'Ajuste negativo',
  'anulacion_compra': 'Anulación de compra',
};

class ProductoDetalleScreen extends StatefulWidget {
  const ProductoDetalleScreen({super.key, required this.productoId});

  final String productoId;

  @override
  State<ProductoDetalleScreen> createState() => _ProductoDetalleScreenState();
}

class _ProductoDetalleScreenState extends State<ProductoDetalleScreen> {
  final _productos = ProductosService();
  late final _producto = _productos.observar(widget.productoId);
  late final _categorias = _productos.categorias();
  late final _compras = DetalleComprasService().porProducto(widget.productoId);
  late final _movimientos = MovimientosService().porProducto(widget.productoId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_Fila?>(
      stream: _producto,
      builder: (context, snap) {
        if (snap.hasError) {
          return _pantallaMensaje(
            Icons.error_outline,
            'No se pudo cargar el producto',
            'Revisa tu conexión e inténtalo de nuevo.',
          );
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return Scaffold(
            appBar: AppBar(title: const Text('Producto')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final p = snap.data;
        if (p == null) {
          return _pantallaMensaje(
            Icons.search_off,
            'El producto ya no existe',
            'Puede haber sido eliminado.',
          );
        }
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Text('${p['nombre'] ?? 'Producto'}'),
              actions: [
                IconButton(
                  tooltip: 'Editar producto',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ProductoFormScreen(productoId: widget.productoId),
                    ),
                  ),
                ),
              ],
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Resumen'),
                  Tab(text: 'Compras'),
                  Tab(text: 'Movimientos'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _centrado(_resumen(p)),
                _centrado(_tabCompras()),
                _centrado(_tabMovimientos()),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _pantallaMensaje(IconData icono, String titulo, String detalle) {
    return Scaffold(
      appBar: AppBar(title: const Text('Producto')),
      body: _Mensaje(icono: icono, titulo: titulo, detalle: detalle),
    );
  }

  Widget _centrado(Widget hijo) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 900),
      child: hijo,
    ),
  );

  // ---------------------------------------------------------------- Resumen

  Widget _resumen(_Fila p) {
    final tema = Theme.of(context);
    final stock = _num(p['stock']).toInt();
    final minimo = _num(p['stockMinimo']).toInt();
    final costo = _num(p['costoPromedio']).toDouble();
    final precio = _num(p['precioVenta'] ?? p['precio']).toDouble();
    final activo = p['activo'] != false;

    final valorCosto = stock * costo;
    final valorVenta = stock * precio;
    final margenUnitario = precio - costo;
    final margenPct = precio == 0 ? null : margenUnitario / precio * 100;
    final utilidad = stock * margenUnitario;
    final sinCosto = costo <= 0;
    const sinDatos = 'Sin costo registrado';
    final descripcion = '${p['descripcion'] ?? ''}'.trim();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${p['nombre'] ?? ''}',
                  style: tema.textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text('${p['codigo'] ?? ''} · ${p['marca'] ?? ''}'),
                const SizedBox(height: 8),
                EstadoStockBadge(
                  stock: stock,
                  stockMinimo: minimo,
                  activo: activo,
                ),
              ],
            ),
          ),
        ),
        _Seccion(
          titulo: 'Información',
          hijos: [
            _Dato('Código', '${p['codigo'] ?? '—'}'),
            _filaCategoria('${p['categoriaId'] ?? ''}'),
            _Dato('Marca', '${p['marca'] ?? '—'}'),
            _Dato('Unidad de medida', '${p['unidadMedida'] ?? '—'}'),
            _Dato('Descripción', descripcion.isEmpty ? '—' : descripcion),
            _Dato('Registrado', Formatos.fecha(_dt(p['fechaRegistro']))),
            _Dato(
              'Última actualización',
              Formatos.fecha(_dt(p['fechaActualizacion'])),
            ),
          ],
        ),
        _Seccion(
          titulo: 'Existencias y costos',
          hijos: [
            _Dato('Existencias', Formatos.unidades(stock), destacado: true),
            _Dato('Stock mínimo', Formatos.unidades(minimo)),
            _Dato('Costo promedio', Formatos.moneda(costo)),
            _Dato('Precio de venta', Formatos.moneda(precio)),
            if (costo > 0 && precio < costo)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: tema.colorScheme.tertiary,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'El precio de venta es inferior al costo promedio.',
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        _Seccion(
          titulo: 'Valoración económica (estimada)',
          hijos: [
            _Dato('Valor al costo', Formatos.moneda(valorCosto)),
            _Dato('Valor potencial de venta', Formatos.moneda(valorVenta)),
            _Dato(
              'Margen unitario',
              sinCosto ? sinDatos : Formatos.moneda(margenUnitario),
            ),
            _Dato(
              'Margen porcentual',
              sinCosto
                  ? sinDatos
                  : (margenPct == null
                        ? 'Sin precio de venta'
                        : '${margenPct.toStringAsFixed(2)}%'),
            ),
            _Dato(
              'Utilidad potencial',
              sinCosto ? sinDatos : Formatos.moneda(utilidad),
            ),
            const SizedBox(height: 8),
            Text(
              'Los márgenes y utilidades son estimaciones comerciales; no '
              'representan ventas realizadas ni utilidades contables.',
              style: tema.textTheme.bodySmall,
            ),
          ],
        ),
      ],
    );
  }

  Widget _filaCategoria(String categoriaId) {
    return StreamBuilder<QuerySnapshot<_Fila>>(
      stream: _categorias,
      builder: (context, snap) {
        String nombre = '—';
        final docs = snap.data?.docs;
        if (docs != null) {
          nombre = 'Sin categoría';
          for (final d in docs) {
            if (d.id == categoriaId) {
              nombre =
                  '${d.data()['nombre'] ?? 'Sin nombre'}'
                  '${d.data()['activo'] == true ? '' : ' (inactiva)'}';
            }
          }
        }
        return _Dato('Categoría', nombre);
      },
    );
  }

  // ---------------------------------------------------------------- Compras

  Widget _tabCompras() {
    return StreamBuilder<List<_Fila>>(
      stream: _compras,
      builder: (context, snap) {
        if (snap.hasError) {
          return const _Mensaje(
            icono: Icons.error_outline,
            titulo: 'No se pudo cargar el historial de compras',
            detalle: 'Revisa tu conexión e inténtalo de nuevo.',
          );
        }
        if (!snap.hasData)
          return const Center(child: CircularProgressIndicator());
        final filas = snap.data!;
        if (filas.isEmpty) {
          return const _Mensaje(
            icono: Icons.shopping_cart_outlined,
            titulo: 'Sin compras registradas',
            detalle:
                'Este producto aún no ha sido adquirido a ningún proveedor.',
          );
        }
        final confirmadas = filas.where(
          (f) => f['estadoCompra'] == 'confirmada',
        );
        final unidades = confirmadas.fold<int>(
          0,
          (t, f) => t + _num(f['cantidad']).toInt(),
        );
        final monto = confirmadas.fold<double>(
          0,
          (t, f) => t + _num(f['subtotal']).toDouble(),
        );

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Confirmadas: ${confirmadas.length} · ${Formatos.unidades(unidades)} · '
              '${Formatos.moneda(monto)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final f in filas) _tarjetaCompra(f),
          ],
        );
      },
    );
  }

  Widget _tarjetaCompra(_Fila f) {
    final tema = Theme.of(context);
    final anulada = f['estadoCompra'] == 'anulada';
    final compraId = f['compraId'];
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: compraId is String
            ? () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CompraDetalleScreen(compraId: compraId),
                ),
              )
            : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${f['codigoCompra'] ?? '—'}',
                      style: tema.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${f['proveedorNombre'] ?? 'Proveedor no disponible'}',
                    ),
                    Text(Formatos.fecha(_dt(f['fechaCompra']))),
                    Text(
                      '${Formatos.unidades(_num(f['cantidad']).toInt())} × '
                      '${Formatos.moneda(_num(f['costoUnitario']))}',
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Formatos.moneda(_num(f['subtotal'])),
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
                      anulada
                          ? Icons.cancel_outlined
                          : Icons.check_circle_outline,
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

  // ------------------------------------------------------------ Movimientos

  Widget _tabMovimientos() {
    return StreamBuilder<List<_Fila>>(
      stream: _movimientos,
      builder: (context, snap) {
        if (snap.hasError) {
          final error = snap.error;
          debugPrint('Error al cargar movimientos: $error');
          final detalle = switch (error) {
            FirebaseException(code: 'permission-denied') =>
              'Firestore denegó el permiso para leer los movimientos.',
            FirebaseException(code: 'unavailable') =>
              'Firestore no está disponible. Inténtalo de nuevo.',
            FirebaseException(:final code) => 'Error de Firestore ($code).',
            _ => 'No se pudo procesar el historial de movimientos.',
          };
          return _Mensaje(
            icono: Icons.error_outline,
            titulo: 'No se pudieron cargar los movimientos',
            detalle: detalle,
          );
        }
        if (!snap.hasData)
          return const Center(child: CircularProgressIndicator());
        final filas = snap.data!;
        if (filas.isEmpty) {
          return const _Mensaje(
            icono: Icons.swap_vert,
            titulo: 'Sin movimientos',
            detalle: 'Las entradas, salidas y ajustes aparecerán aquí.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: filas.length,
          itemBuilder: (_, i) => _tarjetaMovimiento(filas[i]),
        );
      },
    );
  }

  Widget _tarjetaMovimiento(_Fila m) {
    final tema = Theme.of(context);
    final variacion = _num(m['variacionStock']).toInt();
    final entrada = variacion > 0;
    final color = entrada ? tema.colorScheme.primary : tema.colorScheme.error;
    final tipo = '${m['tipo'] ?? ''}';
    final compraId = m['compraId'];
    final motivo = '${m['motivo'] ?? ''}'.trim();

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: compraId is String
            ? () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CompraDetalleScreen(compraId: compraId),
                ),
              )
            : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                entrada ? Icons.arrow_circle_down : Icons.arrow_circle_up,
                color: color,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tiposMovimiento[tipo] ?? tipo,
                      style: tema.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      _fechaHora(_dt(m['fecha'])),
                      style: tema.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Stock: ${_num(m['stockAnterior']).toInt()} → '
                      '${_num(m['stockPosterior']).toInt()}',
                    ),
                    Text(
                      'Costo unitario: ${Formatos.moneda(_num(m['costoUnitario']))} · '
                      'Costo promedio: ${Formatos.moneda(_num(m['costoPromedioPosterior']))}',
                    ),
                    if (motivo.isNotEmpty) Text('Motivo: $motivo'),
                    if (compraId is String)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          tipo == 'anulacion_compra'
                              ? 'Generado por la anulación de una compra'
                              : 'Compra de origen: ver detalle',
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: tema.colorScheme.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${entrada ? '+' : ''}$variacion',
                style: tema.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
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
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: Text(
              valor,
              textAlign: TextAlign.end,
              style:
                  (destacado
                          ? tema.textTheme.titleSmall
                          : tema.textTheme.bodyMedium)
                      ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _Mensaje extends StatelessWidget {
  const _Mensaje({
    required this.icono,
    required this.titulo,
    required this.detalle,
  });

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
            Text(
              titulo,
              style: tema.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              detalle,
              style: tema.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
