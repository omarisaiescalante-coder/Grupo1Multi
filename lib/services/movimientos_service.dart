import 'package:cloud_firestore/cloud_firestore.dart';

class MovimientosService {
  final FirebaseFirestore _db;

  MovimientosService({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  static const String _colMovimientos = 'movimientos_inventario';

  Map<String, dynamic> _mapearMovimiento(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    return {
      'id': doc.id,
      'productoId': data['productoId'] ?? '',
      'tipo': data['tipo'] ?? '',
      'fecha': data['fecha'],
      'cantidad': (data['cantidad'] as num?)?.toInt() ?? 0,
      'variacionStock': (data['variacionStock'] as num?)?.toInt() ?? 0,
      'stockAnterior': (data['stockAnterior'] as num?)?.toInt() ?? 0,
      'stockPosterior': (data['stockPosterior'] as num?)?.toInt() ?? 0,
      'costoUnitario': (data['costoUnitario'] as num?)?.toDouble() ?? 0.0,
      'costoPromedioAnterior':
          (data['costoPromedioAnterior'] as num?)?.toDouble() ?? 0.0,
      'costoPromedioPosterior':
          (data['costoPromedioPosterior'] as num?)?.toDouble() ?? 0.0,
      'motivo': data['motivo'] ?? '',
      'compraId': data['compraId'],
    };
  }

  Stream<List<Map<String, dynamic>>> listar() {
    return _db
        .collection(_colMovimientos)
        .orderBy('fecha', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(_mapearMovimiento).toList());
  }

  Stream<List<Map<String, dynamic>>> porProducto(String productoId) {
    if (productoId.trim().isEmpty) return Stream.value(const []);
    return _db
        .collection(_colMovimientos)
        .where('productoId', isEqualTo: productoId.trim())
        .snapshots()
        .map((snap) {
          final movimientos = snap.docs
              .where((doc) => doc.data().containsKey('fecha'))
              .map(_mapearMovimiento)
              .toList();
          movimientos.sort((a, b) {
            final fechaA = a['fecha'];
            final fechaB = b['fecha'];
            if (fechaA is Timestamp && fechaB is Timestamp) {
              final orden = fechaB.compareTo(fechaA);
              if (orden != 0) return orden;
            } else {
              if (fechaA is Timestamp) return -1;
              if (fechaB is Timestamp) return 1;
            }
            return (b['id'] as String).compareTo(a['id'] as String);
          });
          return movimientos;
        });
  }
}
