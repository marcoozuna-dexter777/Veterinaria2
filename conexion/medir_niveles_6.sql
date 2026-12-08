/* =========================================================================
   MEDIR NIVELES - LA PARTE DE CONFIGURACION, CORREGIDA (segunda vuelta)

   DOS ERRORES MIOS, los dos por asumir nombres:

   1) dbo.campos no tiene una columna 'tabla'. El nombre de la grilla vive en
      dbo.tabla.nomtab, y campos llega por codtab.

   2) dbo.menu no existe. El menu son dbo.Modulos (los titulos del acordeon)
      y dbo.Submodulos (las pantallas), y los permisos cuelgan de
      dbo.PermisosRoles por codsubmod.

   Y UN ERROR DE FORMA, que es el que hizo que no vieras nada: el archivo no
   tenia un solo GO. Sin GO es UN SOLO LOTE, y un nombre de objeto
   inexistente lo rechaza entero al compilar, antes de ejecutar una linea.
   Por eso no salieron ni las consultas buenas que estaban antes del error.

   Ahora va un GO despues de cada consulta: si alguna falla, las otras salen
   igual.

   NO ESCRIBE NADA. Son seis SELECT.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------- 6a
   Como se llaman de verdad las columnas de las tablas de configuracion.
   Primero medir, despues consultar: es lo que me faltaba hacer las dos veces
   anteriores. */
SELECT
    '6a COLUMNAS DE CONFIGURACION' AS grilla,
    t.name                         AS tabla,
    c.column_id                    AS orden,
    c.name                         AS columna,
    ty.name                        AS tipo
FROM sys.tables t
JOIN sys.columns c  ON c.object_id = t.object_id
JOIN sys.types ty   ON ty.user_type_id = c.user_type_id
WHERE t.name IN ('campos','tabla','Modulos','Submodulos','PermisosRoles')
ORDER BY t.name, c.column_id;
GO

/* ---------------------------------------------------------------- 6b
   Que grillas estan registradas hoy, y como se escriben -algunas estan en
   mayuscula y otras no-. */
SELECT '6b GRILLAS REGISTRADAS' AS grilla, codtab, nomtab
FROM dbo.tabla
ORDER BY nomtab;
GO

/* ---------------------------------------------------------------- 6c
   Si alguna de las cinco tablas de niveles ya tiene configuracion de grilla.
   Si no sale ninguna fila, hay que crearlas. */
SELECT
    '6c CAMPOS DE LAS TABLAS DE NIVELES'         AS grilla,
    t.nomtab,
    COUNT(*)                                     AS cuantos_campos,
    SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) AS filas_con_orden_1
FROM dbo.campos c
JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab IN ('familia','categoria','conjunto','grupo','sub','NIVELES')
GROUP BY t.nomtab;
GO

/* ---------------------------------------------------------------- 6d
   Los titulos del menu, para saber debajo de cual colgar la pantalla nueva.
   Mi apuesta es Mantenimiento, donde ya estan Unidades, Marcas, Almacenes y
   Tipos de Producto, pero lo decidis vos cuando veas la lista. */
SELECT '6d MODULOS' AS grilla, *
FROM dbo.Modulos;
GO

/* ---------------------------------------------------------------- 6e
   Las pantallas que ya existen, con su carpeta. Necesito ver el formato
   exacto de url_menu -si lleva '../' adelante y '/' al final- porque
   dbo.PuedeEnPantalla identifica la pantalla por ese texto, y una barra de
   mas deja la pantalla sin permisos sin avisar. */
SELECT TOP 200 '6e SUBMODULOS' AS grilla, *
FROM dbo.Submodulos
ORDER BY codmod, codsubmod;
GO

/* ---------------------------------------------------------------- 6f
   Un ejemplo de grilla sana, para copiarle la forma.

   'almacenes' es una de las nueve que el relevamiento marca como sanas: se
   cargo a mano y tiene el orden numerado. Quiero ver como quedan nomcamp,
   nomcamp1, nomcampver y camposjoin en una que funciona, para que las cinco
   nuevas salgan bien de entrada. */
SELECT '6f EJEMPLO SANO (almacenes)' AS grilla, c.*
FROM dbo.campos c
JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'almacenes'
ORDER BY c.orden;
GO

PRINT '';
PRINT 'Listo. No se escribio nada.';
GO
