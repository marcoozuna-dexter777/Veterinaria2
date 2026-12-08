/* =========================================================================
   APROBACION TAMBIEN PARA COMPRAS + ESTADOS AUTOMATICOS

   Tres cosas, y estan juntas porque se tocan entre si:

   1. El circuito deja de ser "de las solicitudes" y pasa a servir a
      cualquier documento. Compras usa el MISMO: los mismos niveles, los
      mismos procedimientos. La tabla Aprobaciones_Solicitud se convierte en
      dbo.Aprobaciones, con (origen, codigo_origen) en vez de una FK a
      Solicitudes_Compra.

      Se generaliza recien ahora, con el segundo caso real sobre la mesa, no
      antes: hasta hoy habria sido una capa para un solo usuario.

   2. El ESTADO deja de elegirse a mano. Lo escribe el circuito, y sigue
      siendo un codesta de dbo.estados como pidio Marco: Borrador ->
      En aprobacion -> Aprobado / Rechazado.

   3. Las grillas de Solicitud y Compras muestran en que nivel esta, quien
      respondio ultimo y cuando. Son columnas de la cabecera que mantienen
      los procedimientos, no una subconsulta por fila: la grilla sale de
      dbo.campos y ahi no entra un "ultimo registro de otra tabla".

   Idempotente. Va por SSMS.
   ========================================================================= */
USE [Veterinaria]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

/* =========================================================================
   1. LOS ESTADOS DEL CIRCUITO

   Se reusan los que ya estaban con ese nombre -Aprobado y Rechazado- y se
   crean los dos que faltaban. Rechazado estaba con activo=0; se prende,
   porque ahora es un estado al que se llega de verdad.

   Los procedimientos los buscan POR NOMBRE y no por numero: dbo.estados es
   identity y en otra base los codigos serian otros.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.estados WHERE nomesta = 'Borrador')
    INSERT INTO dbo.estados (nomesta, descripcion, activo)
    VALUES ('Borrador', 'Cargado pero todavía no enviado a aprobación.', 1);
GO
IF NOT EXISTS (SELECT 1 FROM dbo.estados WHERE nomesta = 'En aprobación')
    INSERT INTO dbo.estados (nomesta, descripcion, activo)
    VALUES ('En aprobación', 'Esperando respuesta de algún nivel del circuito.', 1);
GO
UPDATE dbo.estados SET activo = 1 WHERE nomesta IN ('Aprobado', 'Rechazado') AND activo = 0;
GO

/* Una funcion para no repetir el SELECT en cada procedimiento. TOP 1 por si
   algun dia hay dos filas con el mismo nombre: mejor una respuesta estable
   que un error a mitad de una transaccion. */
IF OBJECT_ID('dbo.EstadoPorNombre', 'FN') IS NOT NULL DROP FUNCTION dbo.EstadoPorNombre;
GO
CREATE FUNCTION dbo.EstadoPorNombre(@nombre VARCHAR(50))
RETURNS INT
AS
BEGIN
    RETURN (SELECT TOP 1 codesta FROM dbo.estados WHERE nomesta = @nombre ORDER BY codesta);
END;
GO


/* =========================================================================
   2. Aprobaciones_Solicitud -> Aprobaciones

   Se renombra y se le cambia la FK por (origen, codigo_origen). Las filas
   que ya estaban se migran como origen='SOLICITUD_COMPRA'.
   ========================================================================= */
IF OBJECT_ID('dbo.Aprobaciones', 'U') IS NULL
   AND OBJECT_ID('dbo.Aprobaciones_Solicitud', 'U') IS NOT NULL
BEGIN
    EXEC sp_rename 'dbo.Aprobaciones_Solicitud', 'Aprobaciones';
END
GO

/* La FK a Solicitudes_Compra ya no aplica: ahora la tabla guarda tambien
   compras, y una FK no puede apuntar a dos tablas. Lo que la reemplaza es el
   par (origen, codigo_origen) mas los procedimientos, que son los unicos que
   escriben aca. */
DECLARE @fk NVARCHAR(200) = (
    SELECT TOP 1 name FROM sys.foreign_keys
    WHERE parent_object_id = OBJECT_ID('dbo.Aprobaciones')
      AND referenced_object_id = OBJECT_ID('dbo.Solicitudes_Compra'));

IF @fk IS NOT NULL
    EXEC('ALTER TABLE dbo.Aprobaciones DROP CONSTRAINT ' + @fk);
GO

IF COL_LENGTH('dbo.Aprobaciones', 'origen') IS NULL
    ALTER TABLE dbo.Aprobaciones ADD origen VARCHAR(20) NULL;
GO
IF COL_LENGTH('dbo.Aprobaciones', 'codigo_origen') IS NULL
    ALTER TABLE dbo.Aprobaciones ADD codigo_origen INT NULL;
GO

/* Migrar lo que ya habia. codigo_solicitud se deja por ahora: sacarla es
   irreversible y no molesta. */
IF COL_LENGTH('dbo.Aprobaciones', 'codigo_solicitud') IS NOT NULL
    UPDATE dbo.Aprobaciones
    SET origen = 'SOLICITUD_COMPRA', codigo_origen = codigo_solicitud
    WHERE origen IS NULL;
GO

/* El UNIQUE viejo era (codigo_solicitud, intento, nivel). Ahora tiene que
   incluir el origen, si no una compra y una solicitud con el mismo numero
   chocarian entre si. */
IF EXISTS (SELECT 1 FROM sys.key_constraints WHERE name = 'UQ_Aprobaciones_nivel')
    ALTER TABLE dbo.Aprobaciones DROP CONSTRAINT UQ_Aprobaciones_nivel;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Aprobaciones_nivel' AND object_id = OBJECT_ID('dbo.Aprobaciones'))
    CREATE UNIQUE INDEX UX_Aprobaciones_nivel
        ON dbo.Aprobaciones (origen, codigo_origen, intento, nivel);
GO


/* =========================================================================
   3. LAS COLUMNAS DEL CIRCUITO EN LOS DOS DOCUMENTOS

   ultimo_aprobador y fecha_ultima_aprobacion existen para la GRILLA. El dato
   esta en dbo.Aprobaciones, pero la grilla se arma con dbo.campos y ahi no
   entra "el ultimo registro de otra tabla": seria una subconsulta por fila.
   Los procedimientos los escriben al responder, que es el unico momento en
   que cambian.
   ========================================================================= */
IF COL_LENGTH('dbo.Solicitudes_Compra', 'ultimo_aprobador') IS NULL
    ALTER TABLE dbo.Solicitudes_Compra ADD ultimo_aprobador INT NULL;
GO
IF COL_LENGTH('dbo.Solicitudes_Compra', 'fecha_ultima_aprobacion') IS NULL
    ALTER TABLE dbo.Solicitudes_Compra ADD fecha_ultima_aprobacion DATETIME NULL;
GO

IF COL_LENGTH('dbo.Compras', 'estado_aprobacion') IS NULL
    ALTER TABLE dbo.Compras ADD estado_aprobacion VARCHAR(15) NULL;
GO
IF COL_LENGTH('dbo.Compras', 'nivel_actual') IS NULL
    ALTER TABLE dbo.Compras ADD nivel_actual INT NULL;
GO
IF COL_LENGTH('dbo.Compras', 'intento_aprobacion') IS NULL
    ALTER TABLE dbo.Compras ADD intento_aprobacion INT NULL;
GO
IF COL_LENGTH('dbo.Compras', 'ultimo_aprobador') IS NULL
    ALTER TABLE dbo.Compras ADD ultimo_aprobador INT NULL;
GO
IF COL_LENGTH('dbo.Compras', 'fecha_ultima_aprobacion') IS NULL
    ALTER TABLE dbo.Compras ADD fecha_ultima_aprobacion DATETIME NULL;
GO

/* Lo que ya existe arranca en borrador: nunca paso por un circuito. */
UPDATE dbo.Compras
SET estado_aprobacion = 'BORRADOR', intento_aprobacion = 0,
    codesta = dbo.EstadoPorNombre('Borrador')
WHERE estado_aprobacion IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Compras_estado_aprobacion')
    ALTER TABLE dbo.Compras ADD CONSTRAINT CK_Compras_estado_aprobacion
        CHECK (estado_aprobacion IN ('BORRADOR','EN_APROBACION','APROBADA','RECHAZADA'));
GO

/* Las solicitudes que ya pasaron por el circuito: que su codesta diga lo
   mismo que su estado_aprobacion, que hasta hoy eran dos cosas sueltas. */
UPDATE dbo.Solicitudes_Compra
SET codesta = CASE estado_aprobacion
                  WHEN 'BORRADOR'      THEN dbo.EstadoPorNombre('Borrador')
                  WHEN 'EN_APROBACION' THEN dbo.EstadoPorNombre('En aprobación')
                  WHEN 'APROBADA'      THEN dbo.EstadoPorNombre('Aprobado')
                  WHEN 'RECHAZADA'     THEN dbo.EstadoPorNombre('Rechazado')
                  ELSE codesta END
WHERE estado_aprobacion IS NOT NULL;
GO

/* El ultimo que respondio, para las que ya estaban resueltas. */
UPDATE s
SET ultimo_aprobador = a.codusu, fecha_ultima_aprobacion = a.fecha_respuesta
FROM dbo.Solicitudes_Compra s
CROSS APPLY (SELECT TOP 1 codusu, fecha_respuesta
             FROM dbo.Aprobaciones
             WHERE origen = 'SOLICITUD_COMPRA' AND codigo_origen = s.codigo_solicitud
               AND fecha_respuesta IS NOT NULL
             ORDER BY fecha_respuesta DESC) a
WHERE s.ultimo_aprobador IS NULL;
GO


/* =========================================================================
   4. EnviarAprobacion - sirve para los dos documentos

   @origen dice cual: 'SOLICITUD_COMPRA' o 'COMPRA'. El cuerpo es el mismo
   salvo los UPDATE, que van con un IF por documento. Dos IF son mas claros
   -y mas seguros- que armar el UPDATE con sp_executesql.
   ========================================================================= */
IF OBJECT_ID('dbo.EnviarAprobacion', 'P') IS NOT NULL DROP PROCEDURE dbo.EnviarAprobacion;
GO
CREATE PROCEDURE [dbo].[EnviarAprobacion]
    @UsuarioID INT,
    @origen    VARCHAR(20),
    @codigo    INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @origen NOT IN ('SOLICITUD_COMPRA','COMPRA')
    BEGIN RAISERROR ('Origen desconocido: %s', 16, 1, @origen); RETURN; END

    DECLARE @estado VARCHAR(15), @intento INT, @numero VARCHAR(20), @codusu_due INT, @etiqueta VARCHAR(20);

    IF @origen = 'SOLICITUD_COMPRA'
    BEGIN
        SELECT @estado = estado_aprobacion, @intento = ISNULL(intento_aprobacion, 0),
               @numero = numero_sc, @codusu_due = codusu
        FROM Solicitudes_Compra WHERE codigo_solicitud = @codigo AND fecha_baja IS NULL;
        SET @etiqueta = 'Solicitud';
    END
    ELSE
    BEGIN
        SELECT @estado = estado_aprobacion, @intento = ISNULL(intento_aprobacion, 0),
               @numero = numero_oc, @codusu_due = codusu
        FROM Compras WHERE codigo_compras = @codigo AND fecha_baja IS NULL;
        SET @etiqueta = 'Compra';
    END

    IF @numero IS NULL
    BEGIN RAISERROR ('El documento %d no existe.', 16, 1, @codigo); RETURN; END

    IF @estado = 'EN_APROBACION'
    BEGIN RAISERROR ('Ese documento ya esta en aprobacion.', 16, 1); RETURN; END

    IF @estado = 'APROBADA'
    BEGIN RAISERROR ('Ese documento ya esta aprobado.', 16, 1); RETURN; END

    IF @codusu_due <> @UsuarioID
    BEGIN RAISERROR ('Solo quien lo creo puede enviarlo a aprobacion.', 16, 1); RETURN; END

    IF NOT EXISTS (SELECT 1 FROM Niveles_Aprobacion WHERE fecha_baja IS NULL)
    BEGIN RAISERROR ('No hay ningun nivel de aprobacion configurado. Carga al menos uno.', 16, 1); RETURN; END

    /* Sin lineas no hay nada que aprobar. */
    IF (@origen = 'SOLICITUD_COMPRA' AND NOT EXISTS (SELECT 1 FROM Detalles_Solicitud_Compra WHERE codigo_solicitud = @codigo))
       OR (@origen = 'COMPRA' AND NOT EXISTS (SELECT 1 FROM Detalles_Compras WHERE codigo_compras = @codigo))
    BEGIN RAISERROR ('El documento no tiene ningun producto cargado.', 16, 1); RETURN; END

    SET @intento = @intento + 1;

    DECLARE @primero INT = (SELECT MIN(nivel) FROM Niveles_Aprobacion WHERE fecha_baja IS NULL);
    DECLARE @en_aprobacion INT = dbo.EstadoPorNombre('En aprobación');

    BEGIN TRANSACTION;

        INSERT INTO Aprobaciones (origen, codigo_origen, intento, nivel, nomnivel, codrol, resultado)
        SELECT @origen, @codigo, @intento, n.nivel, n.nomnivel, n.codrol, 'PENDIENTE'
        FROM Niveles_Aprobacion n WHERE n.fecha_baja IS NULL;

        IF @origen = 'SOLICITUD_COMPRA'
            UPDATE Solicitudes_Compra
            SET estado_aprobacion = 'EN_APROBACION', nivel_actual = @primero,
                intento_aprobacion = @intento, codesta = @en_aprobacion,
                usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
            WHERE codigo_solicitud = @codigo;
        ELSE
            UPDATE Compras
            SET estado_aprobacion = 'EN_APROBACION', nivel_actual = @primero,
                intento_aprobacion = @intento, codesta = @en_aprobacion,
                usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
            WHERE codigo_compras = @codigo;

        INSERT INTO Notificaciones (codrol, titulo, mensaje, url, icono, origen, codigo_origen)
        SELECT a.codrol,
               @etiqueta + ' ' + @numero + ' para aprobar',
               @etiqueta + ' ' + @numero + ' espera tu aprobacion en el nivel ' + a.nomnivel + '.',
               CASE WHEN @origen = 'SOLICITUD_COMPRA' THEN '../Solicitud_de_Compras/' ELSE '../Compras/' END,
               'inventory', @origen, @codigo
        FROM Aprobaciones a
        WHERE a.origen = @origen AND a.codigo_origen = @codigo
          AND a.intento = @intento AND a.nivel = @primero;

    COMMIT TRANSACTION;

    SELECT @codigo AS CodigoDocumento, @primero AS nivel_actual;
END;
GO


/* =========================================================================
   5. ResponderAprobacion - aprobar o rechazar, para los dos documentos
   ========================================================================= */
IF OBJECT_ID('dbo.ResponderAprobacion', 'P') IS NOT NULL DROP PROCEDURE dbo.ResponderAprobacion;
GO
CREATE PROCEDURE [dbo].[ResponderAprobacion]
    @UsuarioID  INT,
    @origen     VARCHAR(20),
    @codigo     INT,
    @resultado  VARCHAR(12),
    @comentario VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @origen NOT IN ('SOLICITUD_COMPRA','COMPRA')
    BEGIN RAISERROR ('Origen desconocido: %s', 16, 1, @origen); RETURN; END

    IF @resultado NOT IN ('APROBADA','RECHAZADA')
    BEGIN RAISERROR ('La respuesta tiene que ser APROBADA o RECHAZADA.', 16, 1); RETURN; END

    /* Sin motivo, el que recibe el rechazo no sabe que corregir. */
    IF @resultado = 'RECHAZADA' AND (@comentario IS NULL OR LTRIM(RTRIM(@comentario)) = '')
    BEGIN RAISERROR ('Para rechazar hay que escribir el motivo.', 16, 1); RETURN; END

    DECLARE @estado VARCHAR(15), @nivel INT, @intento INT, @numero VARCHAR(20),
            @codusu_due INT, @etiqueta VARCHAR(20), @url VARCHAR(255);

    IF @origen = 'SOLICITUD_COMPRA'
    BEGIN
        SELECT @estado = estado_aprobacion, @nivel = nivel_actual, @intento = intento_aprobacion,
               @numero = numero_sc, @codusu_due = codusu
        FROM Solicitudes_Compra WHERE codigo_solicitud = @codigo AND fecha_baja IS NULL;
        SET @etiqueta = 'Solicitud';
        SET @url = '../Solicitud_de_Compras/';
    END
    ELSE
    BEGIN
        SELECT @estado = estado_aprobacion, @nivel = nivel_actual, @intento = intento_aprobacion,
               @numero = numero_oc, @codusu_due = codusu
        FROM Compras WHERE codigo_compras = @codigo AND fecha_baja IS NULL;
        SET @etiqueta = 'Compra';
        SET @url = '../Compras/';
    END

    IF @numero IS NULL
    BEGIN RAISERROR ('El documento %d no existe.', 16, 1, @codigo); RETURN; END

    IF @estado <> 'EN_APROBACION'
    BEGIN RAISERROR ('Ese documento no esta esperando aprobacion.', 16, 1); RETURN; END

    DECLARE @codrol_nivel INT, @nomnivel VARCHAR(100), @codigo_aprobacion INT;

    SELECT @codigo_aprobacion = codigo_aprobacion, @codrol_nivel = codrol, @nomnivel = nomnivel
    FROM Aprobaciones
    WHERE origen = @origen AND codigo_origen = @codigo AND intento = @intento
      AND nivel = @nivel AND resultado = 'PENDIENTE';

    IF @codigo_aprobacion IS NULL
    BEGIN RAISERROR ('Ese nivel ya fue respondido.', 16, 1); RETURN; END

    /* Se comprueba aca y no solo escondiendo el boton: el endpoint se puede
       llamar a mano. */
    IF NOT EXISTS (SELECT 1 FROM UsuariosRoles WHERE codusu = @UsuarioID AND codrol = @codrol_nivel)
    BEGIN RAISERROR ('No tenes el rol que aprueba este nivel.', 16, 1); RETURN; END

    IF @codusu_due = @UsuarioID
    BEGIN RAISERROR ('No podes aprobar tu propio documento.', 16, 1); RETURN; END

    DECLARE @ahora DATETIME = GETDATE();

    BEGIN TRANSACTION;

        UPDATE Aprobaciones
        SET resultado = @resultado, codusu = @UsuarioID,
            fecha_respuesta = @ahora, comentario = @comentario
        WHERE codigo_aprobacion = @codigo_aprobacion;

        ------------------------------------------------------------ RECHAZO
        IF @resultado = 'RECHAZADA'
        BEGIN
            DECLARE @rechazado INT = dbo.EstadoPorNombre('Rechazado');

            IF @origen = 'SOLICITUD_COMPRA'
                UPDATE Solicitudes_Compra
                SET estado_aprobacion = 'RECHAZADA', nivel_actual = NULL, codesta = @rechazado,
                    ultimo_aprobador = @UsuarioID, fecha_ultima_aprobacion = @ahora,
                    usuario_modificacion = @UsuarioID, fecha_modificacion = @ahora
                WHERE codigo_solicitud = @codigo;
            ELSE
                UPDATE Compras
                SET estado_aprobacion = 'RECHAZADA', nivel_actual = NULL, codesta = @rechazado,
                    ultimo_aprobador = @UsuarioID, fecha_ultima_aprobacion = @ahora,
                    usuario_modificacion = @UsuarioID, fecha_modificacion = @ahora
                WHERE codigo_compras = @codigo;

            INSERT INTO Notificaciones (codusu, titulo, mensaje, url, icono, origen, codigo_origen)
            VALUES (@codusu_due,
                    @etiqueta + ' ' + @numero + ' rechazada',
                    'La rechazaron en ' + @nomnivel + '. Motivo: ' + @comentario,
                    @url, 'block', @origen, @codigo);

            COMMIT TRANSACTION;
            SELECT 'RECHAZADA' AS estado_aprobacion, NULL AS nivel_actual;
            RETURN;
        END

        ---------------------------------------------------------- APROBACION
        DECLARE @siguiente INT = (
            SELECT MIN(nivel) FROM Aprobaciones
            WHERE origen = @origen AND codigo_origen = @codigo AND intento = @intento
              AND resultado = 'PENDIENTE' AND nivel > @nivel);

        IF @siguiente IS NOT NULL
        BEGIN
            IF @origen = 'SOLICITUD_COMPRA'
                UPDATE Solicitudes_Compra
                SET nivel_actual = @siguiente,
                    ultimo_aprobador = @UsuarioID, fecha_ultima_aprobacion = @ahora,
                    usuario_modificacion = @UsuarioID, fecha_modificacion = @ahora
                WHERE codigo_solicitud = @codigo;
            ELSE
                UPDATE Compras
                SET nivel_actual = @siguiente,
                    ultimo_aprobador = @UsuarioID, fecha_ultima_aprobacion = @ahora,
                    usuario_modificacion = @UsuarioID, fecha_modificacion = @ahora
                WHERE codigo_compras = @codigo;

            INSERT INTO Notificaciones (codrol, titulo, mensaje, url, icono, origen, codigo_origen)
            SELECT a.codrol,
                   @etiqueta + ' ' + @numero + ' para aprobar',
                   @etiqueta + ' ' + @numero + ' espera tu aprobacion en el nivel ' + a.nomnivel + '.',
                   @url, 'inventory', @origen, @codigo
            FROM Aprobaciones a
            WHERE a.origen = @origen AND a.codigo_origen = @codigo
              AND a.intento = @intento AND a.nivel = @siguiente;

            COMMIT TRANSACTION;
            SELECT 'EN_APROBACION' AS estado_aprobacion, @siguiente AS nivel_actual;
            RETURN;
        END

        /* Era el ultimo nivel. */
        DECLARE @aprobado INT = dbo.EstadoPorNombre('Aprobado');

        IF @origen = 'SOLICITUD_COMPRA'
            UPDATE Solicitudes_Compra
            SET estado_aprobacion = 'APROBADA', nivel_actual = NULL, codesta = @aprobado,
                ultimo_aprobador = @UsuarioID, fecha_ultima_aprobacion = @ahora,
                usuario_modificacion = @UsuarioID, fecha_modificacion = @ahora
            WHERE codigo_solicitud = @codigo;
        ELSE
            UPDATE Compras
            SET estado_aprobacion = 'APROBADA', nivel_actual = NULL, codesta = @aprobado,
                ultimo_aprobador = @UsuarioID, fecha_ultima_aprobacion = @ahora,
                usuario_modificacion = @UsuarioID, fecha_modificacion = @ahora
            WHERE codigo_compras = @codigo;

        INSERT INTO Notificaciones (codusu, titulo, mensaje, url, icono, origen, codigo_origen)
        VALUES (@codusu_due,
                @etiqueta + ' ' + @numero + ' aprobada',
                'Paso todos los niveles de aprobacion.',
                @url, 'check_circle', @origen, @codigo);

    COMMIT TRANSACTION;

    SELECT 'APROBADA' AS estado_aprobacion, NULL AS nivel_actual;
END;
GO


/* =========================================================================
   6. buscar_aprobaciones - el historial de cualquiera de los dos
   ========================================================================= */
IF OBJECT_ID('dbo.buscar_aprobaciones', 'P') IS NOT NULL DROP PROCEDURE dbo.buscar_aprobaciones;
GO
CREATE PROCEDURE [dbo].[buscar_aprobaciones](@origen VARCHAR(20), @codigo INT)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT a.intento, a.nivel, a.nomnivel, a.resultado,
           a.fecha_respuesta, a.comentario,
           r.nomrol, u.nomusu AS respondio
    FROM dbo.Aprobaciones a
    LEFT JOIN dbo.Roles    r ON r.codrol = a.codrol
    LEFT JOIN dbo.Usuarios u ON u.codusu = a.codusu
    WHERE a.origen = @origen AND a.codigo_origen = @codigo
    ORDER BY a.intento DESC, a.nivel;
END;
GO

/* Los tres viejos quedan como envoltorio: el PHP de Solicitud los sigue
   llamando y no hace falta tocarlo el mismo dia que cambia la base. */
IF OBJECT_ID('dbo.EnviarSolicitudAprobacion', 'P') IS NOT NULL DROP PROCEDURE dbo.EnviarSolicitudAprobacion;
GO
CREATE PROCEDURE [dbo].[EnviarSolicitudAprobacion](@UsuarioID INT, @CodigoSolicitud INT)
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.EnviarAprobacion @UsuarioID, 'SOLICITUD_COMPRA', @CodigoSolicitud;
END;
GO

IF OBJECT_ID('dbo.ResponderSolicitudAprobacion', 'P') IS NOT NULL DROP PROCEDURE dbo.ResponderSolicitudAprobacion;
GO
CREATE PROCEDURE [dbo].[ResponderSolicitudAprobacion]
    (@UsuarioID INT, @CodigoSolicitud INT, @resultado VARCHAR(12), @comentario VARCHAR(255) = NULL)
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.ResponderAprobacion @UsuarioID, 'SOLICITUD_COMPRA', @CodigoSolicitud, @resultado, @comentario;
END;
GO

IF OBJECT_ID('dbo.buscar_aprobaciones_solicitud', 'P') IS NOT NULL DROP PROCEDURE dbo.buscar_aprobaciones_solicitud;
GO
CREATE PROCEDURE [dbo].[buscar_aprobaciones_solicitud](@codigo_solicitud INT)
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.buscar_aprobaciones 'SOLICITUD_COMPRA', @codigo_solicitud;
END;
GO


/* =========================================================================
   7. GuardarActualizarSolicitud y GuardarActualizarCompra:
      el estado ya no llega del formulario

   Se mantiene el parametro @codesta para no romper las llamadas que ya
   existen, pero se IGNORA: el estado lo pone el circuito. Un alta nace en
   Borrador y de ahi en mas lo mueven EnviarAprobacion y ResponderAprobacion.
   ========================================================================= */
IF OBJECT_ID('dbo.GuardarActualizarSolicitud', 'P') IS NOT NULL DROP PROCEDURE dbo.GuardarActualizarSolicitud;
GO
CREATE PROCEDURE [dbo].[GuardarActualizarSolicitud]
    @UsuarioID        INT,
    @CodigoSolicitud  INT = NULL,
    @fecha            DATE,
    @fecha_requerida  DATE,
    @prioridad        VARCHAR(10),
    @motivo           VARCHAR(255),
    @codigo_almacen   INT,
    @codesta          INT = NULL      -- se ignora: lo maneja el circuito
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

    IF (@CodigoSolicitud IS NOT NULL AND @PuedeActualizar = 0)
    BEGIN RAISERROR ('No tienes permiso para actualizar.', 16, 1); RETURN; END

    IF (@CodigoSolicitud IS NULL AND @PuedeGuardar = 0)
    BEGIN RAISERROR ('No tienes permiso para guardar.', 16, 1); RETURN; END

    IF (@fecha_requerida < @fecha)
    BEGIN RAISERROR ('La fecha requerida no puede ser anterior a la fecha de la solicitud.', 16, 1); RETURN; END

    IF (@CodigoSolicitud IS NOT NULL)
    BEGIN
        /* Una vez enviada no se edita: lo que aprobo un nivel tiene que ser
           lo que ve el siguiente. */
        IF EXISTS (SELECT 1 FROM Solicitudes_Compra
                   WHERE codigo_solicitud = @CodigoSolicitud
                     AND estado_aprobacion IN ('EN_APROBACION','APROBADA'))
        BEGIN
            RAISERROR ('Esa solicitud esta en el circuito de aprobacion y no se puede editar.', 16, 1);
            RETURN;
        END

        UPDATE Solicitudes_Compra
        SET fecha = @fecha, fecha_requerida = @fecha_requerida, prioridad = @prioridad,
            motivo = @motivo, codigo_almacen = @codigo_almacen,
            usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
        WHERE codigo_solicitud = @CodigoSolicitud;

        IF @@ROWCOUNT = 0
        BEGIN RAISERROR ('La solicitud %d no existe.', 16, 1, @CodigoSolicitud); RETURN; END

        SELECT @CodigoSolicitud AS CodigoSolicitud;
        RETURN;
    END

    INSERT INTO Solicitudes_Compra
        (fecha, fecha_requerida, prioridad, motivo, codigo_almacen, codusu, codesta,
         estado_aprobacion, intento_aprobacion, fecha_alta)
    VALUES
        (@fecha, @fecha_requerida, @prioridad, @motivo, @codigo_almacen, @UsuarioID,
         dbo.EstadoPorNombre('Borrador'), 'BORRADOR', 0, GETDATE());

    SET @CodigoSolicitud = SCOPE_IDENTITY();

    UPDATE Solicitudes_Compra
    SET numero_sc = 'SC-' + RIGHT('000000' + CAST(@CodigoSolicitud AS VARCHAR(20)), 6)
    WHERE codigo_solicitud = @CodigoSolicitud;

    SELECT @CodigoSolicitud AS CodigoSolicitud;
END;
GO

IF OBJECT_ID('dbo.GuardarActualizarCompra', 'P') IS NOT NULL DROP PROCEDURE dbo.GuardarActualizarCompra;
GO
CREATE PROCEDURE [dbo].[GuardarActualizarCompra]
    @UsuarioID              INT,
    @CodigoCompra           INT = NULL,
    @fecha                  DATE,
    @codprov                INT,
    @codigo_almacen         INT,
    @codesta                INT = NULL,     -- se ignora: lo maneja el circuito
    @codigo_tipo_de_monedas INT,
    @codigo_centro_costo    INT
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

    IF (@CodigoCompra IS NOT NULL AND @PuedeActualizar = 0)
    BEGIN RAISERROR ('No tienes permiso para actualizar.', 16, 1); RETURN; END

    IF (@CodigoCompra IS NULL AND @PuedeGuardar = 0)
    BEGIN RAISERROR ('No tienes permiso para guardar.', 16, 1); RETURN; END

    IF (@CodigoCompra IS NOT NULL)
    BEGIN
        IF EXISTS (SELECT 1 FROM Compras
                   WHERE codigo_compras = @CodigoCompra
                     AND estado_aprobacion IN ('EN_APROBACION','APROBADA'))
        BEGIN
            RAISERROR ('Esa compra esta en el circuito de aprobacion y no se puede editar.', 16, 1);
            RETURN;
        END

        UPDATE Compras
        SET fecha = @fecha, codprov = @codprov, codigo_almacen = @codigo_almacen,
            codigo_tipo_de_monedas = @codigo_tipo_de_monedas,
            codigo_centro_costo = @codigo_centro_costo,
            usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
        WHERE codigo_compras = @CodigoCompra;

        IF @@ROWCOUNT = 0
        BEGIN RAISERROR ('La compra %d no existe.', 16, 1, @CodigoCompra); RETURN; END

        SELECT @CodigoCompra AS CodigoCompra;
        RETURN;
    END

    INSERT INTO Compras
        (fecha, codprov, codigo_almacen, codusu, codesta, total_compras,
         codigo_tipo_de_monedas, codigo_centro_costo,
         estado_aprobacion, intento_aprobacion, fecha_alta)
    VALUES
        (@fecha, @codprov, @codigo_almacen, @UsuarioID, dbo.EstadoPorNombre('Borrador'), 0,
         @codigo_tipo_de_monedas, @codigo_centro_costo,
         'BORRADOR', 0, GETDATE());

    SET @CodigoCompra = SCOPE_IDENTITY();

    /* numero_oc se venia cargando a mano. Ahora lo arma el procedimiento,
       con el mismo formato que ya tenian las compras viejas. */
    UPDATE Compras
    SET numero_oc = 'OC-' + RIGHT('000000' + CAST(@CodigoCompra AS VARCHAR(20)), 6)
    WHERE codigo_compras = @CodigoCompra AND numero_oc IS NULL;

    SELECT @CodigoCompra AS CodigoCompra;
END;
GO


/* =========================================================================
   8. buscar_compra: que devuelva tambien el circuito
   ========================================================================= */
IF OBJECT_ID('dbo.buscar_compra', 'P') IS NOT NULL DROP PROCEDURE dbo.buscar_compra;
GO
CREATE PROCEDURE [dbo].[buscar_compra](@numero_oc VARCHAR(20))
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.codigo_compras,
           c.numero_oc,
           c.fecha,
           c.total_compras,

           c.codprov,                 p.nomprov,
           c.codigo_almacen,          a.nombre_almacen,
           c.codesta,                 e.nomesta,
           c.codigo_tipo_de_monedas,  m.nombre_tipo_de_monedas,
           c.codigo_centro_costo,    cc.nombre_centro_costo,

           c.estado_aprobacion,
           c.nivel_actual,
           c.codusu,

           c.fecha_alta,
           c.fecha_modificacion,
           c.fecha_baja,
           uc.nomusu AS creado_por,
           um.nomusu AS modificado_por
    FROM dbo.Compras c
    LEFT JOIN dbo.Proveedores     p  ON  p.codprov                = c.codprov
    LEFT JOIN dbo.almacenes       a  ON  a.codigo_almacen         = c.codigo_almacen
    LEFT JOIN dbo.estados         e  ON  e.codesta                = c.codesta
    LEFT JOIN dbo.tipo_de_monedas m  ON  m.codigo_tipo_de_monedas = c.codigo_tipo_de_monedas
    LEFT JOIN dbo.centro_costo   cc  ON cc.codigo_centro_costo    = c.codigo_centro_costo
    LEFT JOIN dbo.Usuarios       uc  ON uc.codusu                 = c.codusu
    LEFT JOIN dbo.Usuarios       um  ON um.codusu                 = c.usuario_modificacion
    WHERE c.numero_oc = @numero_oc;
END;
GO

/* Lo mismo para la solicitud: el modal necesita el circuito. */
IF OBJECT_ID('dbo.buscar_solicitud', 'P') IS NOT NULL DROP PROCEDURE dbo.buscar_solicitud;
GO
CREATE PROCEDURE [dbo].[buscar_solicitud](@numero_sc VARCHAR(20))
AS
BEGIN
    SET NOCOUNT ON;

    SELECT s.codigo_solicitud,
           s.numero_sc,
           s.fecha,
           s.fecha_requerida,
           s.prioridad,
           s.motivo,

           s.codigo_almacen,   a.nombre_almacen,
           s.codesta,          e.nomesta,
           s.codusu,          uc.nomusu AS solicitante,

           s.estado_aprobacion,
           s.nivel_actual,

           s.fecha_alta,
           s.fecha_modificacion,
           s.fecha_baja,
           uc.nomusu AS creado_por,
           um.nomusu AS modificado_por
    FROM dbo.Solicitudes_Compra s
    LEFT JOIN dbo.almacenes a  ON  a.codigo_almacen = s.codigo_almacen
    LEFT JOIN dbo.estados   e  ON  e.codesta        = s.codesta
    LEFT JOIN dbo.Usuarios  uc ON uc.codusu         = s.codusu
    LEFT JOIN dbo.Usuarios  um ON um.codusu         = s.usuario_modificacion
    WHERE s.numero_sc = @numero_sc;
END;
GO


/* =========================================================================
   9. LAS GRILLAS: nivel, quien aprobo y cuando

   El FROM de cada grilla suma el join al aprobador (u3). camposjoin va
   cargado en UNA fila por tabla, asi que se reemplaza esa fila entera.
   ========================================================================= */
UPDATE c
SET camposjoin = 'dbo.Solicitudes_Compra
    LEFT JOIN dbo.almacenes       ON dbo.almacenes.codigo_almacen = dbo.Solicitudes_Compra.codigo_almacen
    LEFT JOIN dbo.estados         ON dbo.estados.codesta = dbo.Solicitudes_Compra.codesta
    LEFT JOIN dbo.Usuarios AS u1  ON u1.codusu = dbo.Solicitudes_Compra.codusu
    LEFT JOIN dbo.Usuarios AS u2  ON u2.codusu = dbo.Solicitudes_Compra.usuario_modificacion
    LEFT JOIN dbo.Usuarios AS u3  ON u3.codusu = dbo.Solicitudes_Compra.ultimo_aprobador'
FROM dbo.campos c
JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'solicitudes_compra' AND c.camposjoin IS NOT NULL AND c.camposjoin <> 'null';
GO

UPDATE c
SET camposjoin = 'dbo.Compras
    LEFT JOIN dbo.Proveedores     ON dbo.Proveedores.codprov = dbo.Compras.codprov
    LEFT JOIN dbo.Almacenes       ON dbo.Almacenes.codigo_almacen = dbo.Compras.codigo_almacen
    LEFT JOIN dbo.Estados         ON dbo.Estados.codesta = dbo.Compras.codesta
    LEFT JOIN dbo.Tipo_de_monedas ON dbo.Tipo_de_monedas.codigo_tipo_de_monedas = dbo.Compras.codigo_tipo_de_monedas
    LEFT JOIN dbo.Centro_costo    ON dbo.Centro_costo.codigo_centro_costo = dbo.Compras.codigo_centro_costo
    LEFT JOIN dbo.Usuarios AS u1  ON u1.codusu = dbo.Compras.codusu
    LEFT JOIN dbo.Usuarios AS u2  ON u2.codusu = dbo.Compras.usuario_modificacion
    LEFT JOIN dbo.Usuarios AS u3  ON u3.codusu = dbo.Compras.ultimo_aprobador'
FROM dbo.campos c
JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'compras' AND c.camposjoin IS NOT NULL AND c.camposjoin <> 'null';
GO

/* Las tres columnas nuevas, en las dos grillas. Van despues de ESTADO, que
   ya existe y ahora se llena solo. */
DECLARE @tab INT, @orden INT;

SET @tab = (SELECT codtab FROM dbo.tabla WHERE nomtab = 'solicitudes_compra');
SET @orden = (SELECT ISNULL(MAX(orden), 0) FROM dbo.campos WHERE codtab = @tab);

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @tab AND nomcamp1 = 'nivel_actual')
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES ('dbo.Solicitudes_Compra.nivel_actual', 'nivel_actual', 'NIVEL', 'SI', 'SI', 'NO', @orden + 1, @tab, NULL);

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @tab AND nomcamp1 = 'ultimo_aprobador')
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES ('u3.nomusu', 'ultimo_aprobador', 'RESPONDIO', 'SI', 'SI', 'NO', @orden + 2, @tab, NULL);

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @tab AND nomcamp1 = 'fecha_ultima_aprobacion')
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES ('dbo.Solicitudes_Compra.fecha_ultima_aprobacion', 'fecha_ultima_aprobacion', 'FECHA RESPUESTA', 'SI', 'SI', 'NO', @orden + 3, @tab, NULL);
GO

DECLARE @tab INT, @orden INT;

SET @tab = (SELECT codtab FROM dbo.tabla WHERE nomtab = 'compras');
SET @orden = (SELECT ISNULL(MAX(orden), 0) FROM dbo.campos WHERE codtab = @tab);

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @tab AND nomcamp1 = 'nivel_actual')
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES ('dbo.compras.nivel_actual', 'nivel_actual', 'NIVEL', 'SI', 'SI', 'NO', @orden + 1, @tab, NULL);

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @tab AND nomcamp1 = 'ultimo_aprobador')
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES ('u3.nomusu', 'ultimo_aprobador', 'RESPONDIO', 'SI', 'SI', 'NO', @orden + 2, @tab, NULL);

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @tab AND nomcamp1 = 'fecha_ultima_aprobacion')
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES ('dbo.compras.fecha_ultima_aprobacion', 'fecha_ultima_aprobacion', 'FECHA RESPUESTA', 'SI', 'SI', 'NO', @orden + 3, @tab, NULL);
GO


/* =========================================================================
   10. COMPROBACION
   ========================================================================= */
PRINT '--- estados del circuito ---';
SELECT nomesta, codesta, activo FROM dbo.estados
WHERE nomesta IN ('Borrador','En aprobación','Aprobado','Rechazado') ORDER BY codesta;
GO
PRINT '--- la grilla de solicitudes ---';
EXEC dbo.listar 'solicitudes_compra';
GO
PRINT '--- la grilla de compras ---';
EXEC dbo.listar 'compras';
GO
PRINT '--- el historial de la solicitud 1 ---';
EXEC dbo.buscar_aprobaciones 'SOLICITUD_COMPRA', 1;
GO
