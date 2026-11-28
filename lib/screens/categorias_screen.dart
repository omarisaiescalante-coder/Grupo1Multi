
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/categorias_service.dart';

class CategoriasScreen extends StatefulWidget {
  const CategoriasScreen({super.key});

  @override
  State<CategoriasScreen> createState() => _CategoriasScreenState();
}

class _CategoriasScreenState extends State<CategoriasScreen> {
  final _service = CategoriaService();
  final _buscador = TextEditingController();

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _categorias;

  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _categorias = _service.obtenerCategorias();
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  // Confirmar operaciones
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

  // Registrar o modificar categoría
  Future<void> _formulario({
    String? id,
    Map<String, dynamic>? categoria,
  }) async {
    final codigo = TextEditingController(
      text: categoria?['codigo'] ?? '',
    );

    final nombre = TextEditingController(
      text: categoria?['nombre'] ?? '',
    );

    final descripcion = TextEditingController(
      text: categoria?['descripcion'] ?? '',
    );

    final formKey = GlobalKey<FormState>();

    bool activo = categoria?['activo'] ?? true;

    final navigator = Navigator.of(context, rootNavigator: true);
    final ruta = DialogRoute<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, actualizarDialogo) {
            return AlertDialog(
              title: Text(
                id == null
                    ? 'Nueva categoría'
                    : 'Modificar categoría',
              ),
              content: SizedBox(
                width: 400,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: codigo,
                          decoration: const InputDecoration(
                            labelText: 'Código',
                            prefixIcon: Icon(Icons.tag),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.trim().isEmpty) {
                              return 'Ingrese el código';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 15),

                        TextFormField(
                          controller: nombre,
                          decoration: const InputDecoration(
                            labelText: 'Nombre de categoría',
                            prefixIcon: Icon(Icons.category_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.trim().isEmpty) {
                              return 'Ingrese el nombre';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 15),

                        TextFormField(
                          controller: descripcion,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Descripción',
                            border: OutlineInputBorder(),
                          ),
                        ),

                        const SizedBox(height: 10),

                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Categoría activa'),
                          value: activo,
                          onChanged: (value) {
                            actualizarDialogo(() {
                              activo = value;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),

                FilledButton(
                  onPressed: _ocupado
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) {
                            return;
                          }

                          final codigoGuardado = codigo.text;
                          final nombreGuardado = nombre.text;
                          final descripcionGuardada = descripcion.text;
                          Navigator.pop(ctx);

                          await _confirmar(
                            id == null
                                ? '¿Registrar esta categoría?'
                                : '¿Guardar los cambios de esta categoría?',
                            () async {
                              if (id == null) {
                                await _service.agregarCategoria(
                                  codigo: codigoGuardado,
                                  nombre: nombreGuardado,
                                  descripcion: descripcionGuardada,
                                  activo: activo,
                                );
                              } else {
                                await _service.actualizarCategoria(
                                  id: id,
                                  codigo: codigoGuardado,
                                  nombre: nombreGuardado,
                                  descripcion: descripcionGuardada,
                                  activo: activo,
                                );
                              }
                            },
                          );
                        },
                  child: const Text('Guardar'),
                ),
              ],
            );
          },
        );
      },
    );

    await navigator.push(ruta);
    await ruta.completed;
    codigo.dispose();
    nombre.dispose();
    descripcion.dispose();
  }

  // Mostrar estado de categoría
  Widget _estado(bool activo) {
    final color = activo ? Colors.green : Colors.grey;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        activo ? 'Activa' : 'Inactiva',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de categorías'),
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ocupado ? null : () => _formulario(),
        icon: const Icon(Icons.add),
        label: const Text('Nueva categoría'),
      ),

      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _categorias,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Error al cargar categorías.'),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final texto = _buscador.text.trim().toLowerCase();

          final docs = snapshot.data!.docs.where((doc) {
            final c = doc.data();

            final coincide = [
              'nombre',
              'codigo',
            ].any(
              (k) => '${c[k] ?? ''}'
                  .toLowerCase()
                  .contains(texto),
            );

            return coincide;
          }).toList();

          return Column(
            children: [
              if (_ocupado)
                const LinearProgressIndicator(),

              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: _buscador,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Buscar por nombre o código',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),

              Expanded(
                child: docs.isEmpty
                    ? const Center(
                        child: Text(
                          'No se encontraron categorías.',
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          16, 0, 16, 90,
                        ),
                        itemCount: docs.length,
                        itemBuilder: (context, i) {
                          final doc = docs[i];
                          final c = doc.data();

                          final activo = c['activo'] == true;

                          return Card(
                            child: ListTile(
                              leading: const CircleAvatar(
                                child: Icon(
                                  Icons.category_outlined,
                                ),
                              ),

                              title: Text(
                                '${c['nombre'] ?? 'Sin nombre'}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                              subtitle: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Código: ${c['codigo'] ?? ''}',
                                  ),

                                  Text(
                                    '${c['descripcion'] ?? ''}',
                                  ),

                                  FutureBuilder<int>(
                                    future: _service.contarProductos(
                                      doc.id,
                                    ),
                                    builder: (context, cantidad) {
                                      if (!cantidad.hasData) {
                                        return const Text(
                                          'Productos: ...',
                                        );
                                      }

                                      return Text(
                                        'Productos asociados: '
                                        '${cantidad.data}',
                                      );
                                    },
                                  ),

                                  const SizedBox(height: 5),

                                  _estado(activo),
                                ],
                              ),

                              trailing: PopupMenuButton<String>(
                                enabled: !_ocupado,

                                onSelected: (op) async {
                                  if (op == 'editar') {
                                    await _formulario(
                                      id: doc.id,
                                      categoria: c,
                                    );
                                  } else if (op == 'estado') {
                                    await _confirmar(
                                      activo
                                          ? '¿Desactivar esta categoría?'
                                          : '¿Activar esta categoría?',
                                      () => _service.cambiarEstado(
                                        doc.id,
                                        !activo,
                                      ),
                                    );
                                  } else if (op == 'eliminar') {
                                    await _confirmar(
                                      '¿Eliminar esta categoría?',
                                      () => _service.eliminarCategoria(
                                        doc.id,
                                      ),
                                    );
                                  }
                                },

                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'editar',
                                    child: Text('Modificar'),
                                  ),

                                  PopupMenuItem(
                                    value: 'estado',
                                    child: Text(
                                      activo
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
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
