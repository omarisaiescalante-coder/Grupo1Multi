class MovimientoInventario {
  final String id;

  final String compraId;
  final String detalleCompraId;
  final String productoId;
  final String movimientoOrigenId;
  final String motivo;
  final String tipo;

  final double costoUnitario;
  final double costoPromedioAnterior;
  final double costoPromedioPosterior;

  final int cantidad;
  final int variacionStock;
  final int stockAnterior;
  final int stockPosterior;

  final DateTime fecha;

  const MovimientoInventario({
    required this.id,
    required this.compraId,
    required this.detalleCompraId,
    required this.productoId,
    required this.movimientoOrigenId,
    required this.motivo,
    required this.tipo,
    required this.costoUnitario,
    required this.costoPromedioAnterior,
    required this.costoPromedioPosterior,
    required this.cantidad,
    required this.variacionStock,
    required this.stockAnterior,
    required this.stockPosterior,
    required this.fecha,
  });

  factory MovimientoInventario.fromFirestore(
    String id,
    Map<String, dynamic> datos,
  ) {
    return MovimientoInventario(
      id: id,
      compraId: datos['compraId']?.toString() ?? '',
      detalleCompraId: datos['detalleCompraId']?.toString() ?? '',
      productoId: datos['productoId']?.toString() ?? '',
      movimientoOrigenId: datos['movimientoOrigenId']?.toString() ?? '',
      motivo: datos['motivo']?.toString() ?? '',
      tipo: datos['tipo']?.toString() ?? '',
      costoUnitario: datos['costoUnitario'] as double,
      costoPromedioAnterior: datos['costoPromedioAnterior'] as double,
      costoPromedioPosterior: datos['costoPromedioPosterior'] as double,
      cantidad: datos['cantidad'] as int,
      variacionStock: datos['variacionStock'] as int,
      stockAnterior: datos['stockAnterior'] as int,
      stockPosterior: datos['stockPosterior'] as int,
      fecha: datos['fecha'] as DateTime,
    );
  }
  Map<String, dynamic> toMap() {
    return {
      'compraId': compraId,
      'detalleCompraId': detalleCompraId,
      'productoId': productoId,
      'movimientoOrigenId': movimientoOrigenId,
      'motivo': motivo,
      'tipo': tipo,
      'costoUnitario': costoUnitario,
      'costoPromedioAnterior': costoPromedioAnterior,
      'costoPromedioPosterior': costoPromedioPosterior,
      'cantidad': cantidad,
      'variacionStock': variacionStock,
      'stockAnterior': stockAnterior,
      'stockPosterior': stockPosterior,
      'fecha': fecha,
    };
  }
}
