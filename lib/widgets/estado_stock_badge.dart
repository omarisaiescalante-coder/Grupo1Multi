import 'package:flutter/material.dart';

/// Etiqueta visual para el estado administrativo y las existencias.
/// Muestra el estado según la disponibilidad, el stock y el mínimo configurado.
class EstadoStockBadge extends StatelessWidget {
  const EstadoStockBadge({
    super.key,
    required this.stock,
    this.stockMinimo,
    this.activo = true,
  });

  final int stock;
  final int? stockMinimo;
  final bool activo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final colores = tema.colorScheme;
    final minimo = stockMinimo;

    // Un producto inactivo tiene prioridad sobre los estados de existencias.
    final (texto, icono, fondo, frente) = switch ((
      activo,
      stock,
      minimo != null && stock <= minimo,
    )) {
      (false, _, _) => (
        'Inactivo',
        Icons.pause_circle_outline,
        colores.surfaceContainerHighest,
        colores.onSurfaceVariant,
      ),
      (true, 0, _) => (
        'Agotado',
        Icons.remove_circle_outline,
        colores.errorContainer,
        colores.onErrorContainer,
      ),
      (true, _, true) => (
        'Existencias bajas',
        Icons.warning_amber_rounded,
        colores.tertiaryContainer,
        colores.onTertiaryContainer,
      ),
      _ => (
        'Disponible',
        Icons.check_circle_outline,
        colores.primaryContainer,
        colores.onPrimaryContainer,
      ),
    };

    // El texto y el ícono permiten reconocer el estado también sin color.
    return Chip(
      avatar: Icon(icono, color: frente, size: 18),
      label: Text(texto),
      labelStyle: tema.textTheme.labelMedium?.copyWith(color: frente),
      backgroundColor: fondo,
      side: BorderSide.none,
    );
  }
}