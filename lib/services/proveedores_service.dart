import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Administra proveedores, sus códigos comerciales y su consulta de compras.
class ProveedoresService {
  final FirebaseFirestore _db;

  ProveedoresService(this._db);

  CollectionReference<Map<String, dynamic>> get _proveedores =>
      _db.collection('proveedores');

  // Escucha los cambios en Firestore. La búsqueda parcial se hace en Dart.
  Stream<List<Map<String, dynamic>>> listar({
    String busqueda = '',
    bool? activo,
  }) {
    final termino = busqueda.trim().toLowerCase();
    Query<Map<String, dynamic>> consulta = _proveedores;
    if (activo != null) {
      consulta = consulta.where('activo', isEqualTo: activo);
    }

    return consulta.snapshots().map((snapshot) {
      final filas = snapshot.docs.map(_fila).where((fila) {
        return ['nombreEmpresa', 'codigo', 'rtn'].any(
          (campo) => (fila[campo] as String? ?? '').toLowerCase().contains(termino),
        );
      }).toList();
      filas.sort((a, b) => (a['nombreEmpresa'] as String).toLowerCase()
          .compareTo((b['nombreEmpresa'] as String).toLowerCase()));
      return filas;
    });
  }

  Future<Map<String, dynamic>?> obtener(String id) async {
    final documento = await _proveedores.doc(id).get();
    return documento.exists ? _fila(documento) : null;
  }

  // Firebase genera el ID y el código comercial se valida en proveedores.
  Future<String> crear(Map<String, dynamic> datos) async {
    final campos = _validar(datos);
    final proveedor = _proveedores.doc();
    final codigo = campos['codigo'] as String;
    await _verificarCodigoExistente(codigo, proveedor.id);
    await proveedor.set({
      ...campos,
      'activo': true,
      'fechaRegistro': FieldValue.serverTimestamp(),
    });
    return proveedor.id;
  }

  // La edición conserva el ID que utilizan sus compras asociadas.
  Future<void> actualizar(String id, Map<String, dynamic> datos) async {
    final campos = _validar(datos);
    final codigo = campos['codigo'] as String;
    final proveedor = _proveedores.doc(id);
    await _verificarCodigoExistente(codigo, id);
    await _db.runTransaction((transaccion) async {
      final actual = await transaccion.get(proveedor);
      if (!actual.exists) throw StateError('El proveedor no existe.');
      transaccion.update(proveedor, campos);
    });
  }

  // El historial del proveedor se conserva al cambiar su disponibilidad.
  Future<void> cambiarEstado(String id, bool activo) {
    return _proveedores.doc(id).update({'activo': activo});
  }

  // Consulta las compras en el servidor antes de permitir el borrado.
  Future<void> eliminar(String id) async {
    final compras = await _compras(id).limit(1).get(
      const GetOptions(source: Source.server),
    );
    if (compras.docs.isNotEmpty) {
      throw StateError('El proveedor tiene compras asociadas.');
    }
    await _proveedores.doc(id).delete();
  }

  // Incluye compras confirmadas y anuladas para conservar el historial.
  Stream<List<Map<String, dynamic>>> historialCompras(String id) {
    return _compras(id).snapshots().map((snapshot) {
      return snapshot.docs.map(_fila).toList()..sort(
        (a, b) => (b['fechaCompra'] as Timestamp).compareTo(
          a['fechaCompra'] as Timestamp,
        ),
      );
    });
  }

  // Reutiliza el reporte de compras por proveedor para consultar montos y
  // productos adquiridos desde la pantalla de proveedores.
  Query<Map<String, dynamic>> _compras(String id) =>
      _db.collection('compras').where('proveedorId', isEqualTo: id);

  // Normaliza también los códigos de proveedores registrados anteriormente.
  Future<void> _verificarCodigoExistente(String codigo, String id) async {
    final snapshot = await _proveedores.get(
      const GetOptions(source: Source.server),
    );
    if (snapshot.docs.any((doc) {
      final existente = doc.data()['codigo'];
      return doc.id != id &&
          existente is String &&
          existente.trim().toUpperCase() == codigo;
    })) {
      throw StateError('El código del proveedor ya está registrado.');
    }
  }

  // Solo guarda los campos comerciales. El estado y la fecha se administran
  // mediante sus propias operaciones.
  Map<String, dynamic> _validar(Map<String, dynamic> datos) {
    final campos = <String, dynamic>{};
    for (final campo in [
      'codigo', 'nombreEmpresa', 'rtn', 'contacto', 'telefono', 'correo',
      'direccion',
    ]) {
      final valor = datos[campo];
      if (valor is! String || valor.trim().isEmpty) {
        throw ArgumentError('Completa el campo $campo.');
      }
      campos[campo] = valor.trim();
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(campos['correo'] as String)) {
      throw ArgumentError('El correo electrónico no es válido.');
    }
    campos['codigo'] = (campos['codigo'] as String).toUpperCase();
    if (utf8.encode(campos['codigo'] as String).length > 1000) {
      throw ArgumentError('El código del proveedor es demasiado largo.');
    }
    return campos;
  }

  Map<String, dynamic> _fila(DocumentSnapshot<Map<String, dynamic>> doc) =>
      {...doc.data()!, 'id': doc.id};
}
