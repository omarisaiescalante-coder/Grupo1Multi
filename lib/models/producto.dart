/// Datos comerciales y de inventario de un producto. categoriaId enlaza su categoría.
class Productos {
  final String id;
  final String codigo;
  final String nombre;
  final String descripcion;
  final String categoriaId;
  final String marca;
  final String unidadMedida;
  final double costoPromedio;
  final double precioVenta;
  final int stock;
  final int stockMinimo;
  final bool activo;
  final DateTime fechaRegistro;
  final DateTime fechaActualizacion;

  const Productos ({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.descripcion,
    required this.categoriaId,
    required this.marca,
    required this.unidadMedida,
    required this.costoPromedio,
    required this.precioVenta,
    required this.stock,
    required this.stockMinimo,
    required this.activo,
    required this.fechaRegistro,
    required this.fechaActualizacion,
  });

  factory Productos.fromFirestore(
    String id,
    Map<String, dynamic> datos,
  ) {
    return Productos(
      id: id,
      codigo: datos['codigo']?.toString() ?? '',
      nombre: datos['nombre']?.toString() ?? '',
      descripcion: datos['descripcion']?.toString() ?? '',
      categoriaId: datos['categoriaId']?.toString() ?? '',
      marca: datos['marca']?.toString() ?? '',
      unidadMedida: datos['unidadMedida']?.toString() ?? '',
      costoPromedio: (datos['costoPromedio'] as num).toDouble(),
      precioVenta: (datos['precioVenta'] as num).toDouble(),
      stock: (datos['stock'] as num).toInt(),
      stockMinimo: (datos['stockMinimo'] as num).toInt(),
      activo: datos['activo'] as bool,
      fechaRegistro: datos['fechaRegistro'] as DateTime,
      fechaActualizacion: datos['fechaActualizacion'] as DateTime,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nombre': nombre,
      'descripcion': descripcion,
      'precio': precioVenta,
      'stock': stock,
      'stockMinimo': stockMinimo,
      'activo': activo,
      'fechaRegistro': fechaRegistro,
      'fechaActualizacion': fechaActualizacion,
    };
  }
}