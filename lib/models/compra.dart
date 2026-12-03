class Compras {
  final String id;

  final String codigoCompra;
  final String proveedorId;
  final String numeroFactura;
  final String motivoAnulacion;
  final String observaciones;

  final bool estado;

  final double total;
  final int cantidadProductos;
  final int cantidadUnidades;

  final DateTime fechaRegistro;

  const Compras({
    required this.id,
    required this.numeroFactura,
    required this.codigoCompra,
    required this.motivoAnulacion,
    required this.observaciones,
    required this.estado,
    required this.total,
    required this.cantidadProductos,
    required this.cantidadUnidades,
    required this.fechaRegistro,
    required this.proveedorId,
  });

  factory Compras.fromFirestore(String id, Map<String, dynamic> datos) {
    return Compras(
      id: id,
      numeroFactura: datos['numeroFactura']?.toString() ?? '',
      codigoCompra: datos['codigoCompra']?.toString() ?? '',
      motivoAnulacion: datos['motivoAnulacion']?.toString() ?? '',
      observaciones: datos['observaciones']?.toString() ?? '',
      proveedorId: datos['proveedorId']?.toString() ?? '',
      estado: datos['estado'] as bool,
      total: datos['total'] as double,
      cantidadProductos: datos['cantidadProductos'] as int,
      cantidadUnidades: datos['cantidadUnidades'] as int,
      fechaRegistro: datos['fechaRegistro'] as DateTime,
    );
  }
  Map<String, dynamic> toMap() {
    return {
      'numeroFactura': numeroFactura,
      'codigoCompra': codigoCompra,
      'motivoAnulacion': motivoAnulacion,
      'observaciones': observaciones,
      'estado': estado,
      'total': total,
      'cantidadProductos': cantidadProductos,
      'cantidadUnidades': cantidadUnidades,
      'fechaRegistro': fechaRegistro,
    };
  }
}
