# Sistema Integral de Gestión de Inventarios, Compras y Proveedores

**Grupo 1 · Programación Multiplataforma**

Aplicación para una empresa comercial ficticia que administra su catálogo de productos, se abastece mediante compras a proveedores y controla las existencias en Cloud Firestore. Los importes se presentan en lempiras.

## Integrantes

1.Alex Eduardo Martinez 
2.Pamela Nicolle Jimenez
3.Omar Isai Escalante 

## Plataforma y tecnologías

Las instrucciones de ejecución de este README usan **Flutter Web en Chrome**. El proyecto utiliza Flutter, Dart, Firebase Core y Cloud Firestore. Consulta [pubspec.yaml](pubspec.yaml) para ver las dependencias.

## Módulos

| Módulo | Funciones |
| --- | --- |
| Dashboard | Indicadores de inventario y compras confirmadas del período, con alertas de existencias bajas y agotadas. |
| Categorías | Registro, edición, búsqueda, cambio de estado y consulta de productos asociados. |
| Productos | Catálogo con búsquedas y filtros, ficha individual, valoración e historial de compras y movimientos. |
| Proveedores | Administración de proveedores, historial de compras, montos confirmados y productos adquiridos. |
| Compras | Registro de compras con varios productos, cálculo de subtotales y total, consulta y anulación controlada. |
| Inventario | Salidas y ajustes positivos y negativos con motivo, validación de existencias y registro de movimientos. |
| Kardex | Historial por producto, tipo y período. Muestra entradas, salidas, saldos, costos, motivos y la compra de origen cuando corresponde. |
| Reportes | Inventario general, inventario por categoría, existencias críticas, compras por período, compras por proveedor y Kardex por producto. |

## Colecciones de Firestore

| Colección | Campos principales |
| --- | --- |
| `categoria` | `codigo`, `nombre`, `descripcion`, `activo`, `fechaCreacion` y `fechaActualizacion`. |
| `productos` | `codigo`, `nombre`, `descripcion`, `categoriaId`, `marca`, `unidadMedida`, `costoPromedio`, `precioVenta`, `stock`, `stockMinimo`, `activo`, `fechaRegistro`, `fechaActualizacion` y `ultimoMovimientoId`. |
| `proveedores` | `codigo`, `nombreEmpresa`, `rtn`, `contacto`, `telefono`, `correo`, `direccion`, `activo` y `fechaRegistro`. |
| `compras` | `codigoCompra`, `proveedorId`, `numeroFactura`, `fechaCompra`, `fechaRegistro`, `cantidadProductos`, `cantidadUnidades`, `total`, `estado`, `observaciones`, `fechaAnulacion` y `motivoAnulacion`. |
| `detalle_compras` | `compraId`, `productoId`, `codigoProducto`, `nombreProducto`, `cantidad`, `costoUnitario`, `subtotal`, `stockAnterior`, `stockPosterior`, `costoPromedioAnterior`, `costoPromedioPosterior` y `movimientoId`. |
| `movimientos_inventario` | `productoId`, `tipo`, `cantidad`, `variacionStock`, saldos y costos anteriores y posteriores, `compraId`, `detalleCompraId`, `movimientoOrigenId`, `motivo` y `fecha`. |

El servicio valida los códigos de proveedor mediante una consulta a `proveedores` antes de crear o editar un registro.

```mermaid
erDiagram
    categoria ||--o{ productos : categoriaId
    proveedores ||--o{ compras : proveedorId
    compras ||--|{ detalle_compras : compraId
    productos ||--o{ detalle_compras : productoId
    productos ||--o{ movimientos_inventario : productoId
    compras o|--o{ movimientos_inventario : compraId
    detalle_compras o|--o{ movimientos_inventario : detalleCompraId
```

## Registro de compras

1. Selecciona un proveedor activo y registra el número de factura y la fecha de compra.
2. Agrega hasta 20 productos distintos con su cantidad y costo unitario. El subtotal es la cantidad multiplicada por el costo unitario. El total es la suma de los subtotales.
3. Revisa el resumen y confirma. Firestore registra la compra y sus detalles, incrementa el stock, recalcula el costo promedio y genera una entrada por producto.

### Costo promedio ponderado

```text
Stock nuevo = stock anterior + unidades que ingresan
Costo promedio nuevo = (stock anterior × costo promedio anterior
                       + unidades que ingresan × costo unitario de entrada)
                      ÷ stock nuevo
```

Con 20 unidades a L 200.00 y una compra de 10 unidades a L 260.00, el nuevo stock es de 30 unidades y el costo promedio es de L 220.00. Si el stock anterior era cero, la entrada establece el costo promedio con su costo unitario.

## Movimientos y anulaciones

- **Entrada por compra o ajuste positivo.** Aumenta las existencias y actualiza el costo promedio. El ajuste positivo requiere motivo y costo unitario.
- **Salida o ajuste negativo.** Reduce las existencias, conserva el costo promedio y requiere motivo. La operación se rechaza si supera el stock disponible.
- **Anulación de compra.** Requiere motivo y confirmación. Procede cuando la compra está confirmada, hay stock suficiente y ninguno de sus productos tiene movimientos posteriores a la entrada original. Restaura el stock y el costo promedio anteriores, cambia el estado a `anulada` y genera movimientos compensatorios. La compra, los detalles y las entradas originales se conservan.

Los procesos de compra, ajuste, salida y anulación usan `runTransaction` para guardar juntos los cambios de stock y los registros de auditoría. En las compras nuevas, la fecha de factura se guarda en `fechaCompra` y la entrada del Kardex recibe la hora de registro del servidor.

## Configuración y ejecución

Desde la carpeta raíz del repositorio, con Flutter y Chrome instalados:

```sh
flutter pub get
flutter run -d chrome
```

La aplicación inicializa Firebase con [lib/firebase_options.dart](lib/firebase_options.dart). Si vas a usar otro proyecto de Firebase, habilita Cloud Firestore en ese proyecto y, con Firebase CLI y FlutterFire CLI configuradas, vuelve a generar las opciones:

```sh
flutterfire configure --platforms=web
```

El archivo [firebase.json](firebase.json) referencia las [reglas](firestore.rules) y los [índices](firestore.indexes.json). Las reglas del repositorio definen un acceso temporal para la práctica con vencimiento el 7 de diciembre de 2026 (UTC). Usa datos ficticios para las pruebas.

## Organización del código

- `lib/models/` contiene los modelos de datos.
- `lib/services/` contiene las consultas, validaciones y transacciones.
- `lib/screens/` contiene las pantallas y sus flujos de navegación.
- `lib/widgets/` contiene los componentes reutilizables.
- `lib/utils/` contiene utilidades de cálculo, validación y formato.

### Configuración de Firestore

- `firebase.json` vincula la configuración de FlutterFire y señala los archivos de reglas e índices que usa Firebase CLI al desplegar.
- `firestore.rules` define los permisos temporales del repositorio. Permite registrar detalles y movimientos, y limita la actualización de una compra a su anulación. La app usa las reglas publicadas en el proyecto.
- `firestore.indexes.json` declara índices compuestos para categorías y movimientos. Se habilitan al desplegarlos. El reporte de Kardex por producto filtra por producto en Firestore y aplica el rango de fechas y el orden en Dart.
- `pubspec.yaml` declara el SDK, las dependencias de Flutter y los paquetes de Firebase.

## Capturas de pantalla

### Dashboard

![Dashboard con indicadores y alertas de inventario](docs/capturas/dashboard.png)

### Registro de compra

![Formulario para registrar una compra](docs/capturas/nueva-compra.png)

### Kardex

![Historial de movimientos con filtros por producto, tipo y periodo](docs/capturas/kardex.png)

### Reportes

![Reporte de inventario general con existencias y valor por producto](docs/capturas/reportes.png)
