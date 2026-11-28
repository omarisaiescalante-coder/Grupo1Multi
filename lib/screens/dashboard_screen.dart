
import 'package:flutter/material.dart';

import 'categorias_screen.dart';
import 'productos_screen.dart';


class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final modulos = [
      {
        'titulo': 'Categorías',
        'descripcion': 'Administrar categorías',
        'icono': Icons.category_outlined,
        'color': const Color(0xFF2563EB),
        'pantalla': const CategoriasScreen(),
      },
      {
        'titulo': 'Productos',
        'descripcion': 'Gestionar productos',
        'icono': Icons.inventory_2_outlined,
        'color': const Color(0xFF0D9488),
        'pantalla': const ProductosScreen(),
      },
      {
        'titulo': 'Proveedores',
        'descripcion': 'Administrar proveedores',
        'icono': Icons.local_shipping_outlined,
        'color': const Color(0xFF0891B2),
        //'pantalla': const ProveedoresScreen(),
      },
      {
        'titulo': 'Compras',
        'descripcion': 'Registrar y consultar compras',
        'icono': Icons.shopping_cart_outlined,
        'color': const Color(0xFFD97706),
        //'pantalla': const ComprasScreen(),
      },
      {
        'titulo': 'Movimientos',
        'descripcion': 'Entradas y salidas',
        'icono': Icons.swap_horiz,
        'color': const Color(0xFF7C3AED),
       // 'pantalla': const MovimientosScreen(),
      },
      {
        'titulo': 'Ajustes de inventario',
        'descripcion': 'Controlar existencias',
        'icono': Icons.tune,
        'color': const Color(0xFFDB2777),
        //'pantalla': const AjustesInventarioScreen(),
      },
      {
        'titulo': 'Reportes',
        'descripcion': 'Consultar reportes',
        'icono': Icons.bar_chart_outlined,
        'color': const Color(0xFF16A34A),
       // 'pantalla': const ReportesScreen(),
      },
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF3F5F9),

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Row(
          children: [
            Icon(
              Icons.inventory_2,
              color: Color(0xFF2563EB),
            ),
            SizedBox(width: 10),
            Text(
              'Sistema de Inventario',
              style: TextStyle(
                color: Color(0xFF152238),
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            const Text(
              'Panel principal',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Color(0xFF152238),
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              'Bienvenido. Selecciona el módulo que deseas administrar.',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey,
              ),
            ),

            const SizedBox(height: 28),

            const Text(
              'Módulos del sistema',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF152238),
              ),
            ),

            const SizedBox(height: 16),

            LayoutBuilder(
              builder: (context, constraints) {

                int columnas = 2;

                if (constraints.maxWidth >= 1000) {
                  columnas = 4;
                } else if (constraints.maxWidth >= 600) {
                  columnas = 3;
                }

                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),

                  itemCount: modulos.length,

                  gridDelegate:
                      SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columnas,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: 1.25,
                  ),

                  itemBuilder: (context, index) {
                    final modulo = modulos[index];

                    return _crearModulo(
                      context,
                      titulo: modulo['titulo'] as String,
                      descripcion:
                          modulo['descripcion'] as String,
                      icono: modulo['icono'] as IconData,
                      color: modulo['color'] as Color,
                      pantalla: modulo['pantalla'] as Widget,
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _crearModulo(
    BuildContext context, {
    required String titulo,
    required String descripcion,
    required IconData icono,
    required Color color,
    required Widget pantalla,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(15),

      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => pantalla,
          ),
        );
      },

      child: Container(
        padding: const EdgeInsets.all(18),

        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: const Color(0xFFE5E7EB),
          ),
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,

          children: [

            Container(
              padding: const EdgeInsets.all(12),

              decoration: BoxDecoration(
                color: color.withOpacity(0.10),
                borderRadius: BorderRadius.circular(12),
              ),

              child: Icon(
                icono,
                color: color,
                size: 30,
              ),
            ),

            const SizedBox(height: 15),

            Text(
              titulo,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF152238),
              ),
            ),

            const SizedBox(height: 5),

            Text(
              descripcion,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
