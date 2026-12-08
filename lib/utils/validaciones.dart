/// Validaciones para formularios. Devuelven null si el dato es válido
/// o un mensaje que Flutter puede mostrar debajo del campo.
/// Comparte las mismas reglas de entrada entre los formularios de la aplicación.
class Validaciones {
  Validaciones._();

  static String? obligatorio(String? valor, {String campo = 'este campo'}) {
    if (valor == null || valor.trim().isEmpty) return 'Completa $campo.';
    return null;
  }

  // Revisa el formato básico del correo del proveedor.
  static String? correo(String? valor) {
    final error = obligatorio(valor, campo: 'el correo electrónico');
    if (error != null) return error;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(valor!.trim())
        ? null
        : 'El correo electrónico no es válido.';
  }

  // Úsalo con minimo: 1 para cantidades y minimo: 0 para el stock mínimo.
  static String? entero(String? valor, {required int minimo}) {
    final numero = int.tryParse(valor?.trim() ?? '', radix: 10);
    if (numero == null) return 'Ingresa un número entero.';
    if (numero < minimo) return 'Ingresa un número mayor o igual a $minimo.';
    return null;
  }

  // Acepta punto o coma decimal en precios y costos, y rechaza valores
  // especiales como Infinity o NaN.
  static String? decimalPositivo(String? valor) {
    final texto = valor?.trim().replaceAll(',', '.') ?? '';
    final numero = double.tryParse(texto);
    if (numero == null || !numero.isFinite || numero <= 0) {
      return 'Ingresa un número mayor que cero.';
    }
    return null;
  }

  // Compara días del calendario para permitir cualquier hora del día actual.
  static String? fechaNoFutura(DateTime? valor) {
    if (valor == null) return 'Selecciona una fecha.';
    final fecha = valor.toLocal();
    final hoy = DateTime.now();
    if (DateTime(
      fecha.year,
      fecha.month,
      fecha.day,
    ).isAfter(DateTime(hoy.year, hoy.month, hoy.day))) {
      return 'La fecha no puede ser futura.';
    }
    return null;
  }
}
