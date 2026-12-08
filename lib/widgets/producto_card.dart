import 'package:flutter/material.dart';
import 'estado_stock_badge.dart';


/// Tarjeta reutilizable que muestra los datos de un producto del inventario.
/// Presenta los datos del producto y delega su estado visual a EstadoStockBadge.
class ProductoCard extends StatelessWidget {
  const ProductoCard({
    super.key,
    required this.id,
    required this.nombre,
    required this.descripcion,
    required this.precio,
    required this.stock,
    this.stockMinimo,
    this.activo = true,
    this.onTap,
  });

  // La pantalla entrega los valores que ya leyó de Firestore.
  final String id;
  final String nombre;
  final String descripcion;
  final double precio;
  final int stock;
  final int? stockMinimo;
  final bool activo;

  // La pantalla puede usar este callback para abrir el detalle del producto.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    // El título identifica el producto. Debajo se muestran el precio en
    // lempiras, las unidades disponibles y el ID del documento.
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        onTap: onTap,
        leading: Icon(Icons.inventory_2, color: tema.colorScheme.primary),
        title: Text(
          nombre,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(descripcion),
            const SizedBox(height: 5),
            Text('Precio: L ${precio.toStringAsFixed(2)}'),
            Text('Stock: $stock'),
            EstadoStockBadge(
              stock: stock,
              stockMinimo: stockMinimo,
              activo: activo,
            ),
            Text('ID: $id', style: tema.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
