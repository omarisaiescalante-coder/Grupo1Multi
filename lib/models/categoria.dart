/// Datos de una categoría y conversión entre un documento de Firestore y Dart.
class Categioria {
  final String id;
  final String codigo;
  final String nombre;
  final String descripcion;
  final bool activo;
  final DateTime fechaRegistro;

  const Categioria({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.descripcion,
    required this.activo,
    required this.fechaRegistro,
  });

  factory Categioria.fromFirestore(
    String id,
    Map<String, dynamic> datos,
  ) {
    return Categioria(
      id: id,
      codigo: datos['codigo']?.toString() ?? '',
      nombre: datos['nombre']?.toString() ?? '',
      descripcion: datos['descripcion']?.toString() ?? '',
      activo: datos['activo'] as bool,
      fechaRegistro: datos['fechaRegistro'] as DateTime,
    );
  }
  Map<String, dynamic> toMap() {
    return {
      'nombre': nombre,
      'descripcion': descripcion,
      'activo': activo,
      'fechaRegistro': fechaRegistro,
      
    };
  }
}
