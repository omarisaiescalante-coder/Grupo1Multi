import 'package:cloud_firestore/cloud_firestore.dart';

class ProductosService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Listar productos
  Stream<QuerySnapshot<Map<String, dynamic>>> listar() {
    return _db
        .collection('productos')
        .orderBy('nombre')
        .snapshots();
  }

  // Listar categorías
  Stream<QuerySnapshot<Map<String, dynamic>>> categorias() {
    return _db
        .collection('categoria')
        .orderBy('nombre')
        .snapshots();
  }

  // Activar o desactivar un producto
  Future<void> cambiarEstado(String id, bool activo) async {
    final ref = _db.collection('productos').doc(id);

    await _db.runTransaction((tx) async {
      final doc = await tx.get(ref);
      final datos = doc.data();

      if (datos == null) {
        throw StateError('El producto no existe.');
      }

      if (!activo && (datos['stock'] as num? ?? 0) > 0) {
        throw StateError(
          'No se puede desactivar un producto con existencias.',
        );
      }

      tx.update(ref, {
        'activo': activo,
        'fechaActualizacion': FieldValue.serverTimestamp(),
      });
    });
  }

  // Eliminar un producto
  Future<void> eliminar(String id) async {
    final ref = _db.collection('productos').doc(id);

    for (final coleccion in [
      'detalle_compras',
      'movimientos_inventario',
    ]) {
      final historial = await _db
          .collection(coleccion)
          .where('productoId', isEqualTo: id)
          .limit(1)
          .get();

      if (historial.docs.isNotEmpty) {
        throw StateError(
          'El producto tiene historial y no puede eliminarse.',
        );
      }
    }

    await _db.runTransaction((tx) async {
      final doc = await tx.get(ref);
      final datos = doc.data();

      if (datos == null) {
        throw StateError('El producto no existe.');
      }

      if ((datos['stock'] as num? ?? 0) != 0 ||
          datos['ultimoMovimientoId'] != null) {
        throw StateError(
          'El producto tiene existencias o historial.',
        );
      }

      tx.delete(ref);
    });
  }
}