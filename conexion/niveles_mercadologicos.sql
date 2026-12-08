/* ===========================================================================
   NIVELES MERCADOLOGICOS - modulo de mantenimiento

   familia -> categoria -> conjunto -> grupo -> sub

   Hasta hoy estas cinco tablas no tenian pantalla: se veian como un arbol
   adentro del formulario de Productos y se cargaban por fuera del sistema.
   Esto les da mantenimiento propio.

   ---------------------------------------------------------------------------
   ESTE SCRIPT SE MIDE SOLO ANTES DE TOCAR NADA

   No tengo a la vista el resultado de medir_niveles.sql, asi que en vez de
   asumir nombres de columna -que en este proyecto ya salio mal cuatro veces,
   y el PARSEONLY no lo detecta- el script arranca comprobando.

   De las cinco tablas se da por seguro UNICAMENTE esto, porque es lo que
   usaba el arbol que ya funcionaba en formulario_productos.php:

       familia    codfam, nomfam
       categoria  codcat, nomcat, codfam
       conjunto   codcon, nomcon, codcat
       grupo      codgru, nomgru, codcon
       sub        codsub, nomsub, codgru

   Si alguna de esas columnas no esta, el script FRENA y dice cual. No sigue
   a medias.

   Lo demas -estado y sellos de auditoria- puede estar o no. Si no esta, el
   paso 2 lo agrega: son columnas nuevas que aceptan NULL, con DEFAULT. Eso
   no toca ni una fila existente ni rompe ningun INSERT que ya ande.

   ---------------------------------------------------------------------------
   ES IDEMPOTENTE. Se puede correr dos veces: la segunda no duplica nada.
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO


/* ===========================================================================
   PASO 1 - COMPROBAR LO QUE TIENE QUE ESTAR

   Si falta algo, THROW. Y el THROW corta ESTE lote nomas, no el archivo: por
   eso lo que sigue se protege con una tabla temporal, que sobrevive al GO, y
   no con una variable, que no.
   =========================================================================== */

IF OBJECT_ID('tempdb..#alto') IS NOT NULL DROP TABLE #alto;
CREATE TABLE #alto (motivo VARCHAR(400));
GO

DECLARE @faltan VARCHAR(2000) = '';

DECLARE @esperado TABLE (tabla SYSNAME, columna SYSNAME);
INSERT INTO @esperado VALUES
    ('familia','codfam'),   ('familia','nomfam'),
    ('categoria','codcat'), ('categoria','nomcat'), ('categoria','codfam'),
    ('conjunto','codcon'),  ('conjunto','nomcon'),  ('conjunto','codcat'),
    ('grupo','codgru'),     ('grupo','nomgru'),     ('grupo','codcon'),
    ('sub','codsub'),       ('sub','nomsub'),       ('sub','codgru');

SELECT @faltan = @faltan + e.tabla + '.' + e.columna + '  '
FROM @esperado e
WHERE NOT EXISTS (
    SELECT 1 FROM sys.columns c
    WHERE c.object_id = OBJECT_ID('dbo.' + e.tabla)
      AND c.name = e.columna);

IF @faltan <> ''
BEGIN
    INSERT INTO #alto VALUES ('Faltan columnas: ' + @faltan);
    PRINT '';
    PRINT '=========================================================';
    PRINT ' NO SE APLICO NADA.';
    PRINT '';
    PRINT ' Estas columnas no existen con ese nombre:';
    PRINT '   ' + @faltan;
    PRINT '';
    PRINT ' Corre conexion/medir_niveles.sql y mandame la grilla 1,';
    PRINT ' que dice como se llaman de verdad.';
    PRINT '=========================================================';
    THROW 56001, 'Faltan columnas en las tablas de niveles. Ver el mensaje de arriba.', 1;
END

PRINT 'Paso 1 OK: las 14 columnas basicas estan.';
GO


/* ---------------------------------------------------------------------------
   PASO 1b - LAS CLAVES TIENEN QUE SER IDENTITY

   GuardarNivel hace el INSERT sin codigo y recupera el nuevo con
   SCOPE_IDENTITY(). Si la clave NO es IDENTITY, SCOPE_IDENTITY() devuelve
   NULL y el alta queda: o revienta por clave nula, o inserta con cero.
   Cualquiera de las dos es peor que no dejar correr el script.

   Si salta esto, decime y cambio el alta para que calcule MAX(codigo)+1
   dentro de la transaccion. No lo hago por las dudas porque con dos usuarios
   guardando a la vez el MAX le da el mismo numero a los dos, que es
   exactamente el error que ya se arreglo en la numeracion de asientos.
   --------------------------------------------------------------------------- */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

DECLARE @sin_identity VARCHAR(500) = '';

SELECT @sin_identity = @sin_identity + v.tabla + '.' + v.clave + '  '
FROM (VALUES ('familia','codfam'), ('categoria','codcat'), ('conjunto','codcon'),
             ('grupo','codgru'),   ('sub','codsub')) v(tabla, clave)
WHERE NOT EXISTS (
    SELECT 1 FROM sys.columns c
    WHERE c.object_id = OBJECT_ID('dbo.' + v.tabla)
      AND c.name = v.clave
      AND c.is_identity = 1);

IF @sin_identity <> ''
BEGIN
    INSERT INTO #alto VALUES ('Claves sin IDENTITY: ' + @sin_identity);
    PRINT '';
    PRINT '=========================================================';
    PRINT ' NO SE APLICO NADA.';
    PRINT '';
    PRINT ' Estas claves no son IDENTITY:';
    PRINT '   ' + @sin_identity;
    PRINT '';
    PRINT ' El alta no sabria que codigo ponerles. Avisame y lo';
    PRINT ' cambio.';
    PRINT '=========================================================';
    THROW 56009, 'Hay claves que no son IDENTITY. Ver el mensaje de arriba.', 1;
END

PRINT 'Paso 1b OK: las cinco claves son IDENTITY.';
GO


/* ===========================================================================
   PASO 2 - AGREGAR ESTADO Y AUDITORIA DONDE FALTEN

   Las cinco tablas tienen que poder decir si un nivel sigue vigente y quien
   lo toco. Las columnas se agregan NULLABLE: una columna nueva NOT NULL sobre
   una tabla con filas exige un default y reescribe la tabla entera; nullable
   es instantaneo y no molesta a nadie.

   codesta apunta a dbo.estados, igual que en el resto del sistema. No se le
   pone FK a proposito: varias tablas del sistema guardan codesta suelto y
   agregar la FK aca y no en las otras genera una inconsistencia peor que la
   que arregla.
   =========================================================================== */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

DECLARE @t SYSNAME, @sql NVARCHAR(MAX), @agregadas INT = 0;
DECLARE @tablas TABLE (nombre SYSNAME);
INSERT INTO @tablas VALUES ('familia'),('categoria'),('conjunto'),('grupo'),('sub');

DECLARE cur CURSOR LOCAL FAST_FORWARD FOR SELECT nombre FROM @tablas;
OPEN cur; FETCH NEXT FROM cur INTO @t;
WHILE @@FETCH_STATUS = 0
BEGIN
    /* Una sentencia por columna: si una ya existe, se saltea sola. */
    IF COL_LENGTH('dbo.' + @t, 'codesta') IS NULL
    BEGIN
        SET @sql = 'ALTER TABLE dbo.' + QUOTENAME(@t) + ' ADD codesta INT NULL;';
        EXEC sp_executesql @sql; SET @agregadas = @agregadas + 1;
        PRINT '  + ' + @t + '.codesta';
    END

    IF COL_LENGTH('dbo.' + @t, 'fecha_alta') IS NULL
    BEGIN
        SET @sql = 'ALTER TABLE dbo.' + QUOTENAME(@t) + ' ADD fecha_alta DATETIME NULL;';
        EXEC sp_executesql @sql; SET @agregadas = @agregadas + 1;
        PRINT '  + ' + @t + '.fecha_alta';
    END

    IF COL_LENGTH('dbo.' + @t, 'creado_por') IS NULL
    BEGIN
        SET @sql = 'ALTER TABLE dbo.' + QUOTENAME(@t) + ' ADD creado_por INT NULL;';
        EXEC sp_executesql @sql; SET @agregadas = @agregadas + 1;
        PRINT '  + ' + @t + '.creado_por';
    END

    IF COL_LENGTH('dbo.' + @t, 'fecha_modificacion') IS NULL
    BEGIN
        SET @sql = 'ALTER TABLE dbo.' + QUOTENAME(@t) + ' ADD fecha_modificacion DATETIME NULL;';
        EXEC sp_executesql @sql; SET @agregadas = @agregadas + 1;
        PRINT '  + ' + @t + '.fecha_modificacion';
    END

    IF COL_LENGTH('dbo.' + @t, 'modificado_por') IS NULL
    BEGIN
        SET @sql = 'ALTER TABLE dbo.' + QUOTENAME(@t) + ' ADD modificado_por INT NULL;';
        EXEC sp_executesql @sql; SET @agregadas = @agregadas + 1;
        PRINT '  + ' + @t + '.modificado_por';
    END

    IF COL_LENGTH('dbo.' + @t, 'fecha_baja') IS NULL
    BEGIN
        SET @sql = 'ALTER TABLE dbo.' + QUOTENAME(@t) + ' ADD fecha_baja DATETIME NULL;';
        EXEC sp_executesql @sql; SET @agregadas = @agregadas + 1;
        PRINT '  + ' + @t + '.fecha_baja';
    END

    FETCH NEXT FROM cur INTO @t;
END
CLOSE cur; DEALLOCATE cur;

PRINT 'Paso 2 OK: ' + CAST(@agregadas AS VARCHAR(10)) + ' columnas agregadas.';
GO

/* A las filas que ya estaban se les pone el estado Activo, para que no
   aparezcan todas "sin estado" en la grilla. Solo a las que estan en NULL:
   si alguien ya les puso uno, no se pisa. */
DECLARE @activo INT = (SELECT TOP 1 codesta FROM dbo.estados
                       WHERE LTRIM(RTRIM(nomesta)) = 'Activo');

IF @activo IS NOT NULL
BEGIN
    UPDATE dbo.familia   SET codesta = @activo WHERE codesta IS NULL;
    UPDATE dbo.categoria SET codesta = @activo WHERE codesta IS NULL;
    UPDATE dbo.conjunto  SET codesta = @activo WHERE codesta IS NULL;
    UPDATE dbo.grupo     SET codesta = @activo WHERE codesta IS NULL;
    UPDATE dbo.sub       SET codesta = @activo WHERE codesta IS NULL;
    PRINT 'Paso 2b OK: los niveles que no tenian estado quedaron en Activo.';
END
ELSE
    PRINT 'AVISO: no se encontro el estado "Activo"; los niveles quedan sin estado.';
GO


/* ===========================================================================
   PASO 3 - LEER EL ARBOL ENTERO

   Una sola consulta devuelve los cinco niveles en una lista plana, con el id
   compuesto que usa jstree y el del padre. Plano y no anidado porque jstree
   acepta la lista con 'parent' y armar el anidado en SQL obliga a recursion
   que no aporta nada.

   @solo_activos = 1 para los combos; 0 para la pantalla de mantenimiento,
   donde hay que poder ver y reactivar lo que esta de baja. Eso ultimo es lo
   que pediste que valga para todas las pantallas: lo que se anula se tiene
   que poder ver.
   =========================================================================== */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

CREATE OR ALTER PROCEDURE dbo.buscar_niveles
    @solo_activos BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    SELECT * FROM (
        SELECT  1                       AS nivel,
                'Familia'               AS nivel_nombre,
                f.codfam                AS codigo,
                CAST(f.nomfam AS VARCHAR(200)) AS nombre,
                CAST(NULL AS INT)       AS codigo_padre,
                CAST('1-' AS VARCHAR(4)) + CAST(f.codfam AS VARCHAR(20)) AS id_nodo,
                CAST('#' AS VARCHAR(24))                                  AS id_padre,
                f.codesta, e.nomesta, f.fecha_baja
        FROM dbo.familia f
        LEFT JOIN dbo.estados e ON e.codesta = f.codesta

        UNION ALL
        SELECT 2, 'Categoria', c.codcat, CAST(c.nomcat AS VARCHAR(200)), c.codfam,
               '2-' + CAST(c.codcat AS VARCHAR(20)),
               '1-' + CAST(c.codfam AS VARCHAR(20)),
               c.codesta, e.nomesta, c.fecha_baja
        FROM dbo.categoria c
        LEFT JOIN dbo.estados e ON e.codesta = c.codesta

        UNION ALL
        SELECT 3, 'Conjunto', j.codcon, CAST(j.nomcon AS VARCHAR(200)), j.codcat,
               '3-' + CAST(j.codcon AS VARCHAR(20)),
               '2-' + CAST(j.codcat AS VARCHAR(20)),
               j.codesta, e.nomesta, j.fecha_baja
        FROM dbo.conjunto j
        LEFT JOIN dbo.estados e ON e.codesta = j.codesta

        UNION ALL
        SELECT 4, 'Grupo', g.codgru, CAST(g.nomgru AS VARCHAR(200)), g.codcon,
               '4-' + CAST(g.codgru AS VARCHAR(20)),
               '3-' + CAST(g.codcon AS VARCHAR(20)),
               g.codesta, e.nomesta, g.fecha_baja
        FROM dbo.grupo g
        LEFT JOIN dbo.estados e ON e.codesta = g.codesta

        UNION ALL
        SELECT 5, 'Sub', s.codsub, CAST(s.nomsub AS VARCHAR(200)), s.codgru,
               '5-' + CAST(s.codsub AS VARCHAR(20)),
               '4-' + CAST(s.codgru AS VARCHAR(20)),
               s.codesta, e.nomesta, s.fecha_baja
        FROM dbo.sub s
        LEFT JOIN dbo.estados e ON e.codesta = s.codesta
    ) t
    WHERE @solo_activos = 0 OR t.fecha_baja IS NULL
    ORDER BY t.nivel, t.nombre;
END
GO


/* ===========================================================================
   PASO 4 - UN NIVEL SOLO, PARA EL FORMULARIO

   Devuelve tambien los sellos de auditoria, que es lo que llena la pestania
   Auditoria del modal.
   =========================================================================== */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

CREATE OR ALTER PROCEDURE dbo.buscar_nivel
    @nivel  INT,
    @codigo INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @nivel = 1
        SELECT 1 AS nivel, f.codfam AS codigo, f.nomfam AS nombre,
               CAST(NULL AS INT) AS codigo_padre,
               f.codesta, f.fecha_alta, f.creado_por, f.fecha_modificacion,
               f.modificado_por, f.fecha_baja,
               ca.nomusu AS creado_por_nombre, mo.nomusu AS modificado_por_nombre
        FROM dbo.familia f
        LEFT JOIN dbo.Usuarios ca ON ca.codusu = f.creado_por
        LEFT JOIN dbo.Usuarios mo ON mo.codusu = f.modificado_por
        WHERE f.codfam = @codigo;

    ELSE IF @nivel = 2
        SELECT 2, c.codcat, c.nomcat, c.codfam,
               c.codesta, c.fecha_alta, c.creado_por, c.fecha_modificacion,
               c.modificado_por, c.fecha_baja, ca.nomusu, mo.nomusu
        FROM dbo.categoria c
        LEFT JOIN dbo.Usuarios ca ON ca.codusu = c.creado_por
        LEFT JOIN dbo.Usuarios mo ON mo.codusu = c.modificado_por
        WHERE c.codcat = @codigo;

    ELSE IF @nivel = 3
        SELECT 3, j.codcon, j.nomcon, j.codcat,
               j.codesta, j.fecha_alta, j.creado_por, j.fecha_modificacion,
               j.modificado_por, j.fecha_baja, ca.nomusu, mo.nomusu
        FROM dbo.conjunto j
        LEFT JOIN dbo.Usuarios ca ON ca.codusu = j.creado_por
        LEFT JOIN dbo.Usuarios mo ON mo.codusu = j.modificado_por
        WHERE j.codcon = @codigo;

    ELSE IF @nivel = 4
        SELECT 4, g.codgru, g.nomgru, g.codcon,
               g.codesta, g.fecha_alta, g.creado_por, g.fecha_modificacion,
               g.modificado_por, g.fecha_baja, ca.nomusu, mo.nomusu
        FROM dbo.grupo g
        LEFT JOIN dbo.Usuarios ca ON ca.codusu = g.creado_por
        LEFT JOIN dbo.Usuarios mo ON mo.codusu = g.modificado_por
        WHERE g.codgru = @codigo;

    ELSE IF @nivel = 5
        SELECT 5, s.codsub, s.nomsub, s.codgru,
               s.codesta, s.fecha_alta, s.creado_por, s.fecha_modificacion,
               s.modificado_por, s.fecha_baja, ca.nomusu, mo.nomusu
        FROM dbo.sub s
        LEFT JOIN dbo.Usuarios ca ON ca.codusu = s.creado_por
        LEFT JOIN dbo.Usuarios mo ON mo.codusu = s.modificado_por
        WHERE s.codsub = @codigo;

    ELSE
        THROW 56002, 'El nivel tiene que ser un numero del 1 al 5.', 1;
END
GO


/* ===========================================================================
   PASO 5 - GUARDAR

   Un procedimiento para los cinco niveles. Con @codigo en NULL es alta; con
   codigo, edicion.

   LAS TRES REGLAS QUE VAN ACA Y NO EN EL JAVASCRIPT, porque el javascript se
   saltea escribiendo la URL a mano:

   1. Del nivel 2 al 5 el padre es OBLIGATORIO y tiene que existir. Una
      categoria sin familia no aparece en el arbol -jstree descarta el nodo
      cuyo padre no esta- y el producto clasificado ahi queda invisible.

   2. El nivel 1 no lleva padre. Si lo mandan, se ignora.

   3. No se repite el nombre entre hermanos. Dos "Antibioticos" colgando de
      la misma categoria no se distinguen en el arbol.
   =========================================================================== */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

CREATE OR ALTER PROCEDURE dbo.GuardarNivel
    @nivel        INT,
    @codigo       INT          = NULL,
    @nombre       VARCHAR(200),
    @codigo_padre INT          = NULL,
    @codesta      INT          = NULL,
    @codusu       INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nombre = LTRIM(RTRIM(ISNULL(@nombre, '')));

    IF @nivel NOT BETWEEN 1 AND 5
        THROW 56002, 'El nivel tiene que ser un numero del 1 al 5.', 1;

    IF @nombre = ''
        THROW 56003, 'El nombre no puede quedar vacio.', 1;

    /* Regla 2: la familia no cuelga de nada. */
    IF @nivel = 1 SET @codigo_padre = NULL;

    /* Regla 1: del 2 al 5 el padre es obligatorio y tiene que existir. */
    IF @nivel > 1
    BEGIN
        IF @codigo_padre IS NULL
            THROW 56004, 'Falta elegir de que nivel depende este.', 1;

        DECLARE @existe_padre INT = 0;
        IF @nivel = 2 SELECT @existe_padre = COUNT(*) FROM dbo.familia   WHERE codfam = @codigo_padre;
        IF @nivel = 3 SELECT @existe_padre = COUNT(*) FROM dbo.categoria WHERE codcat = @codigo_padre;
        IF @nivel = 4 SELECT @existe_padre = COUNT(*) FROM dbo.conjunto  WHERE codcon = @codigo_padre;
        IF @nivel = 5 SELECT @existe_padre = COUNT(*) FROM dbo.grupo     WHERE codgru = @codigo_padre;

        IF @existe_padre = 0
            THROW 56005, 'El nivel del que depende no existe.', 1;
    END

    /* Regla 3: sin nombres repetidos entre hermanos. */
    DECLARE @repetido INT = 0;
    IF @nivel = 1
        SELECT @repetido = COUNT(*) FROM dbo.familia
        WHERE LTRIM(RTRIM(nomfam)) = @nombre AND (@codigo IS NULL OR codfam <> @codigo);
    ELSE IF @nivel = 2
        SELECT @repetido = COUNT(*) FROM dbo.categoria
        WHERE LTRIM(RTRIM(nomcat)) = @nombre AND codfam = @codigo_padre
          AND (@codigo IS NULL OR codcat <> @codigo);
    ELSE IF @nivel = 3
        SELECT @repetido = COUNT(*) FROM dbo.conjunto
        WHERE LTRIM(RTRIM(nomcon)) = @nombre AND codcat = @codigo_padre
          AND (@codigo IS NULL OR codcon <> @codigo);
    ELSE IF @nivel = 4
        SELECT @repetido = COUNT(*) FROM dbo.grupo
        WHERE LTRIM(RTRIM(nomgru)) = @nombre AND codcon = @codigo_padre
          AND (@codigo IS NULL OR codgru <> @codigo);
    ELSE
        SELECT @repetido = COUNT(*) FROM dbo.sub
        WHERE LTRIM(RTRIM(nomsub)) = @nombre AND codgru = @codigo_padre
          AND (@codigo IS NULL OR codsub <> @codigo);

    IF @repetido > 0
        THROW 56006, 'Ya hay otro nivel con ese nombre en el mismo lugar.', 1;

    DECLARE @ahora DATETIME = GETDATE();
    DECLARE @nuevo INT;

    BEGIN TRANSACTION;

    IF @codigo IS NULL
    BEGIN
        IF @nivel = 1
        BEGIN
            INSERT INTO dbo.familia (nomfam, codesta, fecha_alta, creado_por)
            VALUES (@nombre, @codesta, @ahora, @codusu);
            SET @nuevo = SCOPE_IDENTITY();
        END
        ELSE IF @nivel = 2
        BEGIN
            INSERT INTO dbo.categoria (nomcat, codfam, codesta, fecha_alta, creado_por)
            VALUES (@nombre, @codigo_padre, @codesta, @ahora, @codusu);
            SET @nuevo = SCOPE_IDENTITY();
        END
        ELSE IF @nivel = 3
        BEGIN
            INSERT INTO dbo.conjunto (nomcon, codcat, codesta, fecha_alta, creado_por)
            VALUES (@nombre, @codigo_padre, @codesta, @ahora, @codusu);
            SET @nuevo = SCOPE_IDENTITY();
        END
        ELSE IF @nivel = 4
        BEGIN
            INSERT INTO dbo.grupo (nomgru, codcon, codesta, fecha_alta, creado_por)
            VALUES (@nombre, @codigo_padre, @codesta, @ahora, @codusu);
            SET @nuevo = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            INSERT INTO dbo.sub (nomsub, codgru, codesta, fecha_alta, creado_por)
            VALUES (@nombre, @codigo_padre, @codesta, @ahora, @codusu);
            SET @nuevo = SCOPE_IDENTITY();
        END
    END
    ELSE
    BEGIN
        SET @nuevo = @codigo;

        IF @nivel = 1
            UPDATE dbo.familia SET nomfam = @nombre, codesta = @codesta,
                   fecha_modificacion = @ahora, modificado_por = @codusu
            WHERE codfam = @codigo;
        ELSE IF @nivel = 2
            UPDATE dbo.categoria SET nomcat = @nombre, codfam = @codigo_padre, codesta = @codesta,
                   fecha_modificacion = @ahora, modificado_por = @codusu
            WHERE codcat = @codigo;
        ELSE IF @nivel = 3
            UPDATE dbo.conjunto SET nomcon = @nombre, codcat = @codigo_padre, codesta = @codesta,
                   fecha_modificacion = @ahora, modificado_por = @codusu
            WHERE codcon = @codigo;
        ELSE IF @nivel = 4
            UPDATE dbo.grupo SET nomgru = @nombre, codcon = @codigo_padre, codesta = @codesta,
                   fecha_modificacion = @ahora, modificado_por = @codusu
            WHERE codgru = @codigo;
        ELSE
            UPDATE dbo.sub SET nomsub = @nombre, codgru = @codigo_padre, codesta = @codesta,
                   fecha_modificacion = @ahora, modificado_por = @codusu
            WHERE codsub = @codigo;
    END

    COMMIT TRANSACTION;

    SELECT @nivel AS nivel, @nuevo AS codigo;
END
GO


/* ===========================================================================
   PASO 6 - DAR DE BAJA

   NO ES UN DELETE. Un nivel con productos colgando no se puede borrar sin
   dejar esos productos apuntando a la nada, y uno con hijos se llevaria la
   rama entera. Se le pone fecha_baja y deja de ofrecerse.

   Y ANTES DE DAR DE BAJA SE AVISA SI TIENE HIJOS VIVOS. Dar de baja una
   familia y dejar sus categorias "activas" colgando de algo que ya no esta
   es la clase de inconsistencia que nadie mira hasta que un reporte sale
   raro.
   =========================================================================== */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

CREATE OR ALTER PROCEDURE dbo.AnularNivel
    @nivel   INT,
    @codigo  INT,
    @codusu  INT,
    @en_cascada BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @nivel NOT BETWEEN 1 AND 5
        THROW 56002, 'El nivel tiene que ser un numero del 1 al 5.', 1;

    DECLARE @hijos INT = 0;
    IF @nivel = 1 SELECT @hijos = COUNT(*) FROM dbo.categoria WHERE codfam = @codigo AND fecha_baja IS NULL;
    IF @nivel = 2 SELECT @hijos = COUNT(*) FROM dbo.conjunto  WHERE codcat = @codigo AND fecha_baja IS NULL;
    IF @nivel = 3 SELECT @hijos = COUNT(*) FROM dbo.grupo     WHERE codcon = @codigo AND fecha_baja IS NULL;
    IF @nivel = 4 SELECT @hijos = COUNT(*) FROM dbo.sub       WHERE codgru = @codigo AND fecha_baja IS NULL;

    IF @hijos > 0 AND @en_cascada = 0
        THROW 56007, 'Este nivel todavia tiene niveles vivos colgando. Dalos de baja primero, o confirma la baja en cascada.', 1;

    DECLARE @ahora DATETIME = GETDATE();

    BEGIN TRANSACTION;

    /* En cascada se baja de abajo hacia arriba. El orden importa: si se
       bajara primero el padre, las consultas de hijos de abajo ya no lo
       encontrarian vivo. */
    IF @en_cascada = 1
    BEGIN
        IF @nivel <= 4
            UPDATE s SET s.fecha_baja = @ahora, s.modificado_por = @codusu, s.fecha_modificacion = @ahora
            FROM dbo.sub s
            JOIN dbo.grupo g    ON g.codgru = s.codgru
            JOIN dbo.conjunto j ON j.codcon = g.codcon
            JOIN dbo.categoria c ON c.codcat = j.codcat
            WHERE s.fecha_baja IS NULL
              AND ((@nivel = 4 AND s.codgru = @codigo)
                OR (@nivel = 3 AND g.codcon = @codigo)
                OR (@nivel = 2 AND j.codcat = @codigo)
                OR (@nivel = 1 AND c.codfam = @codigo));

        IF @nivel <= 3
            UPDATE g SET g.fecha_baja = @ahora, g.modificado_por = @codusu, g.fecha_modificacion = @ahora
            FROM dbo.grupo g
            JOIN dbo.conjunto j  ON j.codcon = g.codcon
            JOIN dbo.categoria c ON c.codcat = j.codcat
            WHERE g.fecha_baja IS NULL
              AND ((@nivel = 3 AND g.codcon = @codigo)
                OR (@nivel = 2 AND j.codcat = @codigo)
                OR (@nivel = 1 AND c.codfam = @codigo));

        IF @nivel <= 2
            UPDATE j SET j.fecha_baja = @ahora, j.modificado_por = @codusu, j.fecha_modificacion = @ahora
            FROM dbo.conjunto j
            JOIN dbo.categoria c ON c.codcat = j.codcat
            WHERE j.fecha_baja IS NULL
              AND ((@nivel = 2 AND j.codcat = @codigo)
                OR (@nivel = 1 AND c.codfam = @codigo));

        IF @nivel = 1
            UPDATE dbo.categoria SET fecha_baja = @ahora, modificado_por = @codusu,
                   fecha_modificacion = @ahora
            WHERE codfam = @codigo AND fecha_baja IS NULL;
    END

    IF @nivel = 1 UPDATE dbo.familia   SET fecha_baja=@ahora, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codfam=@codigo;
    IF @nivel = 2 UPDATE dbo.categoria SET fecha_baja=@ahora, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codcat=@codigo;
    IF @nivel = 3 UPDATE dbo.conjunto  SET fecha_baja=@ahora, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codcon=@codigo;
    IF @nivel = 4 UPDATE dbo.grupo     SET fecha_baja=@ahora, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codgru=@codigo;
    IF @nivel = 5 UPDATE dbo.sub       SET fecha_baja=@ahora, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codsub=@codigo;

    COMMIT TRANSACTION;

    SELECT @nivel AS nivel, @codigo AS codigo, @hijos AS hijos_dados_de_baja;
END
GO


/* ===========================================================================
   PASO 7 - REACTIVAR

   Lo que se anula se tiene que poder ver, y tambien volver atras. Un nivel
   no se puede reactivar si su padre sigue de baja: quedaria colgando de algo
   que no esta, y jstree lo descartaria del arbol sin decir nada.
   =========================================================================== */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

CREATE OR ALTER PROCEDURE dbo.ReactivarNivel
    @nivel  INT,
    @codigo INT,
    @codusu INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @padre_de_baja INT = 0;

    IF @nivel = 2 SELECT @padre_de_baja = COUNT(*) FROM dbo.categoria c JOIN dbo.familia   p ON p.codfam = c.codfam WHERE c.codcat = @codigo AND p.fecha_baja IS NOT NULL;
    IF @nivel = 3 SELECT @padre_de_baja = COUNT(*) FROM dbo.conjunto  j JOIN dbo.categoria p ON p.codcat = j.codcat WHERE j.codcon = @codigo AND p.fecha_baja IS NOT NULL;
    IF @nivel = 4 SELECT @padre_de_baja = COUNT(*) FROM dbo.grupo     g JOIN dbo.conjunto  p ON p.codcon = g.codcon WHERE g.codgru = @codigo AND p.fecha_baja IS NOT NULL;
    IF @nivel = 5 SELECT @padre_de_baja = COUNT(*) FROM dbo.sub       s JOIN dbo.grupo     p ON p.codgru = s.codgru WHERE s.codsub = @codigo AND p.fecha_baja IS NOT NULL;

    IF @padre_de_baja > 0
        THROW 56008, 'No se puede reactivar: el nivel del que depende sigue dado de baja. Reactiva primero el de arriba.', 1;

    DECLARE @ahora DATETIME = GETDATE();

    IF @nivel = 1 UPDATE dbo.familia   SET fecha_baja=NULL, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codfam=@codigo;
    IF @nivel = 2 UPDATE dbo.categoria SET fecha_baja=NULL, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codcat=@codigo;
    IF @nivel = 3 UPDATE dbo.conjunto  SET fecha_baja=NULL, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codcon=@codigo;
    IF @nivel = 4 UPDATE dbo.grupo     SET fecha_baja=NULL, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codgru=@codigo;
    IF @nivel = 5 UPDATE dbo.sub       SET fecha_baja=NULL, modificado_por=@codusu, fecha_modificacion=@ahora WHERE codsub=@codigo;

    SELECT @nivel AS nivel, @codigo AS codigo;
END
GO


/* ===========================================================================
   PASO 8 - LA PANTALLA EN EL MENU Y SUS PERMISOS

   Se cuelga de Mantenimiento, donde ya estan Unidades, Marcas, Almacenes y
   Tipos de Producto.

   EL PERMISO SE PREGUNTA POR LA URL PROPIA, NO POR LA DE OTRA PANTALLA.
   Esto es por el error de pantalla_motivos_ajuste.sql: aquel script pregunto
   por url_menu = '../configuracion/' en vez de por la suya, el NOT EXISTS
   filtro todas las filas que ya existian, y se insertaron CERO permisos. El
   submodulo quedo creado y la pantalla nunca aparecio en el menu. Al final
   de este paso se comprueba cuantos permisos quedaron.
   =========================================================================== */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

/* El modulo donde colgarla: el MISMO que Unidades de Medida, que es la
   pantalla hermana. Se busca por la URL de Unidades y no por el nombre
   'Mantenimiento', porque el nombre del modulo puede estar escrito de
   cualquier forma y la URL es exacta. */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Submodulos
                       WHERE LTRIM(RTRIM(url_menu)) = '../unidades/');

IF @codmod IS NULL
BEGIN
    PRINT 'AVISO: no se encontro ../unidades/, asi que no se donde colgar la pantalla.';
    PRINT '       Los procedimientos quedaron creados igual; falta la entrada de menu.';
END
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos
                   WHERE LTRIM(RTRIM(url_menu)) = '../niveles_mercadologicos/')
    BEGIN
        /* La columna 'orden' puede no existir. Los scripts del proyecto
           ramifican asi y copio el mismo patron en vez de inventar otro. */
        IF COL_LENGTH('dbo.Submodulos', 'orden') IS NULL
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
            VALUES (@codmod, 'Niveles Mercadologicos',
                    'Familia, categoria, conjunto, grupo y sub',
                    '../niveles_mercadologicos/');
        ELSE
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, orden)
            VALUES (@codmod, 'Niveles Mercadologicos',
                    'Familia, categoria, conjunto, grupo y sub',
                    '../niveles_mercadologicos/',
                    (SELECT ISNULL(MAX(orden), 0) + 1
                     FROM dbo.Submodulos WHERE codmod = @codmod));

        PRINT 'Paso 8: submodulo "Niveles Mercadologicos" creado.';
    END
    ELSE
        PRINT 'Paso 8: el submodulo ya estaba.';
END
GO

/* LA URL QUE SE PREGUNTA ES LA PROPIA.

   En pantalla_motivos_ajuste.sql este bloque quedo preguntando por la URL de
   otra pantalla: el NOT EXISTS filtro todas las filas que ya existian y se
   insertaron CERO permisos. El submodulo quedo creado, la pantalla nunca
   aparecio en el menu, y no hubo ningun error. Por eso abajo se cuenta y se
   avisa si quedo en cero. */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL
                          ORDER BY codrol);

IF @rol_admin IS NULL
    PRINT 'ERROR: no existe el rol Administrador.';
ELSE
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
    FROM   dbo.Submodulos s CROSS JOIN dbo.Permisos p
    WHERE  LTRIM(RTRIM(s.url_menu)) = '../niveles_mercadologicos/'
      AND  p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
      AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                        WHERE pr.codrol = @rol_admin
                          AND pr.codsubmod = s.codsubmod
                          AND pr.codper = p.codper);

    PRINT 'Paso 8: permisos agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));

    DECLARE @cuantos INT = (
        SELECT COUNT(*) FROM dbo.PermisosRoles pr
        JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
        WHERE LTRIM(RTRIM(s.url_menu)) = '../niveles_mercadologicos/');

    PRINT 'Paso 8: la pantalla quedo con ' + CAST(@cuantos AS VARCHAR(10)) + ' permisos.';

    IF @cuantos = 0
        PRINT 'AVISO: quedo en CERO. La pantalla no le va a aparecer a nadie.';
END
GO


/* ===========================================================================
   PASO 9 - QUE QUEDO
   =========================================================================== */

SET NOEXEC OFF;
GO

IF EXISTS (SELECT 1 FROM #alto)
BEGIN
    PRINT '';
    PRINT '*** NO SE APLICO NADA. Mira el mensaje del paso 1. ***';
END
ELSE
BEGIN
    PRINT '';
    PRINT 'LISTO.';
END
GO

SELECT 'OBJETOS CREADOS' AS control, name, type_desc
FROM sys.objects
WHERE name IN ('buscar_niveles','buscar_nivel','GuardarNivel','AnularNivel','ReactivarNivel')
ORDER BY name;
GO

SELECT 'CUANTOS NIVELES HAY' AS control, nivel, nivel_nombre, COUNT(*) AS cuantos
FROM (SELECT 1 AS nivel, 'Familia' AS nivel_nombre FROM dbo.familia
      UNION ALL SELECT 2, 'Categoria' FROM dbo.categoria
      UNION ALL SELECT 3, 'Conjunto'  FROM dbo.conjunto
      UNION ALL SELECT 4, 'Grupo'     FROM dbo.grupo
      UNION ALL SELECT 5, 'Sub'       FROM dbo.sub) t
GROUP BY nivel, nivel_nombre
ORDER BY nivel;
GO

IF OBJECT_ID('tempdb..#alto') IS NOT NULL DROP TABLE #alto;
GO
