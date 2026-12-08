/* =========================================================================
   internacion.sql   -   2026-09-27

   INTERNACION

   El animal se queda. Hay que saber desde cuando, quien lo controlo, que se
   le aplico cada dia y que salio del deposito por eso.

   ORDEN DE EJECUCION: despues de clinica.sql.

   CINCO DECISIONES QUE VALE LA PENA DEJAR ESCRITAS

   A. UNA INTERNACION ABIERTA POR MASCOTA. El indice unico filtrado
      UX_Intern_abierta lo garantiza en la base, no solo en el codigo: dos
      pestanas abiertas al mismo tiempo no pueden internar dos veces al
      mismo animal.

   B. DOS COSAS DISTINTAS, DOS TABLAS. La EVOLUCION es lo que se observa
      (temperatura, peso, como paso la noche); el TRATAMIENTO es lo que se
      le hace (una ampolla, suero, una curacion). Se registran en momentos
      distintos y se leen distinto: mezclarlas en una tabla con columnas a
      medias no ahorra nada.

   C. EL TRATAMIENTO DESCUENTA STOCK EN EL ACTO, igual que el consumo de una
      atencion, y por el mismo camino (dbo.RegistrarSalidaStock, reparto
      FEFO por lote). Si la ampolla se abrio, la ampolla ya no esta. Y si no
      hay stock, THROW: no queda un tratamiento registrado sin mercaderia
      que lo respalde.

   D. LO QUE SE APLICA NO TIENE QUE ESTAR EN EL CATALOGO. Una curacion o un
      control no son productos. Por eso la descripcion es NOT NULL y el
      codigo_producto es opcional: lleva codigo solo cuando ademas sale del
      deposito.

   E. NO SE BORRA NADA: SE ANULA. Un tratamiento anulado devuelve el stock
      pero deja la linea, para que quede el rastro de que se habia cargado y
      despues se corrigio. En una internacion eso importa mas que en
      cualquier otra parte del sistema.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LA INTERNACION
   ========================================================================= */
IF OBJECT_ID('dbo.Internaciones', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Internaciones (
        codigo_internacion   INT IDENTITY(1,1) NOT NULL,
        numero_internacion   VARCHAR(20)   NULL,       -- 'INT-000001'
        codmasc              INT           NOT NULL,
        codclie              INT           NULL,
        codigo_atencion      INT           NULL,       -- si entro por una consulta
        fecha_ingreso        DATETIME      NOT NULL,
        fecha_egreso         DATETIME      NULL,
        estado               VARCHAR(12)   NOT NULL,   -- INTERNADO | ALTA | DERIVADO | FALLECIDO
        codigo_veterinario   INT           NULL,
        jaula                VARCHAR(30)   NULL,
        motivo               VARCHAR(255)  NULL,
        diagnostico          VARCHAR(2000) NULL,
        peso_ingreso         DECIMAL(9,3)  NULL,
        peso_egreso          DECIMAL(9,3)  NULL,
        indicaciones_alta    VARCHAR(2000) NULL,
        observacion          VARCHAR(500)  NULL,

        codusu               INT           NOT NULL,
        fecha_alta           DATETIME      NOT NULL CONSTRAINT DF_Intern_alta DEFAULT (GETDATE()),
        fecha_modificacion   DATETIME      NULL,
        usuario_modificacion INT           NULL,
        fecha_baja           DATETIME      NULL,
        usuario_baja         INT           NULL,
        motivo_anulacion     VARCHAR(255)  NULL,

        CONSTRAINT PK_Internaciones PRIMARY KEY (codigo_internacion),
        CONSTRAINT FK_Intern_Mascota  FOREIGN KEY (codmasc)            REFERENCES dbo.Mascotas (codmasc),
        CONSTRAINT FK_Intern_Cliente  FOREIGN KEY (codclie)            REFERENCES dbo.Clientes (codclie),
        CONSTRAINT FK_Intern_Atencion FOREIGN KEY (codigo_atencion)    REFERENCES dbo.Atenciones (codigo_atencion),
        CONSTRAINT FK_Intern_Vet      FOREIGN KEY (codigo_veterinario) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT FK_Intern_Usuario  FOREIGN KEY (codusu)             REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_Intern_estado CHECK (estado IN ('INTERNADO','ALTA','DERIVADO','FALLECIDO')),
        CONSTRAINT CK_Intern_egreso CHECK (fecha_egreso IS NULL OR fecha_egreso >= fecha_ingreso),
        /* Cerrada sin fecha de egreso no se entiende; abierta con fecha
           tampoco. El estado y la fecha tienen que decir lo mismo. */
        CONSTRAINT CK_Intern_coherente CHECK (
            (estado = 'INTERNADO' AND fecha_egreso IS NULL) OR
            (estado <> 'INTERNADO' AND fecha_egreso IS NOT NULL))
    );
    PRINT 'dbo.Internaciones creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Intern_numero' AND object_id = OBJECT_ID('dbo.Internaciones'))
    CREATE UNIQUE INDEX UX_Intern_numero ON dbo.Internaciones (numero_internacion)
        WHERE numero_internacion IS NOT NULL;
GO

/* Ver nota A. El filtro es lo que hace que la regla exista de verdad: sin
   el, un UNIQUE comun sobre codmasc impediria internar dos veces a la misma
   mascota EN TODA SU VIDA. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Intern_abierta' AND object_id = OBJECT_ID('dbo.Internaciones'))
    CREATE UNIQUE INDEX UX_Intern_abierta ON dbo.Internaciones (codmasc)
        WHERE estado = 'INTERNADO' AND fecha_baja IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Intern_estado' AND object_id = OBJECT_ID('dbo.Internaciones'))
    CREATE INDEX IX_Intern_estado ON dbo.Internaciones (estado, fecha_ingreso DESC)
        INCLUDE (codmasc) WHERE fecha_baja IS NULL;
GO


/* =========================================================================
   2. LA EVOLUCION  -  lo que se OBSERVA. Ver nota B.
   ========================================================================= */
IF OBJECT_ID('dbo.Internaciones_Evolucion', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Internaciones_Evolucion (
        codigo_evolucion        INT IDENTITY(1,1) NOT NULL,
        codigo_internacion      INT           NOT NULL,
        fecha_hora              DATETIME      NOT NULL,
        temperatura             DECIMAL(5,2)  NULL,
        peso                    DECIMAL(9,3)  NULL,
        frecuencia_cardiaca     INT           NULL,
        frecuencia_respiratoria INT           NULL,
        come                    VARCHAR(20)   NULL,   -- BIEN | POCO | NADA
        animo                   VARCHAR(20)   NULL,   -- BIEN | DECAIDO | GRAVE
        notas                   VARCHAR(2000) NULL,
        codigo_veterinario      INT           NULL,

        codusu                  INT           NOT NULL,
        fecha_alta              DATETIME      NOT NULL CONSTRAINT DF_InternEv_alta DEFAULT (GETDATE()),
        fecha_baja              DATETIME      NULL,
        usuario_baja            INT           NULL,

        CONSTRAINT PK_InternEv PRIMARY KEY (codigo_evolucion),
        CONSTRAINT FK_InternEv_Int FOREIGN KEY (codigo_internacion)
            REFERENCES dbo.Internaciones (codigo_internacion),
        CONSTRAINT FK_InternEv_Vet FOREIGN KEY (codigo_veterinario) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT FK_InternEv_Usuario FOREIGN KEY (codusu) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_InternEv_temp CHECK (temperatura IS NULL OR temperatura BETWEEN 20 AND 50)
    );
    PRINT 'dbo.Internaciones_Evolucion creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_InternEv_int' AND object_id = OBJECT_ID('dbo.Internaciones_Evolucion'))
    CREATE INDEX IX_InternEv_int ON dbo.Internaciones_Evolucion (codigo_internacion, fecha_hora DESC);
GO


/* =========================================================================
   3. EL TRATAMIENTO  -  lo que se HACE. Ver notas B, C y D.
   ========================================================================= */
IF OBJECT_ID('dbo.Internaciones_Tratamiento', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Internaciones_Tratamiento (
        codigo_tratamiento  INT IDENTITY(1,1) NOT NULL,
        codigo_internacion  INT           NOT NULL,
        fecha_hora          DATETIME      NOT NULL,
        descripcion         VARCHAR(200)  NOT NULL,   -- ver nota D
        codigo_producto     INT           NULL,       -- solo si sale del deposito
        codigo_almacen      INT           NULL,
        cantidad            DECIMAL(18,4) NULL,
        dosis               VARCHAR(100)  NULL,
        via                 VARCHAR(30)   NULL,       -- ORAL | IM | IV | SC | TOPICA
        facturable          BIT           NOT NULL CONSTRAINT DF_InternTr_fact DEFAULT (1),
        precio              DECIMAL(18,4) NULL,
        codigo_veterinario  INT           NULL,
        observacion         VARCHAR(255)  NULL,

        codusu              INT           NOT NULL,
        fecha_alta          DATETIME      NOT NULL CONSTRAINT DF_InternTr_alta DEFAULT (GETDATE()),
        fecha_baja          DATETIME      NULL,
        usuario_baja        INT           NULL,

        CONSTRAINT PK_InternTr PRIMARY KEY (codigo_tratamiento),
        CONSTRAINT FK_InternTr_Int FOREIGN KEY (codigo_internacion)
            REFERENCES dbo.Internaciones (codigo_internacion),
        CONSTRAINT FK_InternTr_Producto FOREIGN KEY (codigo_producto) REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT FK_InternTr_Almacen  FOREIGN KEY (codigo_almacen)  REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_InternTr_Vet      FOREIGN KEY (codigo_veterinario) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT FK_InternTr_Usuario  FOREIGN KEY (codusu) REFERENCES dbo.Usuarios (codusu),
        /* Si lleva producto, tiene que decir de que deposito sale y cuanto:
           un descuento de stock sin deposito ni cantidad no existe. */
        CONSTRAINT CK_InternTr_stock CHECK (
            codigo_producto IS NULL
            OR (codigo_almacen IS NOT NULL AND cantidad IS NOT NULL AND cantidad > 0))
    );
    PRINT 'dbo.Internaciones_Tratamiento creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_InternTr_int' AND object_id = OBJECT_ID('dbo.Internaciones_Tratamiento'))
    CREATE INDEX IX_InternTr_int ON dbo.Internaciones_Tratamiento (codigo_internacion, fecha_hora DESC);
GO


/* =========================================================================
   4. INTERNAR
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarInternacion
    @UsuarioID          INT,
    @codigo_internacion INT           = NULL,     -- NULL = internar
    @codmasc            INT           = NULL,
    @codigo_atencion    INT           = NULL,
    @fecha_ingreso      DATETIME      = NULL,
    @codigo_veterinario INT           = NULL,
    @jaula              VARCHAR(30)   = NULL,
    @motivo             VARCHAR(255)  = NULL,
    @diagnostico        VARCHAR(2000) = NULL,
    @peso_ingreso       DECIMAL(9,3)  = NULL,
    @observacion        VARCHAR(500)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @fecha_ingreso = ISNULL(@fecha_ingreso, GETDATE());

    IF @fecha_ingreso > DATEADD(DAY, 1, GETDATE())
        THROW 50001, N'La fecha de ingreso esta en el futuro.', 1;

    /* ---------- editar una internacion ya abierta ---------- */
    IF @codigo_internacion IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Internaciones
                       WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL)
            THROW 50001, N'La internacion no existe o esta anulada.', 1;

        IF EXISTS (SELECT 1 FROM dbo.Internaciones
                   WHERE codigo_internacion = @codigo_internacion AND estado <> 'INTERNADO')
            THROW 50001, N'Esa internacion ya tiene el alta: no se puede editar. Anulala y hace otra.', 1;

        UPDATE dbo.Internaciones
        SET fecha_ingreso        = @fecha_ingreso,
            codigo_veterinario   = @codigo_veterinario,
            jaula                = NULLIF(LTRIM(RTRIM(@jaula)), ''),
            motivo               = NULLIF(LTRIM(RTRIM(@motivo)), ''),
            diagnostico          = NULLIF(LTRIM(RTRIM(@diagnostico)), ''),
            peso_ingreso         = @peso_ingreso,
            observacion          = NULLIF(LTRIM(RTRIM(@observacion)), ''),
            fecha_modificacion   = GETDATE(),
            usuario_modificacion = @UsuarioID
        WHERE codigo_internacion = @codigo_internacion;

        SELECT codigo_internacion, numero_internacion FROM dbo.Internaciones
        WHERE codigo_internacion = @codigo_internacion;
        RETURN;
    END

    /* ---------- internar ---------- */
    IF @codmasc IS NULL
        THROW 50001, N'Falta la mascota.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND fecha_baja IS NULL)
        THROW 50001, N'La mascota no existe o esta dada de baja.', 1;

    /* El indice unico ya lo impide, pero un mensaje claro vale mas que un
       error de clave duplicada que nadie entiende. */
    IF EXISTS (SELECT 1 FROM dbo.Internaciones
               WHERE codmasc = @codmasc AND estado = 'INTERNADO' AND fecha_baja IS NULL)
        THROW 50001, N'Esa mascota ya esta internada. Dale el alta antes de internarla otra vez.', 1;

    IF @codigo_atencion IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                       WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL)
        THROW 50001, N'La atencion indicada no existe o esta anulada.', 1;

    DECLARE @codclie INT = (SELECT codclie FROM dbo.Mascotas WHERE codmasc = @codmasc);
    DECLARE @ci INT, @numero VARCHAR(20);

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Internaciones
            (codmasc, codclie, codigo_atencion, fecha_ingreso, estado, codigo_veterinario,
             jaula, motivo, diagnostico, peso_ingreso, observacion, codusu, fecha_alta)
        VALUES
            (@codmasc, @codclie, @codigo_atencion, @fecha_ingreso, 'INTERNADO', @codigo_veterinario,
             NULLIF(LTRIM(RTRIM(@jaula)), ''), NULLIF(LTRIM(RTRIM(@motivo)), ''),
             NULLIF(LTRIM(RTRIM(@diagnostico)), ''), @peso_ingreso,
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @ci = SCOPE_IDENTITY();
        SET @numero = 'INT-' + RIGHT('000000' + CAST(@ci AS VARCHAR(10)), 6);

        UPDATE dbo.Internaciones SET numero_internacion = @numero WHERE codigo_internacion = @ci;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @ci AS codigo_internacion, @numero AS numero_internacion;
END;
GO


/* =========================================================================
   5. EL ALTA

   El peso de egreso, si viene, actualiza el peso de la mascota: es la
   medicion mas reciente que hay.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.DarAltaInternacion
    @UsuarioID          INT,
    @codigo_internacion INT,
    @estado             VARCHAR(12)   = 'ALTA',   -- ALTA | DERIVADO | FALLECIDO
    @fecha_egreso       DATETIME      = NULL,
    @peso_egreso        DECIMAL(9,3)  = NULL,
    @indicaciones_alta  VARCHAR(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @estado       = UPPER(LTRIM(RTRIM(ISNULL(@estado, 'ALTA'))));
    SET @fecha_egreso = ISNULL(@fecha_egreso, GETDATE());

    IF @estado NOT IN ('ALTA','DERIVADO','FALLECIDO')
        THROW 50001, N'El estado de egreso tiene que ser ALTA, DERIVADO o FALLECIDO.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Internaciones
                   WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL)
        THROW 50001, N'La internacion no existe o esta anulada.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Internaciones
               WHERE codigo_internacion = @codigo_internacion AND estado <> 'INTERNADO')
        THROW 50001, N'Esa internacion ya tenia el alta.', 1;

    DECLARE @ingreso DATETIME = (SELECT fecha_ingreso FROM dbo.Internaciones
                                 WHERE codigo_internacion = @codigo_internacion);

    IF @fecha_egreso < @ingreso
        THROW 50001, N'El egreso no puede ser antes del ingreso.', 1;

    DECLARE @codmasc INT = (SELECT codmasc FROM dbo.Internaciones WHERE codigo_internacion = @codigo_internacion);

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Internaciones
        SET estado               = @estado,
            fecha_egreso         = @fecha_egreso,
            peso_egreso          = @peso_egreso,
            indicaciones_alta    = NULLIF(LTRIM(RTRIM(@indicaciones_alta)), ''),
            fecha_modificacion   = GETDATE(),
            usuario_modificacion = @UsuarioID
        WHERE codigo_internacion = @codigo_internacion;

        IF @peso_egreso IS NOT NULL
            UPDATE dbo.Mascotas SET peso_actual = @peso_egreso WHERE codmasc = @codmasc;

        /* Si el animal murio, la ficha de la mascota tiene que decirlo: si
           no, va a seguir apareciendo en los avisos de vacunas. */
        IF @estado = 'FALLECIDO'
            UPDATE dbo.Mascotas
            SET fallecida = 1,
                fecha_fallecimiento = CAST(@fecha_egreso AS DATE)
            WHERE codmasc = @codmasc AND fallecida = 0;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_internacion AS codigo_internacion, @estado AS estado;
END;
GO


/* Anular la internacion entera. Se exige que no queden tratamientos vivos:
   cada uno movio stock y tiene que volver por su propio camino, para que
   el kardex quede explicado linea por linea. */
CREATE OR ALTER PROCEDURE dbo.AnularInternacion
    @UsuarioID          INT,
    @codigo_internacion INT,
    @motivo             VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Internaciones
                   WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL)
        THROW 50001, N'La internacion no existe o ya esta anulada.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Internaciones_Tratamiento
               WHERE codigo_internacion = @codigo_internacion
                 AND fecha_baja IS NULL AND codigo_producto IS NOT NULL)
        THROW 50001, N'Quita primero los tratamientos que descontaron stock: cada uno tiene que devolver su mercaderia.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Internaciones_Evolucion
        SET fecha_baja = GETDATE(), usuario_baja = @UsuarioID
        WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL;

        UPDATE dbo.Internaciones_Tratamiento
        SET fecha_baja = GETDATE(), usuario_baja = @UsuarioID
        WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL;

        UPDATE dbo.Internaciones
        SET fecha_baja       = GETDATE(),
            usuario_baja     = @UsuarioID,
            motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
        WHERE codigo_internacion = @codigo_internacion;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_internacion AS codigo_internacion;
END;
GO


/* =========================================================================
   6. LA EVOLUCION
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.RegistrarEvolucion
    @UsuarioID              INT,
    @codigo_internacion     INT,
    @fecha_hora             DATETIME      = NULL,
    @temperatura            DECIMAL(5,2)  = NULL,
    @peso                   DECIMAL(9,3)  = NULL,
    @frecuencia_cardiaca    INT           = NULL,
    @frecuencia_respiratoria INT          = NULL,
    @come                   VARCHAR(20)   = NULL,
    @animo                  VARCHAR(20)   = NULL,
    @notas                  VARCHAR(2000) = NULL,
    @codigo_veterinario     INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @fecha_hora = ISNULL(@fecha_hora, GETDATE());

    IF NOT EXISTS (SELECT 1 FROM dbo.Internaciones
                   WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL)
        THROW 50001, N'La internacion no existe o esta anulada.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Internaciones
               WHERE codigo_internacion = @codigo_internacion AND estado <> 'INTERNADO')
        THROW 50001, N'Esa internacion ya tiene el alta: no se le pueden agregar controles.', 1;

    IF @temperatura IS NOT NULL AND (@temperatura < 20 OR @temperatura > 50)
        THROW 50001, N'Esa temperatura no puede ser: revisa el numero.', 1;

    /* Un control sin ningun dato es una fila que ocupa lugar y no dice nada. */
    IF @temperatura IS NULL AND @peso IS NULL AND @frecuencia_cardiaca IS NULL
       AND @frecuencia_respiratoria IS NULL
       AND NULLIF(LTRIM(RTRIM(ISNULL(@come, ''))), '')  IS NULL
       AND NULLIF(LTRIM(RTRIM(ISNULL(@animo, ''))), '') IS NULL
       AND NULLIF(LTRIM(RTRIM(ISNULL(@notas, ''))), '') IS NULL
        THROW 50001, N'El control esta vacio: cargá al menos un dato o una nota.', 1;

    DECLARE @codmasc INT = (SELECT codmasc FROM dbo.Internaciones WHERE codigo_internacion = @codigo_internacion);
    DECLARE @ce INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Internaciones_Evolucion
            (codigo_internacion, fecha_hora, temperatura, peso, frecuencia_cardiaca,
             frecuencia_respiratoria, come, animo, notas, codigo_veterinario, codusu, fecha_alta)
        VALUES
            (@codigo_internacion, @fecha_hora, @temperatura, @peso, @frecuencia_cardiaca,
             @frecuencia_respiratoria, NULLIF(LTRIM(RTRIM(@come)), ''), NULLIF(LTRIM(RTRIM(@animo)), ''),
             NULLIF(LTRIM(RTRIM(@notas)), ''), @codigo_veterinario, @UsuarioID, GETDATE());

        SET @ce = SCOPE_IDENTITY();

        /* El peso del ultimo control es el peso mas nuevo que hay. */
        IF @peso IS NOT NULL
            UPDATE dbo.Mascotas SET peso_actual = @peso WHERE codmasc = @codmasc;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @ce AS codigo_evolucion;
END;
GO


CREATE OR ALTER PROCEDURE dbo.AnularEvolucion
    @UsuarioID        INT,
    @codigo_evolucion INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Internaciones_Evolucion
                   WHERE codigo_evolucion = @codigo_evolucion AND fecha_baja IS NULL)
        THROW 50001, N'Ese control no existe o ya estaba anulado.', 1;

    UPDATE dbo.Internaciones_Evolucion
    SET fecha_baja = GETDATE(), usuario_baja = @UsuarioID
    WHERE codigo_evolucion = @codigo_evolucion;

    SELECT @codigo_evolucion AS codigo_evolucion;
END;
GO


/* =========================================================================
   7. EL TRATAMIENTO  -  descuenta stock. Ver notas C y D.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.RegistrarTratamientoInternacion
    @UsuarioID          INT,
    @codigo_internacion INT,
    @descripcion        VARCHAR(200),
    @fecha_hora         DATETIME      = NULL,
    @codigo_producto    INT           = NULL,
    @codigo_almacen     INT           = NULL,
    @cantidad           DECIMAL(18,4) = NULL,
    @dosis              VARCHAR(100)  = NULL,
    @via                VARCHAR(30)   = NULL,
    @facturable         BIT           = 1,
    @precio             DECIMAL(18,4) = NULL,
    @codigo_veterinario INT           = NULL,
    @observacion        VARCHAR(255)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @fecha_hora  = ISNULL(@fecha_hora, GETDATE());
    SET @descripcion = NULLIF(LTRIM(RTRIM(ISNULL(@descripcion, ''))), '');

    IF @descripcion IS NULL
        THROW 50001, N'Escribi que se le hizo.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Internaciones
                   WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL)
        THROW 50001, N'La internacion no existe o esta anulada.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Internaciones
               WHERE codigo_internacion = @codigo_internacion AND estado <> 'INTERNADO')
        THROW 50001, N'Esa internacion ya tiene el alta: no se le pueden agregar tratamientos.', 1;

    IF @codigo_producto IS NOT NULL
    BEGIN
        IF @codigo_almacen IS NULL
            THROW 50001, N'Falta el deposito de donde sale el producto.', 1;

        IF @cantidad IS NULL OR @cantidad <= 0
            THROW 50001, N'La cantidad tiene que ser mayor que cero.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.productos
                       WHERE codigo_producto = @codigo_producto AND fecha_baja IS NULL)
            THROW 50001, N'El producto no existe o esta dado de baja.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.almacenes
                       WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
            THROW 50001, N'El deposito no existe o esta dado de baja.', 1;

        /* Un servicio no lleva stock: consumirlo no descontaria nada y la
           linea no se entenderia despues. */
        IF EXISTS (SELECT 1 FROM dbo.productos
                   WHERE codigo_producto = @codigo_producto AND ISNULL(gestiona_stock, 0) = 0)
            THROW 50001, N'Ese producto es un servicio: no lleva stock. Cargalo sin producto y cobralo en la venta.', 1;
    END
    ELSE
    BEGIN
        /* Sin producto no hay descuento de stock, asi que el deposito y la
           cantidad no aplican: se limpian para que la fila no mienta. */
        SET @codigo_almacen = NULL;
        SET @cantidad       = NULL;
    END

    DECLARE @numero VARCHAR(20) = (SELECT numero_internacion FROM dbo.Internaciones
                                   WHERE codigo_internacion = @codigo_internacion);
    DECLARE @ct INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Internaciones_Tratamiento
            (codigo_internacion, fecha_hora, descripcion, codigo_producto, codigo_almacen,
             cantidad, dosis, via, facturable, precio, codigo_veterinario, observacion,
             codusu, fecha_alta)
        VALUES
            (@codigo_internacion, @fecha_hora, @descripcion, @codigo_producto, @codigo_almacen,
             @cantidad, NULLIF(LTRIM(RTRIM(@dosis)), ''), NULLIF(LTRIM(RTRIM(@via)), ''),
             ISNULL(@facturable, 1), @precio, @codigo_veterinario,
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @ct = SCOPE_IDENTITY();

        /* Si no hay stock, THROW adentro y se deshace la linea entera. */
        IF @codigo_producto IS NOT NULL
            EXEC dbo.RegistrarSalidaStock
                 @UsuarioID        = @UsuarioID,
                 @tipo             = 'CONSUMO',
                 @fecha            = @fecha_hora,
                 @codigo_producto  = @codigo_producto,
                 @codigo_almacen   = @codigo_almacen,
                 @cantidad         = @cantidad,
                 @Codigo_lote      = NULL,
                 @origen           = 'INTERNACION',
                 @codigo_origen    = @ct,
                 @numero_documento = @numero,
                 @observacion      = @descripcion;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @ct AS codigo_tratamiento;
END;
GO


/* Quitar un tratamiento: NO se borra la linea, se anula y el stock vuelve.
   Mismo camino que dbo.AnularConsumoAtencion. Ver nota E. */
CREATE OR ALTER PROCEDURE dbo.AnularTratamientoInternacion
    @UsuarioID          INT,
    @codigo_tratamiento INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Internaciones_Tratamiento
                   WHERE codigo_tratamiento = @codigo_tratamiento AND fecha_baja IS NULL)
        THROW 50001, N'Ese tratamiento no existe o ya estaba anulado.', 1;

    DECLARE @numero VARCHAR(20) =
        (SELECT i.numero_internacion
         FROM dbo.Internaciones_Tratamiento t
         JOIN dbo.Internaciones i ON i.codigo_internacion = t.codigo_internacion
         WHERE t.codigo_tratamiento = @codigo_tratamiento);

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Internaciones_Tratamiento
        SET fecha_baja = GETDATE(), usuario_baja = @UsuarioID
        WHERE codigo_tratamiento = @codigo_tratamiento;

        /* Cada salida de este tratamiento vuelve por el mismo deposito y
           lote. SIN COSTO a proposito: la salida no habia tocado el costo
           promedio, asi que la vuelta tampoco tiene que tocarlo. Pasarle un
           costo lo trataria como una compra y moveria el promedio. */
        DECLARE @m_prod INT, @m_alm INT, @m_lote INT, @m_cant DECIMAL(18,4), @pos DECIMAL(18,4);

        DECLARE cur_t CURSOR LOCAL FAST_FORWARD FOR
            SELECT m.codigo_producto, m.codigo_almacen, m.Codigo_lote, m.cantidad
            FROM dbo.Movimientos_Stock m
            WHERE m.origen = 'INTERNACION' AND m.tipo = 'CONSUMO'
              AND m.codigo_origen = @codigo_tratamiento
              AND NOT EXISTS (SELECT 1 FROM dbo.Movimientos_Stock x
                              WHERE x.origen = 'INTERNACION' AND x.tipo = 'ANULA_CONSUMO'
                                AND x.codigo_origen = m.codigo_origen
                                AND x.codigo_almacen = m.codigo_almacen
                                AND ISNULL(x.Codigo_lote, -1) = ISNULL(m.Codigo_lote, -1))
            ORDER BY m.codigo_movimiento;

        OPEN cur_t;
        FETCH NEXT FROM cur_t INTO @m_prod, @m_alm, @m_lote, @m_cant;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @pos = -@m_cant;   -- la salida quedo negativa; vuelve positiva

            EXEC dbo.RegistrarMovimiento
                 @UsuarioID        = @UsuarioID,
                 @tipo             = 'ANULA_CONSUMO',
                 @fecha            = NULL,
                 @codigo_producto  = @m_prod,
                 @codigo_almacen   = @m_alm,
                 @Codigo_lote      = @m_lote,
                 @cantidad         = @pos,
                 @origen           = 'INTERNACION',
                 @codigo_origen    = @codigo_tratamiento,
                 @numero_documento = @numero,
                 @observacion      = 'Se quito el tratamiento de la internacion';

            FETCH NEXT FROM cur_t INTO @m_prod, @m_alm, @m_lote, @m_cant;
        END
        CLOSE cur_t; DEALLOCATE cur_t;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur_t') >= 0 BEGIN CLOSE cur_t; DEALLOCATE cur_t; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_tratamiento AS codigo_tratamiento;
END;
GO


/* =========================================================================
   8. LEER

   buscar_internaciones: el tablero. Por defecto, los que estan internados
   ahora mismo -que es lo que se mira diez veces por dia-.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_internaciones
    @estado  VARCHAR(12) = 'INTERNADO',
    @codmasc INT         = NULL,
    @desde   DATE        = NULL,
    @hasta   DATE        = NULL,
    @texto   VARCHAR(80) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    SELECT i.codigo_internacion, i.numero_internacion, i.estado,
           i.fecha_ingreso, i.fecha_egreso, i.jaula,
           /* Los dias que lleva -o que llevo-. El que esta internado se
              cuenta contra hoy. */
           DATEDIFF(DAY, i.fecha_ingreso, ISNULL(i.fecha_egreso, GETDATE())) AS dias,
           i.codmasc, m.nommasc, ISNULL(e.nombre_especie, m.Especie) AS nombre_especie,
           i.codclie, c.nomclie, c.telclie,
           uv.nomusu AS veterinario,
           i.motivo, i.diagnostico, i.peso_ingreso, i.peso_egreso,
           i.codigo_atencion, a.numero_atencion,
           (SELECT COUNT(*) FROM dbo.Internaciones_Evolucion ev
            WHERE ev.codigo_internacion = i.codigo_internacion AND ev.fecha_baja IS NULL) AS controles,
           (SELECT COUNT(*) FROM dbo.Internaciones_Tratamiento tr
            WHERE tr.codigo_internacion = i.codigo_internacion AND tr.fecha_baja IS NULL) AS tratamientos,
           /* Cuando fue el ultimo control: es el dato que dice si alguien lo
              esta mirando o si se lo olvidaron. */
           (SELECT MAX(ev.fecha_hora) FROM dbo.Internaciones_Evolucion ev
            WHERE ev.codigo_internacion = i.codigo_internacion AND ev.fecha_baja IS NULL) AS ultimo_control
    FROM dbo.Internaciones i
    LEFT JOIN dbo.Mascotas   m  ON m.codmasc = i.codmasc
    LEFT JOIN dbo.Especies   e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Clientes   c  ON c.codclie = i.codclie
    LEFT JOIN dbo.Usuarios   uv ON uv.codusu = i.codigo_veterinario
    LEFT JOIN dbo.Atenciones a  ON a.codigo_atencion = i.codigo_atencion
    WHERE i.fecha_baja IS NULL
      AND (@estado IS NULL OR @estado = '' OR @estado = 'TODOS' OR i.estado = @estado)
      AND (@codmasc IS NULL OR i.codmasc = @codmasc)
      AND (@desde IS NULL OR CAST(i.fecha_ingreso AS DATE) >= @desde)
      AND (@hasta IS NULL OR CAST(i.fecha_ingreso AS DATE) <= @hasta)
      AND (@t IS NULL OR i.numero_internacion LIKE @t OR m.nommasc LIKE @t
                      OR c.nomclie LIKE @t OR i.jaula LIKE @t OR i.motivo LIKE @t)
    ORDER BY CASE WHEN i.estado = 'INTERNADO' THEN 0 ELSE 1 END,
             i.fecha_ingreso DESC;
END;
GO


/* Una internacion completa: cabecera, controles, tratamientos y el total
   de lo que se le uso. Cuatro conjuntos. */
CREATE OR ALTER PROCEDURE dbo.buscar_internacion
    @numero_internacion VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ci INT = (SELECT TOP 1 codigo_internacion FROM dbo.Internaciones
                       WHERE numero_internacion = @numero_internacion ORDER BY codigo_internacion);

    SELECT i.codigo_internacion, i.numero_internacion, i.estado,
           i.fecha_ingreso, i.fecha_egreso,
           DATEDIFF(DAY, i.fecha_ingreso, ISNULL(i.fecha_egreso, GETDATE())) AS dias,
           i.jaula, i.motivo, i.diagnostico, i.indicaciones_alta, i.observacion,
           i.peso_ingreso, i.peso_egreso,
           i.codmasc, m.nommasc, m.sexo, m.color, m.microchip, m.FechaNacimiento,
           ISNULL(e.nombre_especie, m.Especie) AS nombre_especie,
           ISNULL(r.nombre_raza,    m.Raza)    AS nombre_raza,
           i.codclie, c.nomclie, c.documento, c.telclie,
           i.codigo_veterinario, uv.nomusu AS veterinario,
           i.codigo_atencion, a.numero_atencion,
           i.fecha_baja, i.motivo_anulacion,
           CASE WHEN i.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulada
    FROM dbo.Internaciones i
    LEFT JOIN dbo.Mascotas   m  ON m.codmasc = i.codmasc
    LEFT JOIN dbo.Especies   e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas      r  ON r.codigo_raza    = m.codigo_raza
    LEFT JOIN dbo.Clientes   c  ON c.codclie = i.codclie
    LEFT JOIN dbo.Usuarios   uv ON uv.codusu = i.codigo_veterinario
    LEFT JOIN dbo.Atenciones a  ON a.codigo_atencion = i.codigo_atencion
    WHERE i.codigo_internacion = @ci;

    SELECT ev.codigo_evolucion, ev.fecha_hora, ev.temperatura, ev.peso,
           ev.frecuencia_cardiaca, ev.frecuencia_respiratoria,
           ev.come, ev.animo, ev.notas, uv.nomusu AS veterinario, u.nomusu AS cargo
    FROM dbo.Internaciones_Evolucion ev
    LEFT JOIN dbo.Usuarios uv ON uv.codusu = ev.codigo_veterinario
    LEFT JOIN dbo.Usuarios u  ON u.codusu  = ev.codusu
    WHERE ev.codigo_internacion = @ci AND ev.fecha_baja IS NULL
    ORDER BY ev.fecha_hora DESC;

    SELECT tr.codigo_tratamiento, tr.fecha_hora, tr.descripcion,
           tr.codigo_producto, p.nombre AS producto,
           tr.codigo_almacen, al.nombre_almacen AS deposito,
           tr.cantidad, tr.dosis, tr.via, tr.facturable, tr.precio,
           uv.nomusu AS veterinario, tr.observacion,
           CASE WHEN tr.codigo_producto IS NULL THEN 'SIN STOCK'
                ELSE 'DESCONTADO DEL DEPOSITO' END AS afecto_stock
    FROM dbo.Internaciones_Tratamiento tr
    LEFT JOIN dbo.productos p   ON p.codigo_producto = tr.codigo_producto
    LEFT JOIN dbo.almacenes al  ON al.codigo_almacen = tr.codigo_almacen
    LEFT JOIN dbo.Usuarios  uv  ON uv.codusu = tr.codigo_veterinario
    WHERE tr.codigo_internacion = @ci AND tr.fecha_baja IS NULL
    ORDER BY tr.fecha_hora DESC;

    /* Lo que hay para cobrar. Solo lo facturable: un control de temperatura
       no se le cobra a nadie. */
    SELECT COUNT(*) AS lineas_facturables,
           CAST(SUM(ISNULL(tr.precio, 0) * ISNULL(tr.cantidad, 1)) AS DECIMAL(18,2)) AS total_estimado
    FROM dbo.Internaciones_Tratamiento tr
    WHERE tr.codigo_internacion = @ci AND tr.fecha_baja IS NULL AND tr.facturable = 1;
END;
GO


/* Buscar un producto para cargarlo como tratamiento.

   Solo lo que LLEVA STOCK: un servicio no se puede consumir del deposito, y
   ofrecerlo en esta busqueda seria invitar a un error que el SP despues
   rechaza. Y se muestra cuanto hay en el deposito elegido, porque la
   pregunta real del que carga la linea es "¿tengo?". */
CREATE OR ALTER PROCEDURE dbo.buscar_productos_tratamiento
    @texto          VARCHAR(80),
    @codigo_almacen INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @t VARCHAR(82) = '%' + LTRIM(RTRIM(ISNULL(@texto, ''))) + '%';

    SELECT TOP 25
           p.codigo_producto, p.nombre, p.sku, p.codigo_barras,
           u.nombre_unidad,
           CAST(ISNULL((SELECT SUM(s.cantidad) FROM dbo.Stock s
                        WHERE s.codigo_producto = p.codigo_producto
                          AND (@codigo_almacen IS NULL OR s.codigo_almacen = @codigo_almacen)), 0)
                AS DECIMAL(18,2)) AS hay,
           CAST(p.costo_promedio AS DECIMAL(18,2)) AS costo_promedio
    FROM dbo.productos p
    LEFT JOIN dbo.unidad_medida u ON u.codigo_unidad = p.codigo_unidad
    WHERE p.fecha_baja IS NULL
      AND ISNULL(p.gestiona_stock, 0) = 1
      AND (p.nombre LIKE @t OR p.sku LIKE @t OR p.codigo_barras LIKE @t)
    ORDER BY p.nombre;
END;
GO


/* OJO CON ESTE PROCEDIMIENTO: la primera version tenia el NOT EXISTS ADENTRO
   del SUM, y SQL Server no lo admite:

     "No se puede realizar una funcion de agregado en una expresion que
      contiene una agregacion o una subconsulta."

   Y ese error NO lo detecta SET PARSEONLY -o sea, el diag_parse_v1.php dijo
   que estaba todo bien-, porque no es un error de sintaxis: aparece recien al
   CREAR el procedimiento. Fue el unico lote de este script que no entro la
   primera vez que se corrio.

   La forma correcta es resolver el EXISTS ANTES de agregar, en una derivada:
   cada internacion sale de la CTE con un 1 o un 0, y el SUM suma numeros. */
CREATE OR ALTER PROCEDURE dbo.resumen_internacion
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH base AS (
        SELECT i.estado,
               i.fecha_egreso,
               CASE WHEN EXISTS (SELECT 1 FROM dbo.Internaciones_Evolucion ev
                                 WHERE ev.codigo_internacion = i.codigo_internacion
                                   AND ev.fecha_baja IS NULL
                                   AND ev.fecha_hora >= DATEADD(HOUR, -12, GETDATE()))
                    THEN 1 ELSE 0 END AS tiene_control
        FROM dbo.Internaciones i
        WHERE i.fecha_baja IS NULL
    )
    SELECT SUM(CASE WHEN estado = 'INTERNADO' THEN 1 ELSE 0 END) AS internados_ahora,
           SUM(CASE WHEN estado = 'INTERNADO' AND tiene_control = 0
                    THEN 1 ELSE 0 END) AS sin_control_en_12_horas,
           SUM(CASE WHEN estado <> 'INTERNADO'
                     AND CAST(fecha_egreso AS DATE) = CAST(GETDATE() AS DATE)
                    THEN 1 ELSE 0 END) AS egresos_de_hoy
    FROM base;
END;
GO


/* =========================================================================
   9. EL MENU  -  modulo 8 = Clinica
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 8 AND url_menu = '../internacion/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (8, 'Internacion', 'Los que se quedan', '../internacion/');
GO

;WITH si(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 8 AND url_menu = '../internacion/'
),
roles_i(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Empleado'
),
permisos_i(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Actualizar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_i r CROSS JOIN si s CROSS JOIN permisos_i p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos de Internacion al dia.';
GO


/* =========================================================================
   10. COMPROBACION
   ========================================================================= */
DECLARE @faltan NVARCHAR(800) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Internaciones'), ('dbo.Internaciones_Evolucion'), ('dbo.Internaciones_Tratamiento'),
             ('dbo.GuardarInternacion'), ('dbo.DarAltaInternacion'), ('dbo.AnularInternacion'),
             ('dbo.RegistrarEvolucion'), ('dbo.AnularEvolucion'),
             ('dbo.RegistrarTratamientoInternacion'), ('dbo.AnularTratamientoInternacion'),
             ('dbo.buscar_internaciones'), ('dbo.buscar_internacion'),
             ('dbo.buscar_productos_tratamiento'),
             ('dbo.resumen_internacion')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan + N'-- busca el error mas arriba en la pestana Messages.';
    THROW 50001, @faltan, 1;
END

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'UX_Intern_abierta' AND object_id = OBJECT_ID('dbo.Internaciones'))
    THROW 50001, N'Falta UX_Intern_abierta: sin ese indice se puede internar dos veces a la misma mascota.', 1;

PRINT 'Internacion: 3 tablas, 3 indices y 11 procedimientos al dia.';
GO


/* =========================================================================
   11. PENDIENTES CONSCIENTES

   - LA FACTURACION DE LA INTERNACION no esta hecha: los tratamientos se
     marcan facturables y buscar_internacion devuelve el total estimado,
     pero no se genera la venta. Cuando haga falta, se arma igual que el
     consumo de una atencion: leer las lineas facturables y cargarlas en la
     venta. Se dejo afuera a proposito: primero conviene ver como se usa.
   - DIA DE INTERNACION como producto: muchas veterinarias cobran el dia.
     Hoy habria que cargarlo a mano como un tratamiento sin producto. Si se
     quiere automatico, hace falta un producto "dia de internacion" y una
     regla de cuantos dias se cobran.
   - JAULA es texto libre, no un catalogo de jaulas con ocupacion. Para una
     veterinaria chica alcanza; si algun dia hay que saber que jaula esta
     libre, ahi si conviene la tabla.
   - LOS CONTROLES NO AVISAN SOLOS. resumen_internacion cuenta los que no
     tienen control en 12 horas, pero nadie lo mira si no abre la pantalla.
     Un aviso de verdad necesita una tarea programada.
   - ANULAR LA INTERNACION exige quitar antes los tratamientos que movieron
     stock. Es a proposito: cada salida tiene que volver por su propio
     camino para que el kardex quede explicado linea por linea.
   ========================================================================= */
