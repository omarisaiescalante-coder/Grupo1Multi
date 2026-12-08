import 'package:flutter/material.dart';

/// Tarjeta para mostrar un indicador del dashboard.
/// Presenta un indicador del panel con el título, valor e icono que recibe.
class IndicadorCard extends StatelessWidget {
  const IndicadorCard({
    super.key,
    required this.titulo,
    required this.valor,
    required this.icono,s
  });

  final String titulo;

  // La pantalla entrega el valor con su formato, por ejemplo «25» o «L 382.50».
  final String valor;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    // El texto puede ocupar varias líneas cuando hay poco espacio.
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, color: tema.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: tema.textTheme.bodyMedium),
                  const SizedBox(height: 4),
                  Text(valor, style: tema.textTheme.titleLarge),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}