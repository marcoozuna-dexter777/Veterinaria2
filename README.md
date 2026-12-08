# Veterinaria2

Sistema de gestión para una veterinaria: clínica, ventas, compras, inventario,
contabilidad y recursos humanos.

PHP sobre XAMPP (Apache) con SQL Server. La plantilla visual es Velzon.

## Cómo levantarlo

1. Clonar dentro de `htdocs` de XAMPP, de modo que quede en
   `C:\xampp\htdocs\Veterinaria2`. Las rutas del proyecto son relativas a esa
   carpeta y a ese nombre.

2. **Crear `conexion/credenciales.php`** copiando `conexion/credenciales.ejemplo.php`
   y poniéndole los datos reales de la base. Ese archivo **no está en el
   repositorio y no tiene que estarlo**: tiene la contraseña de SQL Server en
   texto plano.

3. Activar en `php.ini` las extensiones que el sistema necesita:

   - `extension=sqlsrv` y `extension=pdo_sqlsrv` — la conexión a la base.
   - `extension=gd` — procesa las fotos de perfil y el logo. Sin esto la
     subida de imágenes se niega a guardar, a propósito.
   - `extension=mbstring` — los acentos.

4. Correr los scripts de `conexion/` en SSMS. El orden importa en algunos
   casos; cada script explica en su cabecera qué hace, qué arregla y de qué
   depende.

## Cómo está organizado

```
conexion/      Los .sql y la conexión. Cada script documenta qué cambia y por qué.
modelos/       Una clase por entidad. Las reglas de negocio NO viven acá:
               están en los procedimientos almacenados.
controladores/ Un endpoint por módulo. Responden siempre JSON con "success"
               explícito, exigen POST y token CSRF para escribir, y toman el
               usuario de la SESIÓN, nunca del POST.
vistas/        Una carpeta por pantalla: index.php, formulario y funciones.js.
vistas/html/   Lo compartido por todas: cabecera, menú, modales comunes.
vistas/Clases/ Listar.js y Filtro.js, la grilla y el filtro compartidos.
compartidos/   Funciones que usan varios módulos.
archivos/      Fotos de perfil y logo. El contenido no va al repositorio;
               el .htaccess sí, porque es el que apaga PHP en esa carpeta.
```

## Cosas que conviene saber antes de tocar

- **Las grillas se configuran en `dbo.campos`**, no en el HTML. Hay seis reglas
  que una grilla tiene que cumplir para no quedar vacía; están documentadas.
  Una columna tiene dos nombres ahí: `nomcamp` (prefijado, para el SELECT) y
  `nomcampver` (el título que se ve y el que espera el filtro).

- **Los parámetros a los procedimientos van con nombre**, nunca por posición.
  Agregar un parámetro en el medio corre todos los demás en silencio hasta que
  alguno cae en un tipo distinto.

- **`new Date('AAAA-MM-DD')` se interpreta como UTC**, así que en Paraguay
  devuelve el día anterior. Hay que armar las fechas por partes.

- **Un cartel verde no prueba nada.** Hubo más de un caso de "guardado
  correctamente" sobre una tabla vacía. Lo que prueba un guardado es volver a
  pedir el registro y encontrarlo.

- **Las bajas son lógicas** (`fecha_baja`), no borrados. Lo anulado se tiene
  que poder seguir viendo.
