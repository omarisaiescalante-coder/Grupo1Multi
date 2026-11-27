import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/productos_service.dart';

class ProductosScreen extends StatefulWidget {
  const ProductosScreen({super.key});

  @override
  State<ProductosScreen> createState() => _ProductosScreenState();
}

class _ProductosScreenState extends State<ProductosScreen> {
  final _service = ProductosService();
  final _buscador = TextEditingController();

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _productos;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _categorias;

  String? _categoria;
  String _estado = 'Todos';
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _productos = _service.listar();
    _categorias = _service.categorias();
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  String _estadoProducto(Map<String, dynamic> p) {
    if (p['activo'] != true) return 'Inactivo';

    final stock = p['stock'] as num? ?? 0;
    final minimo = p['stockMinimo'] as num? ?? 0;

    if (stock == 0) return 'Agotado';
    if (stock <= minimo) return 'Existencias bajas';

    return 'Disponible';
  }

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'Disponible':
        return Colors.green;
      case 'Existencias bajas':
        return Colors.orange;
      case 'Agotado':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _dinero(dynamic valor) {
    return 'L ${(valor as num? ?? 0).toStringAsFixed(2)}';
  }

  Future<void> _confirmar(
    String mensaje,
    Future<void> Function() accion,
  ) async {
    final aceptar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar operación'),
        content: Text(mensaje),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    if (aceptar != true || !mounted || _ocupado) return;

    setState(() => _ocupado = true);

    try {
      await accion();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Operación realizada correctamente.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo completar: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de productos'),
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ocupado
            ? null
            : () => Navigator.pushNamed(
                  context,
                  '/producto-form',
                ),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo producto'),
      ),

      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _categorias,
        builder: (context, categorias) {
          if (categorias.hasError) {
            return const Center(
              child: Text('Error al cargar categorías.'),
            );
          }

          if (!categorias.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final nombres = {
            for (final c in categorias.data!.docs)
              c.id: '${c.data()['nombre']}'
          };

          return Column(
            children: [
              if (_ocupado)
                const LinearProgressIndicator(),

              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [

                    // Buscador de productos
                    TextField(
                      controller: _buscador,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Buscar por nombre, código o marca',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Filtro por categoría
                    DropdownButtonFormField<String>(
                      value: nombres.containsKey(_categoria)
                          ? _categoria
                          : '',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Categoría',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Todas las categorías'),
                        ),
                        ...nombres.entries.map(
                          (c) => DropdownMenuItem(
                            value: c.key,
                            child: Text(c.value),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        setState(() {
                          _categoria = v == '' ? null : v;
                        });
                      },
                    ),

                    const SizedBox(height: 12),

                    // Filtro por estado
                    DropdownButtonFormField<String>(
                      value: _estado,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Estado',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        'Todos',
                        'Disponible',
                        'Existencias bajas',
                        'Agotado',
                        'Inactivo',
                        'Activo',
                      ].map(
                        (e) => DropdownMenuItem(
                          value: e,
                          child: Text(e),
                        ),
                      ).toList(),
                      onChanged: (v) {
                        setState(() {
                          _estado = v ?? 'Todos';
                        });
                      },
                    ),
                  ],
                ),
              ),

              // Listado de productos
              Expanded(
                child: StreamBuilder<
                    QuerySnapshot<Map<String, dynamic>>>(
                  stream: _productos,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('Error al cargar productos.'),
                      );
                    }

                    if (!snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(),
                      );
                    }

                    final texto = _buscador.text
                        .trim()
                        .toLowerCase();

                    final docs = snapshot.data!.docs.where((doc) {
                      final p = doc.data();

                      final coincide = [
                        'nombre',
                        'codigo',
                        'marca'
                      ].any(
                        (k) => '${p[k] ?? ''}'
                            .toLowerCase()
                            .contains(texto),
                      );

                      final categoria =
                          _categoria == null ||
                          !nombres.containsKey(_categoria) ||
                          p['categoriaId'] == _categoria;

                      final estado =
                          _estado == 'Todos' ||
                          (_estado == 'Activo' &&
                              p['activo'] == true) ||
                          _estadoProducto(p) == _estado;

                      return coincide && categoria && estado;
                    }).toList();

                    if (docs.isEmpty) {
                      return const Center(
                        child: Text('No se encontraron productos.'),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        16, 0, 16, 90,
                      ),
                      itemCount: docs.length,
                      itemBuilder: (context, i) {
                        final doc = docs[i];
                        final p = doc.data();
                        final estado = _estadoProducto(p);
                        final color = _colorEstado(estado);

                        return Card(
                          child: ListTile(
                            leading: const Icon(
                              Icons.inventory_2_outlined,
                            ),

                            title: Text(
                              '${p['nombre'] ?? 'Sin nombre'}',
                            ),

                            subtitle: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text('${p['codigo']} · ${p['marca']}'),

                                Text(
                                  nombres[p['categoriaId']] ??
                                      'Sin categoría',
                                ),

                                Text(
                                  'Precio: ${_dinero(p['precioVenta'])}',
                                ),

                                Text(
                                  'Costo: ${_dinero(p['costoPromedio'])}',
                                ),

                                Text(
                                  'Stock: ${p['stock']} | '
                                  'Mínimo: ${p['stockMinimo']}',
                                ),

                                Text(
                                  estado,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),

                            onTap: () => Navigator.pushNamed(
                              context,
                              '/producto-detalle',
                              arguments: doc.id,
                            ),

                            trailing: PopupMenuButton<String>(
                              enabled: !_ocupado,

                              onSelected: (op) async {
                                if (op == 'editar') {
                                  Navigator.pushNamed(
                                    context,
                                    '/producto-form',
                                    arguments: doc.id,
                                  );
                                } else if (op == 'eliminar') {
                                  await _confirmar(
                                    '¿Eliminar este producto?',
                                    () => _service.eliminar(doc.id),
                                  );
                                } else if (op == 'estado') {
                                  final activo = p['activo'] != true;

                                  await _confirmar(
                                    activo
                                        ? '¿Activar producto?'
                                        : '¿Desactivar producto?',
                                    () => _service.cambiarEstado(
                                      doc.id,
                                      activo,
                                    ),
                                  );
                                } else {
                                  Navigator.pushNamed(
                                    context,
                                    '/producto-detalle',
                                    arguments: doc.id,
                                  );
                                }
                              },

                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'detalle',
                                  child: Text('Ver detalle'),
                                ),
                                const PopupMenuItem(
                                  value: 'editar',
                                  child: Text('Editar'),
                                ),
                                PopupMenuItem(
                                  value: 'estado',
                                  child: Text(
                                    p['activo'] == true
                                        ? 'Desactivar'
                                        : 'Activar',
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'eliminar',
                                  child: Text('Eliminar'),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}