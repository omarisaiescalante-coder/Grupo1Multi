import 'package:cloud_firestore/cloud_firestore.dart';

class InventarioService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _colProductos = 'productos';
  static const String _colMovimientos = 'movimientos_inventario';

  // Consultar productos activos disponibles para movimientos
  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerProductosActivos() {
    return _db
        .collection(_colProductos)
        .where('activo', isEqualTo: true)
        .orderBy('nombre')
        .snapshots();
  }

  // Consultar todos los productos para monitoreo de existencias
  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerInventarioCompleto() {
    return _db.collection(_colProductos).orderBy('nombre').snapshots();
  }

  // Calcular estado de disponibilidad según sección 6.3
  String calcularEstadoDisponibilidad(Map<String, dynamic> productoData) {
    final bool activo = productoData['activo'] == true;
    if (!activo) return 'Inactivo';

    final int stock = (productoData['stock'] as num?)?.toInt() ?? 0;
    final int stockMinimo = (productoData['stockMinimo'] as num?)?.toInt() ?? 0;

    if (stock <= 0) return 'Agotado';
    if (stock <= stockMinimo) return 'Existencias bajas';
    return 'Disponible';
  }

  // Calcular indicadores de valoración económica de un producto (Sección 8.1)
  Map<String, double> calcularValoracionProducto(
    Map<String, dynamic> productoData,
  ) {
    final int stock = (productoData['stock'] as num?)?.toInt() ?? 0;
    final double costoPromedio =
        (productoData['costoPromedio'] as num?)?.toDouble() ?? 0.0;
    final double precioVenta =
        (productoData['precioVenta'] as num?)?.toDouble() ?? 0.0;

    final double valorCosto = stock * costoPromedio;
    final double valorPotencialVenta = stock * precioVenta;
    final double margenUnitario = precioVenta - costoPromedio;
    final double margenPorcentual = precioVenta > 0
        ? ((precioVenta - costoPromedio) / precioVenta) * 100
        : 0.0;
    final double utilidadPotencial = stock * margenUnitario;

    return {
      'valorCosto': valorCosto,
      'valorPotencialVenta': valorPotencialVenta,
      'margenUnitario': margenUnitario,
      'margenPorcentual': margenPorcentual,
      'utilidadPotencial': utilidadPotencial,
    };
  }

  // Proceso 2: Registrar salida de inventario
  Future<Map<String, dynamic>?> registrarSalida({
    required String productoId,
    required int cantidad,
    required String motivo,
  }) async {
    return _ejecutarDisminucionInventario(
      productoId: productoId,
      cantidad: cantidad,
      motivo: motivo,
      tipoMovimiento: 'salida',
    );
  }

  // Proceso 3: Registrar ajuste positivo o negativo de inventario
  Future<Map<String, dynamic>?> registrarAjuste({
    required String productoId,
    required bool positivo,
    required int cantidad,
    required String motivo,
    double? costoUnitario,
  }) async {
    if (!positivo) {
      return _ejecutarDisminucionInventario(
        productoId: productoId,
        cantidad: cantidad,
        motivo: motivo,
        tipoMovimiento: 'ajuste_negativo',
      );
    }

    final prodId = productoId.trim();
    final motivoLimpio = motivo.trim();

    if (prodId.isEmpty) {
      throw StateError('Debe seleccionar un producto.');
    }
    if (cantidad <= 0) {
      throw StateError('La cantidad debe ser un número entero mayor que cero.');
    }
    if (costoUnitario == null || costoUnitario <= 0) {
      throw StateError(
        'El costo unitario debe ser mayor que cero para un ajuste positivo.',
      );
    }
    if (motivoLimpio.isEmpty) {
      throw StateError('El motivo del ajuste es obligatorio.');
    }

    final prodRef = _db.collection(_colProductos).doc(prodId);
    final movRef = _db.collection(_colMovimientos).doc();

    return _db.runTransaction<Map<String, dynamic>?>((tx) async {
      final prodDoc = await tx.get(prodRef);
      if (!prodDoc.exists) {
        throw StateError('El producto seleccionado no existe.');
      }

      final prodData = prodDoc.data()!;
      if (prodData['activo'] != true) {
        throw StateError(
          'No se pueden registrar ajustes sobre un producto inactivo.',
        );
      }

      final int stockAnterior = (prodData['stock'] as num?)?.toInt() ?? 0;
      final double costoPromedioAnterior =
          (prodData['costoPromedio'] as num?)?.toDouble() ?? 0.0;

      final int stockPosterior = stockAnterior + cantidad;

      // Recalcular costo promedio ponderado (si stockAnterior == 0, toma el nuevo costo)
      final double costoPromedioPosterior = stockAnterior == 0
          ? costoUnitario
          : ((stockAnterior * costoPromedioAnterior) +
                    (cantidad * costoUnitario)) /
                stockPosterior;

      tx.set(movRef, {
        'productoId': prodId,
        'tipo': 'ajuste_positivo',
        'cantidad': cantidad,
        'variacionStock': cantidad,
        'stockAnterior': stockAnterior,
        'stockPosterior': stockPosterior,
        'costoUnitario': costoUnitario,
        'costoPromedioAnterior': costoPromedioAnterior,
        'costoPromedioPosterior': costoPromedioPosterior,
        'compraId': null,
        'detalleCompraId': null,
        'movimientoOrigenId': null,
        'motivo': motivoLimpio,
        'fecha': FieldValue.serverTimestamp(),
      });

      tx.update(prodRef, {
        'stock': stockPosterior,
        'costoPromedio': costoPromedioPosterior,
        'ultimoMovimientoId': movRef.id,
        'fechaActualizacion': FieldValue.serverTimestamp(),
      });

      return {
        'movimientoId': movRef.id,
        'productoId': prodId,
        'tipo': 'ajuste_positivo',
        'cantidad': cantidad,
        'variacionStock': cantidad,
        'stockAnterior': stockAnterior,
        'stockPosterior': stockPosterior,
        'costoUnitario': costoUnitario,
        'costoPromedioAnterior': costoPromedioAnterior,
        'costoPromedioPosterior': costoPromedioPosterior,
      };
    });
  }

  // Lógica compartida y transaccional para salida y ajuste_negativo
  Future<Map<String, dynamic>?> _ejecutarDisminucionInventario({
    required String productoId,
    required int cantidad,
    required String motivo,
    required String tipoMovimiento,
  }) async {
    final prodId = productoId.trim();
    final motivoLimpio = motivo.trim();

    if (prodId.isEmpty) {
      throw StateError('Debe seleccionar un producto.');
    }
    if (cantidad <= 0) {
      throw StateError('La cantidad debe ser un número entero mayor que cero.');
    }
    if (motivoLimpio.isEmpty) {
      throw StateError('El motivo del movimiento es obligatorio.');
    }

    final prodRef = _db.collection(_colProductos).doc(prodId);
    final movRef = _db.collection(_colMovimientos).doc();

    return _db.runTransaction<Map<String, dynamic>?>((tx) async {
      final prodDoc = await tx.get(prodRef);
      if (!prodDoc.exists) {
        throw StateError('El producto seleccionado no existe.');
      }

      final prodData = prodDoc.data()!;
      if (prodData['activo'] != true) {
        throw StateError(
          'No se pueden registrar movimientos sobre un producto inactivo.',
        );
      }

      final int stockAnterior = (prodData['stock'] as num?)?.toInt() ?? 0;
      final double costoPromedioActual =
          (prodData['costoPromedio'] as num?)?.toDouble() ?? 0.0;

      if (cantidad > stockAnterior) {
        throw StateError(
          'Existencias insuficientes. Stock disponible: $stockAnterior unidades.',
        );
      }

      final int stockPosterior = stockAnterior - cantidad;

      // Las salidas y ajustes negativos conservan el costo promedio unitario
      tx.set(movRef, {
        'productoId': prodId,
        'tipo': tipoMovimiento,
        'cantidad': cantidad,
        'variacionStock': -cantidad,
        'stockAnterior': stockAnterior,
        'stockPosterior': stockPosterior,
        'costoUnitario': costoPromedioActual,
        'costoPromedioAnterior': costoPromedioActual,
        'costoPromedioPosterior': costoPromedioActual,
        'compraId': null,
        'detalleCompraId': null,
        'movimientoOrigenId': null,
        'motivo': motivoLimpio,
        'fecha': FieldValue.serverTimestamp(),
      });

      tx.update(prodRef, {
        'stock': stockPosterior,
        'ultimoMovimientoId': movRef.id,
        'fechaActualizacion': FieldValue.serverTimestamp(),
      });

      return {
        'movimientoId': movRef.id,
        'productoId': prodId,
        'tipo': tipoMovimiento,
        'cantidad': cantidad,
        'variacionStock': -cantidad,
        'stockAnterior': stockAnterior,
        'stockPosterior': stockPosterior,
        'costoUnitario': costoPromedioActual,
        'costoPromedioAnterior': costoPromedioActual,
        'costoPromedioPosterior': costoPromedioActual,
      };
    });
  }
}
