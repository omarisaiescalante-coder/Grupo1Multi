import 'package:cloud_firestore/cloud_firestore.dart';

/// Administra el catálogo y protege los productos que tienen historial de inventario.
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

  // ---- Métodos agregados ----

  // Obtener un producto (incluye 'id'); null si no existe
  Future<Map<String, dynamic>?> obtener(String id) async {
    final doc = await _db.collection('productos').doc(id).get();
    final datos = doc.data();
    return datos == null ? null : {...datos, 'id': doc.id};
  }

  // Observar un producto en tiempo real; null si no existe
  Stream<Map<String, dynamic>?> observar(String id) {
    return _db.collection('productos').doc(id).snapshots().map((doc) {
      final datos = doc.data();
      return datos == null ? null : {...datos, 'id': doc.id};
    });
  }

  // Indica si el producto tiene compras o movimientos asociados
  Future<bool> tieneHistorial(String id) async {
    for (final coleccion in ['detalle_compras', 'movimientos_inventario']) {
      final r = await _db
          .collection(coleccion)
          .where('productoId', isEqualTo: id)
          .limit(1)
          .get();
      if (r.docs.isNotEmpty) return true;
    }
    return false;
  }

  // Registrar un producto nuevo con stock y costo promedio en 0
  /// Registra el producto con stock y costo promedio en cero.
  Future<String> crear(Map<String, dynamic> datos) async {
    final campos = _validar(datos);
    await _verificarCategoria(campos['categoriaId'] as String);
    await _verificarCodigo(campos['codigo'] as String);

    final ref = _db.collection('productos').doc();
    await ref.set({
      ...campos,
      'costoPromedio': 0.0,
      'stock': 0,
      'activo': true,
      'ultimoMovimientoId': null,
      'fechaRegistro': FieldValue.serverTimestamp(),
      'fechaActualizacion': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  // Modificar solo la información comercial; stock y costo no se tocan
  Future<void> actualizar(String id, Map<String, dynamic> datos) async {
    final campos = _validar(datos);
    final ref = _db.collection('productos').doc(id);
    final previo = (await ref.get()).data();
    if (previo == null) {
      throw StateError('El producto no existe.');
    }

    await _verificarCodigo(campos['codigo'] as String, id);

    if (campos['categoriaId'] != previo['categoriaId']) {
      await _verificarCategoria(campos['categoriaId'] as String);
    }

    if (campos['unidadMedida'] != previo['unidadMedida'] &&
        await tieneHistorial(id)) {
      throw StateError(
        'No se puede cambiar la unidad de medida de un producto con historial.',
      );
    }

    await ref.update({
      ...campos,
      'fechaActualizacion': FieldValue.serverTimestamp(),
    });
  }

  Map<String, dynamic> _validar(Map<String, dynamic> datos) {
    String texto(String campo, String nombre) {
      final v = datos[campo];
      if (v is! String || v.trim().isEmpty) {
        throw StateError('Completa $nombre.');
      }
      return v.trim();
    }

    final precio = datos['precioVenta'];
    final minimo = datos['stockMinimo'];
    if (precio is! num || !precio.isFinite || precio <= 0) {
      throw StateError('El precio de venta debe ser mayor que cero.');
    }
    if (minimo is! int || minimo < 0) {
      throw StateError(
        'El stock mínimo debe ser un entero mayor o igual a cero.',
      );
    }

    return {
      'codigo': texto('codigo', 'el código').toUpperCase(),
      'nombre': texto('nombre', 'el nombre'),
      'descripcion': '${datos['descripcion'] ?? ''}'.trim(),
      'categoriaId': texto('categoriaId', 'la categoría'),
      'marca': texto('marca', 'la marca'),
      'unidadMedida': texto('unidadMedida', 'la unidad de medida'),
      'precioVenta': precio.toDouble(),
      'stockMinimo': minimo,
    };
  }

  Future<void> _verificarCategoria(String categoriaId) async {
    final doc = await _db.collection('categoria').doc(categoriaId).get();
    if (!doc.exists) {
      throw StateError('La categoría no existe.');
    }
    if (doc.data()?['activo'] != true) {
      throw StateError(
        'No se pueden asignar productos a una categoría inactiva.',
      );
    }
  }

  Future<void> _verificarCodigo(String codigo, [String? idActual]) async {
    final r = await _db
        .collection('productos')
        .where('codigo', isEqualTo: codigo)
        .limit(2)
        .get();
    if (r.docs.any((d) => d.id != idActual)) {
      throw StateError('El código del producto ya está registrado.');
    }
  }
}