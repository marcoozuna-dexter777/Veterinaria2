/* =========================================================================
   campos_admin.sql   -   2026-09-26

   dbo.campos: el generador arreglado, el reparador de lo que quedo roto, y
   los procedimientos de la pantalla para administrarlo.

   >>> EL PROBLEMA <<<

   Al 2026-09-26, 18 de las 27 grillas del sistema NO CARGAN. Medido
   corriendo `listar` contra todas (diag_campos_v1.php):

     rotas: CIUDAD, DEPARTAMENTOS, DISTRITOS, PROVEEDORES, productos, marca,
            ROLES, USUARIOS, unidad_medida, lote_productos, tipo_cobros,
            tipo_pagos, tipo_impuesto, tipo_de_monedas, TIPODEPRODUCTO,
            fechas, detalles_compras, detalles_solicitud_compra
     sanas: almacenes, CLIENTES, MASCOTAS, compras, solicitudes_compra,
            recepciones_mercaderia, inventarios, stock_actual,
            Niveles_Aprobacion

   Las sanas son EXACTAMENTE las que se cargaron a mano con el orden
   numerado. Todas las que genero RegistrarTablaYCampos estan rotas, y por
   una sola razon: el procedimiento NUNCA ESCRIBE `orden`.

   dbo.listar arma la consulta asi:

       @orden  = (SELECT TOP 1 nomcamp FROM campos WHERE codtab=@t AND orden=1)
       @tablas = (SELECT camposjoin FROM campos WHERE codtab=@t AND camposjoin <> 'null')
       @sql    = 'select distinct '+@campos+' from '+@tablas+@where+' order by '+@orden+' desc'

   En T-SQL, concatenar NULL da NULL. Si NINGUNA fila tiene orden=1, @orden
   queda NULL, @sql entero queda NULL, sp_executesql no ejecuta nada y PHP
   recibe "The active result for the query contains no fields". La grilla
   aparece vacia y parece que se borraron los datos.

   LAS SEIS REGLAS QUE TIENE QUE CUMPLIR CADA GRILLA

     1. EXACTAMENTE UNA fila con orden = 1. Es la columna del ORDER BY.
     2. Esa fila ademas tiene que tener estado='SI'. Con SELECT DISTINCT,
        la columna del ORDER BY TIENE que estar en el SELECT, o SQL Server
        contesta "ORDER BY items must appear in the select list".
     3. EXACTAMENTE UNA fila con camposjoin distinto de 'null': es el FROM
        completo. Con dos, el subquery devuelve varias filas y revienta.
     4. TODAS las filas con orden numerado. Mezclar numeros con NULL manda
        los NULL primero -ordenan antes en ASC- y las celdas salen en otro
        orden que los titulos.
     5. nomcamp con el prefijo dbo.Tabla.columna (o un alias), porque una
        columna que existe en dos tablas del JOIN deja la consulta ambigua.
     6. nomcamp1 con el nombre pelado de la columna: es lo que usa el filtro.

   LO QUE ESTABA MAL EN RegistrarTablaYCampos, ademas del orden

     a) NO ERA IDEMPOTENTE: INSERT INTO dbo.tabla sin comprobar. Corriendolo
        dos veces quedaban dos filas con el mismo nomtab, y `listar` hace
        SELECT codtab FROM tabla WHERE nomtab=@tabla sin TOP 1, asi que ese
        subquery pasa a reventar.
     b) INNER JOIN PARA TODAS LAS FK. Si la columna permite NULL, el INNER
        HACE DESAPARECER FILAS. Caso real: Mascotas.codclie es nullable, asi
        que una mascota sin dueno no se veria nunca, ni para arreglarla.
        (La version anterior, comentada en el cuerpo, usaba LEFT. Cambiarlo
        a INNER fue un retroceso.)
     c) DOS FK A LA MISMA TABLA rompian la consulta: generaba
        'INNER JOIN dbo.Usuarios ... INNER JOIN dbo.Usuarios ...' y SQL
        Server contesta que el nombre de objeto esta duplicado. Le pasa a
        Inventarios, que apunta tres veces a Usuarios.
     d) EL NOMBRE LEGIBLE SOLO FUNCIONABA PARA codesta. Estaba escrito a
        mano. Para cualquier otra FK mostraba el CODIGO: codciu mostraba el
        numero de ciudad en vez del nombre.
     e) METIA TODAS LAS COLUMNAS con estado='SI', incluidas fecha_alta,
        codusu, fecha_modificacion, usuario_modificacion y fecha_baja. Y
        fecha_baja es absurda en la grilla: `listar` filtra justamente por
        fecha_baja IS NULL, asi que la columna siempre sale vacia.
     f) NO ESCRIBIA `visible`, que quedaba NULL. buscar_cabeceras filtra por
        visible='SI', asi que por ese camino no salia ningun titulo.
     g) nomcampver quedaba con el nombre crudo de la columna
        ('codigo_producto') en vez de un titulo legible ('CODIGO PRODUCTO').

   Es idempotente. Va por SSMS: el usuario de la aplicacion no tiene DDL.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* =========================================================================
   1. dbo.ColumnaVisibleDe - que columna de una tabla sirve de "nombre"

   Cuando una grilla tiene una FK, mostrar el codigo no sirve: hay que
   mostrar el nombre. Esto busca, en la tabla referenciada, la primera
   columna de texto que parezca un nombre. Reemplaza al 'codesta -> nomesta'
   que estaba escrito a mano y que no servia para ninguna otra FK.

   Devuelve NULL si no encuentra ninguna: ahi se usa la columna de la FK.
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.ColumnaVisibleDe (@tabla SYSNAME)
RETURNS SYSNAME
AS
BEGIN
    DECLARE @col SYSNAME;

    SELECT TOP 1 @col = c.name
    FROM sys.columns c
    JOIN sys.types t ON t.user_type_id = c.user_type_id
    WHERE c.object_id = OBJECT_ID('dbo.' + @tabla)
      AND t.name IN ('varchar','nvarchar','char','nchar')
    ORDER BY
        /* Preferencia: nom* / nombre* primero, despues descripcion, y si no
           hay nada de eso, la primera columna de texto que aparezca. */
        CASE
            WHEN c.name LIKE 'nombre%'      THEN 1
            WHEN c.name LIKE 'nom[_]%'      THEN 2
            WHEN c.name LIKE 'nom%'         THEN 3
            WHEN c.name LIKE 'descripcion%' THEN 4
            WHEN c.name LIKE 'desc%'        THEN 5
            ELSE 9
        END,
        c.column_id;

    RETURN @col;
END;
GO

/* =========================================================================
   2. dbo.TituloDeColumna - 'codigo_producto' -> 'CODIGO PRODUCTO'
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.TituloDeColumna (@col SYSNAME)
RETURNS VARCHAR(100)
AS
BEGIN
    RETURN UPPER(LTRIM(RTRIM(REPLACE(CAST(@col AS VARCHAR(100)), '_', ' '))));
END;
GO

/* =========================================================================
   3. dbo.RegistrarTablaYCampos - EL GENERADOR, REESCRITO

   Misma firma de siempre mas dos parametros opcionales, asi las llamadas
   que ya existen siguen andando:

       EXEC dbo.RegistrarTablaYCampos 'mi_tabla';

   @Rehacer = 1 borra la configuracion que hubiera y la vuelve a generar.
   Sin eso, sobre una tabla ya registrada avisa y no toca nada: es lo que
   evita duplicar todo por correrlo dos veces.

   @MaxColumnas limita cuantas columnas entran a la grilla con estado='SI'.
   productos tiene 57 campos y 48 en la grilla: ilegible. Las que pasan el
   limite entran igual, pero apagadas, y se prenden desde la pantalla.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.RegistrarTablaYCampos
    @NombreTabla VARCHAR(100),
    @Rehacer     BIT = 0,
    @MaxColumnas INT = 12
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);
    SET @NombreTabla = LTRIM(RTRIM(@NombreTabla));

    DECLARE @objid INT = OBJECT_ID('dbo.' + @NombreTabla);
    IF @objid IS NULL
    BEGIN
        SET @msg = N'No existe la tabla ni la vista dbo.' + @NombreTabla + N'.';
        THROW 50001, @msg, 1;
    END

    /* ---- 3.1 la fila de dbo.tabla, sin duplicar ---- */
    DECLARE @CodTab INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = @NombreTabla ORDER BY codtab);

    IF @CodTab IS NULL
    BEGIN
        INSERT INTO dbo.tabla (nomtab) VALUES (@NombreTabla);
        SET @CodTab = SCOPE_IDENTITY();
    END

    DECLARE @ya INT = (SELECT COUNT(*) FROM dbo.campos WHERE codtab = @CodTab);

    IF @ya > 0 AND ISNULL(@Rehacer, 0) = 0
    BEGIN
        SET @msg = N'La grilla de ' + @NombreTabla + N' ya tiene ' + CAST(@ya AS NVARCHAR(10))
                 + N' campos configurados. Si querés rehacerla desde cero, llamá con @Rehacer = 1 '
                 + N'(se pierde lo que hayas ajustado a mano).';
        THROW 50001, @msg, 1;
    END

    /* ---- 3.2 el mapa de claves foraneas ----

       Se guarda ademas si la columna ADMITE NULL: de eso depende que el
       JOIN sea LEFT o INNER. Con INNER sobre una columna nullable, las filas
       sin ese dato desaparecen de la grilla. */
    DECLARE @fk TABLE (
        id            INT IDENTITY(1,1),
        ColumnaBase   SYSNAME,
        TablaRef      SYSNAME,
        ColumnaRef    SYSNAME,
        ColumnaMuestra SYSNAME NULL,
        EsNullable    BIT,
        Alias         SYSNAME NULL
    );

    INSERT INTO @fk (ColumnaBase, TablaRef, ColumnaRef, ColumnaMuestra, EsNullable)
    SELECT cp.name, tr.name, cr.name,
           dbo.ColumnaVisibleDe(tr.name),
           cp.is_nullable
    FROM sys.foreign_keys fk
    JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
    JOIN sys.columns cp ON cp.object_id = fkc.parent_object_id     AND cp.column_id = fkc.parent_column_id
    JOIN sys.tables  tr ON tr.object_id = fkc.referenced_object_id
    JOIN sys.columns cr ON cr.object_id = fkc.referenced_object_id AND cr.column_id = fkc.referenced_column_id
    WHERE fkc.parent_object_id = @objid;

    /* Una FK por columna: si hubiera dos constraints sobre la misma columna
       -pasa- alcanza con una. */
    ;WITH d AS (SELECT id, ROW_NUMBER() OVER (PARTITION BY ColumnaBase ORDER BY id) rn FROM @fk)
    DELETE FROM @fk WHERE id IN (SELECT id FROM d WHERE rn > 1);

    /* ---- 3.3 alias para las FK ----

       Si la MISMA tabla se referencia mas de una vez -Inventarios apunta
       tres veces a Usuarios- hay que darle un alias a cada JOIN, o la
       consulta no compila ("el nombre de objeto dbo.Usuarios esta
       duplicado"). Se le pone alias a TODAS por igual: es mas parejo de
       leer y evita el caso borde de una tabla que se llame igual que la
       principal. */
    UPDATE @fk SET Alias = 'j' + CAST(id AS VARCHAR(10));

    /* ---- 3.4 las columnas de la tabla, en orden ---- */
    DECLARE @col TABLE (
        pos        INT,
        nombre     SYSNAME,
        es_pk      BIT,
        es_audit   BIT,
        nomcamp    VARCHAR(200),
        nomcamp1   VARCHAR(255),
        titulo     VARCHAR(100),
        estado     VARCHAR(2),
        visible    VARCHAR(2),
        filtro     VARCHAR(2)
    );

    /* Las de auditoria no van a la grilla: son ruido en pantalla. Quedan
       configuradas pero apagadas, y se prenden desde la pantalla si hacen
       falta. fecha_baja ademas no tiene ningun sentido ahi, porque `listar`
       filtra justamente por fecha_baja IS NULL. */
    INSERT INTO @col (pos, nombre, es_pk, es_audit)
    SELECT c.column_id,
           c.name,
           CASE WHEN EXISTS (SELECT 1
                             FROM sys.index_columns ic
                             JOIN sys.indexes i ON i.object_id = ic.object_id AND i.index_id = ic.index_id
                             WHERE ic.object_id = @objid AND ic.column_id = c.column_id AND i.is_primary_key = 1)
                THEN 1 ELSE 0 END,
           CASE WHEN c.name IN ('fecha_alta','codusu','fecha_modificacion',
                                'usuario_modificacion','fecha_baja','fecharegistro')
                THEN 1 ELSE 0 END
    FROM sys.columns c
    WHERE c.object_id = @objid;

    /* Si la tabla no tiene PK declarada -pasa con las vistas- la primera
       columna hace de clave para el ORDER BY. */
    IF NOT EXISTS (SELECT 1 FROM @col WHERE es_pk = 1)
        UPDATE @col SET es_pk = 1 WHERE pos = (SELECT MIN(pos) FROM @col);

    /* ---- 3.5 la expresion de cada columna ---- */
    UPDATE c
    SET nomcamp  = CASE
                     WHEN f.ColumnaBase IS NULL
                       THEN 'dbo.' + @NombreTabla + '.' + c.nombre
                     ELSE f.Alias + '.' + ISNULL(f.ColumnaMuestra, f.ColumnaRef)
                   END,
        /* nomcamp1 es SIEMPRE la columna de ESTA tabla, tambien en las FK:
           es la que usa el filtro para armar su WHERE. */
        nomcamp1 = c.nombre,
        titulo   = dbo.TituloDeColumna(c.nombre)
    FROM @col c
    LEFT JOIN @fk f ON f.ColumnaBase = c.nombre;

    /* ---- 3.6 que se ve y que no ----

       estado  = la columna se ve en la grilla
       visible = el campo se puede sacar/poner desde "Insertar Campos"

       La clave va con estado='SI' -tiene que viajar, es de donde sale el
       codigo de cada fila y es la columna del ORDER BY- y visible='NO',
       para que nadie la saque desde la pantalla y rompa la grilla. */
    UPDATE @col SET estado = 'SI', visible = 'SI', filtro = 'SI';
    UPDATE @col SET estado = 'NO', visible = 'SI', filtro = 'NO' WHERE es_audit = 1;
    UPDATE @col SET estado = 'SI', visible = 'NO', filtro = 'SI' WHERE es_pk = 1;

    /* Demasiadas columnas es tan ilegible como ninguna: productos tenia 48
       en la grilla. Las que pasan el limite entran apagadas. */
    ;WITH r AS (
        SELECT pos, ROW_NUMBER() OVER (ORDER BY es_pk DESC, pos) rn
        FROM @col WHERE estado = 'SI'
    )
    UPDATE c SET estado = 'NO'
    FROM @col c JOIN r ON r.pos = c.pos
    WHERE r.rn > @MaxColumnas;

    /* ---- 3.7 el FROM completo ----

       LEFT cuando la columna admite NULL, INNER cuando no. Es la diferencia
       entre ver todas las filas y perder en silencio las que no tienen ese
       dato cargado. */
    /* STRING_AGG y no la concatenacion con SELECT @x = @x + ...: esa forma
       depende del plan que elija el motor y con ORDER BY no esta garantizada.
       Aca el orden importa, porque los JOIN se leen de arriba hacia abajo. */
    DECLARE @Join NVARCHAR(MAX) = 'dbo.' + @NombreTabla;

    DECLARE @joins NVARCHAR(MAX) = (
        SELECT STRING_AGG(
                 CAST(CHAR(13) + CHAR(10) + '    '
                    + CASE WHEN EsNullable = 1 THEN 'LEFT JOIN ' ELSE 'INNER JOIN ' END
                    + 'dbo.' + TablaRef + ' AS ' + Alias
                    + ' ON ' + Alias + '.' + ColumnaRef
                    + ' = dbo.' + @NombreTabla + '.' + ColumnaBase AS NVARCHAR(MAX)), '')
               WITHIN GROUP (ORDER BY id)
        FROM @fk);

    SET @Join = @Join + ISNULL(@joins, '');

    /* ---- 3.8 escribir ---- */
    BEGIN TRY
        BEGIN TRANSACTION;

        IF @ya > 0 DELETE FROM dbo.campos WHERE codtab = @CodTab;

        /* La clave primero -es la que lleva orden=1- y el resto detras en el
           orden en que estan las columnas en la tabla. TODAS numeradas: si
           quedara alguna en NULL, las celdas y los titulos se descolocan. */
        INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
        SELECT c.nomcamp, c.nomcamp1, c.titulo, c.estado, c.visible, c.filtro,
               ROW_NUMBER() OVER (ORDER BY c.es_pk DESC, c.pos),
               @CodTab,
               'null'
        FROM @col c
        ORDER BY c.es_pk DESC, c.pos;

        /* El FROM va en UNA sola fila, la de codcamp mas bajo: `listar` hace
           WHERE camposjoin <> 'null' y espera un unico valor. */
        UPDATE dbo.campos
        SET camposjoin = @Join
        WHERE codcamp = (SELECT MIN(codcamp) FROM dbo.campos WHERE codtab = @CodTab);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    /* ---- 3.9 devolver como quedo ---- */
    SELECT @CodTab AS codtab, @NombreTabla AS nomtab,
           (SELECT COUNT(*) FROM dbo.campos WHERE codtab = @CodTab) AS campos,
           (SELECT COUNT(*) FROM dbo.campos WHERE codtab = @CodTab AND estado = 'SI') AS en_grilla,
           @Join AS camposjoin;
END;
GO

/* =========================================================================
   4. dbo.RepararOrdenCampos - ARREGLA LO QUE YA QUEDO ROTO

   No regenera nada: respeta las columnas y los titulos que ya estan, y solo
   pone en su lugar lo que hace falta para que la grilla cargue.

   @NombreTabla NULL = repara TODAS las que esten rotas.
   @Simular = 1 solo informa que haria, sin tocar nada.

   Lo que hace por cada tabla:
     - numera `orden` de 1 en adelante respetando el orden actual (codcamp),
       que es el que ya usan los titulos;
     - se asegura de que la fila con orden=1 tenga estado='SI', porque con
       SELECT DISTINCT la columna del ORDER BY tiene que estar en el SELECT;
     - si hay mas de un camposjoin, deja solo el de codcamp mas bajo.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.RepararOrdenCampos
    @NombreTabla VARCHAR(100) = NULL,
    @Simular     BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @r TABLE (codtab INT, nomtab VARCHAR(100), problema VARCHAR(200), accion VARCHAR(300));

    /* Las candidatas: las que no cumplen alguna de las reglas. */
    INSERT INTO @r (codtab, nomtab, problema)
    SELECT t.codtab, t.nomtab,
           CASE
             WHEN SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) = 0 THEN 'ninguna fila con orden=1'
             WHEN SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) > 1 THEN 'varias filas con orden=1'
             WHEN SUM(CASE WHEN ISNULL(c.camposjoin,'null') <> 'null' THEN 1 ELSE 0 END) > 1 THEN 'varios camposjoin'
             WHEN SUM(CASE WHEN c.orden IS NULL THEN 1 ELSE 0 END) > 0 THEN 'orden mezclado con NULL'
             ELSE NULL
           END
    FROM dbo.tabla t
    JOIN dbo.campos c ON c.codtab = t.codtab
    WHERE (@NombreTabla IS NULL OR t.nomtab = @NombreTabla)
    GROUP BY t.codtab, t.nomtab
    HAVING SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) <> 1
        OR SUM(CASE WHEN ISNULL(c.camposjoin,'null') <> 'null' THEN 1 ELSE 0 END) > 1
        OR SUM(CASE WHEN c.orden IS NULL THEN 1 ELSE 0 END) > 0;

    IF NOT EXISTS (SELECT 1 FROM @r)
    BEGIN
        SELECT 'No habia nada que reparar.' AS resultado;
        RETURN;
    END

    IF ISNULL(@Simular, 0) = 1
    BEGIN
        SELECT nomtab, problema, 'se numeraria orden 1..N respetando codcamp' AS accion FROM @r ORDER BY nomtab;
        RETURN;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        /* 4.1 numerar TODAS las filas de esas tablas, por codcamp, que es
               el orden con el que ya se venian mostrando los titulos. */
        ;WITH n AS (
            SELECT c.codcamp,
                   ROW_NUMBER() OVER (PARTITION BY c.codtab ORDER BY c.codcamp) AS rn
            FROM dbo.campos c
            WHERE c.codtab IN (SELECT codtab FROM @r)
        )
        UPDATE c SET orden = n.rn
        FROM dbo.campos c JOIN n ON n.codcamp = c.codcamp;

        /* 4.2 la fila que quedo con orden=1 TIENE que estar en la grilla.
               Si estaba apagada, se prende: sin eso, `select distinct ...
               order by <esa columna>` no compila. Queda con visible='NO'
               para que nadie la vuelva a apagar desde la pantalla. */
        UPDATE c
        SET estado = 'SI', visible = 'NO'
        FROM dbo.campos c
        WHERE c.codtab IN (SELECT codtab FROM @r)
          AND c.orden = 1
          AND ISNULL(c.estado,'NO') <> 'SI';

        /* 4.3 un solo camposjoin: el de codcamp mas bajo. */
        UPDATE c SET camposjoin = 'null'
        FROM dbo.campos c
        WHERE c.codtab IN (SELECT codtab FROM @r)
          AND ISNULL(c.camposjoin,'null') <> 'null'
          AND c.codcamp <> (SELECT MIN(c2.codcamp) FROM dbo.campos c2
                            WHERE c2.codtab = c.codtab AND ISNULL(c2.camposjoin,'null') <> 'null');

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT nomtab, problema, 'reparada' AS resultado FROM @r ORDER BY nomtab;
END;
GO

/* =========================================================================
   5. dbo.diagnosticar_grillas - EL SEMAFORO

   Una fila por grilla, diciendo si carga y por que no. Es lo que muestra la
   pantalla arriba de todo, y lo que conviene mirar despues de tocar
   cualquier cosa de dbo.campos.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.diagnosticar_grillas @NombreTabla VARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT t.codtab,
           t.nomtab,
           COUNT(c.codcamp)                                                AS campos,
           SUM(CASE WHEN c.estado = 'SI' THEN 1 ELSE 0 END)                AS en_grilla,
           SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END)                    AS con_orden_1,
           SUM(CASE WHEN c.orden IS NULL THEN 1 ELSE 0 END)                AS sin_orden,
           SUM(CASE WHEN ISNULL(c.camposjoin,'null') <> 'null' THEN 1 ELSE 0 END) AS con_join,

           /* El problema mas grave primero: el que impide que cargue. */
           CASE
             WHEN COUNT(c.codcamp) = 0                                                        THEN 'ROTA'
             WHEN SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) = 0                            THEN 'ROTA'
             WHEN SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) > 1                            THEN 'ROTA'
             WHEN SUM(CASE WHEN ISNULL(c.camposjoin,'null') <> 'null' THEN 1 ELSE 0 END) <> 1 THEN 'ROTA'
             WHEN SUM(CASE WHEN c.orden = 1 AND c.estado = 'SI' THEN 1 ELSE 0 END) = 0        THEN 'ROTA'
             WHEN SUM(CASE WHEN c.estado = 'SI' THEN 1 ELSE 0 END) = 0                        THEN 'ROTA'
             WHEN SUM(CASE WHEN c.orden IS NULL THEN 1 ELSE 0 END) > 0                        THEN 'RIESGO'
             ELSE 'OK'
           END AS estado_grilla,

           CASE
             WHEN COUNT(c.codcamp) = 0
               THEN 'No tiene ningún campo configurado.'
             WHEN SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) = 0
               THEN 'Ninguna fila tiene orden = 1, que es la columna del ORDER BY. Sin eso la consulta entera queda en NULL y la grilla no carga.'
             WHEN SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) > 1
               THEN 'Hay más de una fila con orden = 1. Tiene que ser una sola.'
             WHEN SUM(CASE WHEN ISNULL(c.camposjoin,'null') <> 'null' THEN 1 ELSE 0 END) = 0
               THEN 'Ninguna fila tiene el FROM cargado en camposjoin.'
             WHEN SUM(CASE WHEN ISNULL(c.camposjoin,'null') <> 'null' THEN 1 ELSE 0 END) > 1
               THEN 'Hay más de un camposjoin. Tiene que estar en una sola fila.'
             WHEN SUM(CASE WHEN c.orden = 1 AND c.estado = 'SI' THEN 1 ELSE 0 END) = 0
               THEN 'La columna con orden = 1 está apagada. Con SELECT DISTINCT, la columna del ORDER BY tiene que estar también en el SELECT.'
             WHEN SUM(CASE WHEN c.estado = 'SI' THEN 1 ELSE 0 END) = 0
               THEN 'No hay ninguna columna encendida: la grilla saldría sin columnas.'
             WHEN SUM(CASE WHEN c.orden IS NULL THEN 1 ELSE 0 END) > 0
               THEN 'Hay filas sin orden mezcladas con filas numeradas. Los NULL ordenan primero, así que los títulos y las celdas pueden salir descolocados.'
             ELSE 'Configuración correcta.'
           END AS detalle
    FROM dbo.tabla t
    LEFT JOIN dbo.campos c ON c.codtab = t.codtab
    WHERE (@NombreTabla IS NULL OR t.nomtab = @NombreTabla)
    GROUP BY t.codtab, t.nomtab
    ORDER BY CASE WHEN SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) <> 1 THEN 0 ELSE 1 END, t.nomtab;
END;
GO

/* =========================================================================
   6. dbo.buscar_campos_tabla - los campos de UNA grilla, para la pantalla
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_campos_tabla @NombreTabla VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @codtab INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = @NombreTabla ORDER BY codtab);

    IF @codtab IS NULL
        THROW 50001, N'Esa tabla no está registrada en dbo.tabla.', 1;

    SELECT c.codcamp, c.nomcamp, c.nomcamp1, c.nomcampver,
           ISNULL(c.estado,  'NO') AS estado,
           ISNULL(c.visible, 'NO') AS visible,
           ISNULL(c.filtro,  'NO') AS filtro,
           c.orden,
           CASE WHEN ISNULL(c.camposjoin,'null') <> 'null' THEN 1 ELSE 0 END AS tiene_join
    FROM dbo.campos c
    WHERE c.codtab = @codtab
    ORDER BY CASE WHEN c.orden IS NULL THEN 1 ELSE 0 END, c.orden, c.codcamp;

    /* El FROM, que se edita aparte: es uno solo para toda la grilla. */
    SELECT TOP 1 c.codcamp, c.camposjoin
    FROM dbo.campos c
    WHERE c.codtab = @codtab AND ISNULL(c.camposjoin,'null') <> 'null'
    ORDER BY c.codcamp;
END;
GO

/* =========================================================================
   7. dbo.GuardarCamposTabla - lo que escribe la pantalla

   Recibe las filas EN EL ORDEN EN QUE QUEDARON despues de arrastrarlas, y
   de ese orden sale `orden`: 1, 2, 3... No se le pide al usuario que
   escriba un numero, se lo deduce de como dejo la lista.

   Valida ANTES de escribir. Una grilla se rompe en silencio y se descubre
   recien cuando alguien entra a la pantalla, asi que conviene no dejar
   guardar una configuracion que no carga.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarCamposTabla
    @NombreTabla VARCHAR(100),
    @lineas      NVARCHAR(MAX),
    @camposjoin  NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);

    DECLARE @codtab INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = @NombreTabla ORDER BY codtab);
    IF @codtab IS NULL
        THROW 50001, N'Esa tabla no está registrada en dbo.tabla.', 1;

    IF ISJSON(@lineas) <> 1
        THROW 50001, N'La lista de campos llegó mal armada.', 1;

    DECLARE @l TABLE (
        codcamp    INT,
        posicion   INT,
        nomcampver VARCHAR(100),
        estado     VARCHAR(2),
        visible    VARCHAR(2),
        filtro     VARCHAR(2)
    );

    INSERT INTO @l (codcamp, posicion, nomcampver, estado, visible, filtro)
    SELECT codcamp, posicion,
           NULLIF(LTRIM(RTRIM(nomcampver)), ''),
           CASE WHEN UPPER(estado)  = 'SI' THEN 'SI' ELSE 'NO' END,
           CASE WHEN UPPER(visible) = 'SI' THEN 'SI' ELSE 'NO' END,
           CASE WHEN UPPER(filtro)  = 'SI' THEN 'SI' ELSE 'NO' END
    FROM OPENJSON(@lineas)
    WITH (codcamp    INT          '$.codcamp',
          posicion   INT          '$.posicion',
          nomcampver VARCHAR(100) '$.nomcampver',
          estado     VARCHAR(2)   '$.estado',
          visible    VARCHAR(2)   '$.visible',
          filtro     VARCHAR(2)   '$.filtro');

    IF NOT EXISTS (SELECT 1 FROM @l)
        THROW 50001, N'No llegó ningún campo.', 1;

    /* Que todas las filas sean de ESTA grilla. */
    IF EXISTS (SELECT 1 FROM @l l
               WHERE NOT EXISTS (SELECT 1 FROM dbo.campos c
                                 WHERE c.codcamp = l.codcamp AND c.codtab = @codtab))
        THROW 50001, N'Llegaron campos que no son de esta grilla.', 1;

    /* Que no falte ninguna: si se guardara una lista incompleta, las que
       faltan quedarian con el orden viejo y se mezclarian con las nuevas. */
    IF (SELECT COUNT(*) FROM @l) <> (SELECT COUNT(*) FROM dbo.campos WHERE codtab = @codtab)
        THROW 50001, N'La lista de campos está incompleta. Recargá la pantalla y volvé a intentar.', 1;

    /* ---- LAS VALIDACIONES QUE EVITAN ROMPER LA GRILLA ---- */

    IF NOT EXISTS (SELECT 1 FROM @l WHERE posicion = 1)
        THROW 50001, N'Falta la primera columna: alguna tiene que quedar en la posición 1.', 1;

    IF (SELECT COUNT(*) FROM @l WHERE posicion = 1) > 1
        THROW 50001, N'Hay más de una columna en la posición 1.', 1;

    /* La primera columna ES la del ORDER BY, asi que tiene que estar
       encendida. Este es el error que dejo 18 grillas sin cargar. */
    IF EXISTS (SELECT 1 FROM @l WHERE posicion = 1 AND estado <> 'SI')
    BEGIN
        SET @msg = N'La primera columna es la que ordena la grilla, así que no puede estar apagada. '
                 + N'Prendéla, o subí otra columna a la posición 1.';
        THROW 50001, @msg, 1;
    END

    IF NOT EXISTS (SELECT 1 FROM @l WHERE estado = 'SI')
        THROW 50001, N'Tenés que dejar al menos una columna encendida, o la grilla sale sin columnas.', 1;

    /* Posiciones sin huecos ni repetidas: es lo que garantiza que los
       titulos y las celdas salgan en el mismo orden. */
    IF EXISTS (SELECT posicion FROM @l GROUP BY posicion HAVING COUNT(*) > 1)
        THROW 50001, N'Hay dos columnas en la misma posición.', 1;

    IF (SELECT MAX(posicion) FROM @l) <> (SELECT COUNT(*) FROM @l)
        THROW 50001, N'Las posiciones tienen huecos. Recargá la pantalla y volvé a intentar.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE c
        SET orden      = l.posicion,
            nomcampver = ISNULL(l.nomcampver, c.nomcampver),
            estado     = l.estado,
            visible    = l.visible,
            filtro     = l.filtro
        FROM dbo.campos c
        JOIN @l l ON l.codcamp = c.codcamp
        WHERE c.codtab = @codtab;

        /* El FROM, si vino. Va SIEMPRE en la fila de codcamp mas bajo, y se
           limpia de las demas: `listar` espera un unico valor. */
        IF @camposjoin IS NOT NULL AND LTRIM(RTRIM(@camposjoin)) <> ''
        BEGIN
            UPDATE dbo.campos SET camposjoin = 'null' WHERE codtab = @codtab;

            UPDATE dbo.campos
            SET camposjoin = @camposjoin
            WHERE codcamp = (SELECT MIN(codcamp) FROM dbo.campos WHERE codtab = @codtab);
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    EXEC dbo.diagnosticar_grillas @NombreTabla;
END;
GO

/* =========================================================================
   8. EL MENU: la pantalla dentro de Configuracion (codmod 6)

   SOLO Administrador. Desde aca se puede dejar sin listado a cualquier
   modulo del sistema: no es una pantalla para el mostrador.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 6 AND nomsubmod = 'Configuracion de Grillas')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (6, 'Configuracion de Grillas', 'Que columnas muestra cada listado y en que orden', '../campos/');
GO

DECLARE @cs INT = (SELECT TOP 1 codsubmod FROM dbo.Submodulos
                   WHERE codmod = 6 AND nomsubmod = 'Configuracion de Grillas' ORDER BY codsubmod);

INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT 1, @cs, p.codper, 'SI'
FROM dbo.Permisos p
WHERE p.nomper IN ('Ver','Guardar','Actualizar')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = 1 AND pr.codsubmod = @cs AND pr.codper = p.codper);

PRINT 'Submodulo Configuracion de Grillas y permisos al dia.';
GO

/* =========================================================================
   9. COMPROBACION Y REPARACION

   Primero se mira que hay, despues se repara, despues se vuelve a mirar.
   ========================================================================= */
PRINT '--- ANTES: como esta cada grilla ---';
EXEC dbo.diagnosticar_grillas;
GO

PRINT '--- que se repararia (simulacion) ---';
EXEC dbo.RepararOrdenCampos @Simular = 1;
GO

PRINT '--- reparando ---';
EXEC dbo.RepararOrdenCampos;
GO

PRINT '--- DESPUES: tendria que estar todo en OK ---';
EXEC dbo.diagnosticar_grillas;
GO
