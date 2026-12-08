
import 'package:cloud_firestore/cloud_firestore.dart';

/// Administra las categorías de Firestore y comprueba sus referencias en productos.
class CategoriaService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Listar categorías
  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerCategorias() {
    return _db
        .collection('categoria')
        .orderBy('nombre')
        .snapshots();
  }

  // Listar únicamente categorías activas
  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerCategoriasActivas() {
    return _db
        .collection('categoria')
        .where('activo', isEqualTo: true)
        .orderBy('nombre')
        .snapshots();
  }

  // Registrar una categoría
  Future<void> agregarCategoria({
    required String codigo,
    required String nombre,
    required String descripcion,
    bool activo = true,
  }) async {
    final codigoLimpio = codigo.trim().toUpperCase();

    if (codigoLimpio.isEmpty || nombre.trim().isEmpty) {
      throw StateError('El código y nombre son obligatorios.');
    }

    final existente = await _db
        .collection('categoria')
        .where('codigo', isEqualTo: codigoLimpio)
        .limit(1)
        .get();

    if (existente.docs.isNotEmpty) {
      throw StateError('El código de categoría ya existe.');
    }

    await _db.collection('categoria').add({
      'codigo': codigoLimpio,
      'nombre': nombre.trim(),
      'descripcion': descripcion.trim(),
      'activo': activo,
      'fechaCreacion': FieldValue.serverTimestamp(),
      'fechaActualizacion': FieldValue.serverTimestamp(),
    });
  }

  // Modificar categoría
  Future<void> actualizarCategoria({
    required String id,
    required String codigo,
    required String nombre,
    required String descripcion,
    required bool activo,
  }) async {
    final codigoLimpio = codigo.trim().toUpperCase();

    if (codigoLimpio.isEmpty || nombre.trim().isEmpty) {
      throw StateError('El código y nombre son obligatorios.');
    }

    final existente = await _db
        .collection('categoria')
        .where('codigo', isEqualTo: codigoLimpio)
        .limit(1)
        .get();

    if (existente.docs.any((doc) => doc.id != id)) {
      throw StateError('El código de categoría ya existe.');
    }

    await _db.collection('categoria').doc(id).update({
      'codigo': codigoLimpio,
      'nombre': nombre.trim(),
      'descripcion': descripcion.trim(),
      'activo': activo,
      'fechaActualizacion': FieldValue.serverTimestamp(),
    });
  }

  // Activar o desactivar categoría
  Future<void> cambiarEstado(String id, bool activo) async {
    final ref = _db.collection('categoria').doc(id);

    await _db.runTransaction((tx) async {
      final doc = await tx.get(ref);

      if (!doc.exists) {
        throw StateError('La categoría no existe.');
      }

      tx.update(ref, {
        'activo': activo,
        'fechaActualizacion': FieldValue.serverTimestamp(),
      });
    });
  }

  // Contar productos asociados
  Future<int> contarProductos(String categoriaId) async {
    final resultado = await _db
        .collection('productos')
        .where('categoriaId', isEqualTo: categoriaId)
        .count()
        .get();

    return resultado.count ?? 0;
  }

  // Eliminar categoría
  Future<void> eliminarCategoria(String id) async {
    final ref = _db.collection('categoria').doc(id);

    final cantidad = await contarProductos(id);

    if (cantidad > 0) {
      throw StateError(
        'No se puede eliminar una categoría con productos asociados.',
      );
    }

    await _db.runTransaction((tx) async {
      final doc = await tx.get(ref);

      if (!doc.exists) {
        throw StateError('La categoría no existe.');
      }

      tx.delete(ref);
    });
  }

  // Buscar categorías por nombre o código
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
      buscarCategorias(String texto) async {
    final resultado = await _db
        .collection('categoria')
        .get();

    final busqueda = texto.trim().toLowerCase();

    return resultado.docs.where((doc) {
      final datos = doc.data();

      final nombre = '${datos['nombre'] ?? ''}'.toLowerCase();
      final codigo = '${datos['codigo'] ?? ''}'.toLowerCase();

      return nombre.contains(busqueda) ||
          codigo.contains(busqueda);
    }).toList();
  }

  // Verificar si una categoría está activa
  Future<bool> categoriaEstaActiva(String id) async {
    final doc = await _db.collection('categoria').doc(id).get();

    return doc.exists && doc.data()?['activo'] == true;
  }
}
