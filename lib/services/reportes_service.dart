import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

typedef _Fila = Map<String, dynamic>;
typedef _Consulta = Query<_Fila>;

/// Lee las colecciones de Firestore y reúne los datos para el panel y los reportes.
class ReportesService {
  final FirebaseFirestore _db;

  ReportesService(this._db);

  // Escucha las cuatro consultas. Solo las compras cambian con el período.
  // Si no se indica un rango, muestra las compras del mes actual.
  Stream<Map<String, dynamic>> dashboard({DateTime? desde, DateTime? hasta}) {
    final hoy = DateTime.now();
    final inicio = desde ?? DateTime(hoy.year, hoy.month);
    final fin = hasta ?? DateTime(hoy.year, hoy.month + 1, 0);
    final consultas = <_Consulta>[
      _db.collection('productos'),
      _db.collection('categoria').where('activo', isEqualTo: true),
      _db.collection('proveedores').where('activo', isEqualTo: true),
      _porFecha(_db.collection('compras'), 'fechaCompra', inicio, fin),
    ];

    // Espera el primer resultado de cada colección. Después recalcula cuando
    // cambia cualquiera de ellas y cancela las escuchas al cerrar la pantalla.
    return Stream.multi((salida) {
      final datos = <int, List<_Fila>>{};
      final escuchas = consultas.asMap().entries.map((entrada) {
        return entrada.value.snapshots().listen((snapshot) {
          datos[entrada.key] = snapshot.docs.map(_fila).toList();
          if (datos.length != consultas.length) return;
          final productos = datos[0]!.map(_valorar).toList();
          final activos = productos.where((fila) => fila['activo'] == true);
          final compras = _resumirCompras(datos[3]!);
          salida.add({
            'productosActivos': activos.length,
            'categoriasActivas': datos[1]!.length,
            'proveedoresActivos': datos[2]!.length,
            'unidadesDisponibles': _sumar(productos, 'stock'),
            'productosConExistenciasBajas': activos.where(_stockBajo).length,
            'productosAgotados': activos.where(_agotado).length,
            'valorAlCosto': _sumar(productos, 'valorAlCosto'),
            'valorPotencialVenta': _sumar(productos, 'valorPotencialVenta'),
            'comprasConfirmadas': compras['comprasConfirmadas'],
            'montoConfirmado': compras['montoConfirmado'],
          });
        }, onError: salida.addError);
      }).toList();
      salida.onCancel = () => Future.wait(escuchas.map((e) => e.cancel()));
    });
  }

  // 1. Une cada producto con su categoría y calcula sus valores económicos.
  Future<List<_Fila>> inventarioGeneral() async {
    final datos = await Future.wait([
      _leer(_db.collection('productos').orderBy('nombre')),
      _leer(_db.collection('categoria')),
    ]);
    final categorias = {for (final fila in datos[1]) fila['id']: fila['nombre']};
    return [
      for (final producto in datos[0])
        {
          ..._valorar(producto),
          'categoria': categorias[producto['categoriaId']],
        },
    ];
  }

  // 2. Agrupa los productos por categoría, incluidas las categorías vacías.
  Future<List<_Fila>> inventarioPorCategoria() async {
    final datos = await Future.wait([
      _leer(_db.collection('productos')),
      _leer(_db.collection('categoria').orderBy('nombre')),
    ]);
    final grupos = <Object?, List<_Fila>>{};
    for (final producto in datos[0]) {
      (grupos[producto['categoriaId']] ??= []).add(_valorar(producto));
    }
    return datos[1].map((categoria) {
      final productos = grupos[categoria['id']] ?? [];
      return <String, dynamic>{
        'categoriaId': categoria['id'],
        'categoria': categoria['nombre'],
        'cantidadProductos': productos.length,
        'unidadesDisponibles': _sumar(productos, 'stock'),
        'valorAlCosto': _sumar(productos, 'valorAlCosto'),
        'valorPotencialVenta': _sumar(productos, 'valorPotencialVenta'),
        'productosCriticos': productos.where((p) => _agotado(p) || _stockBajo(p)).toList(),
      };
    }).toList();
  }

  // 3. Identifica productos activos agotados o con stock bajo.
  Future<List<_Fila>> existenciasCriticas() async {
    final productos = await inventarioGeneral();
    return [
      for (final p in productos)
        if (p['activo'] == true && (_agotado(p) || _stockBajo(p)))
          {
            ...p,
            'estadoStock': _agotado(p) ? 'agotado' : 'existencias bajas',
            'cantidadParaMinimo': (p['stockMinimo'] as int) - (p['stock'] as int),
          },
    ];
  }

  // 4. Incluye ambos estados y separa sus montos y conteos.
  Future<_Fila> comprasPorPeriodo({
    required DateTime desde,
    required DateTime hasta,
  }) async {
    final compras = await _leer(
      _porFecha(_db.collection('compras'), 'fechaCompra', desde, hasta)
          .orderBy('fechaCompra', descending: true),
    );
    return {'desde': desde, 'hasta': hasta, ..._resumirCompras(compras), 'compras': compras};
  }

  // 5. Lee las líneas de las compras confirmadas por lotes y agrupa por
  // producto. Los nombres provienen del detalle histórico de la compra.
  Future<_Fila> comprasPorProveedor(String proveedorId) async {
    final proveedor = await _db.collection('proveedores').doc(proveedorId).get();
    if (!proveedor.exists) throw StateError('El proveedor no existe.');
    final compras = await _leer(
      _db.collection('compras').where('proveedorId', isEqualTo: proveedorId),
    );
    compras.sort((a, b) => (b['fechaCompra'] as Timestamp).compareTo(a['fechaCompra'] as Timestamp));
    final confirmadas = compras.where((c) => c['estado'] == 'confirmada').toList();
    final productos = <String, _Fila>{};
    for (var inicio = 0; inicio < confirmadas.length; inicio += 30) {
      final ids = confirmadas.skip(inicio).take(30).map((c) => c['id']).toList();
      final detalles = await _leer(
        _db.collection('detalle_compras').where('compraId', whereIn: ids),
      );
      for (final detalle in detalles) {
        final id = detalle['productoId'] as String;
        final producto = productos.putIfAbsent(id, () => {
          'productoId': id,
          'codigoProducto': detalle['codigoProducto'],
          'nombreProducto': detalle['nombreProducto'],
          'cantidad': 0,
          'monto': 0.0,
        });
        producto['cantidad'] = (producto['cantidad'] as int) + (detalle['cantidad'] as int);
        producto['monto'] = (producto['monto'] as num) + (detalle['subtotal'] as num);
      }
    }
    return {
      'proveedor': _fila(proveedor),
      ..._resumirCompras(compras),
      'productosAdquiridos': productos.values.toList(),
      'ultimaCompraConfirmada': confirmadas.firstOrNull?['fechaCompra'],
      'compras': compras,
    };
  }

  // 6. Calcula el saldo inicial a partir del último movimiento previo. Si
  // el período queda vacío, el saldo final es igual al inicial.
  Future<_Fila> kardexPorProducto({
    required String productoId,
    required DateTime desde,
    required DateTime hasta,
  }) async {
    final inicio = Timestamp.fromDate(_inicioDelDia(desde));
    final ultimo = _inicioDelDia(hasta);
    if (Timestamp.fromDate(ultimo).compareTo(inicio) < 0) {
      throw ArgumentError('La fecha final debe ser igual o posterior a la inicial.');
    }
    final fin = Timestamp.fromDate(DateTime(ultimo.year, ultimo.month, ultimo.day + 1));
    final movimientos = _db.collection('movimientos_inventario')
        .where('productoId', isEqualTo: productoId);
    final producto = await _db.collection('productos').doc(productoId).get();
    if (!producto.exists) throw StateError('El producto no existe.');

    // Firestore filtra por producto. Dart aplica el rango y el orden por fecha.
    final historial = (await _leer(movimientos))
        .where((fila) => fila['fecha'] is Timestamp)
        .toList();
    historial.sort((a, b) {
      final orden = (a['fecha'] as Timestamp).compareTo(b['fecha'] as Timestamp);
      if (orden != 0) return orden;
      return (a['id'] as String).compareTo(b['id'] as String);
    });

    final filas = <_Fila>[];
    _Fila? anterior;
    for (final fila in historial) {
      final fecha = fila['fecha'] as Timestamp;
      if (fecha.compareTo(fin) >= 0) break;
      if (fecha.compareTo(inicio) < 0) {
        anterior = fila;
      } else {
        filas.add(fila);
      }
    }
    final saldoInicial = filas.firstOrNull?['stockAnterior'] ??
        anterior?['stockPosterior'] ?? 0;
    return {
      'producto': _fila(producto),
      'desde': desde,
      'hasta': hasta,
      'saldoInicial': saldoInicial,
      'saldoFinal': filas.lastOrNull?['stockPosterior'] ?? saldoInicial,
      'movimientos': [
        for (final fila in filas)
          {
            ...fila,
            'entrada': (fila['variacionStock'] as int) > 0 ? fila['cantidad'] : 0,
            'salida': (fila['variacionStock'] as int) < 0 ? fila['cantidad'] : 0,
          },
      ],
    };
  }

  // Ambos días son inclusivos. Se usa el comienzo del día siguiente como
  // límite exclusivo para incluir todos los registros de la fecha final.
  _Consulta _porFecha(_Consulta consulta, String campo, DateTime desde, DateTime hasta) {
    final inicio = _inicioDelDia(desde);
    final ultimo = _inicioDelDia(hasta);
    if (ultimo.isBefore(inicio)) {
      throw ArgumentError('La fecha final debe ser igual o posterior a la inicial.');
    }
    final fin = DateTime(ultimo.year, ultimo.month, ultimo.day + 1);
    return consulta
        .where(campo, isGreaterThanOrEqualTo: Timestamp.fromDate(inicio))
        .where(campo, isLessThan: Timestamp.fromDate(fin));
  }

  DateTime _inicioDelDia(DateTime fecha) => DateTime(fecha.year, fecha.month, fecha.day);

  // Los totales de compras confirmadas excluyen las compras anuladas.
  _Fila _resumirCompras(List<_Fila> compras) {
    final confirmadas = compras.where((fila) => fila['estado'] == 'confirmada');
    final anuladas = compras.where((fila) => fila['estado'] == 'anulada');
    return {
      'comprasConfirmadas': confirmadas.length,
      'comprasAnuladas': anuladas.length,
      'unidadesConfirmadas': _sumar(confirmadas, 'cantidadUnidades'),
      'montoConfirmado': _sumar(confirmadas, 'total'),
      'montoAnulado': _sumar(anuladas, 'total'),
    };
  }

  // Calcula utilidad y margen estimados usando las existencias actuales.
  _Fila _valorar(_Fila producto) {
    final stock = producto['stock'] as int;
    final costo = stock * (producto['costoPromedio'] as num);
    final venta = stock * (producto['precioVenta'] as num);
    final utilidad = venta - costo;
    return {
      ...producto,
      'valorAlCosto': costo,
      'valorPotencialVenta': venta,
      'utilidadPotencial': utilidad,
      'margenPotencialPorcentaje': venta == 0 ? null : utilidad / venta * 100,
    };
  }

  bool _agotado(_Fila producto) => producto['stock'] == 0;
  bool _stockBajo(_Fila producto) =>
      (producto['stock'] as int) > 0 &&
      (producto['stock'] as int) <= (producto['stockMinimo'] as int);

  num _sumar(Iterable<_Fila> filas, String campo) =>
      filas.fold<num>(0, (total, fila) => total + (fila[campo] as num));

  Future<List<_Fila>> _leer(_Consulta consulta) async =>
      (await consulta.get()).docs.map(_fila).toList();

  _Fila _fila(DocumentSnapshot<_Fila> doc) => {...doc.data()!, 'id': doc.id};
}
