import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../utils/formatos.dart';

class DetalleCompraItem extends StatelessWidget {
  const DetalleCompraItem({
    super.key,
    required this.detalle,
    this.onTap,
    this.mostrarHistorialStock = true,
    this.mostrarContextoCompra = false,
  });

  final Map<String, dynamic> detalle;
  final VoidCallback? onTap;
  final bool mostrarHistorialStock;
  final bool mostrarContextoCompra;

  num _num(Object? v) => v is num && v.isFinite ? v : 0;

  String _txt(String clave, [String defecto = '']) =>
      '${detalle[clave] ?? defecto}'.trim();

  DateTime? _fecha(Object? v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final nombre = _txt('nombreProducto', 'Producto sin nombre');
    final codigo = _txt('codigoProducto');
    final cantidad = _num(detalle['cantidad']).toInt();
    final costoUnitario = _num(detalle['costoUnitario']).toDouble();
    final subtotal = _num(detalle['subtotal']).toDouble();

    final stockAnterior = _num(detalle['stockAnterior']).toInt();
    final stockPosterior = _num(detalle['stockPosterior']).toInt();
    final costoPromAnterior = _num(detalle['costoPromedioAnterior']).toDouble();
    final costoPromPosterior = _num(detalle['costoPromedioPosterior'])
        .toDouble();

    final estadoCompra = _txt('estadoCompra');
    final anulada = estadoCompra == 'anulada';
    final codigoCompra = _txt('codigoCompra');
    final proveedorNombre = _txt('proveedorNombre');
    final fechaCompra = _fecha(detalle['fechaCompra']);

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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (mostrarContextoCompra && codigoCompra.isNotEmpty) ...[
                      Text(
                        codigoCompra,
                        style: tema.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (proveedorNombre.isNotEmpty) Text(proveedorNombre),
                      if (fechaCompra != null)
                        Text(
                          Formatos.fecha(fechaCompra),
                          style: tema.textTheme.bodySmall,
                        ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      nombre,
                      style: tema.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        decoration: anulada ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    if (codigo.isNotEmpty)
                      Text(codigo, style: tema.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(
                      '${Formatos.unidades(cantidad)} × ${Formatos.moneda(costoUnitario)}',
                    ),
                    if (mostrarHistorialStock) ...[
                      Text(
                        'Stock: $stockAnterior → $stockPosterior',
                        style: tema.textTheme.bodySmall,
                      ),
                      Text(
                        'Costo promedio: ${Formatos.moneda(costoPromAnterior)} → ${Formatos.moneda(costoPromPosterior)}',
                        style: tema.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Formatos.moneda(subtotal),
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      decoration: anulada ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (estadoCompra.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Chip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      side: BorderSide.none,
                      avatar: Icon(
                        anulada
                            ? Icons.cancel_outlined
                            : Icons.check_circle_outline,
                        size: 16,
                      ),
                      label: Text(anulada ? 'Anulada' : 'Confirmada'),
                      backgroundColor: anulada
                          ? tema.colorScheme.errorContainer
                          : tema.colorScheme.primaryContainer,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
