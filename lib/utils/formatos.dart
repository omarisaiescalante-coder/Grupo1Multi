/// Convierte los datos a texto para mostrarlos en la interfaz.
/// Los valores numéricos y las fechas se convierten a texto al mostrarse.
class Formatos {
  Formatos._();

  // Presenta precios, costos y totales en lempiras con dos decimales.
  static String moneda(num monto) => 'L ${monto.toStringAsFixed(2)}';

  // Muestra la fecha local como dd/MM/yyyy. Un valor nulo deja un guion.
  // Si la fecha viene de Firestore, pásala con timestamp.toDate().
  static String fecha(DateTime? valor) {
    if (valor == null) return '—';
    final local = valor.toLocal();
    final dia = local.day.toString().padLeft(2, '0');
    final mes = local.month.toString().padLeft(2, '0');
    final anio = local.year.toString().padLeft(4, '0');
    return '$dia/$mes/$anio';
  }

  // Ajusta el singular y el plural al mostrar cantidades del inventario.
  static String unidades(int cantidad) =>
      '$cantidad ${cantidad == 1 ? 'unidad' : 'unidades'}';
}
