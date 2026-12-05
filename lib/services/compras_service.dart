import 'package:cloud_firestore/cloud_firestore.dart';

class ComprasService {
  final FirebaseFirestore _db;

  ComprasService({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  static const String _colCompras = 'compras';
  static const String _colDetalleCompras = 'detalle_compras';
  static const String _colProductos = 'productos';
  static const String _colProveedores = 'proveedores';
  static const String _colCategorias = 'categoria';
  static const String _colMovimientos = 'movimientos_inventario';

  Map<String, dynamic> _mapearCompra(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    return {
      'id': doc.id,
      'codigoCompra': data['codigoCompra'] ?? '',
      'numeroFactura': data['numeroFactura'] ?? '',
      'proveedorId': data['proveedorId'] ?? '',
      'fechaCompra': data['fechaCompra'],
      'fechaRegistro': data['fechaRegistro'],
      'cantidadProductos': (data['cantidadProductos'] as num?)?.toInt() ?? 0,
      'cantidadUnidades': (data['cantidadUnidades'] as num?)?.toInt() ?? 0,
      'total': (data['total'] as num?)?.toDouble() ?? 0.0,
      'estado': data['estado'] ?? 'confirmada',
      'observaciones': data['observaciones'] ?? '',
      'fechaAnulacion': data['fechaAnulacion'],
      'motivoAnulacion': data['motivoAnulacion'],
    };
  }

  Stream<List<Map<String, dynamic>>> listar() {
    return _db
        .collection(_colCompras)
        .orderBy('fechaCompra', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(_mapearCompra).toList());
  }

  Stream<Map<String, dynamic>?> observar(String compraId) {
    if (compraId.trim().isEmpty) return Stream.value(null);
    return _db
        .collection(_colCompras)
        .doc(compraId.trim())
        .snapshots()
        .map((doc) => doc.exists ? _mapearCompra(doc) : null);
  }

  Future<Map<String, dynamic>> registrar({
    required String proveedorId,
    required String numeroFactura,
    required DateTime fechaCompra,
    required String observaciones,
    required List<Map<String, dynamic>> lineas,
  }) async {
    final provId = proveedorId.trim();
    final facturaLimpia = numeroFactura.trim().toUpperCase();
    final obsLimpia = observaciones.trim();

    if (provId.isEmpty || facturaLimpia.isEmpty) {
      throw StateError('El proveedor y el número de factura son obligatorios.');
    }
    if (fechaCompra.isAfter(DateTime.now())) {
      throw StateError('La fecha de compra no puede ser futura.');
    }
    if (lineas.isEmpty) {
      throw StateError('Debe agregar al menos un producto a la compra.');
    }

    final Map<String, Map<String, dynamic>> consolidadas = {};
    for (final linea in lineas) {
      final prodId = '${linea['productoId'] ?? ''}'.trim();
      final int cantidad = (linea['cantidad'] as num?)?.toInt() ?? 0;
      final double costoUnitario =
          (linea['costoUnitario'] as num?)?.toDouble() ?? 0.0;

      if (prodId.isEmpty) {
        throw StateError('Cada línea debe incluir un producto válido.');
      }
      if (cantidad <= 0) {
        throw StateError('La cantidad debe ser un entero mayor que cero.');
      }
      if (costoUnitario <= 0) {
        throw StateError('El costo unitario debe ser mayor que cero.');
      }

      if (consolidadas.containsKey(prodId)) {
        final actual = consolidadas[prodId]!;
        final double costoActual = actual['costoUnitario'] as double;
        if ((costoActual - costoUnitario).abs() > 0.004) {
          throw StateError(
            'No se permiten líneas duplicadas del mismo producto con distinto costo unitario.',
          );
        }
        actual['cantidad'] = (actual['cantidad'] as int) + cantidad;
      } else {
        consolidadas[prodId] = {
          'productoId': prodId,
          'cantidad': cantidad,
          'costoUnitario': costoUnitario,
        };
      }
    }

    if (consolidadas.length > 20) {
      throw StateError('Máximo 20 productos diferentes por compra.');
    }

    final facturaDup = await _db
        .collection(_colCompras)
        .where('proveedorId', isEqualTo: provId)
        .where('numeroFactura', isEqualTo: facturaLimpia)
        .limit(1)
        .get();
    if (facturaDup.docs.isNotEmpty) {
      throw StateError(
        'Ya existe una compra con ese número de factura para este proveedor.',
      );
    }

    final compraRef = _db.collection(_colCompras).doc();
    final codigoGenerado = 'CMP-${compraRef.id.substring(0, 6).toUpperCase()}';
    final fechaCompraTs = Timestamp.fromDate(fechaCompra);

    late Map<String, dynamic> resultadoCompra;

    await _db.runTransaction((tx) async {
      final provDoc = await tx.get(_db.collection(_colProveedores).doc(provId));
      if (!provDoc.exists) {
        throw StateError('El proveedor seleccionado no existe.');
      }
      if (provDoc.data()?['activo'] != true) {
        throw StateError(
          'No se pueden registrar compras a proveedores inactivos.',
        );
      }

      final Map<String, DocumentSnapshot<Map<String, dynamic>>> prodDocs = {};
      final Map<String, DocumentSnapshot<Map<String, dynamic>>> catDocs = {};

      for (final prodId in consolidadas.keys) {
        final pDoc = await tx.get(_db.collection(_colProductos).doc(prodId));
        if (!pDoc.exists) {
          throw StateError('Uno de los productos seleccionados no existe.');
        }
        prodDocs[prodId] = pDoc;

        final catId = '${pDoc.data()?['categoriaId'] ?? ''}'.trim();
        if (catId.isEmpty) {
          throw StateError(
            'El producto "${pDoc.data()?['nombre']}" no tiene categoría.',
          );
        }
        if (!catDocs.containsKey(catId)) {
          catDocs[catId] = await tx.get(
            _db.collection(_colCategorias).doc(catId),
          );
        }
      }

      int cantidadUnidades = 0;
      double totalCompra = 0.0;
      final List<Map<String, dynamic>> planes = [];

      for (final entry in consolidadas.entries) {
        final prodId = entry.key;
        final int cantidad = entry.value['cantidad'] as int;
        final double costoUnitario = entry.value['costoUnitario'] as double;

        final pDoc = prodDocs[prodId]!;
        final pData = pDoc.data()!;
        final String nombreProd = '${pData['nombre'] ?? ''}';
        final String codigoProd = '${pData['codigo'] ?? ''}';

        if (pData['activo'] != true) {
          throw StateError('El producto "$nombreProd" está inactivo.');
        }

        final String catId = '${pData['categoriaId']}';
        final cDoc = catDocs[catId];
        if (cDoc == null || !cDoc.exists || cDoc.data()?['activo'] != true) {
          throw StateError(
            'La categoría del producto "$nombreProd" está inactiva.',
          );
        }

        final int stockAnterior = (pData['stock'] as num?)?.toInt() ?? 0;
        final double costoPromAnterior =
            (pData['costoPromedio'] as num?)?.toDouble() ?? 0.0;

        final int stockPosterior = stockAnterior + cantidad;
        final double subtotal = cantidad * costoUnitario;
        final double costoPromPosterior = stockAnterior == 0
            ? costoUnitario
            : ((stockAnterior * costoPromAnterior) +
                      (cantidad * costoUnitario)) /
                  stockPosterior;

        cantidadUnidades += cantidad;
        totalCompra += subtotal;

        planes.add({
          'prodRef': pDoc.reference,
          'detalleRef': _db.collection(_colDetalleCompras).doc(),
          'movRef': _db.collection(_colMovimientos).doc(),
          'productoId': prodId,
          'codigoProducto': codigoProd,
          'nombreProducto': nombreProd,
          'cantidad': cantidad,
          'costoUnitario': costoUnitario,
          'subtotal': subtotal,
          'stockAnterior': stockAnterior,
          'stockPosterior': stockPosterior,
          'costoPromedioAnterior': costoPromAnterior,
          'costoPromedioPosterior': costoPromPosterior,
        });
      }

      tx.set(compraRef, {
        'codigoCompra': codigoGenerado,
        'numeroFactura': facturaLimpia,
        'proveedorId': provId,
        'fechaCompra': fechaCompraTs,
        'fechaRegistro': FieldValue.serverTimestamp(),
        'cantidadProductos': planes.length,
        'cantidadUnidades': cantidadUnidades,
        'total': totalCompra,
        'estado': 'confirmada',
        'observaciones': obsLimpia,
        'fechaAnulacion': null,
        'motivoAnulacion': null,
      });

      for (final plan in planes) {
        final DocumentReference prodRef = plan['prodRef'];
        final DocumentReference detalleRef = plan['detalleRef'];
        final DocumentReference movRef = plan['movRef'];

        tx.set(detalleRef, {
          'compraId': compraRef.id,
          'productoId': plan['productoId'],
          'codigoProducto': plan['codigoProducto'],
          'nombreProducto': plan['nombreProducto'],
          'cantidad': plan['cantidad'],
          'costoUnitario': plan['costoUnitario'],
          'subtotal': plan['subtotal'],
          'stockAnterior': plan['stockAnterior'],
          'stockPosterior': plan['stockPosterior'],
          'costoPromedioAnterior': plan['costoPromedioAnterior'],
          'costoPromedioPosterior': plan['costoPromedioPosterior'],
          'movimientoId': movRef.id,
        });

        tx.set(movRef, {
          'productoId': plan['productoId'],
          'tipo': 'entrada_compra',
          'fecha': FieldValue.serverTimestamp(),  
          'cantidad': plan['cantidad'],
          'variacionStock': plan['cantidad'],
          'stockAnterior': plan['stockAnterior'],
          'stockPosterior': plan['stockPosterior'],
          'costoUnitario': plan['costoUnitario'],
          'costoPromedioAnterior': plan['costoPromedioAnterior'],
          'costoPromedioPosterior': plan['costoPromedioPosterior'],
          'motivo':
              'Entrada por compra $codigoGenerado (Factura $facturaLimpia)',
          'compraId': compraRef.id,
          'detalleCompraId': detalleRef.id,
          'movimientoOrigenId': null,
        });

        tx.update(prodRef, {
          'stock': plan['stockPosterior'],
          'costoPromedio': plan['costoPromedioPosterior'],
          'ultimoMovimientoId': movRef.id,
          'fechaActualizacion': FieldValue.serverTimestamp(),
        });
      }

      resultadoCompra = {
        'id': compraRef.id,
        'codigoCompra': codigoGenerado,
        'numeroFactura': facturaLimpia,
        'proveedorId': provId,
        'fechaCompra': fechaCompraTs,
        'cantidadProductos': planes.length,
        'cantidadUnidades': cantidadUnidades,
        'total': totalCompra,
        'estado': 'confirmada',
        'observaciones': obsLimpia,
      };
    });

    return resultadoCompra;
  }

  Future<void> anular({
    required String compraId,
    required String motivo,
  }) async {
    final motivoLimpio = motivo.trim();
    if (compraId.trim().isEmpty) {
      throw StateError('Debe indicar la compra a anular.');
    }
    if (motivoLimpio.isEmpty) {
      throw StateError('Debe indicar el motivo de la anulación.');
    }

    final detallesSnap = await _db
        .collection(_colDetalleCompras)
        .where('compraId', isEqualTo: compraId.trim())
        .get();

    if (detallesSnap.docs.isEmpty) {
      throw StateError('No se encontraron detalles para esta compra.');
    }

    final compraRef = _db.collection(_colCompras).doc(compraId.trim());

    await _db.runTransaction((tx) async {
      final compraDoc = await tx.get(compraRef);
      if (!compraDoc.exists) {
        throw StateError('La compra no existe.');
      }

      final compraData = compraDoc.data()!;
      if (compraData['estado'] == 'anulada') {
        throw StateError('La compra ya se encuentra anulada.');
      }
      if (compraData['estado'] != 'confirmada') {
        throw StateError('Solo se pueden anular compras confirmadas.');
      }

      final Map<String, DocumentSnapshot<Map<String, dynamic>>> prodDocs = {};
      for (final detSnap in detallesSnap.docs) {
        final prodId = '${detSnap.data()['productoId'] ?? ''}';
        if (!prodDocs.containsKey(prodId)) {
          final pDoc = await tx.get(_db.collection(_colProductos).doc(prodId));
          if (!pDoc.exists) {
            throw StateError('Uno de los productos de la compra no existe.');
          }
          prodDocs[prodId] = pDoc;
        }
      }

      final String codigoCompra = '${compraData['codigoCompra'] ?? compraId}';
      final List<Map<String, dynamic>> reversiones = [];

      for (final detSnap in detallesSnap.docs) {
        final detData = detSnap.data();
        final String prodId = '${detData['productoId']}';
        final String nombreProd = '${detData['nombreProducto'] ?? ''}';
        final String movEntradaId = '${detData['movimientoId'] ?? ''}';
        final int cantidad = (detData['cantidad'] as num?)?.toInt() ?? 0;
        final double costoUnitario =
            (detData['costoUnitario'] as num?)?.toDouble() ?? 0.0;
        final double costoPromAnteriorCompra =
            (detData['costoPromedioAnterior'] as num?)?.toDouble() ?? 0.0;

        final pDoc = prodDocs[prodId]!;
        final pData = pDoc.data()!;
        final String ultimoMovId = '${pData['ultimoMovimientoId'] ?? ''}';
        final int stockActual = (pData['stock'] as num?)?.toInt() ?? 0;
        final double costoPromActual =
            (pData['costoPromedio'] as num?)?.toDouble() ?? 0.0;

        if (ultimoMovId != movEntradaId) {
          throw StateError(
            'No se puede anular: "$nombreProd" tiene movimientos posteriores a esta compra.',
          );
        }

        if (stockActual < cantidad) {
          throw StateError(
            'Stock insuficiente en "$nombreProd" para revertir la compra.',
          );
        }

        reversiones.add({
          'prodRef': pDoc.reference,
          'movCompRef': _db.collection(_colMovimientos).doc(),
          'productoId': prodId,
          'cantidad': cantidad,
          'stockAnterior': stockActual,
          'stockPosterior': stockActual - cantidad,
          'costoUnitario': costoUnitario,
          'costoPromedioAnterior': costoPromActual,
          'costoPromedioPosterior': costoPromAnteriorCompra,
          'detalleCompraId': detSnap.id,
          'movimientoOrigenId': movEntradaId,
        });
      }

      tx.update(compraRef, {
        'estado': 'anulada',
        'fechaAnulacion': FieldValue.serverTimestamp(),
        'motivoAnulacion': motivoLimpio,
      });

      for (final rev in reversiones) {
        final DocumentReference prodRef = rev['prodRef'];
        final DocumentReference movCompRef = rev['movCompRef'];

        tx.set(movCompRef, {
          'productoId': rev['productoId'],
          'tipo': 'anulacion_compra',
          'fecha': FieldValue.serverTimestamp(),
          'cantidad': rev['cantidad'],
          'variacionStock': -(rev['cantidad'] as int),
          'stockAnterior': rev['stockAnterior'],
          'stockPosterior': rev['stockPosterior'],
          'costoUnitario': rev['costoUnitario'],
          'costoPromedioAnterior': rev['costoPromedioAnterior'],
          'costoPromedioPosterior': rev['costoPromedioPosterior'],
          'motivo': 'Anulación de compra $codigoCompra: $motivoLimpio',
          'compraId': compraId.trim(),
          'detalleCompraId': rev['detalleCompraId'],
          'movimientoOrigenId': rev['movimientoOrigenId'],
        });

        tx.update(prodRef, {
          'stock': rev['stockPosterior'],
          'costoPromedio': rev['costoPromedioPosterior'],
          'ultimoMovimientoId': movCompRef.id,
          'fechaActualizacion': FieldValue.serverTimestamp(),
        });
      }
    });
  }
}
