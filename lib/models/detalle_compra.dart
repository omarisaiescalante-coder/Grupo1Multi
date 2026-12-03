class DetalleCompra {
  final String id;

  final String codigoProducto;
  final String compraId;
  final String productoId;
  final String movimientoId;
  final String nombreProducto;

  final double subtotal;
  final double costoUnitario;
  final double costoPromedioAnterior;
  final double costoPromedioPosterior;
  final int cantidad;
  final int stockAnterior;
  final int stockPosterior;

  const DetalleCompra({
    required this.id,
    required this.codigoProducto,
    required this.compraId,
    required this.productoId,
    required this.movimientoId,
    required this.nombreProducto,
    required this.subtotal,
    required this.costoUnitario,
    required this.costoPromedioAnterior,
    required this.costoPromedioPosterior,
    required this.cantidad,
    required this.stockAnterior,
    required this.stockPosterior,
  });

  factory DetalleCompra.fromFirestore(String id, Map<String, dynamic> datos) {
    return DetalleCompra(
      id: id,
      codigoProducto: datos['codigoProducto']?.toString() ?? '',
      compraId: datos['compraId']?.toString() ?? '',
      productoId: datos['productoId']?.toString() ?? '',
      movimientoId: datos['movimientoId']?.toString() ?? '',
      nombreProducto: datos['nombreProducto']?.toString() ?? '',
      subtotal: datos['subtotal'] as double,
      costoUnitario: datos['costoUnitario'] as double,
      costoPromedioAnterior: datos['costoPromedioAnterior'] as double,
      costoPromedioPosterior: datos['costoPromedioPosterior'] as double,
      cantidad: datos['cantidad'] as int,
      stockAnterior: datos['stockAnterior'] as int,
      stockPosterior: datos['stockPosterior'] as int,
    );
  }
  Map<String, dynamic> toMap() {
    return {
      'codigoProducto': codigoProducto,
      'compraId': compraId,
      'productoId': productoId,
      'movimientoId': movimientoId,
      'nombreProducto': nombreProducto,
      'subtotal': subtotal,
      'costoUnitario': costoUnitario,
      'costoPromedioAnterior': costoPromedioAnterior,
      'costoPromedioPosterior': costoPromedioPosterior,
      'cantidad': cantidad,
      'stockAnterior': stockAnterior,
      'stockPosterior': stockPosterior,
    };
  }
}
