/* =========================================================================
   FILTROS v2.1 - QUE LA ADVERTENCIA DEJE DE TAPAR EL ERROR DE VERDAD
   -------------------------------------------------------------------------
   Parche corto sobre filtros_v2.sql. Ejecutar entero en SSMS.

   EL SINTOMA
   ----------
   Filtrar una columna numerica por un texto devolvia el mensaje generico
   "No se pudo aplicar el filtro." en vez de explicar que el valor no
   corresponde al tipo de la columna.

   LO QUE PASABA DE VERDAD
   -----------------------
   En el log de Apache el error que llega a PHP es este:

       SQLSTATE[01003] Advertencia: valor NULL eliminado por el agregado
       u otra operacion SET.

   Eso no es un error, es una ADVERTENCIA: la tira SQL Server cada vez que un
   STRING_AGG se encuentra una fila con NULL y la descarta. Estaba pasando en
   todas las llamadas, tambien en las que funcionaban bien.

   El problema es la combinacion de dos cosas:

     1. Desde PHP 8, PDO viene con el modo de errores en excepcion, y trata
        las advertencias del driver igual que los errores.
     2. Cuando la consulta termina bien, PDO no llega a mirar la advertencia y
        no pasa nada. Cuando algo falla, PDO junta los diagnosticos y levanta
        el PRIMERO... que es la advertencia, no el error.

   Resultado: el error de conversion -el que hay que mostrarle al usuario-
   nunca llegaba a PHP. Quedaba tapado atras de una advertencia inofensiva.

   LA SOLUCION
   -----------
   Sacar la advertencia de raiz, que ademas es lo correcto: los STRING_AGG que
   arman la lista de columnas no deberian estar leyendo filas con el nombre en
   NULL. Se descartan en el WHERE.

   Y como red de seguridad, ANSI_WARNINGS apagado solo alrededor de esos
   agregados. Apagado NO cambia el resultado -los agregados ignoran los NULL
   igual, con o sin la opcion-, unicamente calla el aviso. Se vuelve a
   encender enseguida para que los INSERT y UPDATE corran con la opcion en su
   valor normal: apagada, cualquier tabla con indice filtrado o vista indexada
   rechaza las escrituras.
   ========================================================================= */

USE [Veterinaria];
GO


/* =========================================================================
   filtrar_todo1
   ========================================================================= */
ALTER PROCEDURE [dbo].[filtrar_todo1]
(
    @tabla        VARCHAR(200),
    @nombrecampos NVARCHAR(200),
    @filtro       VARCHAR(10),
    @valor        VARCHAR(MAX),
    @valor2       VARCHAR(100),
    @orden        VARCHAR(100),
    @tipo         VARCHAR(100),
    @codusu       INT = 0,
    @fijado       BIT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @sql    NVARCHAR(MAX);
    DECLARE @campos NVARCHAR(MAX);

    SET ANSI_WARNINGS OFF;
    SET @campos = (SELECT STRING_AGG(dbo.campos.nomcamp1 + ' varchar(max)', ',')
                   FROM   dbo.campos
                   INNER JOIN dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
                   WHERE  dbo.tabla.nomtab = @tabla
                     AND  dbo.campos.estado = 'SI'
                     AND  dbo.campos.nomcamp1 IS NOT NULL);
    SET ANSI_WARNINGS ON;

    IF @campos IS NULL
    BEGIN
        RAISERROR ('La tabla %s no tiene columnas habilitadas en dbo.campos (estado = SI).', 16, 1, @tabla);
        RETURN;
    END

    IF OBJECT_ID('tempdb..##TablaTemporalFiltros2') IS NOT NULL
        DROP TABLE ##TablaTemporalFiltros2;

    SET @sql = N'CREATE TABLE ##TablaTemporalFiltros2(' + @campos + N')';
    EXEC sp_executesql @sql;

    INSERT INTO ##TablaTemporalFiltros2
    EXEC filtrar_todo @tabla, @nombrecampos, @filtro, @valor, @valor2, @orden, @tipo, @codusu, @fijado;
END
GO


/* =========================================================================
   filtrar_todo
   ========================================================================= */
ALTER PROCEDURE [dbo].[filtrar_todo]
(
    @tabla        VARCHAR(200),
    @nombrecampos NVARCHAR(200),
    @filtro       VARCHAR(10),
    @valor        VARCHAR(MAX),
    @valor2       VARCHAR(100),
    @orden        VARCHAR(100),
    @tipo         VARCHAR(100),
    @codusu       INT = 0,
    @fijado       BIT = 0
)
AS
BEGIN
    DECLARE @consulta    NVARCHAR(MAX);
    DECLARE @tablas      NVARCHAR(MAX);
    DECLARE @codigotabla INT;
    DECLARE @val         NVARCHAR(MAX);
    DECLARE @ordenar     NVARCHAR(MAX);
    DECLARE @campos      NVARCHAR(MAX);
    DECLARE @columna     NVARCHAR(MAX);

    SET @codigotabla = (SELECT codtab FROM tabla WHERE nomtab = @tabla);

    SET @columna = (SELECT dbo.campos.nomcamp
                    FROM   dbo.tabla
                    INNER JOIN dbo.campos ON dbo.tabla.codtab = dbo.campos.codtab
                    WHERE  dbo.campos.nomcampver = @nombrecampos
                      AND  dbo.tabla.nomtab      = @tabla
                      AND  dbo.campos.estado     = 'SI');

    IF @columna IS NULL
    BEGIN
        RAISERROR ('La columna "%s" no existe o no esta habilitada en la pantalla %s.', 16, 1, @nombrecampos, @tabla);
        RETURN;
    END

    SET @tablas = @tabla;

    IF @filtro NOT IN ('=', '<>', '>', '<', '>=', '<=', 'like', 'in')
        SET @filtro = '=';

    IF UPPER(LTRIM(RTRIM(ISNULL(@orden, '')))) NOT IN ('ASC', 'DESC')
        SET @orden = 'asc';

    /* Las escrituras van con ANSI_WARNINGS en su valor normal. */
    UPDATE dbo.TablaTemporalFiltros
    SET    filtro = @filtro, valor = @valor, valor2 = @valor2,
           orden  = @orden,  tipo  = @tipo,  fijado = @fijado
    WHERE  codusu = @codusu AND codigotabla = @codigotabla AND nombretabla = @columna;

    IF @@ROWCOUNT = 0
        INSERT INTO dbo.TablaTemporalFiltros
               (codusu, codigotabla, nombretabla, filtro, valor, valor2, orden, tipo, fijado)
        VALUES (@codusu, @codigotabla, @columna, @filtro, @valor, @valor2, @orden, @tipo, @fijado);

    BEGIN TRY

        /* Solo los agregados quedan sin la advertencia. */
        SET ANSI_WARNINGS OFF;

        ;WITH cond AS (
            SELECT condicion =
                CASE
                    WHEN f.filtro = 'in'
                        THEN f.nombretabla + ' IN (' + ISNULL(lista.txt, 'NULL') + ')'
                    WHEN f.tipo = 'CONTIENE'
                        THEN f.nombretabla + ' LIKE ' + ' ''' + '%' + REPLACE(ISNULL(f.valor, ''), '''', '''''') + '%' + ''''
                    WHEN f.tipo = 'ENTRE'
                        THEN '((' + f.nombretabla + '>' + '''' + REPLACE(ISNULL(f.valor,  ''), '''', '''''') + '''' + ')'
                           + ' and ' +
                             '(' + f.nombretabla + '<' + '''' + REPLACE(ISNULL(f.valor2, ''), '''', '''''') + '''' + '))'
                    ELSE
                        f.nombretabla
                      + CASE WHEN f.filtro IN ('=', '<>', '>', '<', '>=', '<=') THEN f.filtro ELSE '=' END
                      + '''' + REPLACE(ISNULL(f.valor, ''), '''', '''''') + ''''
                END
            FROM dbo.TablaTemporalFiltros f
            OUTER APPLY (
                SELECT txt = STRING_AGG('''' + REPLACE(LTRIM(RTRIM(s.value)), '''', '''''') + '''', ',')
                FROM   STRING_SPLIT(REPLACE(ISNULL(f.valor, ''), CHAR(13), ''), CHAR(10)) s
                WHERE  LTRIM(RTRIM(s.value)) <> ''
            ) lista
            WHERE f.codusu      = @codusu
              AND f.codigotabla = @codigotabla
        )
        SELECT @val = STRING_AGG(condicion, ' and ')
        FROM   cond
        WHERE  condicion IS NOT NULL;

        SET @campos = (SELECT STRING_AGG(dbo.campos.nomcamp, ', ')
                       FROM   dbo.campos
                       INNER JOIN dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
                       WHERE  dbo.tabla.nomtab = @tabla
                         AND  dbo.campos.estado = 'SI'
                         AND  dbo.campos.nomcamp IS NOT NULL);

        SET ANSI_WARNINGS ON;

        SET @ordenar = (SELECT orden FROM dbo.TablaTemporalFiltros
                        WHERE codusu = @codusu AND codigotabla = @codigotabla AND nombretabla = @columna);

        IF UPPER(LTRIM(RTRIM(ISNULL(@ordenar, '')))) NOT IN ('ASC', 'DESC')
            SET @ordenar = 'asc';

        IF ((SELECT COUNT(camposjoin) FROM campos WHERE codtab = @codigotabla) > 0)
            SET @tablas = (SELECT camposjoin FROM campos WHERE codtab = @codigotabla AND camposjoin <> 'null');

        SET @consulta = N' select distinct ' + @campos + ' from ' + @tablas
                      + CASE WHEN @val IS NOT NULL AND @val <> '' THEN ' where ' + @val ELSE '' END
                      + CASE WHEN @ordenar IS NOT NULL THEN ' order by ' + @columna + ' ' + @ordenar ELSE '' END;

        UPDATE campos SET filtro = 'SI' WHERE codtab = @codigotabla AND nomcamp = @columna;

        EXEC sp_executesql @consulta;

    END TRY
    BEGIN CATCH
        SET ANSI_WARNINGS ON;   -- por si se salio por el medio del bloque
        THROW;
    END CATCH;
END
GO


/* =========================================================================
   borrar_todo1
   ========================================================================= */
ALTER PROCEDURE [dbo].[borrar_todo1]
(
    @tabla        VARCHAR(200),
    @nombrecampos NVARCHAR(200),
    @codusu       INT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @sql    NVARCHAR(MAX);
    DECLARE @campos NVARCHAR(MAX);

    SET ANSI_WARNINGS OFF;
    SET @campos = (SELECT STRING_AGG(dbo.campos.nomcamp1 + ' varchar(max)', ',')
                   FROM   dbo.campos
                   INNER JOIN dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
                   WHERE  dbo.tabla.nomtab = @tabla
                     AND  dbo.campos.estado = 'SI'
                     AND  dbo.campos.nomcamp1 IS NOT NULL);
    SET ANSI_WARNINGS ON;

    IF @campos IS NULL
    BEGIN
        RAISERROR ('La tabla %s no tiene columnas habilitadas en dbo.campos (estado = SI).', 16, 1, @tabla);
        RETURN;
    END

    IF OBJECT_ID('tempdb..##TablaTemporalFiltros2') IS NOT NULL
        DROP TABLE ##TablaTemporalFiltros2;

    SET @sql = N'CREATE TABLE ##TablaTemporalFiltros2(' + @campos + N')';
    EXEC sp_executesql @sql;

    INSERT INTO ##TablaTemporalFiltros2
    EXEC borrar_filtro @tabla, @nombrecampos, @codusu;
END
GO


/* =========================================================================
   borrar_filtro
   ========================================================================= */
ALTER PROCEDURE [dbo].[borrar_filtro]
(
    @tabla        VARCHAR(200),
    @nombrecampos NVARCHAR(200),
    @codusu       INT = 0
)
AS
BEGIN
    DECLARE @consulta    NVARCHAR(MAX);
    DECLARE @codigotabla INT;
    DECLARE @val         NVARCHAR(MAX);
    DECLARE @campos      NVARCHAR(MAX);
    DECLARE @columna     NVARCHAR(MAX);
    DECLARE @tablas      NVARCHAR(MAX);

    SET @codigotabla = (SELECT codtab FROM tabla WHERE nomtab = @tabla);
    SET @tablas = @tabla;

    SET @columna = (SELECT dbo.campos.nomcamp
                    FROM   dbo.tabla
                    INNER JOIN dbo.campos ON dbo.tabla.codtab = dbo.campos.codtab
                    WHERE  dbo.campos.nomcampver = @nombrecampos
                      AND  dbo.tabla.nomtab      = @tabla
                      AND  dbo.campos.estado     = 'SI');

    DELETE FROM dbo.TablaTemporalFiltros
    WHERE codusu      = @codusu
      AND codigotabla = @codigotabla
      AND nombretabla = @columna
      AND fijado      = 0;

    BEGIN TRY

        SET ANSI_WARNINGS OFF;

        ;WITH cond AS (
            SELECT condicion =
                CASE
                    WHEN f.filtro = 'in'
                        THEN f.nombretabla + ' IN (' + ISNULL(lista.txt, 'NULL') + ')'
                    WHEN f.tipo = 'CONTIENE'
                        THEN f.nombretabla + ' LIKE ' + ' ''' + '%' + REPLACE(ISNULL(f.valor, ''), '''', '''''') + '%' + ''''
                    WHEN f.tipo = 'ENTRE'
                        THEN '((' + f.nombretabla + '>' + '''' + REPLACE(ISNULL(f.valor,  ''), '''', '''''') + '''' + ')'
                           + ' and ' +
                             '(' + f.nombretabla + '<' + '''' + REPLACE(ISNULL(f.valor2, ''), '''', '''''') + '''' + '))'
                    ELSE
                        f.nombretabla
                      + CASE WHEN f.filtro IN ('=', '<>', '>', '<', '>=', '<=') THEN f.filtro ELSE '=' END
                      + '''' + REPLACE(ISNULL(f.valor, ''), '''', '''''') + ''''
                END
            FROM dbo.TablaTemporalFiltros f
            OUTER APPLY (
                SELECT txt = STRING_AGG('''' + REPLACE(LTRIM(RTRIM(s.value)), '''', '''''') + '''', ',')
                FROM   STRING_SPLIT(REPLACE(ISNULL(f.valor, ''), CHAR(13), ''), CHAR(10)) s
                WHERE  LTRIM(RTRIM(s.value)) <> ''
            ) lista
            WHERE f.codusu      = @codusu
              AND f.codigotabla = @codigotabla
        )
        SELECT @val = STRING_AGG(condicion, ' and ')
        FROM   cond
        WHERE  condicion IS NOT NULL;

        SET @campos = (SELECT STRING_AGG(dbo.campos.nomcamp, ', ')
                       FROM   dbo.campos
                       INNER JOIN dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
                       WHERE  dbo.tabla.nomtab = @tabla
                         AND  dbo.campos.estado = 'SI'
                         AND  dbo.campos.nomcamp IS NOT NULL);

        SET ANSI_WARNINGS ON;

        IF ((SELECT COUNT(camposjoin) FROM campos WHERE codtab = @codigotabla) > 0)
            SET @tablas = (SELECT camposjoin FROM campos WHERE codtab = @codigotabla AND camposjoin <> 'null');

        SET @consulta = N'select distinct ' + @campos + ' from ' + @tablas
                      + CASE WHEN @val IS NOT NULL AND @val <> '' THEN ' where ' + @val ELSE '' END;

        UPDATE campos SET filtro = 'NO' WHERE codtab = @codigotabla AND nomcamp = @columna;

        EXEC sp_executesql @consulta;

    END TRY
    BEGIN CATCH
        SET ANSI_WARNINGS ON;
        THROW;
    END CATCH;
END
GO


/* =========================================================================
   VERIFICACION

   Que columnas de COMPRAS tienen el nombre en NULL. Si devuelve filas, ahi
   estaba el origen de la advertencia, y conviene completarlas o darlas de
   baja (estado = 'NO') en vez de dejarlas a medio cargar.
   ========================================================================= */
SELECT 'columnas con nombre en NULL' AS control,
       t.nomtab, c.codcamp, c.nomcamp, c.nomcamp1, c.nomcampver, c.estado
FROM   dbo.campos c
INNER JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE  (c.nomcamp IS NULL OR c.nomcamp1 IS NULL)
ORDER  BY t.nomtab;

SELECT 'ANSI_WARNINGS acotado' AS control,
       CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.filtrar_todo')) LIKE '%SET ANSI_WARNINGS OFF%'
             AND OBJECT_DEFINITION(OBJECT_ID('dbo.filtrar_todo')) LIKE '%SET ANSI_WARNINGS ON%'
            THEN 'OK' ELSE 'FALTA' END AS resultado;
