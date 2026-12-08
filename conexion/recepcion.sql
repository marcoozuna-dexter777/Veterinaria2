/* =========================================================================
   recepcion.sql   -   2026-09-20

   RECEPCION DE MERCADERIAS: lo que efectivamente llego de una orden de
   compra aprobada, en que deposito entro y -si el producto lo pide- con que
   lote y que vencimiento.

   LO QUE DECIDIO MARCO
     - El deposito es dbo.almacenes, la misma lista que usan la OC y la SC.
       La recepcion arranca con el almacen de la OC y se puede cambiar.
     - Una OC se puede recibir en VARIAS entregas. Cada recepcion propone lo
       que falta recibir.
     - NO se puede recibir mas de lo que falta. La OC es el limite de lo que
       se autorizo comprar.
     - Lote y vencimiento se piden en la linea SOLO si el producto tiene
       requiere_lote / requiere_caducidad. Serie queda afuera por ahora.

   DECISIONES DE DISEÑO
     - Una recepcion NO se edita. Es el registro de un hecho: llego esto, tal
       dia. Si se cargo mal se ANULA (baja logica) y se hace otra. Cuando
       exista el stock, anular va a tener que revertir el movimiento; con una
       recepcion editable eso seria un infierno.
     - Cabecera y lineas se guardan en UN SOLO procedimiento y en UNA SOLA
       transaccion. Las lineas viajan como JSON y se leen con OPENJSON. Es a
       proposito: Compras guarda cabecera y detalle con dos procedimientos
       separados, y ya dejo dos ordenes con la cabecera guardada y cero
       lineas. Aca o entra todo o no entra nada.
     - La linea de la recepcion apunta a la LINEA de la OC
       (codigo_detalle_compra), no solo al producto. Es lo que permite saber
       cuanto falta de cada renglon.
     - Compras.estado_recepcion (PENDIENTE / PARCIAL / RECIBIDA) se recalcula
       dentro de la misma transaccion, igual que ultimo_aprobador: la grilla
       sale de dbo.campos y ahi no entra "una suma de otra tabla".
     - Los errores de negocio salen con THROW 50001. El PHP muestra tal cual
       los mensajes con ese numero y cambia cualquier otro por uno generico.

   Es idempotente.
   Va por SSMS: el usuario de la aplicacion no tiene DDL.

   OJO, regla del proyecto: un lote se COMPILA ENTERO antes de ejecutarse.
   Por eso cada tabla, cada columna nueva y cada procedimiento van separados
   por GO: un procedimiento que nombra una columna creada en el MISMO lote no
   compila.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* =========================================================================
   1. CABECERA
   ========================================================================= */
IF OBJECT_ID('dbo.Recepciones_Mercaderia', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Recepciones_Mercaderia (
        codigo_recepcion     INT IDENTITY(1,1) NOT NULL,
        numero_rm            VARCHAR(20)  NULL,          -- 'RM-000001', lo arma el procedimiento
        codigo_compras       INT          NOT NULL,      -- la OC de la que sale
        fecha                DATE         NOT NULL,      -- el dia que llego
        codigo_almacen       INT          NOT NULL,      -- donde entro
        numero_remito        VARCHAR(30)  NULL,          -- remito o factura del proveedor
        observacion          VARCHAR(255) NULL,
        codusu               INT          NOT NULL,      -- quien la recibio
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_Recepciones_alta DEFAULT (GETDATE()),
        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,
        fecha_baja           DATETIME     NULL,          -- anulada

        CONSTRAINT PK_Recepciones_Mercaderia PRIMARY KEY (codigo_recepcion),
        CONSTRAINT FK_Recepciones_Compra   FOREIGN KEY (codigo_compras) REFERENCES dbo.Compras   (codigo_compras),
        CONSTRAINT FK_Recepciones_Almacen  FOREIGN KEY (codigo_almacen) REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_Recepciones_Usuario  FOREIGN KEY (codusu)         REFERENCES dbo.Usuarios  (codusu)
    );
    PRINT 'dbo.Recepciones_Mercaderia creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Recepciones_numero' AND object_id = OBJECT_ID('dbo.Recepciones_Mercaderia'))
    CREATE UNIQUE INDEX UX_Recepciones_numero ON dbo.Recepciones_Mercaderia (numero_rm) WHERE numero_rm IS NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Recepciones_compra' AND object_id = OBJECT_ID('dbo.Recepciones_Mercaderia'))
    CREATE INDEX IX_Recepciones_compra ON dbo.Recepciones_Mercaderia (codigo_compras) INCLUDE (fecha_baja);
GO

/* =========================================================================
   2. LINEAS
   ========================================================================= */
IF OBJECT_ID('dbo.Detalles_Recepcion', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Detalles_Recepcion (
        codigo_detalle_recepcion INT IDENTITY(1,1) NOT NULL,
        codigo_recepcion         INT          NOT NULL,
        codigo_detalle_compra    INT          NOT NULL,  -- la linea de la OC que se esta recibiendo
        codigo_producto          INT          NOT NULL,  -- copia de la linea de la OC, para leer sin JOIN
        cantidad                 INT          NOT NULL,  -- INT como Detalles_Compras.cantidad
        numero_lote              VARCHAR(50)  NULL,
        fecha_vencimiento        DATE         NULL,

        CONSTRAINT PK_Detalles_Recepcion PRIMARY KEY (codigo_detalle_recepcion),
        CONSTRAINT FK_DetRecepcion_Recepcion FOREIGN KEY (codigo_recepcion)      REFERENCES dbo.Recepciones_Mercaderia (codigo_recepcion),
        CONSTRAINT FK_DetRecepcion_LineaOC   FOREIGN KEY (codigo_detalle_compra) REFERENCES dbo.Detalles_Compras (codigo_detalle_compra),
        CONSTRAINT FK_DetRecepcion_Producto  FOREIGN KEY (codigo_producto)       REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT CK_DetRecepcion_cantidad  CHECK (cantidad > 0),
        /* Una linea de la OC aparece una sola vez por recepcion. Si llegaron
           dos cajas del mismo renglon, es UNA linea con cantidad 2. */
        CONSTRAINT UQ_DetRecepcion_linea     UNIQUE (codigo_recepcion, codigo_detalle_compra)
    );
    PRINT 'dbo.Detalles_Recepcion creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_DetRecepcion_lineaOC' AND object_id = OBJECT_ID('dbo.Detalles_Recepcion'))
    CREATE INDEX IX_DetRecepcion_lineaOC ON dbo.Detalles_Recepcion (codigo_detalle_compra) INCLUDE (codigo_recepcion, cantidad);
GO

/* =========================================================================
   3. EN QUE PUNTO DE LA RECEPCION ESTA CADA OC
      NULL o PENDIENTE = no llego nada | PARCIAL | RECIBIDA
   ========================================================================= */
IF COL_LENGTH('dbo.Compras', 'estado_recepcion') IS NULL
BEGIN
    ALTER TABLE dbo.Compras ADD estado_recepcion VARCHAR(15) NULL;
    PRINT 'dbo.Compras.estado_recepcion creada.';
END
GO

/* =========================================================================
   4. RecalcularRecepcionCompra
      Lo llaman GuardarRecepcion y EliminarRecepcion, dentro de su
      transaccion. Solo cuenta recepciones NO anuladas.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.RecalcularRecepcionCompra @codigo_compras INT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.Compras
    SET estado_recepcion =
        CASE
            WHEN NOT EXISTS (SELECT 1
                             FROM dbo.Detalles_Recepcion dr
                             JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = dr.codigo_recepcion
                             WHERE rm.codigo_compras = @codigo_compras AND rm.fecha_baja IS NULL)
                THEN 'PENDIENTE'
            /* Ninguna linea de la OC tiene todavia algo por recibir. */
            WHEN NOT EXISTS (SELECT 1
                             FROM dbo.Detalles_Compras d
                             WHERE d.codigo_compras = @codigo_compras
                               AND d.cantidad > ISNULL((SELECT SUM(dr.cantidad)
                                                        FROM dbo.Detalles_Recepcion dr
                                                        JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = dr.codigo_recepcion
                                                        WHERE dr.codigo_detalle_compra = d.codigo_detalle_compra
                                                          AND rm.fecha_baja IS NULL), 0))
                THEN 'RECIBIDA'
            ELSE 'PARCIAL'
        END
    WHERE codigo_compras = @codigo_compras;
END;
GO

/* =========================================================================
   5. buscar_pendiente_recepcion
      Lo que falta recibir de una OC, renglon por renglon. Es lo que el
      formulario propone al generar una recepcion nueva.
      La cabecera de la OC viene repetida en cada fila: una sola consulta y
      un solo viaje, en vez de dos procedimientos.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_pendiente_recepcion @codigo_compras INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.codigo_compras, c.numero_oc, c.estado_aprobacion,
           ISNULL(c.estado_recepcion, 'PENDIENTE') AS estado_recepcion,
           c.codprov, p.nomprov,
           c.codigo_almacen, a.nombre_almacen,

           d.codigo_detalle_compra, d.codigo_producto, pr.nombre AS nombre_producto,
           d.cantidad                           AS cantidad_pedida,
           ISNULL(r.recibido, 0)                AS cantidad_recibida,
           d.cantidad - ISNULL(r.recibido, 0)   AS cantidad_pendiente,
           CAST(ISNULL(pr.requiere_lote, 0)      AS INT) AS requiere_lote,
           CAST(ISNULL(pr.requiere_caducidad, 0) AS INT) AS requiere_vencimiento
    FROM dbo.Compras c
    JOIN dbo.Detalles_Compras d    ON d.codigo_compras = c.codigo_compras
    LEFT JOIN dbo.productos pr     ON pr.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.Proveedores p    ON p.codprov = c.codprov
    LEFT JOIN dbo.almacenes a      ON a.codigo_almacen = c.codigo_almacen
    OUTER APPLY (SELECT SUM(dr.cantidad) AS recibido
                 FROM dbo.Detalles_Recepcion dr
                 JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = dr.codigo_recepcion
                 WHERE dr.codigo_detalle_compra = d.codigo_detalle_compra
                   AND rm.fecha_baja IS NULL) r
    WHERE c.codigo_compras = @codigo_compras
      AND c.fecha_baja IS NULL
    ORDER BY d.codigo_detalle_compra;
END;
GO

/* =========================================================================
   6. GuardarRecepcion
      Cabecera + lineas en UNA transaccion.

      @lineas es un JSON:
        [{"codigo_detalle_compra":31,"cantidad":4,
          "numero_lote":"L-889","fecha_vencimiento":"2027-03-01"}, ...]

      Las lineas con cantidad 0 o vacia se ignoran: son los renglones que no
      llegaron en esta entrega. El producto NO se toma del JSON sino de la
      linea de la OC: el navegador no decide que producto entra.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarRecepcion
    @UsuarioID       INT,
    @codigo_compras  INT,
    @fecha           DATE,
    @codigo_almacen  INT,
    @numero_remito   VARCHAR(30)  = NULL,
    @observacion     VARCHAR(255) = NULL,
    @lineas          NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(400);

    /* ---- permiso (mismo criterio que el resto de los procedimientos) ---- */
    IF NOT EXISTS (SELECT 1
                   FROM dbo.UsuariosRoles ur
                   JOIN dbo.PermisosRoles pr ON pr.codrol = ur.codrol AND pr.estado = 'SI'
                   JOIN dbo.Permisos p       ON p.codper  = pr.codper
                   WHERE ur.codusu = @UsuarioID AND p.nomper = 'Guardar')
        THROW 50001, N'No tienes permiso para registrar recepciones.', 1;

    /* ---- la OC ---- */
    DECLARE @estado_oc VARCHAR(15), @numero_oc VARCHAR(20);

    SELECT @estado_oc = estado_aprobacion, @numero_oc = numero_oc
    FROM dbo.Compras
    WHERE codigo_compras = @codigo_compras AND fecha_baja IS NULL;

    IF @numero_oc IS NULL
        THROW 50001, N'La orden de compra no existe o esta anulada.', 1;

    IF ISNULL(@estado_oc, '') <> 'APROBADA'
    BEGIN
        SET @msg = N'La orden ' + @numero_oc + N' todavia no esta aprobada: no se puede recibir.';
        THROW 50001, @msg, 1;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'El deposito elegido no existe o esta dado de baja.', 1;

    IF @fecha IS NULL OR @fecha > CAST(GETDATE() AS DATE)
        THROW 50001, N'La fecha de recepcion no puede ser futura.', 1;

    IF ISJSON(@lineas) <> 1
        THROW 50001, N'El detalle de la recepcion llego mal armado.', 1;

    /* ---- las lineas ---- */
    DECLARE @l TABLE (
        codigo_detalle_compra INT,
        cantidad              INT,
        numero_lote           VARCHAR(50),
        fecha_vencimiento     DATE
    );

    INSERT INTO @l (codigo_detalle_compra, cantidad, numero_lote, fecha_vencimiento)
    SELECT codigo_detalle_compra,
           cantidad,
           NULLIF(LTRIM(RTRIM(numero_lote)), ''),
           fecha_vencimiento
    FROM OPENJSON(@lineas)
    WITH (codigo_detalle_compra INT         '$.codigo_detalle_compra',
          cantidad              INT         '$.cantidad',
          numero_lote           VARCHAR(50) '$.numero_lote',
          fecha_vencimiento     DATE        '$.fecha_vencimiento');

    /* Los renglones que no llegaron en esta entrega. */
    DELETE FROM @l WHERE cantidad IS NULL OR cantidad = 0;

    IF NOT EXISTS (SELECT 1 FROM @l)
        THROW 50001, N'No se cargo ninguna cantidad recibida.', 1;

    IF EXISTS (SELECT 1 FROM @l WHERE cantidad < 0)
        THROW 50001, N'Una cantidad recibida no puede ser negativa.', 1;

    IF EXISTS (SELECT codigo_detalle_compra FROM @l GROUP BY codigo_detalle_compra HAVING COUNT(*) > 1)
        THROW 50001, N'Un renglon de la orden aparece dos veces en la recepcion.', 1;

    IF EXISTS (SELECT 1 FROM @l l
               WHERE NOT EXISTS (SELECT 1 FROM dbo.Detalles_Compras d
                                 WHERE d.codigo_detalle_compra = l.codigo_detalle_compra
                                   AND d.codigo_compras = @codigo_compras))
        THROW 50001, N'Hay renglones que no pertenecen a esta orden de compra.', 1;

    /* Lote y vencimiento, solo donde el producto los pide. */
    SELECT TOP 1 @msg = N'Falta el numero de lote de ' + ISNULL(pr.nombre, N'un producto') + N'.'
    FROM @l l
    JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra
    JOIN dbo.productos pr       ON pr.codigo_producto = d.codigo_producto
    WHERE pr.requiere_lote = 1 AND l.numero_lote IS NULL;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    SELECT TOP 1 @msg = N'Falta la fecha de vencimiento de ' + ISNULL(pr.nombre, N'un producto') + N'.'
    FROM @l l
    JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra
    JOIN dbo.productos pr       ON pr.codigo_producto = d.codigo_producto
    WHERE pr.requiere_caducidad = 1 AND l.fecha_vencimiento IS NULL;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* Un producto que llega vencido no se recibe: se devuelve. */
    SELECT TOP 1 @msg = N'El vencimiento de ' + ISNULL(pr.nombre, N'un producto')
                      + N' es anterior a la fecha de recepcion: llego vencido.'
    FROM @l l
    JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra
    JOIN dbo.productos pr       ON pr.codigo_producto = d.codigo_producto
    WHERE l.fecha_vencimiento IS NOT NULL AND l.fecha_vencimiento < @fecha;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* ---- escritura ---- */
    DECLARE @codigo_recepcion INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* Una recepcion por OC a la vez. Sin este candado, dos personas
           recibiendo la misma orden al mismo tiempo leen el mismo pendiente
           y entre las dos reciben el doble. Se libera solo al terminar la
           transaccion. */
        DECLARE @recurso NVARCHAR(100) = N'recepcion_OC_' + CAST(@codigo_compras AS NVARCHAR(20));
        EXEC sp_getapplock @Resource = @recurso, @LockMode = 'Exclusive',
                           @LockOwner = 'Transaction', @LockTimeout = 10000;

        /* El pendiente se calcula RECIEN ACA, con el candado tomado. */
        SELECT TOP 1 @msg = N'De ' + ISNULL(pr.nombre, N'un producto') + N' faltan recibir '
                          + CAST(d.cantidad - ISNULL(r.recibido, 0) AS NVARCHAR(20))
                          + N' y se cargaron ' + CAST(l.cantidad AS NVARCHAR(20))
                          + N'. No se puede recibir mas de lo que pidio la orden.'
        FROM @l l
        JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra
        LEFT JOIN dbo.productos pr  ON pr.codigo_producto = d.codigo_producto
        OUTER APPLY (SELECT SUM(dr.cantidad) AS recibido
                     FROM dbo.Detalles_Recepcion dr
                     JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = dr.codigo_recepcion
                     WHERE dr.codigo_detalle_compra = d.codigo_detalle_compra
                       AND rm.fecha_baja IS NULL) r
        WHERE l.cantidad > d.cantidad - ISNULL(r.recibido, 0);
        IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

        INSERT INTO dbo.Recepciones_Mercaderia
            (codigo_compras, fecha, codigo_almacen, numero_remito, observacion, codusu, fecha_alta)
        VALUES
            (@codigo_compras, @fecha, @codigo_almacen,
             NULLIF(LTRIM(RTRIM(@numero_remito)), ''), NULLIF(LTRIM(RTRIM(@observacion)), ''),
             @UsuarioID, GETDATE());

        SET @codigo_recepcion = SCOPE_IDENTITY();

        UPDATE dbo.Recepciones_Mercaderia
        SET numero_rm = 'RM-' + RIGHT('000000' + CAST(@codigo_recepcion AS VARCHAR(20)), 6)
        WHERE codigo_recepcion = @codigo_recepcion;

        INSERT INTO dbo.Detalles_Recepcion
            (codigo_recepcion, codigo_detalle_compra, codigo_producto, cantidad, numero_lote, fecha_vencimiento)
        SELECT @codigo_recepcion, l.codigo_detalle_compra, d.codigo_producto,
               l.cantidad, l.numero_lote, l.fecha_vencimiento
        FROM @l l
        JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra;

        EXEC dbo.RecalcularRecepcionCompra @codigo_compras;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT r.codigo_recepcion AS CodigoRecepcion, r.numero_rm,
           c.estado_recepcion
    FROM dbo.Recepciones_Mercaderia r
    JOIN dbo.Compras c ON c.codigo_compras = r.codigo_compras
    WHERE r.codigo_recepcion = @codigo_recepcion;
END;
GO

/* =========================================================================
   7. EliminarRecepcion - ANULA (baja logica) y recalcula la OC
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.EliminarRecepcion
    @UsuarioID        INT,
    @codigo_recepcion INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1
                   FROM dbo.UsuariosRoles ur
                   JOIN dbo.PermisosRoles pr ON pr.codrol = ur.codrol AND pr.estado = 'SI'
                   JOIN dbo.Permisos p       ON p.codper  = pr.codper
                   WHERE ur.codusu = @UsuarioID AND p.nomper = 'Eliminar')
        THROW 50001, N'No tienes permiso para anular recepciones.', 1;

    DECLARE @codigo_compras INT;

    SELECT @codigo_compras = codigo_compras
    FROM dbo.Recepciones_Mercaderia
    WHERE codigo_recepcion = @codigo_recepcion AND fecha_baja IS NULL;

    IF @codigo_compras IS NULL
        THROW 50001, N'La recepcion no existe o ya esta anulada.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Recepciones_Mercaderia
        SET fecha_baja = GETDATE(), usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
        WHERE codigo_recepcion = @codigo_recepcion;

        EXEC dbo.RecalcularRecepcionCompra @codigo_compras;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_recepcion AS CodigoRecepcion;
END;
GO

/* =========================================================================
   8. Lectura de una recepcion para el modal
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_recepcion @numero_rm VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT r.codigo_recepcion, r.numero_rm, r.fecha,
           r.codigo_compras, c.numero_oc,
           c.codprov, p.nomprov,
           r.codigo_almacen, a.nombre_almacen,
           r.numero_remito, r.observacion,
           r.codusu, u.nomusu AS recibido_por,
           r.fecha_alta, r.fecha_modificacion, r.fecha_baja,
           um.nomusu AS modificado_por
    FROM dbo.Recepciones_Mercaderia r
    JOIN dbo.Compras c          ON c.codigo_compras = r.codigo_compras
    LEFT JOIN dbo.Proveedores p ON p.codprov = c.codprov
    LEFT JOIN dbo.almacenes a   ON a.codigo_almacen = r.codigo_almacen
    LEFT JOIN dbo.Usuarios u    ON u.codusu = r.codusu
    LEFT JOIN dbo.Usuarios um   ON um.codusu = r.usuario_modificacion
    WHERE r.numero_rm = @numero_rm;
END;
GO

CREATE OR ALTER PROCEDURE dbo.buscar_recepcion_detalle @codigo_recepcion INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT dr.codigo_detalle_recepcion, dr.codigo_detalle_compra,
           dr.codigo_producto, pr.nombre AS nombre_producto,
           d.cantidad AS cantidad_pedida,
           dr.cantidad, dr.numero_lote, dr.fecha_vencimiento
    FROM dbo.Detalles_Recepcion dr
    JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = dr.codigo_detalle_compra
    LEFT JOIN dbo.productos pr  ON pr.codigo_producto = dr.codigo_producto
    WHERE dr.codigo_recepcion = @codigo_recepcion
    ORDER BY dr.codigo_detalle_recepcion;
END;
GO

/* Las recepciones de una OC, para mostrarlas en el modal de la orden. */
CREATE OR ALTER PROCEDURE dbo.buscar_recepciones_de_compra @codigo_compras INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT r.codigo_recepcion, r.numero_rm, r.fecha, a.nombre_almacen,
           r.numero_remito, u.nomusu AS recibido_por,
           (SELECT SUM(dr.cantidad) FROM dbo.Detalles_Recepcion dr
            WHERE dr.codigo_recepcion = r.codigo_recepcion) AS unidades
    FROM dbo.Recepciones_Mercaderia r
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = r.codigo_almacen
    LEFT JOIN dbo.Usuarios u  ON u.codusu = r.codusu
    WHERE r.codigo_compras = @codigo_compras AND r.fecha_baja IS NULL
    ORDER BY r.codigo_recepcion;
END;
GO

/* =========================================================================
   9. EL MODULO EN dbo.tabla Y dbo.campos (la grilla)

   estado  = la columna se ve en la lista
   visible = el campo se ve en "Insertar Campos"
   orden   = la posicion; la fila con orden=1 es la del ORDER BY de listar.
   camposjoin va en UNA SOLA fila.

   Ninguna columna repite nombre: `listar` arma el SELECT pegando nomcamp y
   dos columnas con el mismo nombre dejan la fila con una celda de menos
   (ver grilla_columnas_duplicadas).
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.tabla WHERE nomtab = 'recepciones_mercaderia')
    INSERT INTO dbo.tabla (nomtab) VALUES ('recepciones_mercaderia');
GO

DECLARE @codtab INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'recepciones_mercaderia' ORDER BY codtab);

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @codtab)
BEGIN
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES
    ('dbo.Recepciones_Mercaderia.codigo_recepcion', 'codigo_recepcion', 'CÓDIGO RECEPCIÓN', 'NO', 'NO', 'SI', NULL, @codtab,
     'dbo.Recepciones_Mercaderia
    LEFT JOIN dbo.Compras        ON dbo.Compras.codigo_compras   = dbo.Recepciones_Mercaderia.codigo_compras
    LEFT JOIN dbo.Proveedores    ON dbo.Proveedores.codprov      = dbo.Compras.codprov
    LEFT JOIN dbo.almacenes      ON dbo.almacenes.codigo_almacen = dbo.Recepciones_Mercaderia.codigo_almacen
    LEFT JOIN dbo.Usuarios AS u1 ON u1.codusu                    = dbo.Recepciones_Mercaderia.codusu'),

    ('dbo.Recepciones_Mercaderia.numero_rm',     'numero_rm',      'NÚMERO RM',       'SI', 'NO', 'SI', 1, @codtab, NULL),
    ('dbo.Recepciones_Mercaderia.fecha',         'fecha',          'FECHA',           'SI', 'SI', 'NO', 2, @codtab, NULL),
    ('dbo.Compras.numero_oc',                    'numero_oc',      'ORDEN DE COMPRA', 'SI', 'SI', 'NO', 3, @codtab, NULL),
    ('dbo.Proveedores.nomprov',                  'codprov',        'PROVEEDOR',       'SI', 'SI', 'NO', 4, @codtab, NULL),
    ('dbo.almacenes.nombre_almacen',             'codigo_almacen', 'DEPÓSITO',        'SI', 'SI', 'NO', 5, @codtab, NULL),
    ('dbo.Recepciones_Mercaderia.numero_remito', 'numero_remito',  'REMITO',          'SI', 'SI', 'NO', 6, @codtab, NULL),
    ('u1.nomusu',                                'codusu',         'RECIBIÓ',         'SI', 'SI', 'NO', 7, @codtab, NULL),
    ('dbo.Recepciones_Mercaderia.fecha_alta',    'fecha_alta',     'FECHA ALTA',      'SI', 'SI', 'NO', 8, @codtab, NULL);

    PRINT 'Grilla de recepciones cargada en dbo.campos.';
END
GO

/* =========================================================================
   10. EL MENU: submodulo dentro de Compras (codmod 5) + permisos

   Ver/Guardar/Eliminar para el Administrador (1) y para el rol Compras.
   Actualizar no: una recepcion no se edita, se anula.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 5 AND nomsubmod = 'Recepcion de Mercaderias')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (5, 'Recepcion de Mercaderias', 'Lo que llego de una orden de compra aprobada', '../Recepcion_Mercaderias/');
GO

DECLARE @codsubmod INT = (SELECT TOP 1 codsubmod FROM dbo.Submodulos
                          WHERE codmod = 5 AND nomsubmod = 'Recepcion de Mercaderias' ORDER BY codsubmod);

;WITH roles_con_acceso(codrol) AS (
    SELECT 1                                          -- Administrador
    UNION
    SELECT codrol FROM dbo.Roles WHERE nomrol = 'Compras'
),
permisos(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, @codsubmod, p.codper, 'SI'
FROM roles_con_acceso r CROSS JOIN permisos p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = @codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos al dia.';
GO

/* =========================================================================
   11. COMPROBACION
   ========================================================================= */
PRINT '--- la grilla ---';
EXEC dbo.listar 'recepciones_mercaderia';
GO

PRINT '--- ordenes aprobadas que se podrian recibir ---';
SELECT codigo_compras, numero_oc, estado_aprobacion, ISNULL(estado_recepcion, 'PENDIENTE') AS estado_recepcion
FROM dbo.Compras
WHERE estado_aprobacion = 'APROBADA' AND fecha_baja IS NULL;
GO
