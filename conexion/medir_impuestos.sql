/* ===========================================================================
   TIPOS DE IMPUESTO - QUE HAY Y CUALES SE PUEDEN BORRAR

   NO ESCRIBE NADA. Solo mira.

   La tabla arrastra filas de prueba desde hace tiempo. Son las mismas que
   config_contable.sql decidio esquivar: las correspondencias de IVA se
   mapean POR TASA y no por fila de tipo_impuesto, justamente para no
   depender de este catalogo.

   Borrar a ciegas no se puede. Si una fila esta referenciada por una factura
   o un producto ya cargado, borrarla rompe ese documento; y la basura
   tampoco se distingue por el nombre nomas.

   ---------------------------------------------------------------------------
   COMO ENCUENTRA QUIEN LA USA

   NO con una lista de tablas escrita a mano. Pregunta a sys.foreign_keys
   quien apunta a tipo_impuesto y cuenta sobre esas tablas, armando la
   consulta en el momento.

   Es a proposito: en este proyecto ya falle cuatro veces suponiendo nombres
   de columna -Ejercicios.fecha_baja, Detalles_Recepcion.cantidad_recibida,
   campos.tabla, productos.nivel- y el PARSEONLY no lo detecta. Preguntandole
   al catalogo del motor no hay nada que suponer.

   Va con GO entre lotes: sin GO todo es un solo lote y un nombre inexistente
   impide que corra hasta lo que estaba bien.
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO


/* ---------------------------------------------------------------- 1
   Como se llaman de verdad las columnas, y cual es la clave. */
SELECT
    '1 COLUMNAS DE tipo_impuesto' AS grilla,
    c.column_id                   AS orden,
    c.name                        AS columna,
    ty.name                       AS tipo,
    CASE WHEN c.is_identity = 1 THEN 'IDENTITY' ELSE '' END AS identidad,
    CASE WHEN c.is_nullable = 1 THEN 'NULL' ELSE 'NOT NULL' END AS acepta_null
FROM sys.columns c
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID('dbo.tipo_impuesto')
ORDER BY c.column_id;
GO


/* ---------------------------------------------------------------- 2
   Todas las filas, como estan.

   SELECT * a proposito: todavia no se cuantas columnas tiene ni como se
   llaman, y lo que busco -cual parece de prueba- esta justamente en las
   columnas que no conozco. */
SELECT TOP 200 '2 LAS FILAS' AS grilla, *
FROM dbo.tipo_impuesto;
GO


/* ---------------------------------------------------------------- 3
   Quien apunta a tipo_impuesto. Son las tablas que hay que mirar antes de
   borrar: si una fila esta referenciada, el DELETE lo rechaza el motor
   -y si no hubiera FK, lo que queda es peor: el documento apunta a un
   codigo que ya no existe y nadie se entera-. */
SELECT
    '3 QUIEN LA REFERENCIA'                 AS grilla,
    OBJECT_NAME(fk.parent_object_id)        AS tabla_que_apunta,
    cp.name                                 AS columna,
    fk.name                                 AS nombre_fk,
    fk.delete_referential_action_desc       AS que_pasa_al_borrar
FROM sys.foreign_keys fk
JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
JOIN sys.columns cp ON cp.object_id = fk.parent_object_id AND cp.column_id = fkc.parent_column_id
WHERE fk.referenced_object_id = OBJECT_ID('dbo.tipo_impuesto')
ORDER BY tabla_que_apunta;
GO


/* ---------------------------------------------------------------- 4
   CUANTAS VECES SE USA CADA UNA.

   Recorre las tablas del punto 3 y cuenta. Ademas suma a mano las columnas
   que se LLAMAN como la clave aunque no tengan clave foranea declarada:
   productos.codigo_impuesto es el caso tipico, y es el que mas importa.
   =========================================================================== */

IF OBJECT_ID('tempdb..#uso') IS NOT NULL DROP TABLE #uso;
CREATE TABLE #uso (tabla SYSNAME, columna SYSNAME, codigo INT, cuantos INT);
GO

DECLARE @clave SYSNAME;

/* La clave: primero la primaria, y si no hubiera, la columna IDENTITY. */
SELECT TOP 1 @clave = c.name
FROM sys.indexes i
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns c        ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID('dbo.tipo_impuesto') AND i.is_primary_key = 1;

IF @clave IS NULL
    SELECT TOP 1 @clave = name FROM sys.columns
    WHERE object_id = OBJECT_ID('dbo.tipo_impuesto') AND is_identity = 1;

IF @clave IS NULL
BEGIN
    PRINT 'No se pudo determinar la clave de tipo_impuesto. Mira la grilla 1.';
END
ELSE
BEGIN
    PRINT 'La clave de tipo_impuesto es: ' + @clave;

    DECLARE @tabla SYSNAME, @col SYSNAME, @sql NVARCHAR(MAX);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        /* Las que tienen clave foranea declarada */
        SELECT DISTINCT OBJECT_NAME(fk.parent_object_id), cp.name
        FROM sys.foreign_keys fk
        JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
        JOIN sys.columns cp ON cp.object_id = fk.parent_object_id AND cp.column_id = fkc.parent_column_id
        WHERE fk.referenced_object_id = OBJECT_ID('dbo.tipo_impuesto')
        UNION
        /* Y las que simplemente tienen una columna con ese nombre, sin FK */
        SELECT DISTINCT OBJECT_NAME(c.object_id), c.name
        FROM sys.columns c
        JOIN sys.tables t ON t.object_id = c.object_id
        WHERE c.name = @clave
          AND c.object_id <> OBJECT_ID('dbo.tipo_impuesto');

    OPEN cur; FETCH NEXT FROM cur INTO @tabla, @col;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @sql = N'INSERT INTO #uso (tabla, columna, codigo, cuantos) '
                 + N'SELECT ''' + REPLACE(@tabla,'''','''''') + ''', '''
                 + REPLACE(@col,'''','''''') + ''', '
                 + QUOTENAME(@col) + N', COUNT(*) FROM dbo.' + QUOTENAME(@tabla)
                 + N' WHERE ' + QUOTENAME(@col) + N' IS NOT NULL GROUP BY '
                 + QUOTENAME(@col) + N';';

        /* Cada tabla por su cuenta: si una falla -una vista, un tipo raro-
           se anota y se sigue, en vez de perder todo el informe. */
        BEGIN TRY
            EXEC sp_executesql @sql;
        END TRY
        BEGIN CATCH
            PRINT '  no se pudo contar ' + @tabla + '.' + @col + ': ' + ERROR_MESSAGE();
        END CATCH

        FETCH NEXT FROM cur INTO @tabla, @col;
    END
    CLOSE cur; DEALLOCATE cur;
END
GO

SELECT '4 DONDE SE USA CADA CODIGO' AS grilla, tabla, columna, codigo, cuantos
FROM #uso
ORDER BY codigo, tabla;
GO


/* ---------------------------------------------------------------- 5
   EL VEREDICTO: una fila por tipo de impuesto, con su uso total y si se
   puede borrar.

   Esta es la grilla que hay que mirar. Las que digan SE PUEDE BORRAR no
   estan referenciadas por nada.
   =========================================================================== */

DECLARE @clave2 SYSNAME, @texto SYSNAME, @q NVARCHAR(MAX);

SELECT TOP 1 @clave2 = c.name
FROM sys.indexes i
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns c        ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID('dbo.tipo_impuesto') AND i.is_primary_key = 1;

IF @clave2 IS NULL
    SELECT TOP 1 @clave2 = name FROM sys.columns
    WHERE object_id = OBJECT_ID('dbo.tipo_impuesto') AND is_identity = 1;

/* La columna del nombre: la primera de texto que no sea la clave. */
SELECT TOP 1 @texto = c.name
FROM sys.columns c
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID('dbo.tipo_impuesto')
  AND ty.name IN ('varchar','nvarchar','char','nchar')
  AND c.name <> ISNULL(@clave2, '')
ORDER BY c.column_id;

IF @clave2 IS NOT NULL
BEGIN
    SET @q = N'
    SELECT ''5 VEREDICTO'' AS grilla,
           t.' + QUOTENAME(@clave2) + N' AS codigo,
           ' + CASE WHEN @texto IS NULL THEN N'''(sin nombre)''' ELSE N't.' + QUOTENAME(@texto) END + N' AS nombre,
           ISNULL(u.total, 0) AS veces_usado,
           CASE WHEN ISNULL(u.total, 0) = 0 THEN ''SE PUEDE BORRAR''
                ELSE ''EN USO - no tocar'' END AS veredicto,
           ISNULL(u.donde, '''') AS donde_se_usa
    FROM dbo.tipo_impuesto t
    LEFT JOIN (
        SELECT codigo, SUM(cuantos) AS total,
               STUFF((SELECT '', '' + x.tabla + '' ('' + CAST(x.cuantos AS VARCHAR(10)) + '')''
                      FROM #uso x WHERE x.codigo = u2.codigo
                      FOR XML PATH('''')), 1, 2, '''') AS donde
        FROM #uso u2 GROUP BY codigo
    ) u ON u.codigo = t.' + QUOTENAME(@clave2) + N'
    ORDER BY veces_usado DESC, t.' + QUOTENAME(@clave2) + N';';

    EXEC sp_executesql @q;
END
GO

IF OBJECT_ID('tempdb..#uso') IS NOT NULL DROP TABLE #uso;
GO

PRINT '';
PRINT 'Listo. No se escribio nada. Mandame la grilla 5 (VEREDICTO) y armo el borrado.';
GO
