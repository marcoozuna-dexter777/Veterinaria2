/* =========================================================================
   MEDIR LAS CINCO TABLAS DE NIVELES MERCADOLOGICOS

   familia -> categoria -> conjunto -> grupo -> sub

   ESTE SCRIPT NO ESCRIBE NADA. Son seis SELECT. Se puede correr las veces
   que haga falta y en cualquier momento.

   Para que sirve: el modulo nuevo necesita saber como se llaman de verdad
   las columnas, cual es la clave, si son IDENTITY, si tienen codesta y si
   tienen los sellos de auditoria. Adivinar eso ya fallo tres veces en este
   proyecto -Ejercicios.fecha_baja, Detalles_Recepcion.cantidad_recibida- y
   el PARSEONLY no lo detecta: la sintaxis es valida aunque la columna no
   exista.

   COMO CORRERLO: abrilo en SSMS sobre la base de la veterinaria y dale
   Ejecutar. Van a salir diez grillas. Mandame las diez.

   Lleva GO entre cada consulta A PROPOSITO. Sin GO es un solo lote, y un
   nombre de objeto que no existe lo rechaza entero al compilar: no corre ni
   una linea, ni siquiera las consultas buenas de antes del error. Asi fue
   como las dos primeras versiones de este archivo no devolvieron nada.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------- 1
   Las columnas de las cinco tablas, en orden.

   Lo que estoy buscando: el nombre exacto de la clave y del nombre
   (codfam/nomfam y sus hermanas), si la clave es IDENTITY -eso decide si el
   alta manda el codigo o lo pone la base-, si hay una columna de estado, y
   si estan fecha_alta / creado_por / fecha_modificacion / modificado_por /
   fecha_baja, que son las que llenan la pestana de Auditoria. */
SELECT
    'COLUMNAS'                         AS grilla,
    t.name                             AS tabla,
    c.column_id                        AS orden,
    c.name                             AS columna,
    ty.name                            AS tipo,
    CASE WHEN ty.name IN ('varchar','char','nvarchar','nchar')
         THEN CASE WHEN c.max_length = -1 THEN 'max'
                   ELSE CAST(c.max_length / CASE WHEN ty.name LIKE 'n%' THEN 2 ELSE 1 END AS varchar(10))
              END
         WHEN ty.name IN ('decimal','numeric')
         THEN CAST(c.precision AS varchar(10)) + ',' + CAST(c.scale AS varchar(10))
         ELSE '' END                   AS largo,
    CASE WHEN c.is_nullable = 1 THEN 'NULL' ELSE 'NOT NULL' END AS acepta_null,
    CASE WHEN c.is_identity = 1 THEN 'IDENTITY' ELSE '' END     AS identidad,
    ISNULL(dc.definition, '')          AS valor_por_defecto
FROM sys.tables t
JOIN sys.columns c          ON c.object_id = t.object_id
JOIN sys.types ty           ON ty.user_type_id = c.user_type_id
LEFT JOIN sys.default_constraints dc ON dc.object_id = c.default_object_id
WHERE t.name IN ('familia','categoria','conjunto','grupo','sub')
ORDER BY CASE t.name WHEN 'familia' THEN 1 WHEN 'categoria' THEN 2
                     WHEN 'conjunto' THEN 3 WHEN 'grupo' THEN 4 ELSE 5 END,
         c.column_id;
GO

/* ---------------------------------------------------------------- 2
   Las claves primarias.

   Necesito saber cual es la columna clave de cada tabla para el WHERE del
   editar y del dar de baja. Si alguna tabla NO tiene clave primaria, eso
   tambien es informacion: habria que agregarsela antes de colgarle una
   pantalla. */
SELECT
    'CLAVES PRIMARIAS'  AS grilla,
    t.name              AS tabla,
    i.name              AS indice,
    ic.key_ordinal      AS posicion,
    c.name              AS columna
FROM sys.tables t
JOIN sys.indexes i        ON i.object_id = t.object_id AND i.is_primary_key = 1
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns c        ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE t.name IN ('familia','categoria','conjunto','grupo','sub')
ORDER BY t.name, ic.key_ordinal;
GO

/* ---------------------------------------------------------------- 3
   Las claves foraneas, en las dos direcciones.

   Hacia adentro: confirma que la jerarquia esta declarada en la base
   -categoria.codfam apunta a familia- y no solo en el codigo que arma el
   arbol.

   Hacia afuera: QUIEN DEPENDE de estas tablas. Es lo que decide si "dar de
   baja" puede ser un DELETE o tiene que ser un cambio de estado: si
   productos apunta a sub, borrar un sub usado deja productos huerfanos. */
SELECT
    'CLAVES FORANEAS'                       AS grilla,
    OBJECT_NAME(fk.parent_object_id)        AS tabla_que_apunta,
    cp.name                                 AS columna,
    OBJECT_NAME(fk.referenced_object_id)    AS tabla_apuntada,
    cr.name                                 AS columna_apuntada,
    fk.name                                 AS nombre_fk
FROM sys.foreign_keys fk
JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
JOIN sys.columns cp ON cp.object_id = fk.parent_object_id     AND cp.column_id = fkc.parent_column_id
JOIN sys.columns cr ON cr.object_id = fk.referenced_object_id AND cr.column_id = fkc.referenced_column_id
WHERE OBJECT_NAME(fk.parent_object_id)     IN ('familia','categoria','conjunto','grupo','sub')
   OR OBJECT_NAME(fk.referenced_object_id) IN ('familia','categoria','conjunto','grupo','sub')
ORDER BY tabla_apuntada, tabla_que_apunta;
GO

/* ---------------------------------------------------------------- 4
   Cuantas filas hay en cada nivel.

   Si estan vacias, el modulo arranca de cero y hay que cargarlas a mano. Si
   tienen datos, hay que respetarlos: son los que ya clasifican productos. */
SELECT 'CUANTAS FILAS' AS grilla, 'familia'   AS tabla, COUNT(*) AS filas FROM dbo.familia
UNION ALL SELECT 'CUANTAS FILAS', 'categoria', COUNT(*) FROM dbo.categoria
UNION ALL SELECT 'CUANTAS FILAS', 'conjunto',  COUNT(*) FROM dbo.conjunto
UNION ALL SELECT 'CUANTAS FILAS', 'grupo',     COUNT(*) FROM dbo.grupo
UNION ALL SELECT 'CUANTAS FILAS', 'sub',       COUNT(*) FROM dbo.sub;
GO

/* ---------------------------------------------------------------- 5
   Donde guarda el producto su clasificacion.

   El formulario manda un par nivel + codigo. Quiero ver como se llaman esas
   columnas en la tabla y de que tipo son, porque el selector nuevo tiene que
   escribir ahi mismo. */
SELECT
    'CLASIFICACION EN PRODUCTOS' AS grilla,
    c.name                       AS columna,
    ty.name                      AS tipo,
    CASE WHEN c.is_nullable = 1 THEN 'NULL' ELSE 'NOT NULL' END AS acepta_null
FROM sys.columns c
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID('dbo.productos')
  AND (c.name IN ('nivel','codigo')
       OR c.name LIKE '%fam%' OR c.name LIKE '%cat%' OR c.name LIKE '%con%'
       OR c.name LIKE '%gru%' OR c.name LIKE '%sub%')
ORDER BY c.column_id;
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
