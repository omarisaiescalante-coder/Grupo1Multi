import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../utils/formatos.dart';

class MovimientoItem extends StatelessWidget {
  const MovimientoItem({
    super.key,
    required this.movimiento,
    this.producto,
    this.onTap,
    this.mostrarEtiquetaDireccion = true,
  });

  final Map<String, dynamic> movimiento;
  final Map<String, dynamic>? producto;
  final VoidCallback? onTap;
  final bool mostrarEtiquetaDireccion;

  static const Map<String, String> etiquetasTipo = {
    'entrada_compra': 'Entrada por compra',
    'salida': 'Salida',
    'ajuste_positivo': 'Ajuste positivo',
    'ajuste_negativo': 'Ajuste negativo',
    'anulacion_compra': 'Anulación de compra',
  };

  num _num(Object? v) => v is num && v.isFinite ? v : 0;

  DateTime? _fecha(Object? v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    return null;
  }

  String _formatearFechaHora(DateTime? fecha) {
    if (fecha == null) return '—';
    final local = fecha.toLocal();
    final hora = local.hour.toString().padLeft(2, '0');
    final minuto = local.minute.toString().padLeft(2, '0');
    return '${Formatos.fecha(local)} $hora:$minuto';
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final tipo = '${movimiento['tipo'] ?? ''}'.trim();
    final variacion = _num(movimiento['variacionStock']).toInt();
    final cantidad = _num(movimiento['cantidad']).toInt();
    final stockAnterior = _num(movimiento['stockAnterior']).toInt();
    final stockPosterior = _num(movimiento['stockPosterior']).toInt();
    final costoUnitario = _num(movimiento['costoUnitario']).toDouble();
    final costoPromAnterior = _num(movimiento['costoPromedioAnterior'])
        .toDouble();
    final costoPromPosterior = _num(movimiento['costoPromedioPosterior'])
        .toDouble();
    final motivo = '${movimiento['motivo'] ?? ''}'.trim();
    final compraId = movimiento['compraId'];
    final tieneCompra = compraId is String && compraId.trim().isNotEmpty;

    final bool esEntrada =
        variacion > 0 ||
        (variacion == 0 &&
            (tipo == 'entrada_compra' || tipo == 'ajuste_positivo'));
    final int deltaVisible = variacion != 0
        ? variacion
        : (esEntrada ? cantidad : -cantidad);

    final color = esEntrada ? tema.colorScheme.primary : tema.colorScheme.error;
    final icono = esEntrada ? Icons.arrow_circle_down : Icons.arrow_circle_up;

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icono, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      etiquetasTipo[tipo] ??
                          (tipo.isEmpty ? 'Movimiento' : tipo),
                      style: tema.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (producto != null)
                      Text(
                        '${producto!['codigo'] ?? ''} · ${producto!['nombre'] ?? ''}',
                      ),
                    Text(
                      _formatearFechaHora(_fecha(movimiento['fecha'])),
                      style: tema.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text('Stock: $stockAnterior → $stockPosterior'),
                    Text('Costo unitario: ${Formatos.moneda(costoUnitario)}'),
                    Text(
                      'Costo promedio: ${Formatos.moneda(costoPromAnterior)} → ${Formatos.moneda(costoPromPosterior)}',
                      style: tema.textTheme.bodySmall,
                    ),
                    if (motivo.isNotEmpty) Text('Motivo: $motivo'),
                    if (tieneCompra)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          tipo == 'anulacion_compra'
                              ? 'Generado por la anulación de una compra'
                              : 'Compra de origen: ver detalle',
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: tema.colorScheme.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${deltaVisible > 0 ? '+' : ''}$deltaVisible',
                    style: tema.textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (mostrarEtiquetaDireccion)
                    Text(
                      esEntrada ? 'Entrada' : 'Salida',
                      style: tema.textTheme.bodySmall,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
