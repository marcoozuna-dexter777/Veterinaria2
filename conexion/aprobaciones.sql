/* =========================================================================
   APROBACION DE SOLICITUDES DE COMPRA + NOTIFICACIONES

   Como quedo definido:

   - Los niveles los configura la empresa: son filas de dbo.Niveles_Aprobacion,
     no estan escritos en el codigo. Se agregan y se sacan desde su pantalla.
   - Cada nivel tiene un ROL aprobador. Cualquier usuario con ese rol puede
     responder ese nivel; no se atan personas al circuito.
   - El circuito es EN ORDEN: al nivel 2 le llega recien cuando el 1 aprobo.
   - En cada nivel ALCANZA CON UNO. El primero que responde resuelve.
   - Un rechazo devuelve la solicitud al solicitante, que la corrige y la
     vuelve a enviar: ahi el circuito arranca otra vez desde el primer nivel.

   Las notificaciones se guardan por ROL, no por persona, justamente porque
   cualquiera del rol puede responder: si se mandaran a un usuario, el resto
   del equipo no se enteraria.

   Idempotente. Va por SSMS: el usuario de la aplicacion no tiene DDL.
   ========================================================================= */
USE [Veterinaria]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

/* =========================================================================
   1. LOS NIVELES QUE CONFIGURA LA EMPRESA
   ========================================================================= */
IF OBJECT_ID('dbo.Niveles_Aprobacion', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Niveles_Aprobacion (
        codigo_nivel         INT IDENTITY(1,1) NOT NULL,

        /* La POSICION en el circuito: 1 responde primero, 2 despues. Es lo
           que ordena el recorrido, no el codigo interno. */
        nivel                INT           NOT NULL,

        nomnivel             VARCHAR(100)  NOT NULL,   -- "Jefe de Area", "Gerencia"
        codrol               INT           NOT NULL,   -- quien puede responderlo

        fecha_alta           DATETIME      NULL CONSTRAINT DF_Niveles_Aprobacion_fecha_alta DEFAULT (GETDATE()),
        fecha_modificacion   DATETIME      NULL,
        usuario_modificacion INT           NULL,

        /* Baja logica, igual que el resto del sistema: un nivel que se saca
           no se borra, asi las solicitudes viejas siguen mostrando por donde
           pasaron. */
        fecha_baja           DATETIME      NULL,

        CONSTRAINT PK_Niveles_Aprobacion PRIMARY KEY (codigo_nivel),
        CONSTRAINT FK_Niveles_Aprobacion_roles FOREIGN KEY (codrol) REFERENCES dbo.Roles (codrol),
        CONSTRAINT CK_Niveles_Aprobacion_nivel CHECK (nivel > 0)
    );

    /* Dos niveles activos no pueden compartir posicion. Filtrado por
       fecha_baja: un nivel dado de baja deja su numero libre. */
    CREATE UNIQUE INDEX UX_Niveles_Aprobacion_nivel
        ON dbo.Niveles_Aprobacion (nivel) WHERE fecha_baja IS NULL;
END
GO

/* =========================================================================
   2. LO QUE PASO CON CADA SOLICITUD EN CADA NIVEL

   Una fila por nivel y por solicitud. Es el historial: quien respondio,
   cuando y por que. No se pisa ni se borra.

   El "intento" existe por el reenvio: si una solicitud se rechaza y se
   vuelve a mandar, las filas viejas quedan como intento 1 y las nuevas son
   el intento 2. Sin eso, o se pierde el historial o no se sabe cual vale.
   ========================================================================= */
IF OBJECT_ID('dbo.Aprobaciones_Solicitud', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Aprobaciones_Solicitud (
        codigo_aprobacion  INT IDENTITY(1,1) NOT NULL,
        codigo_solicitud   INT           NOT NULL,
        intento            INT           NOT NULL CONSTRAINT DF_Aprobaciones_intento DEFAULT (1),

        nivel              INT           NOT NULL,
        nomnivel           VARCHAR(100)  NOT NULL,   -- copiado: el nivel puede cambiar de nombre despues
        codrol             INT           NOT NULL,   -- copiado por el mismo motivo

        /* PENDIENTE mientras no le toca o esta esperando respuesta. */
        resultado          VARCHAR(12)   NOT NULL CONSTRAINT DF_Aprobaciones_resultado DEFAULT ('PENDIENTE'),

        codusu             INT           NULL,       -- quien respondio
        fecha_respuesta    DATETIME      NULL,
        comentario         VARCHAR(255)  NULL,       -- obligatorio al rechazar

        fecha_alta         DATETIME      NULL CONSTRAINT DF_Aprobaciones_fecha_alta DEFAULT (GETDATE()),

        CONSTRAINT PK_Aprobaciones_Solicitud PRIMARY KEY (codigo_aprobacion),
        CONSTRAINT FK_Aprobaciones_solicitud FOREIGN KEY (codigo_solicitud) REFERENCES dbo.Solicitudes_Compra (codigo_solicitud),
        CONSTRAINT FK_Aprobaciones_rol       FOREIGN KEY (codrol)   REFERENCES dbo.Roles (codrol),
        CONSTRAINT FK_Aprobaciones_usuario   FOREIGN KEY (codusu)   REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_Aprobaciones_resultado CHECK (resultado IN ('PENDIENTE','APROBADA','RECHAZADA')),
        CONSTRAINT UQ_Aprobaciones_nivel UNIQUE (codigo_solicitud, intento, nivel)
    );
END
GO

/* =========================================================================
   3. NOTIFICACIONES

   Van a un ROL y no a una persona: cualquiera de ese rol puede responder el
   nivel, asi que si se le mandara a uno solo el resto no se entera. La
   notificacion al SOLICITANTE -cuando le aprueban o le rechazan- si va a un
   usuario: ahi el destinatario es uno solo.

   Por eso las dos columnas admiten NULL y el CHECK exige exactamente una.
   ========================================================================= */
IF OBJECT_ID('dbo.Notificaciones', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Notificaciones (
        codigo_notificacion INT IDENTITY(1,1) NOT NULL,

        codrol              INT           NULL,   -- destinatario: un rol entero
        codusu              INT           NULL,   -- o una persona

        titulo              VARCHAR(150)  NOT NULL,
        mensaje             VARCHAR(500)  NOT NULL,
        url                 VARCHAR(255)  NULL,   -- a donde lleva el click
        icono               VARCHAR(60)   NULL,

        /* De donde salio, para poder ir al registro y para no duplicar. */
        origen              VARCHAR(40)   NULL,   -- 'SOLICITUD_COMPRA'
        codigo_origen       INT           NULL,

        leida               BIT           NOT NULL CONSTRAINT DF_Notificaciones_leida DEFAULT (0),
        fecha_leida         DATETIME      NULL,
        usuario_leida       INT           NULL,   -- quien la leyo, si era de un rol

        fecha_alta          DATETIME      NULL CONSTRAINT DF_Notificaciones_fecha_alta DEFAULT (GETDATE()),

        CONSTRAINT PK_Notificaciones PRIMARY KEY (codigo_notificacion),
        CONSTRAINT FK_Notificaciones_rol     FOREIGN KEY (codrol)        REFERENCES dbo.Roles (codrol),
        CONSTRAINT FK_Notificaciones_usuario FOREIGN KEY (codusu)        REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT FK_Notificaciones_leida   FOREIGN KEY (usuario_leida) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_Notificaciones_destino CHECK (
            (codrol IS NOT NULL AND codusu IS NULL) OR
            (codrol IS NULL AND codusu IS NOT NULL))
    );

    CREATE INDEX IX_Notificaciones_pendientes ON dbo.Notificaciones (leida, fecha_alta DESC);
END
GO

/* =========================================================================
   4. EN QUE PUNTO DEL CIRCUITO ESTA CADA SOLICITUD

   Va en Solicitudes_Compra y no se deduce del historial: se consulta en cada
   listado y en cada apertura, y recorrer las aprobaciones para saberlo
   seria una consulta por fila.

   codesta -el estado que elige el usuario- NO se toca: son dos cosas
   distintas. Una solicitud puede estar "Pendiente" para el negocio y
   "EN_APROBACION" para el circuito.
   ========================================================================= */
IF COL_LENGTH('dbo.Solicitudes_Compra', 'estado_aprobacion') IS NULL
    ALTER TABLE dbo.Solicitudes_Compra
        ADD estado_aprobacion VARCHAR(15) NULL;
GO
IF COL_LENGTH('dbo.Solicitudes_Compra', 'nivel_actual') IS NULL
    ALTER TABLE dbo.Solicitudes_Compra ADD nivel_actual INT NULL;
GO
IF COL_LENGTH('dbo.Solicitudes_Compra', 'intento_aprobacion') IS NULL
    ALTER TABLE dbo.Solicitudes_Compra ADD intento_aprobacion INT NULL;
GO

/* Las que ya existen quedan en BORRADOR: nunca pasaron por un circuito. */
UPDATE dbo.Solicitudes_Compra
SET estado_aprobacion = 'BORRADOR', intento_aprobacion = 0
WHERE estado_aprobacion IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Solicitudes_estado_aprobacion')
    ALTER TABLE dbo.Solicitudes_Compra ADD CONSTRAINT CK_Solicitudes_estado_aprobacion
        CHECK (estado_aprobacion IN ('BORRADOR','EN_APROBACION','APROBADA','RECHAZADA'));
GO


/* =========================================================================
   5. GuardarActualizarNivelAprobacion - el ABM de los niveles
   ========================================================================= */
IF OBJECT_ID('dbo.GuardarActualizarNivelAprobacion', 'P') IS NOT NULL DROP PROCEDURE dbo.GuardarActualizarNivelAprobacion;
GO
CREATE PROCEDURE [dbo].[GuardarActualizarNivelAprobacion]
    @UsuarioID    INT,
    @CodigoNivel  INT = NULL,
    @nivel        INT,
    @nomnivel     VARCHAR(100),
    @codrol       INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @PuedeGuardar BIT = 0, @PuedeActualizar BIT = 0;

    SELECT
        @PuedeGuardar    = MAX(CASE WHEN p.nomper = 'Guardar'    THEN 1 ELSE 0 END),
        @PuedeActualizar = MAX(CASE WHEN p.nomper = 'Actualizar' THEN 1 ELSE 0 END)
    FROM Usuarios u
    LEFT JOIN UsuariosRoles ur ON u.codusu = ur.codusu
    LEFT JOIN PermisosRoles pr ON ur.codrol = pr.codrol
    LEFT JOIN Permisos p       ON pr.codper = p.codper
    WHERE u.codusu = @UsuarioID;

    IF (@CodigoNivel IS NOT NULL AND @PuedeActualizar = 0)
    BEGIN RAISERROR ('No tienes permiso para actualizar.', 16, 1); RETURN; END

    IF (@CodigoNivel IS NULL AND @PuedeGuardar = 0)
    BEGIN RAISERROR ('No tienes permiso para guardar.', 16, 1); RETURN; END

    IF (@nivel <= 0)
    BEGIN RAISERROR ('El nivel tiene que ser mayor que cero.', 16, 1); RETURN; END

    /* La posicion no se puede repetir entre niveles vigentes: dos "nivel 2"
       dejarian el circuito sin un orden definido. */
    IF EXISTS (SELECT 1 FROM Niveles_Aprobacion
               WHERE nivel = @nivel AND fecha_baja IS NULL
                 AND (@CodigoNivel IS NULL OR codigo_nivel <> @CodigoNivel))
    BEGIN
        RAISERROR ('Ya hay un nivel %d activo. Cambia el numero o da de baja el otro.', 16, 1, @nivel);
        RETURN;
    END

    IF (@CodigoNivel IS NOT NULL)
    BEGIN
        UPDATE Niveles_Aprobacion
        SET nivel = @nivel, nomnivel = @nomnivel, codrol = @codrol,
            usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
        WHERE codigo_nivel = @CodigoNivel;

        IF @@ROWCOUNT = 0
        BEGIN RAISERROR ('El nivel %d no existe.', 16, 1, @CodigoNivel); RETURN; END

        SELECT @CodigoNivel AS CodigoNivel;
        RETURN;
    END

    INSERT INTO Niveles_Aprobacion (nivel, nomnivel, codrol, fecha_alta)
    VALUES (@nivel, @nomnivel, @codrol, GETDATE());

    SELECT SCOPE_IDENTITY() AS CodigoNivel;
END;
GO


/* =========================================================================
   6. EliminarNivelAprobacion - baja logica

   No se borra la fila: las solicitudes que ya pasaron por ese nivel tienen
   que poder seguir mostrando por donde pasaron.
   ========================================================================= */
IF OBJECT_ID('dbo.EliminarNivelAprobacion', 'P') IS NOT NULL DROP PROCEDURE dbo.EliminarNivelAprobacion;
GO
CREATE PROCEDURE [dbo].[EliminarNivelAprobacion]
    @UsuarioID   INT,
    @CodigoNivel INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @PuedeEliminar BIT = 0;

    SELECT @PuedeEliminar = MAX(CASE WHEN p.nomper = 'Eliminar' THEN 1 ELSE 0 END)
    FROM Usuarios u
    LEFT JOIN UsuariosRoles ur ON u.codusu  = ur.codusu
    LEFT JOIN PermisosRoles pr ON ur.codrol = pr.codrol
    LEFT JOIN Permisos p       ON pr.codper = p.codper
    WHERE u.codusu = @UsuarioID;

    IF (@PuedeEliminar = 0)
    BEGIN RAISERROR ('No tienes permiso para eliminar.', 16, 1); RETURN; END

    IF NOT EXISTS (SELECT 1 FROM Niveles_Aprobacion WHERE codigo_nivel = @CodigoNivel AND fecha_baja IS NULL)
    BEGIN RAISERROR ('El nivel no existe o ya estaba dado de baja.', 16, 1); RETURN; END

    /* Con solicitudes en curso no se saca: quedarian esperando a un nivel
       que ya no existe y nadie podria responderlas. */
    IF EXISTS (SELECT 1
               FROM Aprobaciones_Solicitud a
               JOIN Solicitudes_Compra s ON s.codigo_solicitud = a.codigo_solicitud
               JOIN Niveles_Aprobacion n ON n.codigo_nivel = @CodigoNivel
               WHERE s.estado_aprobacion = 'EN_APROBACION'
                 AND a.intento   = s.intento_aprobacion
                 AND a.nivel     = n.nivel
                 AND a.resultado = 'PENDIENTE')
    BEGIN
        RAISERROR ('Hay solicitudes esperando en ese nivel. Resolvelas antes de sacarlo.', 16, 1);
        RETURN;
    END

    UPDATE Niveles_Aprobacion
    SET fecha_baja = GETDATE(), usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
    WHERE codigo_nivel = @CodigoNivel;
END;
GO


/* =========================================================================
   7. buscar_niveles_aprobacion - los niveles vigentes, en orden
   ========================================================================= */
IF OBJECT_ID('dbo.buscar_niveles_aprobacion', 'P') IS NOT NULL DROP PROCEDURE dbo.buscar_niveles_aprobacion;
GO
CREATE PROCEDURE [dbo].[buscar_niveles_aprobacion]
AS
BEGIN
    SET NOCOUNT ON;

    SELECT n.codigo_nivel, n.nivel, n.nomnivel, n.codrol, r.nomrol
    FROM dbo.Niveles_Aprobacion n
    LEFT JOIN dbo.Roles r ON r.codrol = n.codrol
    WHERE n.fecha_baja IS NULL
    ORDER BY n.nivel;
END;
GO


/* =========================================================================
   8. EnviarSolicitudAprobacion

   Arma el circuito: una fila PENDIENTE por cada nivel vigente, deja la
   solicitud EN_APROBACION parada en el primero y avisa al rol que le toca.

   Se puede enviar una solicitud en BORRADOR o una RECHAZADA que se corrigio.
   En el segundo caso sube el intento: las filas del intento anterior quedan
   como historial y no se mezclan con las nuevas.
   ========================================================================= */
IF OBJECT_ID('dbo.EnviarSolicitudAprobacion', 'P') IS NOT NULL DROP PROCEDURE dbo.EnviarSolicitudAprobacion;
GO
CREATE PROCEDURE [dbo].[EnviarSolicitudAprobacion]
    @UsuarioID       INT,
    @CodigoSolicitud INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @estado VARCHAR(15), @intento INT, @numero VARCHAR(20), @codusu_sol INT;

    SELECT @estado = estado_aprobacion, @intento = ISNULL(intento_aprobacion, 0),
           @numero = numero_sc, @codusu_sol = codusu
    FROM Solicitudes_Compra
    WHERE codigo_solicitud = @CodigoSolicitud AND fecha_baja IS NULL;

    IF @numero IS NULL
    BEGIN RAISERROR ('La solicitud %d no existe.', 16, 1, @CodigoSolicitud); RETURN; END

    IF @estado = 'EN_APROBACION'
    BEGIN RAISERROR ('Esa solicitud ya esta en aprobacion.', 16, 1); RETURN; END

    IF @estado = 'APROBADA'
    BEGIN RAISERROR ('Esa solicitud ya esta aprobada.', 16, 1); RETURN; END

    /* Solo el que la creo la manda a aprobar. */
    IF @codusu_sol <> @UsuarioID
    BEGIN RAISERROR ('Solo quien creo la solicitud puede enviarla a aprobacion.', 16, 1); RETURN; END

    IF NOT EXISTS (SELECT 1 FROM Niveles_Aprobacion WHERE fecha_baja IS NULL)
    BEGIN
        RAISERROR ('No hay ningun nivel de aprobacion configurado. Carga al menos uno.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM Detalles_Solicitud_Compra WHERE codigo_solicitud = @CodigoSolicitud)
    BEGIN
        RAISERROR ('La solicitud no tiene ningun producto cargado.', 16, 1);
        RETURN;
    END

    SET @intento = @intento + 1;

    BEGIN TRANSACTION;

        INSERT INTO Aprobaciones_Solicitud (codigo_solicitud, intento, nivel, nomnivel, codrol, resultado)
        SELECT @CodigoSolicitud, @intento, n.nivel, n.nomnivel, n.codrol, 'PENDIENTE'
        FROM Niveles_Aprobacion n
        WHERE n.fecha_baja IS NULL;

        DECLARE @primero INT = (SELECT MIN(nivel) FROM Niveles_Aprobacion WHERE fecha_baja IS NULL);

        UPDATE Solicitudes_Compra
        SET estado_aprobacion  = 'EN_APROBACION',
            nivel_actual       = @primero,
            intento_aprobacion = @intento,
            usuario_modificacion = @UsuarioID,
            fecha_modificacion   = GETDATE()
        WHERE codigo_solicitud = @CodigoSolicitud;

        /* Aviso al rol que tiene que responder primero. */
        INSERT INTO Notificaciones (codrol, titulo, mensaje, url, icono, origen, codigo_origen)
        SELECT a.codrol,
               'Solicitud ' + @numero + ' para aprobar',
               'La solicitud ' + @numero + ' espera tu aprobacion en el nivel ' + a.nomnivel + '.',
               '../Solicitud_de_Compras/', 'inventory',
               'SOLICITUD_COMPRA', @CodigoSolicitud
        FROM Aprobaciones_Solicitud a
        WHERE a.codigo_solicitud = @CodigoSolicitud AND a.intento = @intento AND a.nivel = @primero;

    COMMIT TRANSACTION;

    SELECT @CodigoSolicitud AS CodigoSolicitud, @primero AS nivel_actual;
END;
GO


/* =========================================================================
   9. ResponderSolicitudAprobacion - aprobar o rechazar un nivel

   Un solo procedimiento para las dos respuestas: comparten todos los
   controles y solo cambia el final. Separarlos era repetir el mismo
   preambulo dos veces.
   ========================================================================= */
IF OBJECT_ID('dbo.ResponderSolicitudAprobacion', 'P') IS NOT NULL DROP PROCEDURE dbo.ResponderSolicitudAprobacion;
GO
CREATE PROCEDURE [dbo].[ResponderSolicitudAprobacion]
    @UsuarioID       INT,
    @CodigoSolicitud INT,
    @resultado       VARCHAR(12),          -- 'APROBADA' o 'RECHAZADA'
    @comentario      VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @resultado NOT IN ('APROBADA','RECHAZADA')
    BEGIN RAISERROR ('La respuesta tiene que ser APROBADA o RECHAZADA.', 16, 1); RETURN; END

    /* El motivo del rechazo no es opcional: sin el, el solicitante no sabe
       que corregir y el historial no sirve para nada. */
    IF @resultado = 'RECHAZADA' AND (@comentario IS NULL OR LTRIM(RTRIM(@comentario)) = '')
    BEGIN RAISERROR ('Para rechazar hay que escribir el motivo.', 16, 1); RETURN; END

    DECLARE @estado VARCHAR(15), @nivel INT, @intento INT, @numero VARCHAR(20), @codusu_sol INT;

    SELECT @estado = estado_aprobacion, @nivel = nivel_actual,
           @intento = intento_aprobacion, @numero = numero_sc, @codusu_sol = codusu
    FROM Solicitudes_Compra
    WHERE codigo_solicitud = @CodigoSolicitud AND fecha_baja IS NULL;

    IF @numero IS NULL
    BEGIN RAISERROR ('La solicitud %d no existe.', 16, 1, @CodigoSolicitud); RETURN; END

    IF @estado <> 'EN_APROBACION'
    BEGIN RAISERROR ('Esa solicitud no esta esperando aprobacion.', 16, 1); RETURN; END

    DECLARE @codrol_nivel INT, @nomnivel VARCHAR(100), @codigo_aprobacion INT;

    SELECT @codigo_aprobacion = codigo_aprobacion, @codrol_nivel = codrol, @nomnivel = nomnivel
    FROM Aprobaciones_Solicitud
    WHERE codigo_solicitud = @CodigoSolicitud AND intento = @intento
      AND nivel = @nivel AND resultado = 'PENDIENTE';

    IF @codigo_aprobacion IS NULL
    BEGIN RAISERROR ('Ese nivel ya fue respondido.', 16, 1); RETURN; END

    /* Quien responde tiene que tener el rol del nivel. Se comprueba ACA y no
       solo en la pantalla: el boton se puede esconder, el endpoint no. */
    IF NOT EXISTS (SELECT 1 FROM UsuariosRoles WHERE codusu = @UsuarioID AND codrol = @codrol_nivel)
    BEGIN
        RAISERROR ('No tenes el rol que aprueba este nivel.', 16, 1);
        RETURN;
    END

    /* Nadie se aprueba su propia solicitud. */
    IF @codusu_sol = @UsuarioID
    BEGIN RAISERROR ('No podes aprobar tu propia solicitud.', 16, 1); RETURN; END

    BEGIN TRANSACTION;

        UPDATE Aprobaciones_Solicitud
        SET resultado = @resultado, codusu = @UsuarioID,
            fecha_respuesta = GETDATE(), comentario = @comentario
        WHERE codigo_aprobacion = @codigo_aprobacion;

        IF @resultado = 'RECHAZADA'
        BEGIN
            /* Los niveles que faltaban ya no se responden: el circuito se
               corto aca. Quedan como PENDIENTE del intento viejo, que es el
               historial de hasta donde llego. */
            UPDATE Solicitudes_Compra
            SET estado_aprobacion = 'RECHAZADA', nivel_actual = NULL,
                usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
            WHERE codigo_solicitud = @CodigoSolicitud;

            INSERT INTO Notificaciones (codusu, titulo, mensaje, url, icono, origen, codigo_origen)
            VALUES (@codusu_sol,
                    'Solicitud ' + @numero + ' rechazada',
                    'La rechazaron en ' + @nomnivel + '. Motivo: ' + @comentario,
                    '../Solicitud_de_Compras/', 'block',
                    'SOLICITUD_COMPRA', @CodigoSolicitud);

            COMMIT TRANSACTION;
            SELECT 'RECHAZADA' AS estado_aprobacion, NULL AS nivel_actual;
            RETURN;
        END

        /* Aprobada: si hay otro nivel por delante, le toca a ese. */
        DECLARE @siguiente INT = (
            SELECT MIN(nivel) FROM Aprobaciones_Solicitud
            WHERE codigo_solicitud = @CodigoSolicitud AND intento = @intento
              AND resultado = 'PENDIENTE' AND nivel > @nivel);

        IF @siguiente IS NOT NULL
        BEGIN
            UPDATE Solicitudes_Compra
            SET nivel_actual = @siguiente,
                usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
            WHERE codigo_solicitud = @CodigoSolicitud;

            INSERT INTO Notificaciones (codrol, titulo, mensaje, url, icono, origen, codigo_origen)
            SELECT a.codrol,
                   'Solicitud ' + @numero + ' para aprobar',
                   'La solicitud ' + @numero + ' espera tu aprobacion en el nivel ' + a.nomnivel + '.',
                   '../Solicitud_de_Compras/', 'inventory',
                   'SOLICITUD_COMPRA', @CodigoSolicitud
            FROM Aprobaciones_Solicitud a
            WHERE a.codigo_solicitud = @CodigoSolicitud AND a.intento = @intento AND a.nivel = @siguiente;

            COMMIT TRANSACTION;
            SELECT 'EN_APROBACION' AS estado_aprobacion, @siguiente AS nivel_actual;
            RETURN;
        END

        /* Era el ultimo nivel. */
        UPDATE Solicitudes_Compra
        SET estado_aprobacion = 'APROBADA', nivel_actual = NULL,
            usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
        WHERE codigo_solicitud = @CodigoSolicitud;

        INSERT INTO Notificaciones (codusu, titulo, mensaje, url, icono, origen, codigo_origen)
        VALUES (@codusu_sol,
                'Solicitud ' + @numero + ' aprobada',
                'Paso todos los niveles de aprobacion.',
                '../Solicitud_de_Compras/', 'check_circle',
                'SOLICITUD_COMPRA', @CodigoSolicitud);

    COMMIT TRANSACTION;

    SELECT 'APROBADA' AS estado_aprobacion, NULL AS nivel_actual;
END;
GO


/* =========================================================================
   10. buscar_aprobaciones_solicitud - el historial de una solicitud
   ========================================================================= */
IF OBJECT_ID('dbo.buscar_aprobaciones_solicitud', 'P') IS NOT NULL DROP PROCEDURE dbo.buscar_aprobaciones_solicitud;
GO
CREATE PROCEDURE [dbo].[buscar_aprobaciones_solicitud](@codigo_solicitud INT)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT a.intento, a.nivel, a.nomnivel, a.resultado,
           a.fecha_respuesta, a.comentario,
           r.nomrol, u.nomusu AS respondio
    FROM dbo.Aprobaciones_Solicitud a
    LEFT JOIN dbo.Roles    r ON r.codrol = a.codrol
    LEFT JOIN dbo.Usuarios u ON u.codusu = a.codusu
    WHERE a.codigo_solicitud = @codigo_solicitud
    ORDER BY a.intento DESC, a.nivel;
END;
GO


/* =========================================================================
   11. buscar_notificaciones - las del usuario, por si mismo y por su rol
   ========================================================================= */
IF OBJECT_ID('dbo.buscar_notificaciones', 'P') IS NOT NULL DROP PROCEDURE dbo.buscar_notificaciones;
GO
CREATE PROCEDURE [dbo].[buscar_notificaciones](@codusu INT, @solo_sin_leer BIT = 0)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP 30
           n.codigo_notificacion, n.titulo, n.mensaje, n.url, n.icono,
           n.origen, n.codigo_origen, n.leida, n.fecha_alta
    FROM dbo.Notificaciones n
    WHERE (n.codusu = @codusu
           OR n.codrol IN (SELECT codrol FROM dbo.UsuariosRoles WHERE codusu = @codusu))
      AND (@solo_sin_leer = 0 OR n.leida = 0)
    ORDER BY n.fecha_alta DESC;
END;
GO

IF OBJECT_ID('dbo.MarcarNotificacionLeida', 'P') IS NOT NULL DROP PROCEDURE dbo.MarcarNotificacionLeida;
GO
/* @CodigoNotificacion en NULL marca todas las del usuario. */
CREATE PROCEDURE [dbo].[MarcarNotificacionLeida]
    @UsuarioID           INT,
    @CodigoNotificacion  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE n
    SET leida = 1, fecha_leida = GETDATE(), usuario_leida = @UsuarioID
    FROM dbo.Notificaciones n
    WHERE n.leida = 0
      AND (@CodigoNotificacion IS NULL OR n.codigo_notificacion = @CodigoNotificacion)
      AND (n.codusu = @UsuarioID
           OR n.codrol IN (SELECT codrol FROM dbo.UsuariosRoles WHERE codusu = @UsuarioID));

    SELECT @@ROWCOUNT AS marcadas;
END;
GO


/* =========================================================================
   12. EL MODULO DE NIVELES EN dbo.tabla / dbo.campos

   Se registra igual que los demas para que la grilla salga de la
   configuracion y no de una consulta escrita a mano.

   OJO: un campo con orden=1 es obligatorio. `listar` usa ese campo para el
   ORDER BY y si ninguno lo tiene, @orden queda NULL, el @sql entero se
   vuelve NULL y la grilla sale vacia sin decir por que.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.tabla WHERE nomtab = 'Niveles_Aprobacion')
    INSERT INTO dbo.tabla (nomtab) VALUES ('Niveles_Aprobacion');
GO

DECLARE @codtab INT = (SELECT codtab FROM dbo.tabla WHERE nomtab = 'Niveles_Aprobacion');

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @codtab)
BEGIN
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES
    ('dbo.Niveles_Aprobacion.codigo_nivel', 'codigo_nivel', 'CODIGO NIVEL', 'NO', 'NO', 'SI', NULL, @codtab,
     'dbo.Niveles_Aprobacion
    LEFT JOIN dbo.Roles ON dbo.Roles.codrol = dbo.Niveles_Aprobacion.codrol'),

    ('dbo.Niveles_Aprobacion.nivel',    'nivel',    'NIVEL',  'SI', 'NO', 'SI', 1, @codtab, NULL),
    ('dbo.Niveles_Aprobacion.nomnivel', 'nomnivel', 'NOMBRE', 'SI', 'SI', 'NO', 2, @codtab, NULL),
    ('dbo.Roles.nomrol',                'codrol',   'ROL QUE APRUEBA', 'SI', 'SI', 'NO', 3, @codtab, NULL);
END
GO


/* =========================================================================
   13. COMPROBACION
   ========================================================================= */
PRINT '--- niveles configurados ---';
EXEC dbo.buscar_niveles_aprobacion;
GO
PRINT '--- la grilla de niveles ---';
EXEC dbo.listar 'Niveles_Aprobacion';
GO
