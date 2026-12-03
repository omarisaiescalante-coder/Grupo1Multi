import 'package:cloud_firestore/cloud_firestore.dart';

enum EstadoDisponibilidad {
  disponible('Disponible'),
  existenciasBajas('Existencias bajas'),
  agotado('Agotado'),
  inactivo('Inactivo');

  const EstadoDisponibilidad(this.etiqueta);
  final String etiqueta;
}

class CalculoInventario {
  CalculoInventario._();

  static num _num(Object? valor) => valor is num && valor.isFinite ? valor : 0;

  static int _entero(Object? valor) => _num(valor).toInt();

  static double _decimal(Object? valor) => _num(valor).toDouble();

  // --- Compras ---

  /// Subtotal de compra = Cantidad * Costo unitario
  static double subtotalLinea({
    required int cantidad,
    required double costoUnitario,
  }) {
    if (cantidad <= 0 || costoUnitario <= 0) return 0.0;
    return cantidad * costoUnitario;
  }

  /// Total de compra = Suma de los subtotales de cada línea
  static double totalCompra(Iterable<Map<String, dynamic>> lineas) {
    return lineas.fold<double>(
      0.0,
      (acumulado, linea) =>
          acumulado +
          subtotalLinea(
            cantidad: _entero(linea['cantidad']),
            costoUnitario: _decimal(linea['costoUnitario'] ?? linea['costo']),
          ),
    );
  }

  /// Total de unidades adquiridas en una lista de líneas
  static int totalUnidades(Iterable<Map<String, dynamic>> lineas) {
    return lineas.fold<int>(
      0,
      (acumulado, linea) => acumulado + _entero(linea['cantidad']),
    );
  }

  // --- Existencias y costo promedio ponderado ---

  /// Stock después de una entrada = Stock anterior + Cantidad ingresada
  static int stockDespuesEntrada({
    required int stockAnterior,
    required int cantidadIngresada,
  }) {
    return stockAnterior + cantidadIngresada;
  }

  /// Stock después de una salida = Stock anterior - Cantidad retirada
  static int stockDespuesSalida({
    required int stockAnterior,
    required int cantidadRetirada,
  }) {
    return stockAnterior - cantidadRetirada;
  }

  /// Costo promedio ponderado:
  /// ((Stock anterior * Costo promedio anterior) + (Cantidad ingresada * Costo unitario de entrada)) / Stock posterior
  /// Si stockAnterior <= 0, toma el costo unitario de entrada.
  static double costoPromedioPonderado({
    required int stockAnterior,
    required double costoPromedioAnterior,
    required int cantidadIngresada,
    required double costoUnitarioEntrada,
  }) {
    if (cantidadIngresada <= 0) return costoPromedioAnterior;
    if (stockAnterior <= 0) return costoUnitarioEntrada;

    final stockPosterior = stockAnterior + cantidadIngresada;
    if (stockPosterior <= 0) return costoUnitarioEntrada;

    final valorAnterior = stockAnterior * costoPromedioAnterior;
    final valorEntrada = cantidadIngresada * costoUnitarioEntrada;
    return (valorAnterior + valorEntrada) / stockPosterior;
  }

  /// Calcula el costo promedio resultante tras una disminución (salida o ajuste negativo).
  /// Mientras existan unidades disponibles, se conserva el costo promedio actual.
  static double costoPromedioTrasDisminucion({
    required double costoPromedioActual,
  }) {
    return costoPromedioActual;
  }

  // --- Valoración económica y márgenes estimados ---

  /// Valor del inventario al costo = Stock actual * Costo promedio
  static double valorInventarioCosto({
    required int stockActual,
    required double costoPromedio,
  }) {
    return stockActual * costoPromedio;
  }

  /// Valor potencial de venta = Stock actual * Precio de venta
  static double valorPotencialVenta({
    required int stockActual,
    required double precioVenta,
  }) {
    return stockActual * precioVenta;
  }

  /// Margen unitario estimado = Precio de venta - Costo promedio
  static double margenUnitarioEstimado({
    required double precioVenta,
    required double costoPromedio,
  }) {
    return precioVenta - costoPromedio;
  }

  /// Margen porcentual estimado = ((Precio de venta - Costo promedio) / Precio de venta) * 100
  /// Devuelve null si el precio de venta es menor o igual a cero para evitar división por cero.
  static double? margenPorcentualEstimado({
    required double precioVenta,
    required double costoPromedio,
  }) {
    if (precioVenta <= 0) return null;
    return ((precioVenta - costoPromedio) / precioVenta) * 100;
  }

  /// Utilidad potencial del inventario = Stock actual * (Precio de venta - Costo promedio)
  static double utilidadPotencialInventario({
    required int stockActual,
    required double precioVenta,
    required double costoPromedio,
  }) {
    return stockActual * (precioVenta - costoPromedio);
  }

  /// Resumen completo de valoración económica a partir de un mapa de producto
  static Map<String, double?> resumenValoracionProducto(
    Map<String, dynamic> producto,
  ) {
    final stock = _entero(producto['stock']);
    final costoPromedio = _decimal(producto['costoPromedio']);
    final precioVenta = _decimal(producto['precioVenta'] ?? producto['precio']);

    final valorCosto = valorInventarioCosto(
      stockActual: stock,
      costoPromedio: costoPromedio,
    );
    final valorVenta = valorPotencialVenta(
      stockActual: stock,
      precioVenta: precioVenta,
    );
    final margenUnitario = margenUnitarioEstimado(
      precioVenta: precioVenta,
      costoPromedio: costoPromedio,
    );
    final margenPorcentual = margenPorcentualEstimado(
      precioVenta: precioVenta,
      costoPromedio: costoPromedio,
    );
    final utilidadPotencial = utilidadPotencialInventario(
      stockActual: stock,
      precioVenta: precioVenta,
      costoPromedio: costoPromedio,
    );

    return {
      'valorCosto': valorCosto,
      'valorPotencialVenta': valorVenta,
      'margenUnitario': margenUnitario,
      'margenPorcentual': margenPorcentual,
      'utilidadPotencial': utilidadPotencial,
    };
  }

  // --- Estado de disponibilidad y faltantes ---

  /// Calcula el estado de disponibilidad del producto según existencias, mínimo y estado activo.
  static EstadoDisponibilidad estadoDisponibilidad({
    required int stock,
    required int stockMinimo,
    bool activo = true,
  }) {
    if (!activo) return EstadoDisponibilidad.inactivo;
    if (stock <= 0) return EstadoDisponibilidad.agotado;
    if (stock <= stockMinimo) return EstadoDisponibilidad.existenciasBajas;
    return EstadoDisponibilidad.disponible;
  }

  static EstadoDisponibilidad estadoDesdeMapa(Map<String, dynamic> producto) {
    return estadoDisponibilidad(
      stock: _entero(producto['stock']),
      stockMinimo: _entero(producto['stockMinimo']),
      activo: producto['activo'] != false,
    );
  }

  /// Unidades necesarias para alcanzar el stock mínimo recomendado (0 si ya cumple o supera).
  static int faltanteParaStockMinimo({
    required int stock,
    required int stockMinimo,
  }) {
    final diferencia = stockMinimo - stock;
    return diferencia > 0 ? diferencia : 0;
  }

  /// Convierte un valor de Firestore (`Timestamp` o `DateTime`) a `DateTime?` de forma segura.
  static DateTime? fechaDesdeValor(Object? valor) {
    if (valor is Timestamp) return valor.toDate();
    if (valor is DateTime) return valor;
    return null;
  }
}
