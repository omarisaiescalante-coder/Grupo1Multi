/// Identidad comercial, datos de contacto y estado de un proveedor.
class Proveedores{

final String id;
final String codigo;
final String nombreEmpresa;
final String rtn;
final String contacto;
final String telefono;
final String correo;
final String direccion;
final bool activo;
final DateTime fechaRegistro;

const Proveedores({
  required this.id,
  required this.codigo,
  required this.nombreEmpresa,
  required this.rtn,
  required this.contacto,
  required this.telefono,
  required this.correo,
  required this.direccion,
  required this.activo,
  required this.fechaRegistro,

});

  factory Proveedores.fromFirestore(
    String id,
    Map<String, dynamic> datos,
  ) {
    return Proveedores(
      id: id,
      codigo: datos['codigo']?.toString() ?? '',
      nombreEmpresa: datos['nombreEmpresa']?.toString() ?? '',
      rtn: datos['rtn']?.toString() ?? '',
      contacto: datos['contacto']?.toString() ?? '',
      telefono: datos['telefono']?.toString() ?? '',
      correo: datos['correo']?.toString() ?? '',
      direccion: datos['direccion']?.toString() ?? '',
      activo: datos['activo'] as bool,
      fechaRegistro: datos['fechaRegistro'] as DateTime,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'codigo': codigo,
      'nombreEmpresa': nombreEmpresa,
      'rtn': rtn,
      'contacto': contacto,
      'telefono': telefono,
      'correo': correo,
      'direccion': direccion,
      'activo': activo,
      'fechaRegistro': fechaRegistro,
    };
  }
}