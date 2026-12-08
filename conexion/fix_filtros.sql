/* =========================================================================
   FILTROS: TABLA PERMANENTE + CIERRE DE LA INYECCION SQL
   -------------------------------------------------------------------------
   Ejecutar entero en SSMS, sobre la base Veterinaria.
   Al final hay un bloque de VERIFICACION y otro de VUELTA ATRAS.

   Toca 4 procedimientos: filtrar_todo1, filtrar_todo, borrar_todo1 y
   borrar_filtro. Los usan LOS 20 MODULOS, no solo Compras.

   =========================================================================
   QUE ARREGLA, POR PARTES
   =========================================================================

   PARTE 1 - La tabla del filtro deja de ser temporal.
   ---------------------------------------------------
   ##TablaTemporalFiltros es donde se guarda el filtro vigente de cada
   columna, y ningun procedimiento la crea: los cuatro dan por sentado que ya
   existe. Una tabla con ## vive en tempdb mientras siga conectada la sesion
   que la creo; cuando esa conexion se cierra, desaparece y el filtro empieza
   a fallar. Que funcionara entre un request y otro era casualidad: el pool
   de ODBC reciclaba la misma conexion fisica.

   Pasa a ser dbo.TablaTemporalFiltros, permanente. Es lo que siempre tendria
   que haber sido: no es informacion pasajera de una consulta, es el estado
   del filtro que el usuario dejo puesto.

   PARTE 2 - ##TablaTemporalFiltros2 se limpia antes de crearse.
   -------------------------------------------------------------
   Esa si es temporal de verdad y esta bien que lo sea: se crea y se lee
   dentro del mismo pedido. Pero se creaba sin comprobar si ya existia. Si la
   conexion se reutiliza -que es justamente lo que hace el pool- el segundo
   filtro moria con "ya existe un objeto con ese nombre". En el PHP habia un
   "drop table" para esto, pero estaba escrito DESPUES de un return: nunca se
   ejecuto ni una vez.

   PARTE 3 - Inyeccion SQL en el valor del filtro.
   ------------------------------------------------
   filtrar_todo arma la consulta concatenando el valor que escribio el
   usuario adentro de comillas simples:

       ... nombretabla + filtro + '''' + valor + ''''

   Una comilla en el valor cierra el literal y lo que sigue se ejecuta como
   SQL. Comprobado en el sistema: filtrando CODIGO COMPRAS por

       20              -> 1 fila     (correcto)
       20' OR '1'='1   -> 16 filas   (todas)

   Y eso es solo la version inofensiva. Con la misma puerta se puede leer o
   modificar cualquier tabla de la base.

   La solucion aca es duplicar las comillas del valor antes de concatenarlo
   (REPLACE(valor, '''', '''''')): asi una comilla queda como dato y no como
   fin del literal. Ademas se limita el operador y el orden a una lista de
   valores permitidos, porque tambien viajan desde el navegador.

   Lo que NO se toca: @campos y @tablas se arman con nombres que salen de las
   tablas de configuracion dbo.campos y dbo.tabla, no de lo que escribe el
   usuario. Quien pueda editar esas tablas ya tiene acceso a la base.

   PARTE 4 - Un INSERT al que le faltaba una columna.
   ---------------------------------------------------
   El INSERT de filtrar_todo no incluia valor2, que es el segundo extremo del
   filtro "ENTRE". Resultado: la primera vez que filtrabas ENTRE en una
   columna, valor2 entraba NULL y el rango salia mal; recien a la segunda,
   cuando el UPDATE si lo escribia, funcionaba.

   =========================================================================
   LO QUE ESTE SCRIPT NO ARREGLA (queda anotado, hablamos despues)
   =========================================================================
   El filtro es COMPARTIDO ENTRE TODOS LOS USUARIOS. La tabla no tiene
   columna de usuario, y filtrar_todo ademas hace
   "update campos set filtro='SI'", que escribe en la configuracion global.
   Si dos personas filtran la misma pantalla al mismo tiempo, se pisan.
   Arreglarlo requiere que el codigo de usuario llegue hasta estos
   procedimientos, o sea tocar tambien Funciones1.php, funciones2.php y
   Filtro.js. No lo meti aca para no mezclar dos cambios grandes.
   ========================================================================= */

USE [Veterinaria];
GO


/* =========================================================================
   PARTE 1 - dbo.TablaTemporalFiltros, permanente
   ========================================================================= */

IF OBJECT_ID('dbo.TablaTemporalFiltros', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.TablaTemporalFiltros (
        codigotabla  INT           NOT NULL,   -- dbo.tabla.codtab
        nombretabla  NVARCHAR(200) NOT NULL,   -- ojo: guarda el NOMBRE DE COLUMNA
        filtro       VARCHAR(10)   NULL,       -- operador: =, <>, like, >, <
        valor        VARCHAR(100)  NULL,
        valor2       VARCHAR(100)  NULL,       -- segundo extremo del "ENTRE"
        orden        VARCHAR(100)  NULL,       -- asc / desc
        tipo         VARCHAR(100)  NULL,       -- texto del operador elegido
        CONSTRAINT PK_TablaTemporalFiltros PRIMARY KEY (codigotabla, nombretabla)
    );

    /* La clave primaria no es decoracion: el UPDATE y el DELETE de los
       procedimientos filtran por (codigotabla, nombretabla). Sin ella nada
       impedia que quedaran dos filas para la misma columna, y entonces el
       WHERE que se arma sale con la condicion repetida. */
END
GO

/* Si la tabla ## todavia existe en esta instancia, se traen sus filas para
   no perder los filtros que haya puestos. Si ya se murio, no pasa nada. */
IF OBJECT_ID('tempdb..##TablaTemporalFiltros') IS NOT NULL
BEGIN
    INSERT INTO dbo.TablaTemporalFiltros (codigotabla, nombretabla, filtro, valor, valor2, orden, tipo)
    SELECT t.codigotabla, t.nombretabla, t.filtro, t.valor, t.valor2, t.orden, t.tipo
    FROM   ##TablaTemporalFiltros t
    WHERE  NOT EXISTS (SELECT 1 FROM dbo.TablaTemporalFiltros d
                       WHERE d.codigotabla = t.codigotabla
                         AND d.nombretabla = t.nombretabla);

    PRINT 'Filas migradas desde ##TablaTemporalFiltros.';
END
GO


/* =========================================================================
   PARTE 2 - filtrar_todo1
   ========================================================================= */
ALTER PROCEDURE [dbo].[filtrar_todo1]
(
    @tabla        VARCHAR(200),
    @nombrecampos NVARCHAR(200),
    @filtro       VARCHAR(10),
    @valor        VARCHAR(100),
    @valor2       VARCHAR(100),
    @orden        VARCHAR(100),
    @tipo         VARCHAR(100)
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @sql    NVARCHAR(MAX);
    DECLARE @campos NVARCHAR(MAX);

    SET @campos = (SELECT STRING_AGG(dbo.campos.nomcamp1 + ' varchar(max)', ',')
                   FROM   dbo.campos
                   INNER JOIN dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
                   WHERE  dbo.tabla.nomtab = @tabla AND dbo.campos.estado = 'SI');

    /* Antes, si la tabla no tenia columnas configuradas en dbo.campos,
       @campos quedaba NULL, el CREATE TABLE no se ejecutaba y el error que
       veia el usuario era "El nombre de objeto '##TablaTemporalFiltros2' no
       es valido": un mensaje que manda a buscar el problema al lugar
       equivocado. Ahora se dice lo que realmente pasa. */
    IF @campos IS NULL
    BEGIN
        RAISERROR ('La tabla %s no tiene columnas habilitadas en dbo.campos (estado = SI).', 16, 1, @tabla);
        RETURN;
    END

    /* La tabla de resultados es de un solo uso, pero si la conexion se
       reutiliza -el pool de ODBC lo hace- todavia esta la de la vuelta
       anterior y el CREATE fallaba con "ya existe un objeto con ese nombre". */
    IF OBJECT_ID('tempdb..##TablaTemporalFiltros2') IS NOT NULL
        DROP TABLE ##TablaTemporalFiltros2;

    SET @sql = N'CREATE TABLE ##TablaTemporalFiltros2(' + @campos + N')';
    EXEC sp_executesql @sql;

    INSERT INTO ##TablaTemporalFiltros2
    EXEC filtrar_todo @tabla, @nombrecampos, @filtro, @valor, @valor2, @orden, @tipo;
END
GO


/* =========================================================================
   PARTE 3 - filtrar_todo
   ========================================================================= */
ALTER PROCEDURE [dbo].[filtrar_todo]
(
    @tabla        VARCHAR(200),
    @nombrecampos NVARCHAR(200),
    @filtro       VARCHAR(10),
    @valor        VARCHAR(100),
    @valor2       VARCHAR(100),
    @orden        VARCHAR(100),
    @tipo         VARCHAR(100)
)
AS
BEGIN
    DECLARE @consulta    NVARCHAR(MAX);
    DECLARE @tablas      NVARCHAR(MAX);
    DECLARE @codigotabla INT;
    DECLARE @val         NVARCHAR(MAX);
    DECLARE @ordenar     NVARCHAR(MAX);
    DECLARE @opcion      NVARCHAR(MAX);
    DECLARE @campos      NVARCHAR(MAX);
    DECLARE @columna     NVARCHAR(MAX);

    SET @codigotabla = (SELECT codtab FROM tabla WHERE nomtab = @tabla);

    SET @columna = (SELECT dbo.campos.nomcamp
                    FROM   dbo.tabla
                    INNER JOIN dbo.campos ON dbo.tabla.codtab = dbo.campos.codtab
                    WHERE  dbo.campos.nomcampver = @nombrecampos
                      AND  dbo.tabla.nomtab      = @tabla
                      AND  dbo.campos.estado     = 'SI');

    SET @tablas = @tabla;

    /* ---------------------------------------------------------------------
       El operador y el orden tambien vienen del navegador, asi que tampoco
       pueden entrar crudos a la consulta. Se limitan a una lista cerrada: lo
       que no este en la lista se trata como el valor por defecto en vez de
       pasar tal cual.
       --------------------------------------------------------------------- */
    IF @filtro NOT IN ('=', '<>', '>', '<', '>=', '<=', 'like')
        SET @filtro = '=';

    IF UPPER(LTRIM(RTRIM(ISNULL(@orden, '')))) NOT IN ('ASC', 'DESC')
        SET @orden = 'asc';

    UPDATE dbo.TablaTemporalFiltros
    SET    filtro = @filtro, valor = @valor, valor2 = @valor2, orden = @orden, tipo = @tipo
    WHERE  codigotabla = @codigotabla AND nombretabla = @columna;

    /* valor2 faltaba en esta lista: la primera vez que se filtraba por
       "ENTRE" en una columna, el segundo extremo entraba NULL. */
    IF @@ROWCOUNT = 0
        INSERT INTO dbo.TablaTemporalFiltros (codigotabla, nombretabla, filtro, valor, valor2, orden, tipo)
        VALUES (@codigotabla, @columna, @filtro, @valor, @valor2, @orden, @tipo);

    BEGIN TRY

        /* -----------------------------------------------------------------
           ACA ESTABA LA INYECCION.

           El valor se mete adentro de comillas simples, asi que una comilla
           escrita por el usuario cerraba el literal y todo lo que seguia se
           ejecutaba como SQL. REPLACE(valor, '''', '''''') duplica cada
           comilla: asi queda como un caracter mas del dato y no como el
           final del texto. Es la forma correcta de escapar un literal en
           T-SQL, y hay que hacerlo en los tres casos y en los dos valores.
           ----------------------------------------------------------------- */
        SET @val = (SELECT STRING_AGG(
                        CASE
                            WHEN tipo = 'CONTIENE'
                                THEN nombretabla + ' LIKE ' + ' ''' + '%' + REPLACE(valor, '''', '''''') + '%' + ''''
                            WHEN tipo = 'ENTRE'
                                THEN '((' + nombretabla + '>' + '''' + REPLACE(valor,  '''', '''''') + '''' + ')'
                                   + ' and ' +
                                     '(' + nombretabla + '<' + '''' + REPLACE(valor2, '''', '''''') + '''' + '))'
                            ELSE
                                nombretabla
                              + CASE WHEN filtro IN ('=', '<>', '>', '<', '>=', '<=') THEN filtro ELSE '=' END
                              + '''' + REPLACE(valor, '''', '''''') + ''''
                        END, ' and ')
                    FROM dbo.TablaTemporalFiltros
                    WHERE codigotabla = @codigotabla);

        SET @ordenar = (SELECT orden FROM dbo.TablaTemporalFiltros
                        WHERE codigotabla = @codigotabla AND nombretabla = @columna);

        IF UPPER(LTRIM(RTRIM(ISNULL(@ordenar, '')))) NOT IN ('ASC', 'DESC')
            SET @ordenar = 'asc';

        SET @campos = (SELECT STRING_AGG(dbo.campos.nomcamp, ', ')
                       FROM   dbo.campos
                       INNER JOIN dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
                       WHERE  dbo.tabla.nomtab = @tabla AND dbo.campos.estado = 'SI');

        IF ((SELECT COUNT(camposjoin) FROM campos WHERE codtab = @codigotabla) > 0)
            SET @tablas = (SELECT camposjoin FROM campos WHERE codtab = @codigotabla AND camposjoin <> 'null');

        IF (((SELECT COUNT(valor) FROM dbo.TablaTemporalFiltros WHERE codigotabla = @codigotabla AND valor <> 'null') > 0)
        AND ((SELECT COUNT(orden) FROM dbo.TablaTemporalFiltros WHERE codigotabla = @codigotabla AND nombretabla = @columna AND orden <> 'null') > 0))
        BEGIN
            SET @consulta = (N' select distinct ' + @campos + ' from ' + @tablas + ' where ' + @val + ' order by ' + @columna + ' ' + @ordenar);
            SET @opcion = '1.1';
        END

        IF (((SELECT COUNT(valor) FROM dbo.TablaTemporalFiltros WHERE codigotabla = @codigotabla AND valor <> 'null') = 0)
        AND ((SELECT COUNT(orden) FROM dbo.TablaTemporalFiltros WHERE codigotabla = @codigotabla AND nombretabla = @columna AND orden <> 'null') > 0))
        BEGIN
            SET @consulta = (N' select distinct ' + @campos + ' from ' + @tablas + ' order by ' + @columna + ' ' + @ordenar);
            SET @opcion = '1.2';
        END

        IF (((SELECT COUNT(valor) FROM dbo.TablaTemporalFiltros WHERE codigotabla = @codigotabla AND valor <> 'null') > 0)
        AND ((SELECT COUNT(orden) FROM dbo.TablaTemporalFiltros WHERE codigotabla = @codigotabla AND nombretabla = @columna AND orden <> 'null') = 0))
        BEGIN
            SET @consulta = (N' select distinct ' + @campos + ' from ' + @tablas + ' where ' + @val);
            SET @opcion = '1.3';
        END

        UPDATE campos SET filtro = 'SI' WHERE codtab = @codigotabla AND nomcamp = @columna;

        EXEC sp_executesql @consulta;

    END TRY
    BEGIN CATCH
        SELECT
            ERROR_NUMBER()    AS ErrorNumber,
            ERROR_SEVERITY()  AS ErrorSeverity,
            ERROR_STATE()     AS ErrorState,
            ERROR_PROCEDURE() AS ErrorProcedure,
            ERROR_LINE()      AS ErrorLine,
            ERROR_MESSAGE()   AS ErrorMessage;
    END CATCH;
END
GO


/* =========================================================================
   PARTE 4 - borrar_todo1
   ========================================================================= */
ALTER PROCEDURE [dbo].[borrar_todo1]
(
    @tabla        VARCHAR(200),
    @nombrecampos NVARCHAR(200)
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @sql    NVARCHAR(MAX);
    DECLARE @campos NVARCHAR(MAX);

    SET @campos = (SELECT STRING_AGG(dbo.campos.nomcamp1 + ' varchar(max)', ',')
                   FROM   dbo.campos
                   INNER JOIN dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
                   WHERE  dbo.tabla.nomtab = @tabla AND dbo.campos.estado = 'SI');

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
    EXEC borrar_filtro @tabla, @nombrecampos;
END
GO


/* =========================================================================
   PARTE 5 - borrar_filtro
   ========================================================================= */
ALTER PROCEDURE [dbo].[borrar_filtro]
(
    @tabla        VARCHAR(200),
    @nombrecampos NVARCHAR(200)
)
AS
BEGIN
    DECLARE @consulta    NVARCHAR(MAX);
    DECLARE @codigotabla INT;
    DECLARE @val         NVARCHAR(MAX);
    DECLARE @opcion      NVARCHAR(100);
    DECLARE @campos      NVARCHAR(MAX);
    DECLARE @columna     NVARCHAR(MAX);
    DECLARE @tablas      NVARCHAR(MAX);

    SET @codigotabla = (SELECT codtab FROM tabla WHERE nomtab = @tabla);
    SET @tablas = @tabla;

    /* Se agrego estado = 'SI', que aca faltaba y en filtrar_todo si estaba.
       Sin eso, una columna deshabilitada con el mismo nombre visible hacia
       que la subconsulta devolviera mas de una fila y reventara. */
    SET @columna = (SELECT dbo.campos.nomcamp
                    FROM   dbo.tabla
                    INNER JOIN dbo.campos ON dbo.tabla.codtab = dbo.campos.codtab
                    WHERE  dbo.campos.nomcampver = @nombrecampos
                      AND  dbo.tabla.nomtab      = @tabla
                      AND  dbo.campos.estado     = 'SI');

    DELETE FROM dbo.TablaTemporalFiltros
    WHERE codigotabla = @codigotabla AND nombretabla = @columna;

    BEGIN TRY

        /* Mismo escapado que en filtrar_todo: aca se rearma el WHERE con los
           filtros que QUEDAN puestos en las otras columnas, y esos valores
           tambien los escribio un usuario. */
        SET @val = (SELECT STRING_AGG(
                        CASE
                            WHEN tipo = 'CONTIENE'
                                THEN nombretabla + ' LIKE ' + ' ''' + '%' + REPLACE(valor, '''', '''''') + '%' + ''''
                            WHEN tipo = 'ENTRE'
                                THEN '((' + nombretabla + '>' + '''' + REPLACE(valor,  '''', '''''') + '''' + ')'
                                   + ' and ' +
                                     '(' + nombretabla + '<' + '''' + REPLACE(valor2, '''', '''''') + '''' + '))'
                            ELSE
                                nombretabla
                              + CASE WHEN filtro IN ('=', '<>', '>', '<', '>=', '<=') THEN filtro ELSE '=' END
                              + '''' + REPLACE(valor, '''', '''''') + ''''
                        END, ' and ')
                    FROM dbo.TablaTemporalFiltros
                    WHERE codigotabla = @codigotabla);

        SET @campos = (SELECT STRING_AGG(dbo.campos.nomcamp, ', ')
                       FROM   dbo.campos
                       INNER JOIN dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
                       WHERE  dbo.tabla.nomtab = @tabla AND dbo.campos.estado = 'SI');

        IF ((SELECT COUNT(camposjoin) FROM campos WHERE codtab = @codigotabla) > 0)
            SET @tablas = (SELECT camposjoin FROM campos WHERE codtab = @codigotabla AND camposjoin <> 'null');

        IF (((SELECT COUNT(valor) FROM dbo.TablaTemporalFiltros WHERE codigotabla = @codigotabla AND valor <> 'null') > 0))
        BEGIN
            SET @consulta = (N'select distinct ' + @campos + ' from ' + @tablas + ' where ' + @val);
            SET @opcion = '1.1';
        END

        IF (((SELECT COUNT(valor) FROM dbo.TablaTemporalFiltros WHERE codigotabla = @codigotabla AND valor <> 'null') = 0))
        BEGIN
            SET @consulta = (N'select distinct ' + @campos + ' from ' + @tablas);
            SET @opcion = '1.2';
        END

        UPDATE campos SET filtro = 'NO' WHERE codtab = @codigotabla AND nomcamp = @columna;

        EXEC sp_executesql @consulta;

    END TRY
    BEGIN CATCH
        SELECT
            ERROR_NUMBER()    AS ErrorNumber,
            ERROR_SEVERITY()  AS ErrorSeverity,
            ERROR_STATE()     AS ErrorState,
            ERROR_PROCEDURE() AS ErrorProcedure,
            ERROR_LINE()      AS ErrorLine,
            ERROR_MESSAGE()   AS ErrorMessage;
    END CATCH;
END
GO


/* =========================================================================
   VERIFICACION
   ========================================================================= */

SELECT 'tabla permanente creada' AS control,
       COUNT(*) AS existe
FROM   sys.tables WHERE name = 'TablaTemporalFiltros';

SELECT 'filas de filtro guardadas' AS control, COUNT(*) AS filas
FROM   dbo.TablaTemporalFiltros;

SELECT 'ya no se usa la version ##' AS control,
       CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.filtrar_todo')) LIKE '%##TablaTemporalFiltros %'
              OR OBJECT_DEFINITION(OBJECT_ID('dbo.filtrar_todo')) LIKE '%##TablaTemporalFiltros,%'
            THEN 'QUEDAN REFERENCIAS' ELSE 'OK' END AS resultado;

SELECT 'escapado aplicado' AS control,
       CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.filtrar_todo'))   LIKE '%REPLACE(valor%'
             AND OBJECT_DEFINITION(OBJECT_ID('dbo.borrar_filtro'))  LIKE '%REPLACE(valor%'
            THEN 'OK' ELSE 'FALTA' END AS resultado;

/* Prueba directa de la inyeccion. La primera tiene que devolver 1 fila y la
   segunda TAMBIEN 1 fila (ninguna): antes la segunda devolvia las 16. */
-- EXEC filtrar_todo1 'COMPRAS', 'CÓDIGO COMPRAS', '=', '20', '', 'asc', 'Es igual';
-- EXEC borrar_todo1  'COMPRAS', 'CÓDIGO COMPRAS';
-- EXEC filtrar_todo1 'COMPRAS', 'CÓDIGO COMPRAS', '=', '20'' OR ''1''=''1', '', 'asc', 'Es igual';
-- EXEC borrar_todo1  'COMPRAS', 'CÓDIGO COMPRAS';


/* =========================================================================
   VUELTA ATRAS
   -------------------------------------------------------------------------
   Los procedimientos viejos estan en el archivo filtro_borrar.sql que me
   pasaste: alcanza con volver a ejecutarlo. Despues, si queres sacar la
   tabla nueva:

       DROP TABLE dbo.TablaTemporalFiltros;

   Y tener en cuenta que si volves atras, vuelve la inyeccion.
   ========================================================================= */
