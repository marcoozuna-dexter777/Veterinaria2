/* =========================================================================
   clinica.sql   -   2026-09-27

   LA PARTE VETERINARIA. Hasta ahora el sistema sabia de productos, stock,
   compras y ventas, y anotaba mascotas. No sabia nada de lo que les pasa a
   esas mascotas.

   CINCO COSAS, EN UN SOLO ARCHIVO PORQUE SE APOYAN ENTRE ELLAS:

     1. HISTORIA CLINICA: la atencion, con signos, diagnostico y tratamiento.
     2. VACUNAS Y DESPARASITACIONES, con la proxima fecha calculada.
     3. AGENDA DE TURNOS.
     4. CONSUMO INTERNO: lo que se usa en una atencion descuenta stock.
     5. AVISO DE LOTES POR VENCER.

   ORDEN DE EJECUCION (despues de todos los anteriores):
     ... -> clientes_mascotas.sql -> ventas.sql -> ... -> ESTE.
   Necesita: dbo.Mascotas, dbo.Clientes, dbo.Especies, dbo.productos,
   dbo.lote_productos, dbo.almacenes, dbo.Usuarios y -sobre todo-
   dbo.RegistrarSalidaStock y dbo.RegistrarMovimiento.

   DOS DECISIONES QUE ATRAVIESAN TODO

   a) LA ATENCION SE CIERRA. Mientras esta ABIERTA se edita libremente
      -el veterinario esta escribiendo mientras atiende-. Al CERRARLA queda
      congelada: es un documento clinico, y un documento clinico que se
      puede reescribir despues no sirve como respaldo de nada. Si algo esta
      mal, se anula con motivo y se hace otra.

   b) EL CONSUMO DESCUENTA STOCK EN EL ACTO, no al cerrar. Si el
      veterinario abrio la ampolla, la ampolla ya no esta, aunque la
      atencion siga abierta. Y quitar un consumo no borra la linea: la
      anula y devuelve el stock, para que quede el rastro.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. QUIEN ATIENDE

   dbo.Usuarios no tiene forma de distinguir un veterinario de un cajero:
   solo codusu, nomusu, contrasena y activo. Se le agrega una marca.

   Si nadie esta marcado, las pantallas caen a "todos los usuarios
   activos". Es a proposito: una pantalla con el combo de veterinarios
   vacio no se puede usar, y el dia que se instala esto todavia no hay
   nadie marcado.
   ========================================================================= */
IF COL_LENGTH('dbo.Usuarios', 'es_veterinario') IS NULL
BEGIN
    ALTER TABLE dbo.Usuarios ADD es_veterinario BIT NOT NULL
        CONSTRAINT DF_Usuarios_esvet DEFAULT (0);
    PRINT 'dbo.Usuarios.es_veterinario creada.';
END
GO

CREATE OR ALTER PROCEDURE dbo.buscar_veterinarios
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.Usuarios WHERE es_veterinario = 1 AND activo = 1)
        SELECT codusu, nomusu, 1 AS marcado
        FROM dbo.Usuarios WHERE es_veterinario = 1 AND activo = 1 ORDER BY nomusu;
    ELSE
        /* Todavia nadie fue marcado como veterinario: se devuelven todos
           los activos para que la pantalla se pueda usar igual. */
        SELECT codusu, nomusu, 0 AS marcado
        FROM dbo.Usuarios WHERE activo = 1 ORDER BY nomusu;
END;
GO


/* =========================================================================
   2. TIPOS DE ATENCION
   ========================================================================= */
IF OBJECT_ID('dbo.Tipos_Atencion', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Tipos_Atencion (
        codigo_tipo_atencion INT IDENTITY(1,1) NOT NULL,
        nombre_tipo_atencion VARCHAR(40) NOT NULL,
        fecha_baja           DATETIME    NULL,

        CONSTRAINT PK_Tipos_Atencion PRIMARY KEY (codigo_tipo_atencion),
        CONSTRAINT UQ_Tipos_Atencion UNIQUE (nombre_tipo_atencion)
    );
    PRINT 'dbo.Tipos_Atencion creada.';
END
GO

INSERT INTO dbo.Tipos_Atencion (nombre_tipo_atencion)
SELECT n.nombre
FROM (VALUES ('CONSULTA'), ('CONTROL'), ('VACUNACION'), ('DESPARASITACION'),
             ('CIRUGIA'), ('URGENCIA'), ('PELUQUERIA'), ('INTERNACION')) n(nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Tipos_Atencion t WHERE t.nombre_tipo_atencion = n.nombre);
GO


/* =========================================================================
   3. LA ATENCION

   codclie se GUARDA, no se saca de la mascota en cada consulta. Una
   mascota puede cambiar de dueno -se regala, se hereda-, y la atencion
   tiene que seguir diciendo quien la trajo ese dia.

   Los signos van en columnas numericas, no en un texto libre: asi el peso
   de cada atencion arma la curva de peso del animal, que es lo primero que
   mira un veterinario en un control.
   ========================================================================= */
IF OBJECT_ID('dbo.Atenciones', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Atenciones (
        codigo_atencion      INT IDENTITY(1,1) NOT NULL,
        numero_atencion      VARCHAR(20)   NULL,          -- 'ATN-000001'
        fecha                DATETIME      NOT NULL,
        codmasc              INT           NOT NULL,
        codclie              INT           NULL,          -- quien la trajo ESE dia
        codigo_veterinario   INT           NULL,
        codigo_tipo_atencion INT           NULL,

        motivo               VARCHAR(255)  NULL,          -- por que vino
        anamnesis            VARCHAR(2000) NULL,          -- lo que cuenta el dueno

        /* Signos. NULL = no se tomo, que no es lo mismo que cero. */
        peso                 DECIMAL(9,3)  NULL,          -- kg
        temperatura          DECIMAL(5,2)  NULL,          -- grados
        frecuencia_cardiaca  INT           NULL,          -- lat/min
        frecuencia_respiratoria INT        NULL,          -- resp/min

        diagnostico          VARCHAR(2000) NULL,
        tratamiento          VARCHAR(2000) NULL,
        indicaciones         VARCHAR(2000) NULL,          -- lo que se lleva el dueno
        proximo_control      DATE          NULL,

        estado               VARCHAR(10)   NOT NULL CONSTRAINT DF_Atenciones_estado DEFAULT ('ABIERTA'),
        fecha_cierre         DATETIME      NULL,
        usuario_cierre       INT           NULL,

        codusu               INT           NOT NULL,
        fecha_alta           DATETIME      NOT NULL CONSTRAINT DF_Atenciones_alta DEFAULT (GETDATE()),
        fecha_modificacion   DATETIME      NULL,
        usuario_modificacion INT           NULL,
        fecha_baja           DATETIME      NULL,
        usuario_baja         INT           NULL,
        motivo_anulacion     VARCHAR(255)  NULL,

        CONSTRAINT PK_Atenciones PRIMARY KEY (codigo_atencion),
        CONSTRAINT FK_Atenciones_Mascota  FOREIGN KEY (codmasc) REFERENCES dbo.Mascotas (codmasc),
        CONSTRAINT FK_Atenciones_Cliente  FOREIGN KEY (codclie) REFERENCES dbo.Clientes (codclie),
        CONSTRAINT FK_Atenciones_Vet      FOREIGN KEY (codigo_veterinario) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT FK_Atenciones_Tipo     FOREIGN KEY (codigo_tipo_atencion)
                                          REFERENCES dbo.Tipos_Atencion (codigo_tipo_atencion),
        CONSTRAINT FK_Atenciones_Usuario  FOREIGN KEY (codusu) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_Atenciones_estado   CHECK (estado IN ('ABIERTA', 'CERRADA')),
        CONSTRAINT CK_Atenciones_peso     CHECK (peso IS NULL OR peso > 0),
        CONSTRAINT CK_Atenciones_temp     CHECK (temperatura IS NULL OR (temperatura > 20 AND temperatura < 50))
    );
    PRINT 'dbo.Atenciones creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Atenciones_numero' AND object_id = OBJECT_ID('dbo.Atenciones'))
    CREATE UNIQUE INDEX UX_Atenciones_numero ON dbo.Atenciones (numero_atencion) WHERE numero_atencion IS NOT NULL;
GO

/* El indice que importa: la historia de UNA mascota, de lo mas nuevo a lo
   mas viejo. Es la consulta que se hace cien veces por dia. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Atenciones_mascota' AND object_id = OBJECT_ID('dbo.Atenciones'))
    CREATE INDEX IX_Atenciones_mascota ON dbo.Atenciones (codmasc, fecha DESC)
        INCLUDE (peso, codigo_veterinario) WHERE fecha_baja IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Atenciones_fecha' AND object_id = OBJECT_ID('dbo.Atenciones'))
    CREATE INDEX IX_Atenciones_fecha ON dbo.Atenciones (fecha) WHERE fecha_baja IS NULL;
GO


/* =========================================================================
   4. LO QUE SE USO EN LA ATENCION

   Descuenta stock de verdad, con dbo.RegistrarSalidaStock: el mismo camino
   que usa una venta, con reparto FEFO por lote.

   Una linea NO se borra: se anula -fecha_baja- y el stock vuelve. Asi
   queda el rastro de que se habia usado y despues se corrigio.

   facturable + precio: si el consumo se le va a cobrar al dueno, la linea
   ya lleva el precio congelado y la venta se arma con eso. Hoy la venta se
   carga aparte; la columna esta para que ese dia no haya que migrar nada.
   ========================================================================= */
IF OBJECT_ID('dbo.Atenciones_Consumos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Atenciones_Consumos (
        codigo_consumo     INT IDENTITY(1,1) NOT NULL,
        codigo_atencion    INT           NOT NULL,
        codigo_producto    INT           NOT NULL,
        codigo_almacen     INT           NOT NULL,   -- de donde salio
        cantidad           DECIMAL(18,4) NOT NULL,
        facturable         BIT           NOT NULL CONSTRAINT DF_AtenCons_fact DEFAULT (1),
        precio             DECIMAL(18,4) NULL,       -- congelado al momento del consumo
        observacion        VARCHAR(255)  NULL,

        codusu             INT           NOT NULL,
        fecha_alta         DATETIME      NOT NULL CONSTRAINT DF_AtenCons_alta DEFAULT (GETDATE()),
        fecha_baja         DATETIME      NULL,
        usuario_baja       INT           NULL,

        CONSTRAINT PK_Atenciones_Consumos PRIMARY KEY (codigo_consumo),
        CONSTRAINT FK_AtenCons_Atencion FOREIGN KEY (codigo_atencion) REFERENCES dbo.Atenciones (codigo_atencion),
        CONSTRAINT FK_AtenCons_Producto FOREIGN KEY (codigo_producto) REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT FK_AtenCons_Almacen  FOREIGN KEY (codigo_almacen)  REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_AtenCons_Usuario  FOREIGN KEY (codusu)          REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_AtenCons_cantidad CHECK (cantidad > 0)
    );
    PRINT 'dbo.Atenciones_Consumos creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_AtenCons_atencion' AND object_id = OBJECT_ID('dbo.Atenciones_Consumos'))
    CREATE INDEX IX_AtenCons_atencion ON dbo.Atenciones_Consumos (codigo_atencion) INCLUDE (cantidad, precio);
GO


/* =========================================================================
   5. EL PLAN DE VACUNAS

   Un tipo de vacuna sabe cada cuanto se repite. De ahi sale la proxima
   fecha, que es lo unico que convierte a esto en algo util: sin proxima
   fecha es un cuaderno; con proxima fecha es una lista de a quien llamar.

   dosis_iniciales / dias_entre_dosis: el cachorro lleva 2 o 3 dosis
   separadas por 21 dias, y RECIEN DESPUES pasa a la revacunacion anual.
   Por eso la proxima fecha no es siempre "un ano": depende de cuantas
   dosis lleva puestas.
   ========================================================================= */
IF OBJECT_ID('dbo.Tipos_Vacuna', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Tipos_Vacuna (
        codigo_tipo_vacuna  INT IDENTITY(1,1) NOT NULL,
        nombre_tipo_vacuna  VARCHAR(60)  NOT NULL,
        codigo_especie      INT          NULL,   -- NULL = sirve para cualquiera
        es_desparasitacion  BIT          NOT NULL CONSTRAINT DF_TipoVac_desp DEFAULT (0),
        dosis_iniciales     INT          NOT NULL CONSTRAINT DF_TipoVac_dosis DEFAULT (1),
        dias_entre_dosis    INT          NULL,   -- entre las dosis iniciales
        meses_revacunacion  INT          NULL,   -- despues, cada cuantos meses
        observacion         VARCHAR(255) NULL,
        fecha_baja          DATETIME     NULL,

        CONSTRAINT PK_Tipos_Vacuna PRIMARY KEY (codigo_tipo_vacuna),
        CONSTRAINT FK_TipoVac_Especie FOREIGN KEY (codigo_especie) REFERENCES dbo.Especies (codigo_especie),
        CONSTRAINT CK_TipoVac_dosis CHECK (dosis_iniciales >= 1)
    );
    PRINT 'dbo.Tipos_Vacuna creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_TipoVac_nombre' AND object_id = OBJECT_ID('dbo.Tipos_Vacuna'))
    CREATE UNIQUE INDEX UX_TipoVac_nombre ON dbo.Tipos_Vacuna (nombre_tipo_vacuna) WHERE fecha_baja IS NULL;
GO

/* Un plan de arranque con lo tipico de una veterinaria de barrio. Se puede
   cambiar entero desde la pantalla: son datos, no reglas del sistema. */
DECLARE @canino INT = (SELECT TOP 1 codigo_especie FROM dbo.Especies WHERE nombre_especie = 'CANINO');
DECLARE @felino INT = (SELECT TOP 1 codigo_especie FROM dbo.Especies WHERE nombre_especie = 'FELINO');

INSERT INTO dbo.Tipos_Vacuna
    (nombre_tipo_vacuna, codigo_especie, es_desparasitacion, dosis_iniciales, dias_entre_dosis, meses_revacunacion, observacion)
SELECT v.nombre, v.especie, v.desp, v.dosis, v.dias, v.meses, v.obs
FROM (VALUES
    ('QUINTUPLE (PUPPY / DHPP)',  @canino, 0, 3, 21, 12, 'Cachorro: 3 dosis cada 21 dias, despues anual.'),
    ('ANTIRRABICA CANINA',        @canino, 0, 1, NULL, 12, 'Anual.'),
    ('TRIPLE FELINA',             @felino, 0, 2, 21, 12, 'Gatito: 2 dosis cada 21 dias, despues anual.'),
    ('ANTIRRABICA FELINA',        @felino, 0, 1, NULL, 12, 'Anual.'),
    ('LEUCEMIA FELINA',           @felino, 0, 2, 21, 12, NULL),
    ('DESPARASITACION INTERNA',   NULL,    1, 1, NULL, 3,  'Cada 3 meses. En cachorros, mas seguido.'),
    ('DESPARASITACION EXTERNA',   NULL,    1, 1, NULL, 1,  'Pipeta o collar, segun el producto.')
) v(nombre, especie, desp, dosis, dias, meses, obs)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Tipos_Vacuna t WHERE t.nombre_tipo_vacuna = v.nombre);
GO

PRINT 'dbo.Tipos_Vacuna sembrada.';
GO


/* =========================================================================
   6. LA APLICACION

   Una vacuna o desparasitacion efectivamente puesta.

   proxima_fecha se calcula al guardar pero queda EDITABLE: el veterinario
   sabe mejor que la tabla cuando adelantar o atrasar un refuerzo.
   ========================================================================= */
IF OBJECT_ID('dbo.Aplicaciones', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Aplicaciones (
        codigo_aplicacion  INT IDENTITY(1,1) NOT NULL,
        codmasc            INT          NOT NULL,
        codigo_tipo_vacuna INT          NOT NULL,
        codigo_atencion    INT          NULL,   -- si salio de una consulta
        fecha              DATE         NOT NULL,
        dosis_numero       INT          NOT NULL CONSTRAINT DF_Aplic_dosis DEFAULT (1),
        proxima_fecha      DATE         NULL,   -- NULL = no lleva refuerzo
        codigo_producto    INT          NULL,   -- que producto se uso
        numero_lote        VARCHAR(50)  NULL,
        codigo_veterinario INT          NULL,
        observacion        VARCHAR(255) NULL,

        codusu             INT          NOT NULL,
        fecha_alta         DATETIME     NOT NULL CONSTRAINT DF_Aplic_alta DEFAULT (GETDATE()),
        fecha_baja         DATETIME     NULL,
        usuario_baja       INT          NULL,
        motivo_anulacion   VARCHAR(255) NULL,

        CONSTRAINT PK_Aplicaciones PRIMARY KEY (codigo_aplicacion),
        CONSTRAINT FK_Aplic_Mascota  FOREIGN KEY (codmasc)            REFERENCES dbo.Mascotas (codmasc),
        CONSTRAINT FK_Aplic_Tipo     FOREIGN KEY (codigo_tipo_vacuna) REFERENCES dbo.Tipos_Vacuna (codigo_tipo_vacuna),
        CONSTRAINT FK_Aplic_Atencion FOREIGN KEY (codigo_atencion)    REFERENCES dbo.Atenciones (codigo_atencion),
        CONSTRAINT FK_Aplic_Producto FOREIGN KEY (codigo_producto)    REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT FK_Aplic_Vet      FOREIGN KEY (codigo_veterinario) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT FK_Aplic_Usuario  FOREIGN KEY (codusu)             REFERENCES dbo.Usuarios (codusu)
    );
    PRINT 'dbo.Aplicaciones creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Aplic_mascota' AND object_id = OBJECT_ID('dbo.Aplicaciones'))
    CREATE INDEX IX_Aplic_mascota ON dbo.Aplicaciones (codmasc, fecha DESC) WHERE fecha_baja IS NULL;
GO

/* El indice de la plata: a quien hay que llamar. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Aplic_proxima' AND object_id = OBJECT_ID('dbo.Aplicaciones'))
    CREATE INDEX IX_Aplic_proxima ON dbo.Aplicaciones (proxima_fecha)
        INCLUDE (codmasc, codigo_tipo_vacuna) WHERE fecha_baja IS NULL AND proxima_fecha IS NOT NULL;
GO


/* =========================================================================
   7. LA AGENDA
   ========================================================================= */
IF OBJECT_ID('dbo.Turnos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Turnos (
        codigo_turno         INT IDENTITY(1,1) NOT NULL,
        fecha_hora           DATETIME     NOT NULL,
        duracion_minutos     INT          NOT NULL CONSTRAINT DF_Turnos_dur DEFAULT (30),
        codclie              INT          NULL,
        codmasc              INT          NULL,
        codigo_veterinario   INT          NULL,
        codigo_tipo_atencion INT          NULL,
        motivo               VARCHAR(255) NULL,
        estado               VARCHAR(12)  NOT NULL CONSTRAINT DF_Turnos_estado DEFAULT ('PENDIENTE'),
        codigo_atencion      INT          NULL,   -- la atencion que salio de este turno
        observacion          VARCHAR(255) NULL,

        codusu               INT          NOT NULL,
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_Turnos_alta DEFAULT (GETDATE()),
        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,
        fecha_baja           DATETIME     NULL,

        CONSTRAINT PK_Turnos PRIMARY KEY (codigo_turno),
        CONSTRAINT FK_Turnos_Cliente  FOREIGN KEY (codclie)              REFERENCES dbo.Clientes (codclie),
        CONSTRAINT FK_Turnos_Mascota  FOREIGN KEY (codmasc)              REFERENCES dbo.Mascotas (codmasc),
        CONSTRAINT FK_Turnos_Vet      FOREIGN KEY (codigo_veterinario)   REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT FK_Turnos_Tipo     FOREIGN KEY (codigo_tipo_atencion) REFERENCES dbo.Tipos_Atencion (codigo_tipo_atencion),
        CONSTRAINT FK_Turnos_Atencion FOREIGN KEY (codigo_atencion)      REFERENCES dbo.Atenciones (codigo_atencion),
        CONSTRAINT FK_Turnos_Usuario  FOREIGN KEY (codusu)               REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_Turnos_estado   CHECK (estado IN ('PENDIENTE','CONFIRMADO','ATENDIDO','AUSENTE','CANCELADO')),
        CONSTRAINT CK_Turnos_duracion CHECK (duracion_minutos BETWEEN 5 AND 600)
    );
    PRINT 'dbo.Turnos creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Turnos_fecha' AND object_id = OBJECT_ID('dbo.Turnos'))
    CREATE INDEX IX_Turnos_fecha ON dbo.Turnos (fecha_hora)
        INCLUDE (codigo_veterinario, duracion_minutos, estado) WHERE fecha_baja IS NULL;
GO


/* =========================================================================
   8. dbo.ProximaFechaVacuna

   Cuando toca la proxima, segun cuantas dosis lleva puestas.

   - Si todavia le faltan dosis iniciales: a los dias_entre_dosis.
   - Si ya completo las iniciales: a los meses_revacunacion.
   - Si el tipo no tiene revacunacion: NULL, no lleva refuerzo.
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.ProximaFechaVacuna
    (@codigo_tipo_vacuna INT, @fecha DATE, @dosis_numero INT)
RETURNS DATE
AS
BEGIN
    DECLARE @dosis_ini INT, @dias INT, @meses INT;

    SELECT @dosis_ini = dosis_iniciales, @dias = dias_entre_dosis, @meses = meses_revacunacion
    FROM dbo.Tipos_Vacuna WHERE codigo_tipo_vacuna = @codigo_tipo_vacuna;

    IF @dosis_ini IS NULL RETURN NULL;

    /* Todavia esta en el esquema inicial: la proxima es la dosis que
       sigue. */
    IF @dosis_numero < @dosis_ini AND @dias IS NOT NULL
        RETURN DATEADD(DAY, @dias, @fecha);

    IF @meses IS NULL RETURN NULL;

    RETURN DATEADD(MONTH, @meses, @fecha);
END;
GO


/* =========================================================================
   9. GUARDAR LA ATENCION

   Mientras esta ABIERTA se edita. CERRADA no se toca: es un documento
   clinico.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarAtencion
    @UsuarioID              INT,
    @codigo_atencion        INT           = NULL,
    @codmasc                INT,
    @codigo_veterinario     INT           = NULL,
    @codigo_tipo_atencion   INT           = NULL,
    @fecha                  DATETIME      = NULL,
    @motivo                 VARCHAR(255)  = NULL,
    @anamnesis              VARCHAR(2000) = NULL,
    @peso                   DECIMAL(9,3)  = NULL,
    @temperatura            DECIMAL(5,2)  = NULL,
    @frecuencia_cardiaca    INT           = NULL,
    @frecuencia_respiratoria INT          = NULL,
    @diagnostico            VARCHAR(2000) = NULL,
    @tratamiento            VARCHAR(2000) = NULL,
    @indicaciones           VARCHAR(2000) = NULL,
    @proximo_control        DATE          = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    SET @fecha = ISNULL(@fecha, GETDATE());

    IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND fecha_baja IS NULL)
        THROW 50001, N'La mascota no existe o esta dada de baja.', 1;

    IF @fecha > DATEADD(MINUTE, 5, GETDATE())
        THROW 50001, N'La fecha de la atencion esta en el futuro.', 1;

    IF @peso IS NOT NULL AND @peso <= 0
        THROW 50001, N'El peso tiene que ser mayor que cero.', 1;

    /* Un rango amplio a proposito: un reptil no tiene la temperatura de un
       perro. Lo que se ataja es el dedazo -37 escrito como 370-. */
    IF @temperatura IS NOT NULL AND (@temperatura <= 20 OR @temperatura >= 50)
        THROW 50001, N'Esa temperatura no parece posible. Revisala.', 1;

    /* El dueno del dia de hoy queda congelado en la atencion. */
    DECLARE @codclie INT = (SELECT codclie FROM dbo.Mascotas WHERE codmasc = @codmasc);

    BEGIN TRY
        BEGIN TRANSACTION;

        IF ISNULL(@codigo_atencion, 0) = 0
        BEGIN
            INSERT INTO dbo.Atenciones
                (fecha, codmasc, codclie, codigo_veterinario, codigo_tipo_atencion,
                 motivo, anamnesis, peso, temperatura, frecuencia_cardiaca, frecuencia_respiratoria,
                 diagnostico, tratamiento, indicaciones, proximo_control,
                 estado, codusu, fecha_alta)
            VALUES
                (@fecha, @codmasc, @codclie, @codigo_veterinario, @codigo_tipo_atencion,
                 NULLIF(LTRIM(RTRIM(@motivo)), ''), NULLIF(LTRIM(RTRIM(@anamnesis)), ''),
                 @peso, @temperatura, @frecuencia_cardiaca, @frecuencia_respiratoria,
                 NULLIF(LTRIM(RTRIM(@diagnostico)), ''), NULLIF(LTRIM(RTRIM(@tratamiento)), ''),
                 NULLIF(LTRIM(RTRIM(@indicaciones)), ''), @proximo_control,
                 'ABIERTA', @UsuarioID, GETDATE());

            SET @codigo_atencion = SCOPE_IDENTITY();

            UPDATE dbo.Atenciones
            SET numero_atencion = 'ATN-' + RIGHT('000000' + CAST(@codigo_atencion AS VARCHAR(10)), 6)
            WHERE codigo_atencion = @codigo_atencion;
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                           WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL)
                THROW 50001, N'La atencion no existe o esta anulada.', 1;

            IF EXISTS (SELECT 1 FROM dbo.Atenciones
                       WHERE codigo_atencion = @codigo_atencion AND estado = 'CERRADA')
                THROW 50001, N'Esta atencion esta cerrada y no se puede modificar. Si esta mal, anulala y hace otra.', 1;

            UPDATE dbo.Atenciones
            SET fecha                   = @fecha,
                codigo_veterinario      = @codigo_veterinario,
                codigo_tipo_atencion    = @codigo_tipo_atencion,
                motivo                  = NULLIF(LTRIM(RTRIM(@motivo)), ''),
                anamnesis               = NULLIF(LTRIM(RTRIM(@anamnesis)), ''),
                peso                    = @peso,
                temperatura             = @temperatura,
                frecuencia_cardiaca     = @frecuencia_cardiaca,
                frecuencia_respiratoria = @frecuencia_respiratoria,
                diagnostico             = NULLIF(LTRIM(RTRIM(@diagnostico)), ''),
                tratamiento             = NULLIF(LTRIM(RTRIM(@tratamiento)), ''),
                indicaciones            = NULLIF(LTRIM(RTRIM(@indicaciones)), ''),
                proximo_control         = @proximo_control,
                fecha_modificacion      = GETDATE(),
                usuario_modificacion    = @UsuarioID
            WHERE codigo_atencion = @codigo_atencion;
        END

        /* El peso de la ficha se actualiza con el de la atencion: es el
           ultimo peso conocido, que es justo lo que la ficha quiere decir.
           Solo si esta atencion es la mas nueva de esa mascota -cargar una
           consulta vieja no deberia pisar el peso de hoy-. */
        IF @peso IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM dbo.Atenciones a
                           WHERE a.codmasc = @codmasc AND a.fecha_baja IS NULL
                             AND a.peso IS NOT NULL
                             AND a.fecha > @fecha)
            UPDATE dbo.Mascotas SET peso_actual = @peso WHERE codmasc = @codmasc;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT a.codigo_atencion, a.numero_atencion, a.estado
    FROM dbo.Atenciones a WHERE a.codigo_atencion = @codigo_atencion;
END;
GO


/* Cerrar: congela el documento. */
CREATE OR ALTER PROCEDURE dbo.CerrarAtencion
    @UsuarioID       INT,
    @codigo_atencion INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                   WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL)
        THROW 50001, N'La atencion no existe o esta anulada.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Atenciones WHERE codigo_atencion = @codigo_atencion AND estado = 'CERRADA')
        THROW 50001, N'Esa atencion ya estaba cerrada.', 1;

    /* Sin diagnostico no hay documento clinico que valga: es el minimo. */
    IF NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                   WHERE codigo_atencion = @codigo_atencion
                     AND (NULLIF(LTRIM(RTRIM(diagnostico)), '') IS NOT NULL
                          OR NULLIF(LTRIM(RTRIM(tratamiento)), '') IS NOT NULL))
        THROW 50001, N'Para cerrar la atencion cargá al menos el diagnostico o el tratamiento.', 1;

    UPDATE dbo.Atenciones
    SET estado         = 'CERRADA',
        fecha_cierre   = GETDATE(),
        usuario_cierre = @UsuarioID
    WHERE codigo_atencion = @codigo_atencion;

    SELECT @codigo_atencion AS codigo_atencion;
END;
GO


/* Anular: baja logica. Los consumos NO se devuelven solos -lo que se uso,
   se uso-; hay que anularlos uno por uno si de verdad no se usaron. Se
   avisa cuantos quedan vivos para que nadie se olvide. */
CREATE OR ALTER PROCEDURE dbo.AnularAtencion
    @UsuarioID       INT,
    @codigo_atencion INT,
    @motivo          VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                   WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL)
        THROW 50001, N'La atencion no existe o ya esta anulada.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Atenciones
        SET fecha_baja       = GETDATE(),
            usuario_baja     = @UsuarioID,
            motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
        WHERE codigo_atencion = @codigo_atencion;

        /* Las vacunas aplicadas en esta atencion se sueltan de ella, pero
           NO se anulan: la vacuna se le puso al animal igual. */
        UPDATE dbo.Aplicaciones SET codigo_atencion = NULL
        WHERE codigo_atencion = @codigo_atencion;

        /* El turno vuelve a quedar pendiente. */
        UPDATE dbo.Turnos SET codigo_atencion = NULL, estado = 'PENDIENTE'
        WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT COUNT(*) AS consumos_vivos
    FROM dbo.Atenciones_Consumos
    WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL;
END;
GO


/* =========================================================================
   10. CONSUMO INTERNO: lo que se usa en la atencion descuenta stock

   Descuenta EN EL ACTO, no al cerrar: si el veterinario abrio la ampolla,
   la ampolla ya no esta.

   dbo.RegistrarSalidaStock es el mismo camino que usa una venta: reparto
   FEFO por lote, y si no hay stock THROW y no se graba la linea.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.RegistrarConsumoAtencion
    @UsuarioID       INT,
    @codigo_atencion INT,
    @codigo_producto INT,
    @codigo_almacen  INT,
    @cantidad        DECIMAL(18,4),
    @facturable      BIT           = 1,
    @precio          DECIMAL(18,4) = NULL,
    @observacion     VARCHAR(255)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);

    IF NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                   WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL)
        THROW 50001, N'La atencion no existe o esta anulada.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Atenciones WHERE codigo_atencion = @codigo_atencion AND estado = 'CERRADA')
        THROW 50001, N'La atencion esta cerrada: no se le pueden agregar consumos.', 1;

    IF @cantidad IS NULL OR @cantidad <= 0
        THROW 50001, N'La cantidad tiene que ser mayor que cero.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE codigo_producto = @codigo_producto AND fecha_baja IS NULL)
        THROW 50001, N'El producto no existe o esta dado de baja.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'El deposito no existe o esta dado de baja.', 1;

    /* Un servicio no lleva stock: consumirlo no descuenta nada y la linea
       no se entenderia despues. */
    IF EXISTS (SELECT 1 FROM dbo.productos
               WHERE codigo_producto = @codigo_producto AND ISNULL(gestiona_stock, 0) = 0)
        THROW 50001, N'Ese producto es un servicio: no lleva stock. Cobralo en la venta, no lo cargues como consumo.', 1;

    DECLARE @numero VARCHAR(20) = (SELECT numero_atencion FROM dbo.Atenciones WHERE codigo_atencion = @codigo_atencion);
    DECLARE @codigo_consumo INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Atenciones_Consumos
            (codigo_atencion, codigo_producto, codigo_almacen, cantidad,
             facturable, precio, observacion, codusu, fecha_alta)
        VALUES
            (@codigo_atencion, @codigo_producto, @codigo_almacen, @cantidad,
             ISNULL(@facturable, 1), @precio, NULLIF(LTRIM(RTRIM(@observacion)), ''),
             @UsuarioID, GETDATE());

        SET @codigo_consumo = SCOPE_IDENTITY();

        /* Si no hay stock, THROW adentro y se deshace la linea entera: no
           queda un consumo registrado sin mercaderia que lo respalde. */
        EXEC dbo.RegistrarSalidaStock
             @UsuarioID        = @UsuarioID,
             @tipo             = 'CONSUMO',
             @fecha            = NULL,
             @codigo_producto  = @codigo_producto,
             @codigo_almacen   = @codigo_almacen,
             @cantidad         = @cantidad,
             @Codigo_lote      = NULL,
             @origen           = 'ATENCION',
             @codigo_origen    = @codigo_consumo,
             @numero_documento = @numero,
             @observacion      = @observacion;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_consumo AS codigo_consumo;
END;
GO


/* Quitar un consumo: NO se borra la linea, se anula y el stock vuelve.
   Asi queda el rastro de que se habia cargado y despues se corrigio. */
CREATE OR ALTER PROCEDURE dbo.AnularConsumoAtencion
    @UsuarioID      INT,
    @codigo_consumo INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);

    IF NOT EXISTS (SELECT 1 FROM dbo.Atenciones_Consumos
                   WHERE codigo_consumo = @codigo_consumo AND fecha_baja IS NULL)
        THROW 50001, N'Ese consumo no existe o ya estaba anulado.', 1;

    DECLARE @numero VARCHAR(20) =
        (SELECT a.numero_atencion FROM dbo.Atenciones_Consumos c
         JOIN dbo.Atenciones a ON a.codigo_atencion = c.codigo_atencion
         WHERE c.codigo_consumo = @codigo_consumo);

    DECLARE @base INT = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT);

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Atenciones_Consumos
        SET fecha_baja = GETDATE(), usuario_baja = @UsuarioID
        WHERE codigo_consumo = @codigo_consumo;

        /* Cada salida de este consumo vuelve por el mismo deposito y lote.

           SIN COSTO a proposito: la salida no habia tocado el costo
           promedio, asi que la vuelta tampoco tiene que tocarlo. Pasarle un
           costo lo trataria como una compra y movería el promedio. */
        DECLARE @m_prod INT, @m_alm INT, @m_lote INT, @m_cant DECIMAL(18,4), @pos DECIMAL(18,4);

        DECLARE cur_c CURSOR LOCAL FAST_FORWARD FOR
            SELECT m.codigo_producto, m.codigo_almacen, m.Codigo_lote, m.cantidad
            FROM dbo.Movimientos_Stock m
            WHERE m.origen = 'ATENCION' AND m.tipo = 'CONSUMO'
              AND m.codigo_origen = @codigo_consumo
              AND NOT EXISTS (SELECT 1 FROM dbo.Movimientos_Stock x
                              WHERE x.origen = 'ATENCION' AND x.tipo = 'ANULA_CONSUMO'
                                AND x.codigo_origen = m.codigo_origen)
            ORDER BY m.codigo_movimiento;

        OPEN cur_c;
        FETCH NEXT FROM cur_c INTO @m_prod, @m_alm, @m_lote, @m_cant;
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
                 @origen           = 'ATENCION',
                 @codigo_origen    = @codigo_consumo,
                 @numero_documento = @numero,
                 @observacion      = 'Se quito el consumo de la atencion';

            FETCH NEXT FROM cur_c INTO @m_prod, @m_alm, @m_lote, @m_cant;
        END
        CLOSE cur_c; DEALLOCATE cur_c;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur_c') >= 0 BEGIN CLOSE cur_c; DEALLOCATE cur_c; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_consumo AS codigo_consumo;
END;
GO


/* =========================================================================
   11. VACUNAS: guardar y anular
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarAplicacion
    @UsuarioID          INT,
    @codigo_aplicacion  INT          = NULL,
    @codmasc            INT,
    @codigo_tipo_vacuna INT,
    @codigo_atencion    INT          = NULL,
    @fecha              DATE         = NULL,
    @dosis_numero       INT          = NULL,
    @proxima_fecha      DATE         = NULL,
    @codigo_producto    INT          = NULL,
    @numero_lote        VARCHAR(50)  = NULL,
    @codigo_veterinario INT          = NULL,
    @observacion        VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @fecha = ISNULL(@fecha, CAST(GETDATE() AS DATE));

    IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND fecha_baja IS NULL)
        THROW 50001, N'La mascota no existe o esta dada de baja.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Tipos_Vacuna
                   WHERE codigo_tipo_vacuna = @codigo_tipo_vacuna AND fecha_baja IS NULL)
        THROW 50001, N'Ese tipo de vacuna no existe o esta dado de baja.', 1;

    IF @fecha > DATEADD(DAY, 1, CAST(GETDATE() AS DATE))
        THROW 50001, N'La fecha de la aplicacion esta en el futuro.', 1;

    /* Que numero de dosis es: la que sigue a la ultima que tiene puesta de
       ese mismo tipo. Se puede forzar desde la pantalla -un animal que
       llega con la libreta de otra veterinaria-. */
    IF @dosis_numero IS NULL
        SET @dosis_numero = 1 + ISNULL((SELECT MAX(dosis_numero) FROM dbo.Aplicaciones
                                        WHERE codmasc = @codmasc
                                          AND codigo_tipo_vacuna = @codigo_tipo_vacuna
                                          AND fecha_baja IS NULL), 0);

    /* La proxima fecha se calcula, pero si la pantalla mando una, manda la
       de la pantalla: el veterinario sabe mejor que la tabla. */
    IF @proxima_fecha IS NULL
        SET @proxima_fecha = dbo.ProximaFechaVacuna(@codigo_tipo_vacuna, @fecha, @dosis_numero);

    IF @proxima_fecha IS NOT NULL AND @proxima_fecha <= @fecha
        THROW 50001, N'La proxima fecha tiene que ser posterior a la de hoy.', 1;

    IF ISNULL(@codigo_aplicacion, 0) = 0
    BEGIN
        INSERT INTO dbo.Aplicaciones
            (codmasc, codigo_tipo_vacuna, codigo_atencion, fecha, dosis_numero, proxima_fecha,
             codigo_producto, numero_lote, codigo_veterinario, observacion, codusu, fecha_alta)
        VALUES
            (@codmasc, @codigo_tipo_vacuna, @codigo_atencion, @fecha, @dosis_numero, @proxima_fecha,
             @codigo_producto, NULLIF(LTRIM(RTRIM(@numero_lote)), ''), @codigo_veterinario,
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_aplicacion = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Aplicaciones
                       WHERE codigo_aplicacion = @codigo_aplicacion AND fecha_baja IS NULL)
            THROW 50001, N'La aplicacion no existe o esta anulada.', 1;

        UPDATE dbo.Aplicaciones
        SET codigo_tipo_vacuna = @codigo_tipo_vacuna,
            fecha              = @fecha,
            dosis_numero       = @dosis_numero,
            proxima_fecha      = @proxima_fecha,
            codigo_producto    = @codigo_producto,
            numero_lote        = NULLIF(LTRIM(RTRIM(@numero_lote)), ''),
            codigo_veterinario = @codigo_veterinario,
            observacion        = NULLIF(LTRIM(RTRIM(@observacion)), '')
        WHERE codigo_aplicacion = @codigo_aplicacion;
    END

    SELECT a.codigo_aplicacion, a.dosis_numero, a.proxima_fecha,
           t.nombre_tipo_vacuna
    FROM dbo.Aplicaciones a
    JOIN dbo.Tipos_Vacuna t ON t.codigo_tipo_vacuna = a.codigo_tipo_vacuna
    WHERE a.codigo_aplicacion = @codigo_aplicacion;
END;
GO


CREATE OR ALTER PROCEDURE dbo.AnularAplicacion
    @UsuarioID         INT,
    @codigo_aplicacion INT,
    @motivo            VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Aplicaciones
                   WHERE codigo_aplicacion = @codigo_aplicacion AND fecha_baja IS NULL)
        THROW 50001, N'La aplicacion no existe o ya esta anulada.', 1;

    UPDATE dbo.Aplicaciones
    SET fecha_baja       = GETDATE(),
        usuario_baja     = @UsuarioID,
        motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
    WHERE codigo_aplicacion = @codigo_aplicacion;

    SELECT @codigo_aplicacion AS codigo_aplicacion;
END;
GO


/* =========================================================================
   12. LA AGENDA: guardar turno y cambiarle el estado
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarTurno
    @UsuarioID            INT,
    @codigo_turno         INT          = NULL,
    @fecha_hora           DATETIME,
    @duracion_minutos     INT          = 30,
    @codclie              INT          = NULL,
    @codmasc              INT          = NULL,
    @codigo_veterinario   INT          = NULL,
    @codigo_tipo_atencion INT          = NULL,
    @motivo               VARCHAR(255) = NULL,
    @observacion          VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    SET @duracion_minutos = ISNULL(@duracion_minutos, 30);

    IF @fecha_hora IS NULL
        THROW 50001, N'El turno necesita fecha y hora.', 1;

    IF @duracion_minutos < 5 OR @duracion_minutos > 600
        THROW 50001, N'La duracion tiene que estar entre 5 minutos y 10 horas.', 1;

    IF @codmasc IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND fecha_baja IS NULL)
        THROW 50001, N'La mascota no existe o esta dada de baja.', 1;

    /* Si vino la mascota y no el cliente, se toma el dueno de la mascota. */
    IF @codclie IS NULL AND @codmasc IS NOT NULL
        SET @codclie = (SELECT codclie FROM dbo.Mascotas WHERE codmasc = @codmasc);

    /* DOS TURNOS ENCIMA DEL MISMO VETERINARIO.

       Se controla por solapamiento real -inicio < fin del otro Y fin >
       inicio del otro-, no por hora exacta: un turno de 30 minutos a las
       9:00 y otro a las 9:15 se pisan igual aunque la hora no coincida.

       Solo cuenta contra los que siguen en pie: un turno cancelado o con
       ausencia no ocupa lugar. */
    IF @codigo_veterinario IS NOT NULL
    BEGIN
        SELECT TOP 1 @msg = N'Ese veterinario ya tiene un turno a las '
                          + CONVERT(VARCHAR(5), t.fecha_hora, 108)
                          + N' (' + CAST(t.duracion_minutos AS NVARCHAR(10)) + N' min'
                          + ISNULL(N', ' + m.nommasc, N'') + N').'
        FROM dbo.Turnos t
        LEFT JOIN dbo.Mascotas m ON m.codmasc = t.codmasc
        WHERE t.fecha_baja IS NULL
          AND t.codigo_veterinario = @codigo_veterinario
          AND t.estado IN ('PENDIENTE', 'CONFIRMADO')
          AND (@codigo_turno IS NULL OR t.codigo_turno <> @codigo_turno)
          AND @fecha_hora < DATEADD(MINUTE, t.duracion_minutos, t.fecha_hora)
          AND DATEADD(MINUTE, @duracion_minutos, @fecha_hora) > t.fecha_hora;
        IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;
    END

    IF ISNULL(@codigo_turno, 0) = 0
    BEGIN
        INSERT INTO dbo.Turnos
            (fecha_hora, duracion_minutos, codclie, codmasc, codigo_veterinario,
             codigo_tipo_atencion, motivo, estado, observacion, codusu, fecha_alta)
        VALUES
            (@fecha_hora, @duracion_minutos, @codclie, @codmasc, @codigo_veterinario,
             @codigo_tipo_atencion, NULLIF(LTRIM(RTRIM(@motivo)), ''), 'PENDIENTE',
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_turno = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Turnos WHERE codigo_turno = @codigo_turno AND fecha_baja IS NULL)
            THROW 50001, N'El turno no existe o fue borrado.', 1;

        IF EXISTS (SELECT 1 FROM dbo.Turnos WHERE codigo_turno = @codigo_turno AND estado = 'ATENDIDO')
            THROW 50001, N'Ese turno ya fue atendido: no se puede cambiar.', 1;

        UPDATE dbo.Turnos
        SET fecha_hora           = @fecha_hora,
            duracion_minutos     = @duracion_minutos,
            codclie              = @codclie,
            codmasc              = @codmasc,
            codigo_veterinario   = @codigo_veterinario,
            codigo_tipo_atencion = @codigo_tipo_atencion,
            motivo               = NULLIF(LTRIM(RTRIM(@motivo)), ''),
            observacion          = NULLIF(LTRIM(RTRIM(@observacion)), ''),
            fecha_modificacion   = GETDATE(),
            usuario_modificacion = @UsuarioID
        WHERE codigo_turno = @codigo_turno;
    END

    SELECT codigo_turno, fecha_hora, estado FROM dbo.Turnos WHERE codigo_turno = @codigo_turno;
END;
GO


/* Cambiar el estado. Con 'ATENDIDO' se puede enganchar la atencion que
   salio del turno. */
CREATE OR ALTER PROCEDURE dbo.CambiarEstadoTurno
    @UsuarioID       INT,
    @codigo_turno    INT,
    @estado          VARCHAR(12),
    @codigo_atencion INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Turnos WHERE codigo_turno = @codigo_turno AND fecha_baja IS NULL)
        THROW 50001, N'El turno no existe o fue borrado.', 1;

    IF @estado NOT IN ('PENDIENTE','CONFIRMADO','ATENDIDO','AUSENTE','CANCELADO')
        THROW 50001, N'Ese estado no existe.', 1;

    IF @estado = 'ATENDIDO' AND @codigo_atencion IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                       WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL)
        THROW 50001, N'La atencion que se quiere enganchar no existe o esta anulada.', 1;

    UPDATE dbo.Turnos
    SET estado               = @estado,
        codigo_atencion      = CASE WHEN @estado = 'ATENDIDO' THEN @codigo_atencion ELSE codigo_atencion END,
        fecha_modificacion   = GETDATE(),
        usuario_modificacion = @UsuarioID
    WHERE codigo_turno = @codigo_turno;

    SELECT codigo_turno, estado FROM dbo.Turnos WHERE codigo_turno = @codigo_turno;
END;
GO


/* =========================================================================
   13. CONSULTAS
   ========================================================================= */

/* El listado de atenciones. */
CREATE OR ALTER PROCEDURE dbo.buscar_atenciones
    @codmasc            INT  = NULL,
    @codigo_veterinario INT  = NULL,
    @desde              DATE = NULL,
    @hasta              DATE = NULL,
    @estado             VARCHAR(10) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT a.codigo_atencion, a.numero_atencion, a.fecha,
           a.codmasc, m.nommasc, e.nombre_especie, r.nombre_raza,
           a.codclie, c.nomclie, c.telclie,
           a.codigo_veterinario, u.nomusu AS veterinario,
           a.codigo_tipo_atencion, ta.nombre_tipo_atencion,
           a.motivo, a.peso, a.temperatura, a.diagnostico,
           a.proximo_control, a.estado,
           (SELECT COUNT(*) FROM dbo.Atenciones_Consumos cc
            WHERE cc.codigo_atencion = a.codigo_atencion AND cc.fecha_baja IS NULL) AS consumos
    FROM dbo.Atenciones a
    LEFT JOIN dbo.Mascotas       m  ON m.codmasc = a.codmasc
    LEFT JOIN dbo.Especies       e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas          r  ON r.codigo_raza = m.codigo_raza
    LEFT JOIN dbo.Clientes       c  ON c.codclie = a.codclie
    LEFT JOIN dbo.Usuarios       u  ON u.codusu = a.codigo_veterinario
    LEFT JOIN dbo.Tipos_Atencion ta ON ta.codigo_tipo_atencion = a.codigo_tipo_atencion
    WHERE a.fecha_baja IS NULL
      AND (@codmasc IS NULL OR a.codmasc = @codmasc)
      AND (@codigo_veterinario IS NULL OR a.codigo_veterinario = @codigo_veterinario)
      AND (@desde IS NULL OR CAST(a.fecha AS DATE) >= @desde)
      AND (@hasta IS NULL OR CAST(a.fecha AS DATE) <= @hasta)
      AND (@estado IS NULL OR a.estado = @estado)
    ORDER BY a.fecha DESC, a.codigo_atencion DESC;
END;
GO


/* Una atencion entera: cabecera, consumos y vacunas aplicadas. */
CREATE OR ALTER PROCEDURE dbo.buscar_atencion
    @numero_atencion VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ca INT = (SELECT TOP 1 codigo_atencion FROM dbo.Atenciones
                       WHERE numero_atencion = @numero_atencion ORDER BY codigo_atencion);

    SELECT a.codigo_atencion, a.numero_atencion, a.fecha,
           a.codmasc, m.nommasc, m.sexo, m.castrado, m.color, m.microchip,
           m.FechaNacimiento, e.nombre_especie, r.nombre_raza,
           a.codclie, c.nomclie, c.telclie, c.documento,
           a.codigo_veterinario, u.nomusu AS veterinario,
           a.codigo_tipo_atencion, ta.nombre_tipo_atencion,
           a.motivo, a.anamnesis, a.peso, a.temperatura,
           a.frecuencia_cardiaca, a.frecuencia_respiratoria,
           a.diagnostico, a.tratamiento, a.indicaciones, a.proximo_control,
           a.estado, a.fecha_cierre, uc.nomusu AS cerro,
           a.codusu, ua.nomusu AS cargo, a.fecha_alta,
           a.fecha_baja, ub.nomusu AS anulo, a.motivo_anulacion,
           CASE WHEN a.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulada,
           /* La edad, que es lo primero que se mira en una ficha. */
           CASE WHEN m.FechaNacimiento IS NULL THEN NULL
                ELSE DATEDIFF(MONTH, m.FechaNacimiento, a.fecha) END AS edad_meses
    FROM dbo.Atenciones a
    LEFT JOIN dbo.Mascotas       m  ON m.codmasc = a.codmasc
    LEFT JOIN dbo.Especies       e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas          r  ON r.codigo_raza = m.codigo_raza
    LEFT JOIN dbo.Clientes       c  ON c.codclie = a.codclie
    LEFT JOIN dbo.Usuarios       u  ON u.codusu = a.codigo_veterinario
    LEFT JOIN dbo.Usuarios       uc ON uc.codusu = a.usuario_cierre
    LEFT JOIN dbo.Usuarios       ua ON ua.codusu = a.codusu
    LEFT JOIN dbo.Usuarios       ub ON ub.codusu = a.usuario_baja
    LEFT JOIN dbo.Tipos_Atencion ta ON ta.codigo_tipo_atencion = a.codigo_tipo_atencion
    WHERE a.codigo_atencion = @ca;

    SELECT cc.codigo_consumo, cc.codigo_producto, p.nombre AS nombre_producto,
           um.nombre_unidad AS unidad,
           cc.codigo_almacen, al.nombre_almacen,
           cc.cantidad, cc.facturable, cc.precio,
           CAST(cc.cantidad * ISNULL(cc.precio, 0) AS DECIMAL(18,2)) AS total_linea,
           cc.observacion, cc.fecha_alta,
           CASE WHEN cc.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulado
    FROM dbo.Atenciones_Consumos cc
    LEFT JOIN dbo.productos     p  ON p.codigo_producto = cc.codigo_producto
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    LEFT JOIN dbo.almacenes     al ON al.codigo_almacen = cc.codigo_almacen
    WHERE cc.codigo_atencion = @ca
    ORDER BY cc.codigo_consumo;

    SELECT ap.codigo_aplicacion, ap.codigo_tipo_vacuna, tv.nombre_tipo_vacuna,
           tv.es_desparasitacion, ap.fecha, ap.dosis_numero, ap.proxima_fecha,
           ap.numero_lote, ap.observacion
    FROM dbo.Aplicaciones ap
    JOIN dbo.Tipos_Vacuna tv ON tv.codigo_tipo_vacuna = ap.codigo_tipo_vacuna
    WHERE ap.codigo_atencion = @ca AND ap.fecha_baja IS NULL
    ORDER BY ap.fecha;
END;
GO


/* LA HISTORIA DE UNA MASCOTA: todo lo que le paso, en un solo lugar.

   Cuatro conjuntos: la ficha, las atenciones, las vacunas y la curva de
   peso. Es la pantalla que el veterinario abre antes de tocar al animal. */
CREATE OR ALTER PROCEDURE dbo.historia_mascota
    @codmasc INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT m.codmasc, m.nommasc, m.sexo, m.castrado, m.color, m.microchip,
           m.FechaNacimiento, m.peso_actual, m.fallecida, m.fecha_fallecimiento,
           m.observacion,
           e.nombre_especie, r.nombre_raza,
           m.codclie, c.nomclie, c.telclie, c.telclie2, c.mailclie, c.documento,
           CASE WHEN m.FechaNacimiento IS NULL THEN NULL
                ELSE DATEDIFF(MONTH, m.FechaNacimiento, @hoy) END AS edad_meses,
           (SELECT COUNT(*) FROM dbo.Atenciones a
            WHERE a.codmasc = m.codmasc AND a.fecha_baja IS NULL) AS atenciones,
           (SELECT MAX(a.fecha) FROM dbo.Atenciones a
            WHERE a.codmasc = m.codmasc AND a.fecha_baja IS NULL) AS ultima_atencion
    FROM dbo.Mascotas m
    LEFT JOIN dbo.Especies e ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas    r ON r.codigo_raza = m.codigo_raza
    LEFT JOIN dbo.Clientes c ON c.codclie = m.codclie
    WHERE m.codmasc = @codmasc;

    SELECT a.codigo_atencion, a.numero_atencion, a.fecha,
           ta.nombre_tipo_atencion, u.nomusu AS veterinario,
           a.motivo, a.peso, a.temperatura, a.diagnostico, a.tratamiento,
           a.proximo_control, a.estado
    FROM dbo.Atenciones a
    LEFT JOIN dbo.Tipos_Atencion ta ON ta.codigo_tipo_atencion = a.codigo_tipo_atencion
    LEFT JOIN dbo.Usuarios       u  ON u.codusu = a.codigo_veterinario
    WHERE a.codmasc = @codmasc AND a.fecha_baja IS NULL
    ORDER BY a.fecha DESC;

    SELECT ap.codigo_aplicacion, tv.nombre_tipo_vacuna, tv.es_desparasitacion,
           ap.fecha, ap.dosis_numero, ap.proxima_fecha, ap.numero_lote,
           u.nomusu AS veterinario, ap.observacion,
           CASE WHEN ap.proxima_fecha IS NULL THEN NULL
                ELSE DATEDIFF(DAY, @hoy, ap.proxima_fecha) END AS dias,
           /* Solo la ULTIMA de cada tipo manda: las anteriores ya fueron
              reemplazadas por su refuerzo. */
           CASE WHEN ap.codigo_aplicacion = (SELECT MAX(x.codigo_aplicacion) FROM dbo.Aplicaciones x
                                             WHERE x.codmasc = ap.codmasc
                                               AND x.codigo_tipo_vacuna = ap.codigo_tipo_vacuna
                                               AND x.fecha_baja IS NULL)
                THEN 1 ELSE 0 END AS es_la_ultima
    FROM dbo.Aplicaciones ap
    JOIN dbo.Tipos_Vacuna tv ON tv.codigo_tipo_vacuna = ap.codigo_tipo_vacuna
    LEFT JOIN dbo.Usuarios u ON u.codusu = ap.codigo_veterinario
    WHERE ap.codmasc = @codmasc AND ap.fecha_baja IS NULL
    ORDER BY ap.fecha DESC;

    /* La curva de peso, de lo mas viejo a lo mas nuevo: asi se dibuja. */
    SELECT CAST(a.fecha AS DATE) AS fecha, a.peso
    FROM dbo.Atenciones a
    WHERE a.codmasc = @codmasc AND a.fecha_baja IS NULL AND a.peso IS NOT NULL
    ORDER BY a.fecha;
END;
GO


/* A QUIEN HAY QUE LLAMAR.

   La consulta que convierte el cuaderno de vacunas en trabajo. Devuelve
   la ULTIMA aplicacion de cada par (mascota, tipo) cuya proxima fecha ya
   paso o esta por llegar.

   Solo la ultima: si un perro tiene tres quintuples, la de hace dos anos
   no hay que reclamarla -ya se la dieron de nuevo-. */
CREATE OR ALTER PROCEDURE dbo.buscar_vacunas_pendientes
    @dias    INT = 30,
    @codclie INT = NULL,
    @solo_vencidas BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);
    DECLARE @limite DATE = DATEADD(DAY, ISNULL(@dias, 30), @hoy);

    ;WITH ultimas AS (
        SELECT ap.*,
               ROW_NUMBER() OVER (PARTITION BY ap.codmasc, ap.codigo_tipo_vacuna
                                  ORDER BY ap.fecha DESC, ap.codigo_aplicacion DESC) AS rn
        FROM dbo.Aplicaciones ap
        WHERE ap.fecha_baja IS NULL AND ap.proxima_fecha IS NOT NULL
    )
    SELECT u.codigo_aplicacion, u.codmasc, m.nommasc,
           e.nombre_especie, r.nombre_raza,
           m.codclie, c.nomclie, c.telclie, c.telclie2, c.mailclie,
           u.codigo_tipo_vacuna, tv.nombre_tipo_vacuna, tv.es_desparasitacion,
           u.fecha AS ultima_aplicacion, u.dosis_numero, u.proxima_fecha,
           DATEDIFF(DAY, @hoy, u.proxima_fecha) AS dias,
           CASE WHEN u.proxima_fecha < @hoy THEN 'VENCIDA' ELSE 'POR VENCER' END AS situacion
    FROM ultimas u
    JOIN dbo.Mascotas     m  ON m.codmasc = u.codmasc
    JOIN dbo.Tipos_Vacuna tv ON tv.codigo_tipo_vacuna = u.codigo_tipo_vacuna
    LEFT JOIN dbo.Especies e ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas    r ON r.codigo_raza = m.codigo_raza
    LEFT JOIN dbo.Clientes c ON c.codclie = m.codclie
    WHERE u.rn = 1
      AND m.fecha_baja IS NULL
      /* Un animal fallecido no se vacuna. */
      AND ISNULL(m.fallecida, 0) = 0
      AND u.proxima_fecha <= @limite
      AND (ISNULL(@solo_vencidas, 0) = 0 OR u.proxima_fecha < @hoy)
      AND (@codclie IS NULL OR m.codclie = @codclie)
    ORDER BY u.proxima_fecha;
END;
GO


/* La agenda de un rango de dias. */
CREATE OR ALTER PROCEDURE dbo.buscar_turnos
    @desde              DATE = NULL,
    @hasta              DATE = NULL,
    @codigo_veterinario INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @desde = ISNULL(@desde, CAST(GETDATE() AS DATE));
    SET @hasta = ISNULL(@hasta, @desde);

    SELECT t.codigo_turno, t.fecha_hora, t.duracion_minutos,
           DATEADD(MINUTE, t.duracion_minutos, t.fecha_hora) AS fecha_fin,
           t.codclie, c.nomclie, c.telclie,
           t.codmasc, m.nommasc, e.nombre_especie,
           t.codigo_veterinario, u.nomusu AS veterinario,
           t.codigo_tipo_atencion, ta.nombre_tipo_atencion,
           t.motivo, t.estado, t.observacion,
           t.codigo_atencion, a.numero_atencion
    FROM dbo.Turnos t
    LEFT JOIN dbo.Clientes       c  ON c.codclie = t.codclie
    LEFT JOIN dbo.Mascotas       m  ON m.codmasc = t.codmasc
    LEFT JOIN dbo.Especies       e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Usuarios       u  ON u.codusu = t.codigo_veterinario
    LEFT JOIN dbo.Tipos_Atencion ta ON ta.codigo_tipo_atencion = t.codigo_tipo_atencion
    LEFT JOIN dbo.Atenciones     a  ON a.codigo_atencion = t.codigo_atencion
    WHERE t.fecha_baja IS NULL
      AND CAST(t.fecha_hora AS DATE) BETWEEN @desde AND @hasta
      AND (@codigo_veterinario IS NULL OR t.codigo_veterinario = @codigo_veterinario)
    ORDER BY t.fecha_hora;
END;
GO


/* LOTES POR VENCER.

   Los dias de aviso salen de la configuracion -stock_dias_aviso_vencimiento,
   hoy en 60-, que es la MISMA que ya usa la consulta de stock. Un solo
   lugar donde cambiar el criterio.

   Solo lo que TIENE stock: un lote vencido con cantidad cero ya no es un
   problema, es historia.

   IMPORTANTE: esto avisa, no descarta. Sacar del stock lo vencido es un
   ajuste con el motivo VENCIMIENTO, que ya existe en Motivos_Ajuste. */
CREATE OR ALTER PROCEDURE dbo.buscar_lotes_por_vencer
    @dias           INT = NULL,
    @codigo_almacen INT = NULL,
    @incluir_vencidos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SET @dias = ISNULL(@dias, TRY_CAST(dbo.ObtenerConfiguracion('stock_dias_aviso_vencimiento', '60') AS INT));
    SET @dias = ISNULL(@dias, 60);

    DECLARE @limite DATE = DATEADD(DAY, @dias, @hoy);

    SELECT l.Codigo_lote, l.numero_lote, l.Fecha_vencimiento,
           DATEDIFF(DAY, @hoy, l.Fecha_vencimiento) AS dias,
           CASE WHEN l.Fecha_vencimiento < @hoy THEN 'VENCIDO' ELSE 'POR VENCER' END AS situacion,
           p.codigo_producto, p.nombre AS nombre_producto, p.codigo_barras,
           um.nombre_unidad AS unidad,
           s.codigo_almacen, a.nombre_almacen,
           s.cantidad,
           CAST(s.cantidad * ISNULL(p.costo_promedio, 0) AS DECIMAL(18,2)) AS valor
    FROM dbo.Stock s
    JOIN dbo.lote_productos l ON l.Codigo_lote = s.Codigo_lote
    JOIN dbo.productos      p ON p.codigo_producto = s.codigo_producto
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    LEFT JOIN dbo.almacenes     a  ON a.codigo_almacen = s.codigo_almacen
    WHERE s.cantidad > 0
      AND l.Fecha_vencimiento IS NOT NULL
      AND l.Fecha_vencimiento <= @limite
      AND (ISNULL(@incluir_vencidos, 1) = 1 OR l.Fecha_vencimiento >= @hoy)
      AND (@codigo_almacen IS NULL OR s.codigo_almacen = @codigo_almacen)
      AND p.fecha_baja IS NULL
    ORDER BY l.Fecha_vencimiento, p.nombre;
END;
GO


/* Buscador de mascotas por texto: por nombre de la mascota, del dueno, por
   microchip o por documento del dueno. */
CREATE OR ALTER PROCEDURE dbo.buscar_mascotas_texto
    @texto VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @like VARCHAR(102) = '%' + LTRIM(RTRIM(@texto)) + '%';
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT TOP 20
           m.codmasc, m.nommasc, m.sexo, m.peso_actual, m.microchip,
           m.fallecida,
           e.nombre_especie, r.nombre_raza,
           m.codclie, c.nomclie, c.telclie, c.documento,
           CASE WHEN m.FechaNacimiento IS NULL THEN NULL
                ELSE DATEDIFF(MONTH, m.FechaNacimiento, @hoy) END AS edad_meses,
           (SELECT MAX(a.fecha) FROM dbo.Atenciones a
            WHERE a.codmasc = m.codmasc AND a.fecha_baja IS NULL) AS ultima_atencion
    FROM dbo.Mascotas m
    LEFT JOIN dbo.Especies e ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas    r ON r.codigo_raza = m.codigo_raza
    LEFT JOIN dbo.Clientes c ON c.codclie = m.codclie
    WHERE m.fecha_baja IS NULL
      AND (m.nommasc LIKE @like OR c.nomclie LIKE @like
           OR m.microchip LIKE @like OR c.documento LIKE @like
           OR CAST(m.codmasc AS VARCHAR(20)) = LTRIM(RTRIM(@texto)))
    ORDER BY ISNULL(m.fallecida, 0), m.nommasc;
END;
GO


/* Los catalogos que necesitan las pantallas. */
CREATE OR ALTER PROCEDURE dbo.buscar_catalogos_clinica
AS
BEGIN
    SET NOCOUNT ON;

    SELECT codigo_tipo_atencion, nombre_tipo_atencion
    FROM dbo.Tipos_Atencion WHERE fecha_baja IS NULL ORDER BY nombre_tipo_atencion;

    SELECT tv.codigo_tipo_vacuna, tv.nombre_tipo_vacuna, tv.codigo_especie,
           e.nombre_especie, tv.es_desparasitacion, tv.dosis_iniciales,
           tv.dias_entre_dosis, tv.meses_revacunacion, tv.observacion
    FROM dbo.Tipos_Vacuna tv
    LEFT JOIN dbo.Especies e ON e.codigo_especie = tv.codigo_especie
    WHERE tv.fecha_baja IS NULL
    ORDER BY tv.es_desparasitacion, tv.nombre_tipo_vacuna;
END;
GO


/* =========================================================================
   14. EL MENU

   Un modulo propio: la parte clinica no es Ventas ni Compras.
   ========================================================================= */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos WHERE nommod = 'Clinica' ORDER BY codmod);

IF @codmod IS NULL
BEGIN
    INSERT INTO dbo.Modulos (nommod) VALUES ('Clinica');
    SET @codmod = SCOPE_IDENTITY();
    PRINT 'Modulo Clinica creado.';
END

INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
SELECT @codmod, s.nombre, s.descripcion, s.url
FROM (VALUES
    ('Historia Clinica', 'Atenciones, signos, diagnostico y tratamiento', '../historia_clinica/'),
    ('Agenda de Turnos', 'Quien viene, cuando y con que veterinario',      '../agenda/'),
    ('Vacunas',          'Aplicadas y a quien le toca',                    '../vacunas/'),
    ('Por Vencer',       'Lotes de medicamentos proximos a vencer',        '../vencimientos/')
) s(nombre, descripcion, url)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Submodulos x WHERE x.codmod = @codmod AND x.url_menu = s.url);

PRINT 'Submodulos de Clinica al dia.';
GO

/* Permisos: Administrador y Empleado. La clinica la usa todo el que
   atiende, no solo el dueno. */
;WITH sc(codsubmod) AS (
    SELECT s.codsubmod FROM dbo.Submodulos s
    JOIN dbo.Modulos m ON m.codmod = s.codmod
    WHERE m.nommod = 'Clinica'
),
roles_c(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Empleado'
),
permisos_c(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Actualizar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_c r CROSS JOIN sc s CROSS JOIN permisos_c p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Permisos de Clinica al dia.';
GO


/* =========================================================================
   15. COMPROBACION

   SSMS corre lote por lote y sigue aunque uno falle. Este bloque tira un
   error ruidoso al final si falta algo.
   ========================================================================= */
DECLARE @faltan NVARCHAR(2000) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Tipos_Atencion'), ('dbo.Atenciones'), ('dbo.Atenciones_Consumos'),
             ('dbo.Tipos_Vacuna'), ('dbo.Aplicaciones'), ('dbo.Turnos'),
             ('dbo.ProximaFechaVacuna'),
             ('dbo.GuardarAtencion'), ('dbo.CerrarAtencion'), ('dbo.AnularAtencion'),
             ('dbo.RegistrarConsumoAtencion'), ('dbo.AnularConsumoAtencion'),
             ('dbo.GuardarAplicacion'), ('dbo.AnularAplicacion'),
             ('dbo.GuardarTurno'), ('dbo.CambiarEstadoTurno'),
             ('dbo.buscar_atenciones'), ('dbo.buscar_atencion'), ('dbo.historia_mascota'),
             ('dbo.buscar_vacunas_pendientes'), ('dbo.buscar_turnos'),
             ('dbo.buscar_lotes_por_vencer'), ('dbo.buscar_mascotas_texto'),
             ('dbo.buscar_veterinarios'), ('dbo.buscar_catalogos_clinica')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan + N'-- busca el error mas arriba en los mensajes.';
    THROW 50001, @faltan, 1;
END

IF COL_LENGTH('dbo.Usuarios', 'es_veterinario') IS NULL
    THROW 50001, N'Falta dbo.Usuarios.es_veterinario: el ALTER no entro.', 1;

PRINT 'Todo creado: 6 tablas, 1 funcion y 18 procedimientos.';
GO

PRINT '--- tipos de atencion ---';
SELECT * FROM dbo.Tipos_Atencion ORDER BY nombre_tipo_atencion;
GO

PRINT '--- plan de vacunas ---';
SELECT tv.nombre_tipo_vacuna, e.nombre_especie, tv.es_desparasitacion,
       tv.dosis_iniciales, tv.dias_entre_dosis, tv.meses_revacunacion
FROM dbo.Tipos_Vacuna tv LEFT JOIN dbo.Especies e ON e.codigo_especie = tv.codigo_especie
ORDER BY tv.es_desparasitacion, tv.nombre_tipo_vacuna;
GO

PRINT '--- lotes por vencer (con los dias de la configuracion) ---';
EXEC dbo.buscar_lotes_por_vencer;
GO

PRINT '--- quien puede atender ---';
EXEC dbo.buscar_veterinarios;
GO


/* =========================================================================
   16. PENDIENTES CONSCIENTES

   - FACTURAR LA ATENCION. Los consumos ya llevan facturable y precio, pero
     todavia no hay un boton que arme la venta con eso. Es el paso que
     sigue.
   - RECETAS Y CERTIFICADOS imprimibles (vacunacion, salud para viaje).
   - INTERNACION: dias, evolucion diaria, tratamientos aplicados.
   - DESCARTAR LO VENCIDO desde la pantalla de avisos. El motivo
     VENCIMIENTO ya existe en Motivos_Ajuste; falta el boton que haga el
     ajuste de salida.
   - RECORDATORIOS AUTOMATICOS por WhatsApp o mail. Hoy la lista de a quien
     llamar esta; el llamado lo hace una persona.
   - El consumo sale por FEFO automatico. Si se necesita elegir el lote a
     mano -un tratamiento que sigue con el lote empezado-, hay que pasarle
     el lote a RegistrarSalidaStock, que ya lo acepta.
   ========================================================================= */
