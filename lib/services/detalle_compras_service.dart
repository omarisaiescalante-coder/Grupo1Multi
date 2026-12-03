import 'package:cloud_firestore/cloud_firestore.dart';

class DetalleComprasService {
  final FirebaseFirestore _db;

  DetalleComprasService({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  static const String _colDetalleCompras = 'detalle_compras';
  static const String _colCompras = 'compras';
  static const String _colProveedores = 'proveedores';

  Map<String, dynamic> _mapearDetalleBase(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    return {
      'id': doc.id,
      'compraId': data['compraId'] ?? '',
      'productoId': data['productoId'] ?? '',
      'codigoProducto': data['codigoProducto'] ?? '',
      'nombreProducto': data['nombreProducto'] ?? '',
      'cantidad': (data['cantidad'] as num?)?.toInt() ?? 0,
      'costoUnitario': (data['costoUnitario'] as num?)?.toDouble() ?? 0.0,
      'subtotal': (data['subtotal'] as num?)?.toDouble() ?? 0.0,
      'stockAnterior': (data['stockAnterior'] as num?)?.toInt() ?? 0,
      'stockPosterior': (data['stockPosterior'] as num?)?.toInt() ?? 0,
      'costoPromedioAnterior':
          (data['costoPromedioAnterior'] as num?)?.toDouble() ?? 0.0,
      'costoPromedioPosterior':
          (data['costoPromedioPosterior'] as num?)?.toDouble() ?? 0.0,
    };
  }

  Stream<List<Map<String, dynamic>>> porCompra(String compraId) {
    if (compraId.trim().isEmpty) return Stream.value(const []);
    return _db
        .collection(_colDetalleCompras)
        .where('compraId', isEqualTo: compraId.trim())
        .snapshots()
        .map((snap) => snap.docs.map(_mapearDetalleBase).toList());
  }

  Stream<List<Map<String, dynamic>>> porProducto(String productoId) async* {
    if (productoId.trim().isEmpty) {
      yield const [];
      return;
    }

    final Map<String, Map<String, dynamic>> cacheCompras = {};
    final Map<String, String> cacheProveedores = {};

    await for (final snap
        in _db
            .collection(_colDetalleCompras)
            .where('productoId', isEqualTo: productoId.trim())
            .snapshots()) {
      final List<Map<String, dynamic>> enriched = [];

      for (final doc in snap.docs) {
        final base = _mapearDetalleBase(doc);
        final String compraId = '${base['compraId'] ?? ''}';

        Map<String, dynamic>? compraData = cacheCompras[compraId];
        if (compraData == null && compraId.isNotEmpty) {
          final cDoc = await _db.collection(_colCompras).doc(compraId).get();
          if (cDoc.exists && cDoc.data() != null) {
            compraData = cDoc.data()!;
            cacheCompras[compraId] = compraData;
          }
        }

        final String proveedorId = '${compraData?['proveedorId'] ?? ''}';
        String proveedorNombre = cacheProveedores[proveedorId] ?? '';
        if (proveedorNombre.isEmpty && proveedorId.isNotEmpty) {
          final pDoc = await _db
              .collection(_colProveedores)
              .doc(proveedorId)
              .get();
          if (pDoc.exists && pDoc.data() != null) {
            proveedorNombre = '${pDoc.data()!['nombreEmpresa'] ?? ''}';
            cacheProveedores[proveedorId] = proveedorNombre;
          }
        }

        enriched.add({
          ...base,
          'codigoCompra': compraData?['codigoCompra'] ?? '',
          'fechaCompra': compraData?['fechaCompra'],
          'estadoCompra': compraData?['estado'] ?? '',
          'proveedorNombre': proveedorNombre,
        });
      }

      yield enriched;
    }
  }
}
