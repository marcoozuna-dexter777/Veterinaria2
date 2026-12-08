/* =========================================================================
   SOLICITUD DE COMPRA (SC) - paso 2 del proceso

   Copia de Compras. Lo que cambia y por que:

   - numero_sc en vez de numero_oc. Mismo formato ('SC-000001') y mismo tipo,
     VARCHAR(20).
   - No hay proveedor, ni moneda, ni precio, ni total: en una solicitud
     todavia no se sabe a quien se le compra ni a cuanto. Por eso tampoco hay
     RecalcularTotal.
   - El detalle lleva UNIDAD DE MEDIDA por linea, que Compras no tiene y el
     paso 2 si pide.
   - El SECTOR se representa con dbo.almacenes, que ya existe y ya tiene su
     combo. No se creo tabla nueva ni se uso centro_costo.
   - El SOLICITANTE es el usuario que crea la solicitud (codusu), igual que
     en Compras.

   Todo el script es idempotente: se puede correr de nuevo sin romper nada.
   Hay que ejecutarlo con una cuenta con permisos de DDL (el usuario de la
   aplicacion NO los tiene, a proposito).
   ========================================================================= */
USE [Veterinaria]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

/* =========================================================================
   1. LAS DOS TABLAS
   ========================================================================= */
IF OBJECT_ID('dbo.Solicitudes_Compra', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Solicitudes_Compra (
        codigo_solicitud     INT IDENTITY(1,1) NOT NULL,
        numero_sc            VARCHAR(20)  NULL,
        fecha                DATE         NOT NULL,
        fecha_requerida      DATE         NOT NULL,
        prioridad            VARCHAR(10)  NOT NULL,
        motivo               VARCHAR(255)     NULL,

        /* El sector que solicita. Es dbo.almacenes: la etiqueta del
           formulario dice SECTOR, la tabla es la que ya existia. */
        codigo_almacen       INT          NOT NULL,

        /* El solicitante. Lo pone el servidor con el usuario de la sesion,
           no se elige de un combo. */
        codusu               INT          NOT NULL,

        codesta              INT          NOT NULL,

        /* Los cinco sellos, iguales a los de Compras. */
        fecha_alta           DATETIME     NULL CONSTRAINT DF_Solicitudes_Compra_fecha_alta DEFAULT (GETDATE()),
        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,
        fecha_baja           DATETIME     NULL,

        CONSTRAINT PK_Solicitudes_Compra PRIMARY KEY (codigo_solicitud),
        CONSTRAINT FK_Solicitudes_Compra_almacenes FOREIGN KEY (codigo_almacen)       REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_Solicitudes_Compra_usuarios  FOREIGN KEY (codusu)               REFERENCES dbo.Usuarios  (codusu),
        CONSTRAINT FK_Solicitudes_Compra_estados   FOREIGN KEY (codesta)              REFERENCES dbo.estados   (codesta),
        CONSTRAINT FK_Solicitudes_Compra_usuariom  FOREIGN KEY (usuario_modificacion) REFERENCES dbo.Usuarios  (codusu)
    );

    /* numero_sc es unico cuando tiene valor. El indice filtrado deja pasar
       los NULL -una fila recien insertada todavia no tiene numero- pero no
       dos solicitudes con el mismo numero. */
    CREATE UNIQUE INDEX UX_Solicitudes_Compra_numero_sc
        ON dbo.Solicitudes_Compra (numero_sc) WHERE numero_sc IS NOT NULL;
END
GO

IF OBJECT_ID('dbo.Detalles_Solicitud_Compra', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Detalles_Solicitud_Compra (
        codigo_detalle_solicitud INT IDENTITY(1,1) NOT NULL,
        codigo_solicitud         INT            NOT NULL,
        codigo_producto          INT            NOT NULL,
        cantidad                 DECIMAL(18,4)  NOT NULL,

        /* La unidad de medida de ESTA linea. Arranca con la del producto
           pero se puede cambiar: se pueden pedir 2 cajas de algo que se
           inventaria por unidad. */
        codigo_unidad            INT            NOT NULL,

        CONSTRAINT PK_Detalles_Solicitud_Compra PRIMARY KEY (codigo_detalle_solicitud),
        CONSTRAINT FK_Detalles_Solicitud_cabecera FOREIGN KEY (codigo_solicitud) REFERENCES dbo.Solicitudes_Compra (codigo_solicitud),
        CONSTRAINT FK_Detalles_Solicitud_producto FOREIGN KEY (codigo_producto)  REFERENCES dbo.productos          (codigo_producto),
        CONSTRAINT FK_Detalles_Solicitud_unidad   FOREIGN KEY (codigo_unidad)    REFERENCES dbo.unidad_medida      (codigo_unidad),

        /* Un producto una sola vez por solicitud. Es la misma regla que
           Compras: sin esto, la misma linea repetida rompe el pedido. */
        CONSTRAINT UQ_Detalles_Solicitud_producto UNIQUE (codigo_solicitud, codigo_producto)
    );
END
GO


/* =========================================================================
   2. buscar_solicitud - LA CABECERA

   Busca por NUMERO_SC, que es lo que la grilla manda al abrir una fila
   (codigo_solicitud no viaja al navegador). VARCHAR(20), no INT: el valor
   es 'SC-000001' y con el parametro declarado INT el motor convierte la
   columna y revienta antes de filtrar.

   Todos los joins LEFT: si falta el almacen o el estado, la solicitud tiene
   que abrirse igual y no desaparecer.
   ========================================================================= */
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
   3. buscar_solicitud_detalle - LAS LINEAS

   LEFT JOIN a productos y a unidad_medida: si el producto o la unidad se
   dieron de baja, la linea igual tiene que aparecer con la cantidad que se
   pidio, no desaparecer del detalle.

   ORDER BY para que las lineas salgan siempre en el mismo orden.
   ========================================================================= */
IF OBJECT_ID('dbo.buscar_solicitud_detalle', 'P') IS NOT NULL DROP PROCEDURE dbo.buscar_solicitud_detalle;
GO
CREATE PROCEDURE [dbo].[buscar_solicitud_detalle](@codigo_solicitud INT)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT d.codigo_detalle_solicitud,
           d.codigo_producto,
           p.nombre AS nombre_producto,
           d.cantidad,
           d.codigo_unidad,
           u.nombre_unidad
    FROM dbo.Detalles_Solicitud_Compra d
    LEFT JOIN dbo.productos     p ON p.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.unidad_medida u ON u.codigo_unidad   = d.codigo_unidad
    WHERE d.codigo_solicitud = @codigo_solicitud
    ORDER BY d.codigo_detalle_solicitud;
END;
GO


/* =========================================================================
   4. GuardarActualizarSolicitud - ALTA Y EDICION DE LA CABECERA

   Mismos permisos que GuardarActualizarCompra: Guardar para el alta,
   Actualizar para la edicion.

   codusu y fecha_alta NO estan en el UPDATE: quien creo la solicitud y
   cuando no cambian porque alguien la edite despues.

   El numero_sc se arma DESPUES del INSERT, con el identity recien asignado:
   'SC-' + el codigo a seis digitos. Es el mismo formato que 'OC-000022'.
   ========================================================================= */
IF OBJECT_ID('dbo.GuardarActualizarSolicitud', 'P') IS NOT NULL DROP PROCEDURE dbo.GuardarActualizarSolicitud;
GO
CREATE PROCEDURE [dbo].[GuardarActualizarSolicitud]
    @UsuarioID        INT,
    @CodigoSolicitud  INT = NULL,      -- NULL si es una solicitud nueva
    @fecha            DATE,
    @fecha_requerida  DATE,
    @prioridad        VARCHAR(10),
    @motivo           VARCHAR(255),
    @codigo_almacen   INT,
    @codesta          INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @PuedeGuardar    BIT = 0;
    DECLARE @PuedeActualizar BIT = 0;

    SELECT
        @PuedeGuardar    = MAX(CASE WHEN p.nomper = 'Guardar'    THEN 1 ELSE 0 END),
        @PuedeActualizar = MAX(CASE WHEN p.nomper = 'Actualizar' THEN 1 ELSE 0 END)
    FROM Usuarios u
    LEFT JOIN UsuariosRoles ur ON u.codusu = ur.codusu
    LEFT JOIN PermisosRoles pr ON ur.codrol = pr.codrol
    LEFT JOIN Permisos p       ON pr.codper = p.codper
    WHERE u.codusu = @UsuarioID;

    IF (@CodigoSolicitud IS NOT NULL AND @PuedeActualizar = 0)
    BEGIN
        RAISERROR ('No tienes permiso para actualizar.', 16, 1);
        RETURN;
    END

    IF (@CodigoSolicitud IS NULL AND @PuedeGuardar = 0)
    BEGIN
        RAISERROR ('No tienes permiso para guardar.', 16, 1);
        RETURN;
    END

    /* La fecha requerida no puede ser anterior a la de la solicitud: seria
       pedir algo para antes de haberlo pedido. */
    IF (@fecha_requerida < @fecha)
    BEGIN
        RAISERROR ('La fecha requerida no puede ser anterior a la fecha de la solicitud.', 16, 1);
        RETURN;
    END

    -- Actualizacion
    IF (@CodigoSolicitud IS NOT NULL AND @PuedeActualizar = 1)
    BEGIN
        UPDATE Solicitudes_Compra
        SET fecha                = @fecha,
            fecha_requerida      = @fecha_requerida,
            prioridad            = @prioridad,
            motivo               = @motivo,
            codigo_almacen       = @codigo_almacen,
            codesta              = @codesta,

            usuario_modificacion = @UsuarioID,
            fecha_modificacion   = GETDATE()
        WHERE codigo_solicitud = @CodigoSolicitud;

        /* Sin esto, un codigo que no existe devolvia el id igual, como si
           hubiera guardado. */
        IF @@ROWCOUNT = 0
        BEGIN
            RAISERROR ('La solicitud %d no existe.', 16, 1, @CodigoSolicitud);
            RETURN;
        END

        SELECT @CodigoSolicitud AS CodigoSolicitud;
        RETURN;
    END

    -- Insercion nueva
    IF (@CodigoSolicitud IS NULL AND @PuedeGuardar = 1)
    BEGIN
        INSERT INTO Solicitudes_Compra
            (fecha, fecha_requerida, prioridad, motivo,
             codigo_almacen, codusu, codesta, fecha_alta)
        VALUES
            (@fecha, @fecha_requerida, @prioridad, @motivo,
             @codigo_almacen, @UsuarioID, @codesta, GETDATE());

        SET @CodigoSolicitud = SCOPE_IDENTITY();

        UPDATE Solicitudes_Compra
        SET numero_sc = 'SC-' + RIGHT('000000' + CAST(@CodigoSolicitud AS VARCHAR(20)), 6)
        WHERE codigo_solicitud = @CodigoSolicitud;

        SELECT @CodigoSolicitud AS CodigoSolicitud;
    END
END;
GO


/* =========================================================================
   5. GuardarActualizarSolicitudDetalle - ALTA Y EDICION DE UNA LINEA

   Sin precio ni valor_total y sin recalculo: una solicitud no tiene importe.

   Las dos comprobaciones de producto repetido son las de Compras: una para
   el alta y otra para la edicion, que ademas excluye la propia linea.
   ========================================================================= */
IF OBJECT_ID('dbo.GuardarActualizarSolicitudDetalle', 'P') IS NOT NULL DROP PROCEDURE dbo.GuardarActualizarSolicitudDetalle;
GO
CREATE PROCEDURE [dbo].[GuardarActualizarSolicitudDetalle]
    @UsuarioID               INT,
    @CodigoDetalleSolicitud  INT = NULL,
    @CodigoSolicitud         INT,
    @codigo_producto         INT,
    @cantidad                DECIMAL(18,4),
    @codigo_unidad           INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @PuedeGuardar    BIT = 0;
    DECLARE @PuedeActualizar BIT = 0;

    SELECT
        @PuedeGuardar    = MAX(CASE WHEN p.nomper = 'Guardar'    THEN 1 ELSE 0 END),
        @PuedeActualizar = MAX(CASE WHEN p.nomper = 'Actualizar' THEN 1 ELSE 0 END)
    FROM Usuarios u
    LEFT JOIN UsuariosRoles ur ON u.codusu = ur.codusu
    LEFT JOIN PermisosRoles pr ON ur.codrol = pr.codrol
    LEFT JOIN Permisos p       ON pr.codper = p.codper
    WHERE u.codusu = @UsuarioID;

    IF (@CodigoDetalleSolicitud IS NOT NULL AND @PuedeActualizar = 0)
    BEGIN
        RAISERROR ('No tienes permiso para actualizar detalles.', 16, 1);
        RETURN;
    END

    IF (@CodigoDetalleSolicitud IS NULL AND @PuedeGuardar = 0)
    BEGIN
        RAISERROR ('No tienes permiso para guardar detalles.', 16, 1);
        RETURN;
    END

    IF (@cantidad <= 0)
    BEGIN
        RAISERROR ('La cantidad tiene que ser mayor que cero.', 16, 1);
        RETURN;
    END

    -- Un producto una sola vez por solicitud
    IF (@CodigoDetalleSolicitud IS NULL AND EXISTS (
            SELECT 1 FROM Detalles_Solicitud_Compra
            WHERE codigo_solicitud = @CodigoSolicitud
              AND codigo_producto  = @codigo_producto))
    BEGIN
        RAISERROR ('El producto ya esta cargado en esta solicitud.', 16, 1);
        RETURN;
    END

    IF (@CodigoDetalleSolicitud IS NOT NULL AND EXISTS (
            SELECT 1 FROM Detalles_Solicitud_Compra
            WHERE codigo_solicitud         = @CodigoSolicitud
              AND codigo_producto          = @codigo_producto
              AND codigo_detalle_solicitud <> @CodigoDetalleSolicitud))
    BEGIN
        RAISERROR ('Ese producto ya esta en otra linea de esta solicitud.', 16, 1);
        RETURN;
    END

    -- Actualizacion
    IF (@CodigoDetalleSolicitud IS NOT NULL AND @PuedeActualizar = 1)
    BEGIN
        UPDATE Detalles_Solicitud_Compra
        SET codigo_producto = @codigo_producto,
            cantidad        = @cantidad,
            codigo_unidad   = @codigo_unidad
        WHERE codigo_detalle_solicitud = @CodigoDetalleSolicitud
          AND codigo_solicitud         = @CodigoSolicitud;

        /* Las dos claves en el WHERE: asi un pedido armado a mano no puede
           editar la linea de OTRA solicitud. */
        IF @@ROWCOUNT = 0
        BEGIN
            RAISERROR ('La linea de detalle no existe en esta solicitud.', 16, 1);
            RETURN;
        END

        SELECT @CodigoDetalleSolicitud AS CodigoDetalleSolicitud;
        RETURN;
    END

    -- Insercion nueva
    IF (@CodigoDetalleSolicitud IS NULL AND @PuedeGuardar = 1)
    BEGIN
        INSERT INTO Detalles_Solicitud_Compra (codigo_solicitud, codigo_producto, cantidad, codigo_unidad)
        VALUES (@CodigoSolicitud, @codigo_producto, @cantidad, @codigo_unidad);

        SELECT SCOPE_IDENTITY() AS CodigoDetalleSolicitud;
    END
END;
GO


/* =========================================================================
   6. EliminarSolicitud

   Igual que EliminarCompra: respeta el modo de borrado de dbo.configuracion
   ('borrado_modo'), y en borrado real borra las dos tablas o ninguna.
   ========================================================================= */
IF OBJECT_ID('dbo.EliminarSolicitud', 'P') IS NOT NULL DROP PROCEDURE dbo.EliminarSolicitud;
GO
CREATE PROCEDURE [dbo].[EliminarSolicitud]
    @UsuarioID       INT,
    @CodigoSolicitud INT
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
    BEGIN
        RAISERROR ('No tienes permiso para eliminar.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM Solicitudes_Compra WHERE codigo_solicitud = @CodigoSolicitud)
    BEGIN
        RAISERROR ('La solicitud %d no existe.', 16, 1, @CodigoSolicitud);
        RETURN;
    END

    DECLARE @modo VARCHAR(200) = dbo.ObtenerConfiguracion('borrado_modo', 'LOGICO');

    ------------------------------------------------------------ BAJA LOGICA
    IF (@modo = 'LOGICO')
    BEGIN
        IF EXISTS (SELECT 1 FROM Solicitudes_Compra
                   WHERE codigo_solicitud = @CodigoSolicitud AND fecha_baja IS NOT NULL)
        BEGIN
            RAISERROR ('La solicitud %d ya estaba dada de baja.', 16, 1, @CodigoSolicitud);
            RETURN;
        END

        UPDATE Solicitudes_Compra
        SET fecha_baja           = GETDATE(),
            usuario_modificacion = @UsuarioID,
            fecha_modificacion   = GETDATE()
        WHERE codigo_solicitud = @CodigoSolicitud;

        RETURN;
    END

    ----------------------------------------------------------- BORRADO REAL
    SET XACT_ABORT ON;

    BEGIN TRANSACTION;

        DELETE FROM Detalles_Solicitud_Compra WHERE codigo_solicitud = @CodigoSolicitud;
        DELETE FROM Solicitudes_Compra        WHERE codigo_solicitud = @CodigoSolicitud;

    COMMIT TRANSACTION;
END;
GO


/* =========================================================================
   7. EliminarSolicitudDetalle - BORRAR UNA LINEA

   Las DOS claves en el WHERE y devuelve cuantas filas borro, para que el PHP
   pueda distinguir "borre la linea" de "esa linea no era de esta solicitud".
   ========================================================================= */
IF OBJECT_ID('dbo.EliminarSolicitudDetalle', 'P') IS NOT NULL DROP PROCEDURE dbo.EliminarSolicitudDetalle;
GO
CREATE PROCEDURE [dbo].[EliminarSolicitudDetalle]
    @codigo_solicitud         INT,
    @codigo_detalle_solicitud INT
AS
BEGIN
    SET NOCOUNT ON;

    DELETE FROM dbo.Detalles_Solicitud_Compra
    WHERE codigo_detalle_solicitud = @codigo_detalle_solicitud
      AND codigo_solicitud         = @codigo_solicitud;

    SELECT @@ROWCOUNT AS filas_borradas;
END;
GO


/* =========================================================================
   8. EL MODULO EN dbo.tabla Y dbo.campos

   Sin esto la grilla no existe: `listar` y `buscar_cabeceras` sacan de aca
   que columnas salen y en que orden.

   Recordar la semantica:
     estado  = la columna se ve en la lista
     visible = el campo se ve en "Insertar Campos"
     orden   = la posicion; la fila con orden=1 es ademas la que `listar` usa
               para el ORDER BY.

   numero_sc va con visible='NO' para que no se pueda sacar desde Insertar
   Campos, igual que NUMERO OC en Compras.

   camposjoin lleva el FROM COMPLETO y va cargado en UNA SOLA fila -la de
   codigo_solicitud-; las demas quedan en NULL. `listar` hace
   (SELECT camposjoin ... WHERE camposjoin <> 'null') y si hubiera dos filas
   cargadas el subquery devuelve mas de un valor y revienta.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.tabla WHERE nomtab = 'solicitudes_compra')
    INSERT INTO dbo.tabla (nomtab) VALUES ('solicitudes_compra');
GO
IF NOT EXISTS (SELECT 1 FROM dbo.tabla WHERE nomtab = 'detalles_solicitud_compra')
    INSERT INTO dbo.tabla (nomtab) VALUES ('detalles_solicitud_compra');
GO

DECLARE @codtab INT = (SELECT codtab FROM dbo.tabla WHERE nomtab = 'solicitudes_compra');

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @codtab)
BEGIN
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES
    ('dbo.Solicitudes_Compra.codigo_solicitud', 'codigo_solicitud', 'CÓDIGO SOLICITUD', 'NO', 'NO', 'SI', NULL, @codtab,
     'dbo.Solicitudes_Compra
    LEFT JOIN dbo.almacenes       ON dbo.almacenes.codigo_almacen = dbo.Solicitudes_Compra.codigo_almacen
    LEFT JOIN dbo.estados         ON dbo.estados.codesta = dbo.Solicitudes_Compra.codesta
    LEFT JOIN dbo.Usuarios AS u1  ON u1.codusu = dbo.Solicitudes_Compra.codusu
    LEFT JOIN dbo.Usuarios AS u2  ON u2.codusu = dbo.Solicitudes_Compra.usuario_modificacion'),

    ('dbo.Solicitudes_Compra.numero_sc',       'numero_sc',       'NÚMERO SC',        'SI', 'NO', 'SI', 1, @codtab, NULL),
    ('dbo.Solicitudes_Compra.fecha',           'fecha',           'FECHA',            'SI', 'SI', 'NO', 2, @codtab, NULL),
    ('dbo.Solicitudes_Compra.fecha_requerida', 'fecha_requerida', 'FECHA REQUERIDA',  'SI', 'SI', 'NO', 3, @codtab, NULL),
    ('dbo.Solicitudes_Compra.prioridad',       'prioridad',       'PRIORIDAD',        'SI', 'SI', 'NO', 4, @codtab, NULL),
    ('dbo.almacenes.nombre_almacen',           'codigo_almacen',  'SECTOR',           'SI', 'SI', 'NO', 5, @codtab, NULL),
    ('u1.nomusu',                              'codusu',          'SOLICITANTE',      'SI', 'SI', 'NO', 6, @codtab, NULL),
    ('dbo.estados.nomesta',                    'nomesta',         'ESTADO',           'SI', 'SI', 'NO', 7, @codtab, NULL);
END
GO


/* =========================================================================
   9. COMPROBACION
   ========================================================================= */
PRINT '--- columnas que va a devolver la grilla ---';
EXEC dbo.listar 'solicitudes_compra';
GO
PRINT '--- titulos ---';
SELECT c.nomcampver, c.estado, c.visible, c.orden
FROM dbo.campos c
INNER JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'solicitudes_compra'
ORDER BY ISNULL(c.orden, c.codcamp), c.codcamp;
GO
