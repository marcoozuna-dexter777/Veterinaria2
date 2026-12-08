/* ===========================================================================
   PUNTO 3 DEL MODULO DE CONTABILIDAD: LOS ASIENTOS (EL LIBRO DIARIO)

   ===========================================================================
   UNA CORRECCION AL ORDEN QUE YO MISMO PROPUSE
   ===========================================================================

   En contabilidad-que-falta.md puse "Ejercicios y bloqueo de periodos" como
   punto 5, despues de los asientos. Estaba mal y se ve al escribir esto: el
   numero de asiento es CORRELATIVO POR EJERCICIO, y la fecha tiene que caer
   en un periodo abierto. Sin ejercicios no hay contra que numerar ni contra
   que validar.

   Hacerlo despues significaria renumerar los asientos ya cargados, que es
   justo lo que un Libro Diario no permite. Asi que los ejercicios vienen
   aca, en el mismo script.

   ===========================================================================
   LA REGLA QUE DEFINE TODO LO DEMAS: UN ASIENTO NO SE EDITA NI SE BORRA
   ===========================================================================

   La Ley 1034/83 del Comerciante, en su articulo 77, prohibe expresamente
   alterar el orden de los asientos, dejar blancos, hacer interlineaciones,
   raspaduras o enmiendas, y tachar asiento alguno. Un Libro Diario que se
   puede editar no es un Libro Diario.

   Asi que en este sistema:

     - GuardarAsiento solo INSERTA. No hay "editar asiento", ni para
       corregirle el concepto.
     - Para corregir se hace el ASIENTO CONTRARIO (dbo.AnularAsiento) y
       despues el correcto. Los dos quedan a la vista, que es como tiene que
       ser: el libro cuenta lo que paso, incluido el error.
     - La numeracion la da el servidor y es corrida por ejercicio. Nadie la
       escribe.

   Esto no es rigidez por gusto: es lo que hace que el libro sirva como
   prueba. Y es la razon por la que el punto 4 -los asientos automaticos-
   va a generar un contra-asiento cada vez que se anule una venta, en vez de
   borrar el asiento original.

   ===========================================================================
   NECESITA: conexion/plan_cuentas.sql y conexion/config_contable.sql
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Plan_Cuentas') IS NULL
BEGIN
    PRINT 'ERROR: falta dbo.Plan_Cuentas. Corre antes conexion/plan_cuentas.sql.';
    THROW 53000, 'Falta el plan de cuentas. No se creo nada.', 1;
END
GO


/* ===========================================================================
   LOTE 1 - LOS EJERCICIOS

   Un ejercicio es el ano contable. Todo asiento pertenece a uno.

   EL BLOQUEO DE PERIODOS ES UNA FECHA, NO UNA TABLA DE MESES. Se guarda
   "bloqueado_hasta": despues de declarar el IVA de octubre se pone
   31/10/2026 y nadie puede volver a cargar nada con fecha de octubre o
   antes. Una tabla de periodos mensuales daria lo mismo con doce veces mas
   piezas; una fecha se entiende de un vistazo y es imposible dejarla a
   medias (no se puede bloquear octubre y dejar septiembre abierto, que
   ademas no tendria sentido).
   =========================================================================== */
IF OBJECT_ID('dbo.Ejercicios') IS NULL
BEGIN
    CREATE TABLE dbo.Ejercicios (
        codigo_ejercicio     INT IDENTITY(1,1) NOT NULL,
        nombre               VARCHAR(40)  NOT NULL,
        fecha_desde          DATE         NOT NULL,
        fecha_hasta          DATE         NOT NULL,
        estado               VARCHAR(10)  NOT NULL CONSTRAINT DF_Ejer_estado DEFAULT ('ABIERTO'),

        /* Hasta que fecha esta cerrado para cargar. NULL = nada bloqueado. */
        bloqueado_hasta      DATE         NULL,

        /* El ultimo numero de asiento usado. Se incrementa con un UPDATE
           atomico y no con un MAX(numero)+1: con dos usuarios guardando a
           la vez, el MAX le da el mismo numero a los dos y el libro queda
           con un numero repetido. */
        ultimo_numero        INT          NOT NULL CONSTRAINT DF_Ejer_ultnum DEFAULT (0),

        fecha_cierre         DATETIME     NULL,
        codusu               INT          NULL,
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_Ejer_alta DEFAULT (SYSDATETIME()),
        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,

        CONSTRAINT PK_Ejercicios PRIMARY KEY (codigo_ejercicio),
        CONSTRAINT UQ_Ejercicios_nombre UNIQUE (nombre),
        CONSTRAINT CK_Ejercicios_estado CHECK (estado IN ('ABIERTO','CERRADO')),
        CONSTRAINT CK_Ejercicios_fechas CHECK (fecha_hasta > fecha_desde)
    );
    PRINT 'Tabla dbo.Ejercicios creada.';
END
ELSE PRINT 'dbo.Ejercicios ya existia.';
GO

/* ===========================================================================
   LOTE 2 - LOS ASIENTOS
   =========================================================================== */
IF OBJECT_ID('dbo.Asientos') IS NULL
BEGIN
    CREATE TABLE dbo.Asientos (
        codigo_asiento       INT IDENTITY(1,1) NOT NULL,
        codigo_ejercicio     INT          NOT NULL,

        /* Correlativo POR EJERCICIO. Lo da el servidor. */
        numero               INT          NOT NULL,

        fecha                DATE         NOT NULL,

        /* De donde salio. DIARIO es el que carga una persona a mano; el
           resto los va a generar el punto 4 y sirven para filtrar el libro
           y para saber que no se tocan a mano. */
        tipo                 VARCHAR(20)  NOT NULL,

        concepto             VARCHAR(255) NOT NULL,

        /* Que documento lo origino, para poder ir del asiento a la venta y
           al reves. Es lo que necesita la anulacion para saber que revertir
           y lo que evita que el punto 4 genere dos veces el mismo asiento. */
        origen_modulo        VARCHAR(30)  NULL,
        origen_codigo        INT          NULL,

        /* Totales desnormalizados. Se guardan porque listar el libro
           sumando el detalle de cada asiento es una consulta por fila, y
           porque permiten comprobar sin abrir el asiento que debe = haber.
           Los escribe SOLO el procedimiento, nunca a mano. */
        total_debe           DECIMAL(18,4) NOT NULL CONSTRAINT DF_Asi_debe  DEFAULT (0),
        total_haber          DECIMAL(18,4) NOT NULL CONSTRAINT DF_Asi_haber DEFAULT (0),

        anulado              CHAR(2)      NOT NULL CONSTRAINT DF_Asi_anul DEFAULT ('NO'),
        /* Si este asiento ES el reverso de otro, cual. Y si este asiento
           FUE revertido, el reverso apunta a el. Un solo campo alcanza
           porque la relacion es uno a uno. */
        codigo_asiento_revertido INT      NULL,

        codusu               INT          NULL,
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_Asi_alta DEFAULT (SYSDATETIME()),

        CONSTRAINT PK_Asientos PRIMARY KEY (codigo_asiento),
        CONSTRAINT UQ_Asientos_numero UNIQUE (codigo_ejercicio, numero),
        CONSTRAINT FK_Asientos_ejercicio FOREIGN KEY (codigo_ejercicio)
            REFERENCES dbo.Ejercicios (codigo_ejercicio),
        CONSTRAINT FK_Asientos_revertido FOREIGN KEY (codigo_asiento_revertido)
            REFERENCES dbo.Asientos (codigo_asiento),
        CONSTRAINT CK_Asientos_anulado CHECK (anulado IN ('SI','NO')),
        CONSTRAINT CK_Asientos_tipo CHECK (tipo IN
            ('APERTURA','DIARIO','VENTA','COMPRA','COBRO','PAGO','AJUSTE','CIERRE','REVERSO')),
        /* La igualdad debe = haber se valida en el procedimiento, pero
           ademas queda escrita aca: asi ninguna carga directa por SQL
           puede dejar un asiento descuadrado. */
        CONSTRAINT CK_Asientos_cuadra CHECK (total_debe = total_haber),
        CONSTRAINT CK_Asientos_positivo CHECK (total_debe > 0)
    );

    CREATE INDEX IX_Asientos_fecha  ON dbo.Asientos (fecha);
    CREATE INDEX IX_Asientos_origen ON dbo.Asientos (origen_modulo, origen_codigo);
    PRINT 'Tabla dbo.Asientos creada.';
END
ELSE PRINT 'dbo.Asientos ya existia.';
GO


/* ===========================================================================
   LOTE 3 - EL DETALLE
   =========================================================================== */
IF OBJECT_ID('dbo.Asientos_Detalle') IS NULL
BEGIN
    CREATE TABLE dbo.Asientos_Detalle (
        codigo_detalle       INT IDENTITY(1,1) NOT NULL,
        codigo_asiento       INT          NOT NULL,
        linea                INT          NOT NULL,
        codigo_cuenta        INT          NOT NULL,
        debe                 DECIMAL(18,4) NOT NULL CONSTRAINT DF_AsiDet_debe  DEFAULT (0),
        haber                DECIMAL(18,4) NOT NULL CONSTRAINT DF_AsiDet_haber DEFAULT (0),
        concepto             VARCHAR(255) NULL,

        CONSTRAINT PK_Asientos_Detalle PRIMARY KEY (codigo_detalle),
        CONSTRAINT UQ_Asientos_Detalle_linea UNIQUE (codigo_asiento, linea),
        CONSTRAINT FK_AsiDet_asiento FOREIGN KEY (codigo_asiento)
            REFERENCES dbo.Asientos (codigo_asiento),
        CONSTRAINT FK_AsiDet_cuenta FOREIGN KEY (codigo_cuenta)
            REFERENCES dbo.Plan_Cuentas (codigo_cuenta),

        CONSTRAINT CK_AsiDet_no_negativo CHECK (debe >= 0 AND haber >= 0),
        /* Una linea es del debe O del haber, nunca de los dos: una linea
           con 1000 en los dos lados suma igual en los totales y no dice
           nada. */
        CONSTRAINT CK_AsiDet_un_lado CHECK (NOT (debe > 0 AND haber > 0)),
        /* Y nunca de ninguno: una linea en cero es un renglon vacio en el
           libro, que es justo lo que la ley no permite. */
        CONSTRAINT CK_AsiDet_no_vacia CHECK (debe > 0 OR haber > 0)
    );

    CREATE INDEX IX_AsiDet_cuenta  ON dbo.Asientos_Detalle (codigo_cuenta);
    CREATE INDEX IX_AsiDet_asiento ON dbo.Asientos_Detalle (codigo_asiento);
    PRINT 'Tabla dbo.Asientos_Detalle creada.';
END
ELSE PRINT 'dbo.Asientos_Detalle ya existia.';
GO


/* ===========================================================================
   LOTE 4 - ABRIR UN EJERCICIO

   No se permiten ejercicios que se pisen: un asiento con fecha 15/03 tiene
   que pertenecer a uno solo, sin ambiguedad.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.GuardarEjercicio
    @codigo_ejercicio INT         = NULL,
    @nombre           VARCHAR(40),
    @fecha_desde      DATE,
    @fecha_hasta      DATE,
    @bloqueado_hasta  DATE        = NULL,
    @codusu           INT         = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombre = LTRIM(RTRIM(@nombre));
    IF @codigo_ejercicio = 0 SET @codigo_ejercicio = NULL;

    IF @nombre = ''              THROW 53010, 'El ejercicio necesita un nombre.', 1;
    IF @fecha_hasta <= @fecha_desde
                                 THROW 53011, 'La fecha de cierre tiene que ser posterior a la de inicio.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Ejercicios
                WHERE nombre = @nombre
                  AND (@codigo_ejercicio IS NULL OR codigo_ejercicio <> @codigo_ejercicio))
        THROW 53012, 'Ya hay un ejercicio con ese nombre.', 1;

    /* Dos rangos se pisan si cada uno empieza antes de que termine el otro. */
    IF EXISTS (SELECT 1 FROM dbo.Ejercicios
                WHERE (@codigo_ejercicio IS NULL OR codigo_ejercicio <> @codigo_ejercicio)
                  AND fecha_desde <= @fecha_hasta
                  AND fecha_hasta >= @fecha_desde)
        THROW 53013, 'Ese periodo se pisa con otro ejercicio ya cargado.', 1;

    IF @bloqueado_hasta IS NOT NULL
       AND (@bloqueado_hasta < @fecha_desde OR @bloqueado_hasta > @fecha_hasta)
        THROW 53014, 'La fecha de bloqueo tiene que caer dentro del ejercicio.', 1;

    IF @codigo_ejercicio IS NULL
    BEGIN
        INSERT INTO dbo.Ejercicios (nombre, fecha_desde, fecha_hasta, bloqueado_hasta, codusu)
        VALUES (@nombre, @fecha_desde, @fecha_hasta, @bloqueado_hasta, @codusu);
        SELECT codigo_ejercicio = CAST(SCOPE_IDENTITY() AS INT);
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM dbo.Ejercicios WHERE codigo_ejercicio = @codigo_ejercicio AND estado = 'CERRADO')
        THROW 53015, 'El ejercicio esta cerrado: no se le pueden cambiar las fechas.', 1;

    /* Mover el inicio o el fin dejando asientos afuera partiria el libro. */
    IF EXISTS (SELECT 1 FROM dbo.Asientos
                WHERE codigo_ejercicio = @codigo_ejercicio
                  AND (fecha < @fecha_desde OR fecha > @fecha_hasta))
        THROW 53016, 'Hay asientos con fecha fuera del periodo nuevo. Primero hay que resolverlos.', 1;

    UPDATE dbo.Ejercicios
       SET nombre = @nombre, fecha_desde = @fecha_desde, fecha_hasta = @fecha_hasta,
           bloqueado_hasta = @bloqueado_hasta,
           fecha_modificacion = SYSDATETIME(), usuario_modificacion = @codusu
     WHERE codigo_ejercicio = @codigo_ejercicio;

    SELECT codigo_ejercicio = @codigo_ejercicio;
END;
GO

/* ===========================================================================
   LOTE 5 - GRABAR UN ASIENTO

   El detalle llega como JSON, que es lo mas simple de armar desde PHP:

     [{"cuenta":12,"debe":110000,"haber":0,"concepto":"Venta 001-001-0000123"},
      {"cuenta":40,"debe":0,"haber":100000},
      {"cuenta":55,"debe":0,"haber":10000}]

   "cuenta" es el codigo_cuenta de dbo.Plan_Cuentas, no el codigo de texto:
   el codigo de texto lo puede cambiar el contador y el numero no.

   LO QUE SE RECHAZA, Y POR QUE:
     - sin ejercicio abierto para esa fecha
     - fecha dentro de un periodo ya bloqueado
     - menos de dos lineas: un asiento de una linea no puede cuadrar
     - una cuenta que no existe, no es imputable o esta dada de baja
     - una linea con importe en el debe Y en el haber, o en ninguno
     - debe distinto de haber
     - un asiento automatico repetido (mismo origen_modulo + origen_codigo)

   LA IGUALDAD SE COMPRUEBA SOBRE LOS DECIMALES, NO SOBRE FLOTANTES. Todo
   entra como DECIMAL(18,4). Comparar sumas en coma flotante da diferencias
   de centesimos que no existen, y un asiento rechazado por 0,0000001 es
   imposible de entender para el que lo esta cargando.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.GuardarAsiento
    @fecha          DATE,
    @tipo           VARCHAR(20)  = 'DIARIO',
    @concepto       VARCHAR(255),
    @detalle_json   NVARCHAR(MAX),
    @origen_modulo  VARCHAR(30)  = NULL,
    @origen_codigo  INT          = NULL,
    @codusu         INT          = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @concepto = LTRIM(RTRIM(@concepto));
    IF @concepto = '' THROW 53020, 'El asiento necesita un concepto.', 1;

    IF @tipo NOT IN ('APERTURA','DIARIO','VENTA','COMPRA','COBRO','PAGO','AJUSTE','CIERRE','REVERSO')
        THROW 53021, 'Tipo de asiento desconocido.', 1;

    /* ---- El ejercicio ---- */
    DECLARE @ejer INT, @bloq DATE, @estado VARCHAR(10);

    SELECT TOP 1 @ejer = codigo_ejercicio, @bloq = bloqueado_hasta, @estado = estado
      FROM dbo.Ejercicios
     WHERE @fecha BETWEEN fecha_desde AND fecha_hasta;

    IF @ejer IS NULL
        THROW 53022, 'No hay ningun ejercicio contable que incluya esa fecha. Hay que crearlo primero.', 1;

    IF @estado = 'CERRADO'
        THROW 53023, 'El ejercicio de esa fecha esta cerrado.', 1;

    IF @bloq IS NOT NULL AND @fecha <= @bloq
        THROW 53024, 'Ese periodo ya esta cerrado para cargar. La fecha tiene que ser posterior al bloqueo.', 1;

    /* ---- Que el automatico no se duplique ---- */
    IF @origen_modulo IS NOT NULL AND @origen_codigo IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.Asientos
                    WHERE origen_modulo = @origen_modulo
                      AND origen_codigo = @origen_codigo
                      AND anulado = 'NO')
        THROW 53025, 'Ese documento ya tiene un asiento generado.', 1;

    /* ---- El detalle ---- */
    DECLARE @lineas TABLE (linea INT IDENTITY(1,1), cuenta INT,
                           debe DECIMAL(18,4), haber DECIMAL(18,4), concepto VARCHAR(255));

    BEGIN TRY
        INSERT INTO @lineas (cuenta, debe, haber, concepto)
        SELECT j.cuenta, ISNULL(j.debe, 0), ISNULL(j.haber, 0), j.concepto
        FROM OPENJSON(@detalle_json)
             WITH (cuenta   INT            '$.cuenta',
                   debe     DECIMAL(18,4)  '$.debe',
                   haber    DECIMAL(18,4)  '$.haber',
                   concepto VARCHAR(255)   '$.concepto') j;
    END TRY
    BEGIN CATCH
        THROW 53026, 'El detalle del asiento no se pudo leer.', 1;
    END CATCH

    DECLARE @n INT = (SELECT COUNT(*) FROM @lineas);
    IF @n < 2 THROW 53027, 'Un asiento necesita por lo menos dos lineas.', 1;

    IF EXISTS (SELECT 1 FROM @lineas WHERE debe < 0 OR haber < 0)
        THROW 53028, 'No puede haber importes negativos. Para restar se usa el otro lado del asiento.', 1;

    IF EXISTS (SELECT 1 FROM @lineas WHERE debe > 0 AND haber > 0)
        THROW 53029, 'Hay una linea con importe en el debe y en el haber a la vez.', 1;

    IF EXISTS (SELECT 1 FROM @lineas WHERE debe = 0 AND haber = 0)
        THROW 53030, 'Hay una linea sin importe.', 1;

    DECLARE @mala VARCHAR(400);

    SELECT TOP 1 @mala = ISNULL(p.codigo + ' ' + p.nombre, 'codigo ' + CAST(l.cuenta AS varchar(10)))
      FROM @lineas l
      LEFT JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = l.cuenta
     WHERE p.codigo_cuenta IS NULL OR p.imputable <> 'SI' OR p.fecha_baja IS NOT NULL;

    IF @mala IS NOT NULL
        THROW 53031, 'Hay una cuenta que no puede recibir asientos. Tiene que ser imputable y estar activa.', 1;

    DECLARE @debe DECIMAL(18,4)  = (SELECT SUM(debe)  FROM @lineas);
    DECLARE @haber DECIMAL(18,4) = (SELECT SUM(haber) FROM @lineas);

    IF @debe <> @haber
        THROW 53032, 'El asiento no cuadra: el debe y el haber tienen que dar lo mismo.', 1;

    IF @debe <= 0
        THROW 53033, 'El asiento suma cero.', 1;

    /* ---- Grabar ---- */
    BEGIN TRANSACTION;

    /* El numero sale de un UPDATE atomico sobre la fila del ejercicio y no
       de un MAX(numero)+1: con dos usuarios guardando al mismo tiempo el
       MAX le daria el mismo numero a los dos y el UNIQUE haria fallar a uno
       despues de haber hecho todo el trabajo.

       La forma "SET @var = columna = columna + 1" incrementa y devuelve en
       la MISMA operacion, con la fila bloqueada. Se usa esta y no un
       OUTPUT INTO porque AnularAsiento llama a este procedimiento con
       INSERT ... EXEC, y ahi un OUTPUT INTO puede ser rechazado. */
    DECLARE @nro INT;

    UPDATE dbo.Ejercicios
       SET @nro = ultimo_numero = ultimo_numero + 1
     WHERE codigo_ejercicio = @ejer;

    INSERT INTO dbo.Asientos (codigo_ejercicio, numero, fecha, tipo, concepto,
                              origen_modulo, origen_codigo, total_debe, total_haber, codusu)
    VALUES (@ejer, @nro, @fecha, @tipo, @concepto,
            @origen_modulo, @origen_codigo, @debe, @haber, @codusu);

    DECLARE @id INT = CAST(SCOPE_IDENTITY() AS INT);

    INSERT INTO dbo.Asientos_Detalle (codigo_asiento, linea, codigo_cuenta, debe, haber, concepto)
    SELECT @id, l.linea, l.cuenta, l.debe, l.haber, NULLIF(LTRIM(RTRIM(ISNULL(l.concepto,''))), '')
    FROM   @lineas l
    ORDER  BY l.linea;

    COMMIT TRANSACTION;

    SELECT codigo_asiento = @id, numero = @nro, codigo_ejercicio = @ejer,
           total_debe = @debe, total_haber = @haber;
END;
GO


/* ===========================================================================
   LOTE 6 - ANULAR = HACER EL ASIENTO CONTRARIO

   No se borra nada y no se edita nada. Se crea un asiento nuevo con el debe
   y el haber dados vuelta, y los dos quedan a la vista. Es lo que pide el
   articulo 77 de la Ley 1034 y, de paso, es lo unico que deja entender
   despues que paso.

   El reverso lleva la FECHA QUE SE LE DE, no la del asiento original: si el
   original es de un periodo ya bloqueado, el reverso va en el periodo
   abierto. Corregir septiembre en noviembre es correcto; volver a tocar
   septiembre despues de haberlo declarado, no.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.AnularAsiento
    @codigo_asiento INT,
    @fecha          DATE         = NULL,   -- NULL = hoy
    @motivo         VARCHAR(200) = NULL,
    @codusu         INT          = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @orig_fecha DATE, @orig_num INT, @orig_concepto VARCHAR(255),
            @orig_anulado CHAR(2), @orig_tipo VARCHAR(20);

    SELECT @orig_fecha = fecha, @orig_num = numero, @orig_concepto = concepto,
           @orig_anulado = anulado, @orig_tipo = tipo
      FROM dbo.Asientos WHERE codigo_asiento = @codigo_asiento;

    IF @orig_fecha IS NULL THROW 53040, 'Ese asiento no existe.', 1;
    IF @orig_anulado = 'SI' THROW 53041, 'Ese asiento ya estaba anulado.', 1;
    IF @orig_tipo = 'REVERSO' THROW 53042, 'No se anula un asiento de reverso: anula el original.', 1;

    IF @fecha IS NULL SET @fecha = CAST(SYSDATETIME() AS DATE);

    /* El reverso se arma dando vuelta el detalle y se graba con el mismo
       procedimiento de siempre, asi pasa por TODAS las validaciones: fecha
       en ejercicio abierto, periodo no bloqueado, cuentas vigentes. Si una
       cuenta del asiento original se dio de baja despues, esto lo va a
       rechazar, y esta bien que lo haga: hay que reactivarla para poder
       revertir. */
    DECLARE @json NVARCHAR(MAX) =
        (SELECT codigo_cuenta AS cuenta,
                haber         AS debe,      -- dados vuelta a proposito
                debe          AS haber,
                concepto
           FROM dbo.Asientos_Detalle
          WHERE codigo_asiento = @codigo_asiento
          ORDER BY linea
            FOR JSON PATH);

    DECLARE @concepto VARCHAR(255) =
        LEFT('Anula asiento ' + CAST(@orig_num AS varchar(12))
             + ' del ' + CONVERT(varchar(10), @orig_fecha, 103)
             + ISNULL(' - ' + NULLIF(LTRIM(RTRIM(@motivo)), ''), ''), 255);

    BEGIN TRANSACTION;

    DECLARE @r TABLE (codigo_asiento INT, numero INT, codigo_ejercicio INT,
                      total_debe DECIMAL(18,4), total_haber DECIMAL(18,4));

    INSERT INTO @r
    EXEC dbo.GuardarAsiento
            @fecha         = @fecha,
            @tipo          = 'REVERSO',
            @concepto      = @concepto,
            @detalle_json  = @json,
            @origen_modulo = NULL,
            @origen_codigo = NULL,
            @codusu        = @codusu;

    DECLARE @nuevo INT = (SELECT TOP 1 codigo_asiento FROM @r);

    UPDATE dbo.Asientos SET anulado = 'SI' WHERE codigo_asiento = @codigo_asiento;
    UPDATE dbo.Asientos SET codigo_asiento_revertido = @codigo_asiento WHERE codigo_asiento = @nuevo;

    COMMIT TRANSACTION;

    SELECT codigo_asiento = @nuevo, numero = (SELECT TOP 1 numero FROM @r);
END;
GO

/* ===========================================================================
   LOTE 7 - LEER EL LIBRO DIARIO
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.buscar_asientos
    @desde       DATE        = NULL,
    @hasta       DATE        = NULL,
    @tipo        VARCHAR(20) = NULL,
    @ver_anulados CHAR(2)    = 'SI',
    @texto       VARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    /* Las anuladas se MUESTRAN por defecto, con su marca. Un Libro Diario
       que saltea numeros no cuadra, y el que lo lee tiene que poder ver que
       un asiento se anulo y con cual. Es la misma decision que se tomo en
       vw_libro_ventas con las ventas anuladas. */
    SELECT  a.codigo_asiento, a.numero, a.fecha, a.tipo, a.concepto,
            a.total_debe, a.total_haber, a.anulado,
            a.origen_modulo, a.origen_codigo,
            ejercicio = e.nombre,
            /* Si este asiento fue anulado, con que asiento. Si este ES un
               reverso, de cual. */
            revierte_a = r.numero,
            anulado_por = (SELECT TOP 1 x.numero FROM dbo.Asientos x
                            WHERE x.codigo_asiento_revertido = a.codigo_asiento),
            lineas = (SELECT COUNT(*) FROM dbo.Asientos_Detalle d
                       WHERE d.codigo_asiento = a.codigo_asiento)
    FROM    dbo.Asientos a
    JOIN    dbo.Ejercicios e ON e.codigo_ejercicio = a.codigo_ejercicio
    LEFT JOIN dbo.Asientos r ON r.codigo_asiento = a.codigo_asiento_revertido
    WHERE   (@desde IS NULL OR a.fecha >= @desde)
      AND   (@hasta IS NULL OR a.fecha <= @hasta)
      AND   (@tipo  IS NULL OR @tipo = '' OR a.tipo = @tipo)
      AND   (@ver_anulados = 'SI' OR a.anulado = 'NO')
      AND   (@texto IS NULL OR @texto = ''
             OR a.concepto LIKE '%' + @texto + '%'
             OR CAST(a.numero AS varchar(12)) = @texto)
    ORDER   BY a.fecha, a.numero;
END;
GO


/* Un asiento con su detalle. Dos conjuntos de resultados. */
CREATE OR ALTER PROCEDURE dbo.buscar_asiento
    @codigo_asiento INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT  a.codigo_asiento, a.numero, a.fecha, a.tipo, a.concepto,
            a.total_debe, a.total_haber, a.anulado,
            a.origen_modulo, a.origen_codigo,
            ejercicio = e.nombre,
            revierte_a = r.numero,
            anulado_por = (SELECT TOP 1 x.numero FROM dbo.Asientos x
                            WHERE x.codigo_asiento_revertido = a.codigo_asiento)
    FROM    dbo.Asientos a
    JOIN    dbo.Ejercicios e ON e.codigo_ejercicio = a.codigo_ejercicio
    LEFT JOIN dbo.Asientos r ON r.codigo_asiento = a.codigo_asiento_revertido
    WHERE   a.codigo_asiento = @codigo_asiento;

    SELECT  d.linea, d.codigo_cuenta, p.codigo AS cuenta_codigo, p.nombre AS cuenta_nombre,
            d.debe, d.haber, d.concepto
    FROM    dbo.Asientos_Detalle d
    JOIN    dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
    WHERE   d.codigo_asiento = @codigo_asiento
    ORDER   BY d.linea;
END;
GO


/* Los ejercicios, con cuantos asientos tiene cada uno. */
CREATE OR ALTER PROCEDURE dbo.buscar_ejercicios
AS
BEGIN
    SET NOCOUNT ON;
    SELECT  e.codigo_ejercicio, e.nombre, e.fecha_desde, e.fecha_hasta,
            e.estado, e.bloqueado_hasta, e.ultimo_numero,
            asientos = (SELECT COUNT(*) FROM dbo.Asientos a
                         WHERE a.codigo_ejercicio = e.codigo_ejercicio)
    FROM    dbo.Ejercicios e
    ORDER   BY e.fecha_desde DESC;
END;
GO


/* ===========================================================================
   LOTE 8 - EL CONTROL QUE DEMUESTRA QUE EL LIBRO CUADRA

   No alcanza con que cada asiento cuadre: hay que poder comprobarlo sobre
   el libro entero, y comprobarlo contra el DETALLE y no contra los totales
   guardados en la cabecera. Si alguien tocara la base por fuera de los
   procedimientos, los totales de la cabecera podrian mentir; el detalle es
   el dato de verdad.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.control_libro_diario
    @codigo_ejercicio INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @p TABLE (problema VARCHAR(60), detalle VARCHAR(400));

    /* Cabecera que no coincide con su propio detalle */
    INSERT INTO @p
    SELECT 'LA CABECERA NO COINCIDE CON EL DETALLE',
           'Asiento ' + CAST(a.numero AS varchar(12))
           + ': cabecera ' + CAST(a.total_debe AS varchar(30))
           + ' / detalle ' + CAST(ISNULL(SUM(d.debe), 0) AS varchar(30))
    FROM   dbo.Asientos a
    LEFT JOIN dbo.Asientos_Detalle d ON d.codigo_asiento = a.codigo_asiento
    WHERE  (@codigo_ejercicio IS NULL OR a.codigo_ejercicio = @codigo_ejercicio)
    GROUP  BY a.codigo_asiento, a.numero, a.total_debe, a.total_haber
    HAVING ISNULL(SUM(d.debe), 0) <> a.total_debe
        OR ISNULL(SUM(d.haber), 0) <> a.total_haber;

    /* Asiento sin detalle */
    INSERT INTO @p
    SELECT 'ASIENTO SIN LINEAS', 'Asiento ' + CAST(a.numero AS varchar(12))
    FROM   dbo.Asientos a
    WHERE  (@codigo_ejercicio IS NULL OR a.codigo_ejercicio = @codigo_ejercicio)
      AND  NOT EXISTS (SELECT 1 FROM dbo.Asientos_Detalle d WHERE d.codigo_asiento = a.codigo_asiento);

    /* Hueco en la numeracion: la ley no permite saltear numeros */
    INSERT INTO @p
    SELECT 'HUECO EN LA NUMERACION',
           'Falta el numero ' + CAST(n.falta AS varchar(12)) + ' en ' + e.nombre
    FROM   dbo.Ejercicios e
    CROSS  APPLY (SELECT TOP 200 v.number AS falta
                    FROM master.dbo.spt_values v
                   WHERE v.type = 'P' AND v.number BETWEEN 1 AND e.ultimo_numero
                     AND NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                                      WHERE a.codigo_ejercicio = e.codigo_ejercicio
                                        AND a.numero = v.number)) n
    WHERE  (@codigo_ejercicio IS NULL OR e.codigo_ejercicio = @codigo_ejercicio);

    /* Asiento imputado a una cuenta que ya no es imputable. No es un error
       del pasado -el asiento era valido cuando se hizo- pero hay que verlo:
       el mayor de esa cuenta va a tener movimientos y el plan dice que no
       deberia recibirlos. */
    INSERT INTO @p
    SELECT 'CUENTA QUE YA NO ES IMPUTABLE',
           p.codigo + ' ' + p.nombre + ' tiene ' + CAST(COUNT(*) AS varchar(10)) + ' movimiento(s)'
    FROM   dbo.Asientos_Detalle d
    JOIN   dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
    JOIN   dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
    WHERE  (@codigo_ejercicio IS NULL OR a.codigo_ejercicio = @codigo_ejercicio)
      AND  (p.imputable <> 'SI' OR p.fecha_baja IS NOT NULL)
    GROUP  BY p.codigo, p.nombre;

    SELECT * FROM @p;

    /* El resumen: lo que se mira primero. */
    SELECT  asientos    = COUNT(*),
            anulados    = SUM(CASE WHEN a.anulado = 'SI' THEN 1 ELSE 0 END),
            suma_debe   = ISNULL(SUM(a.total_debe), 0),
            suma_haber  = ISNULL(SUM(a.total_haber), 0),
            diferencia  = ISNULL(SUM(a.total_debe), 0) - ISNULL(SUM(a.total_haber), 0),
            problemas   = (SELECT COUNT(*) FROM @p)
    FROM    dbo.Asientos a
    WHERE   (@codigo_ejercicio IS NULL OR a.codigo_ejercicio = @codigo_ejercicio);
END;
GO

/* ===========================================================================
   LOTE 9 - EL EJERCICIO EN CURSO

   Se crea el del ano corriente si no hay ninguno que incluya hoy. Sin un
   ejercicio abierto no se puede grabar NI UN asiento, asi que dejarlo sin
   crear seria entregar un modulo que no arranca.

   El ano contable va del 1 de enero al 31 de diciembre, que es el que usa
   Paraguay para el IRE salvo autorizacion expresa de la DNIT.
   =========================================================================== */
DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @anio INT = YEAR(@hoy);

IF NOT EXISTS (SELECT 1 FROM dbo.Ejercicios WHERE @hoy BETWEEN fecha_desde AND fecha_hasta)
BEGIN
    INSERT INTO dbo.Ejercicios (nombre, fecha_desde, fecha_hasta)
    VALUES ('Ejercicio ' + CAST(@anio AS varchar(4)),
            DATEFROMPARTS(@anio, 1, 1),
            DATEFROMPARTS(@anio, 12, 31));
    PRINT 'Ejercicio ' + CAST(@anio AS varchar(4)) + ' creado (01/01 al 31/12).';
END
ELSE PRINT 'Ya habia un ejercicio para la fecha de hoy.';
GO


/* ===========================================================================
   LOTE 10 - EL MENU Y LOS PERMISOS
   =========================================================================== */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Contabilidad' ORDER BY codmod);

IF @codmod IS NULL
BEGIN
    PRINT 'ERROR: no existe el modulo "Contabilidad".';
    SELECT codmod, nommod FROM dbo.Modulos ORDER BY codmod;
END
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../asientos/')
    BEGIN
        IF COL_LENGTH('dbo.Submodulos', 'orden') IS NULL
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
            VALUES (@codmod, 'Libro Diario', 'Los asientos contables', '../asientos/');
        ELSE
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, orden)
            VALUES (@codmod, 'Libro Diario', 'Los asientos contables', '../asientos/', 3);
        PRINT 'Submodulo "Libro Diario" creado.';
    END
    ELSE PRINT 'El submodulo "Libro Diario" ya estaba.';

    IF COL_LENGTH('dbo.Submodulos', 'orden') IS NOT NULL
    BEGIN
        UPDATE dbo.Submodulos SET orden = 1 WHERE url_menu = '../plan_cuentas/';
        UPDATE dbo.Submodulos SET orden = 2 WHERE url_menu = '../config_contable/';
        UPDATE dbo.Submodulos SET orden = 4 WHERE url_menu = '../libros_fiscales/';
        UPDATE dbo.Submodulos SET orden = 5 WHERE url_menu = '../impuestos/';
        UPDATE dbo.Submodulos SET orden = 6 WHERE url_menu = '../timbrados/';
        UPDATE dbo.Submodulos SET orden = 7 WHERE url_menu = '../monedas/';
        UPDATE dbo.Submodulos SET orden = 8 WHERE url_menu = '../Cotizaciones/';
    END
END
GO

/* La url que se pregunta es LA PROPIA: en pantalla_motivos_ajuste.sql este
   mismo bloque quedo preguntando por otra pantalla y se insertaron cero
   permisos, asi que esa pantalla nunca aparecio. */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL
                          ORDER BY codrol);

IF @rol_admin IS NULL
    PRINT 'ERROR: no existe el rol Administrador.';
ELSE
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
    FROM   dbo.Submodulos s
    CROSS  JOIN dbo.Permisos p
    WHERE  s.url_menu = '../asientos/'
      AND  p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
      AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                        WHERE pr.codrol = @rol_admin
                          AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);
    PRINT 'Permisos del Administrador agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
END
GO


/* ===========================================================================
   LOTE 11 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(80), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.Ejercicios'), ('dbo.Asientos'), ('dbo.Asientos_Detalle'),
             ('dbo.GuardarEjercicio'), ('dbo.GuardarAsiento'), ('dbo.AnularAsiento'),
             ('dbo.buscar_asientos'), ('dbo.buscar_asiento'),
             ('dbo.buscar_ejercicios'), ('dbo.control_libro_diario')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

INSERT INTO @e
SELECT 'NO HAY EJERCICIO ABIERTO PARA HOY',
       'Sin esto no se puede grabar ningun asiento.'
WHERE NOT EXISTS (SELECT 1 FROM dbo.Ejercicios
                   WHERE CAST(SYSDATETIME() AS DATE) BETWEEN fecha_desde AND fecha_hasta
                     AND estado = 'ABIERTO');

INSERT INTO @e
SELECT 'LA PANTALLA NO LE APARECE A NADIE', 'Submodulo creado pero sin filas en PermisosRoles'
WHERE EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../asientos/')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
                  WHERE s.url_menu = '../asientos/');

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN
    PRINT ''; PRINT '=== TODO BIEN ===';
END
GO

PRINT '';
PRINT '--- Ejercicios ---';
EXEC dbo.buscar_ejercicios;
GO

PRINT '';
PRINT '--- Control del libro (todavia vacio, tiene que dar 0 problemas) ---';
EXEC dbo.control_libro_diario;
GO
