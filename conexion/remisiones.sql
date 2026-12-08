/* =========================================================================
   remisiones.sql   -   2026-09-27

   NOTAS DE REMISION

   El papel que viaja con la mercaderia. Dice que sale, de donde a donde,
   quien lo lleva y en que vehiculo.

   ORDEN DE EJECUCION: despues de comprobantes.sql y de ventas.sql.

   SEIS DECISIONES QUE VALE LA PENA DEJAR ESCRITAS

   A. HAY DOS CLASES DE REMISION Y MUEVEN EL STOCK DISTINTO:

        DE_VENTA      la venta ya se hizo y el stock YA SALIO con ella. La
                      remision solo documenta el traslado: NO mueve nada.
                      Mover stock otra vez seria descontar dos veces.

        INDEPENDIENTE la mercaderia sale ahora y se factura despues. Aca SI
                      sale del deposito, al emitir la remision.

      Es la distincion que hace que este modulo sea correcto o no, y esta en
      una columna -origen- en vez de deducirse de si codigo_venta es nulo,
      porque una remision independiente tambien termina apuntando a la venta
      cuando se factura.

   B. LA REMISION INDEPENDIENTE SALE COMO 'TRANSF_SALIDA' con origen
      'REMISION'. dbo.RegistrarMovimiento tiene la lista de tipos validos
      escrita a mano adentro y rechaza cualquier otro, asi que un tipo propio
      obligaria a reemplazar ese procedimiento entero. Y TRANSF_SALIDA no es
      un tipo prestado cualquiera: una remision independiente es literalmente
      un traslado de mercaderia todavia no vendida, que es lo que ese tipo
      significa. La vuelta atras entra como 'TRANSF_ENTRADA'.

   C. FACTURAR UNA REMISION INDEPENDIENTE NO PUEDE DESCONTAR DE NUEVO. Para
      eso dbo.GuardarVenta recibe dos parametros OPCIONALES nuevos al final
      -@sin_movimiento_stock y @remisiones-. Van al final a proposito: los
      ocho parametros que ya tenia quedan en la misma posicion, asi que el
      modelo de Ventas y el punto de venta siguen funcionando sin tocar una
      linea. Este script reemplaza GuardarVenta; el resto del procedimiento
      es identico al que estaba.

   D. NO SE PUEDE REMITIR MAS DE LO VENDIDO. Igual que con las notas de
      credito: sin ese control, dos remisiones de la misma venta documentan
      el traslado de mercaderia que nunca salio.

   E. LOS DATOS DEL TRANSPORTE SON PARTE DEL COMPROBANTE, no un comentario.
      Direccion de partida y de llegada, transportista, RUC, chapa y
      conductor tienen su columna, porque es lo que se controla en la ruta.

   F. LA REMISION NO SE EDITA: se anula y se hace otra. Lleva numero fiscal.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LA REMISION
   ========================================================================= */
IF OBJECT_ID('dbo.Notas_Remision', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Notas_Remision (
        codigo_remision   INT IDENTITY(1,1) NOT NULL,
        numero_remision   VARCHAR(20)  NULL,       -- '001-001-0000123'
        codigo_timbrado   INT          NULL,
        numero_timbrado   VARCHAR(20)  NULL,
        fecha             DATE         NOT NULL,   -- fecha de emision
        fecha_traslado    DATE         NULL,       -- cuando sale de verdad
        origen            VARCHAR(14)  NOT NULL,   -- DE_VENTA | INDEPENDIENTE; ver nota A
        motivo_traslado   VARCHAR(20)  NOT NULL,   -- VENTA | TRASLADO | CONSIGNACION | DEVOLUCION | REPARACION | EXPOSICION
        estado            VARCHAR(12)  NOT NULL,   -- EMITIDA | ENTREGADA | FACTURADA | ANULADA
        codclie           INT          NULL,
        codigo_venta      INT          NULL,       -- la venta, antes o despues
        codigo_almacen    INT          NOT NULL,   -- de donde sale

        direccion_partida VARCHAR(200) NULL,
        direccion_llegada VARCHAR(200) NULL,
        transportista     VARCHAR(120) NULL,
        ruc_transportista VARCHAR(20)  NULL,
        chapa_vehiculo    VARCHAR(20)  NULL,
        conductor         VARCHAR(120) NULL,
        documento_conductor VARCHAR(20) NULL,

        observacion       VARCHAR(255) NULL,

        codusu            INT      NOT NULL,
        fecha_alta        DATETIME NOT NULL CONSTRAINT DF_Rem_alta DEFAULT (GETDATE()),
        fecha_modificacion DATETIME NULL,
        usuario_modificacion INT   NULL,
        fecha_baja        DATETIME NULL,
        usuario_baja      INT      NULL,
        motivo_anulacion  VARCHAR(255) NULL,

        CONSTRAINT PK_Notas_Remision PRIMARY KEY (codigo_remision),
        CONSTRAINT FK_Rem_Cliente  FOREIGN KEY (codclie)         REFERENCES dbo.Clientes (codclie),
        CONSTRAINT FK_Rem_Venta    FOREIGN KEY (codigo_venta)    REFERENCES dbo.Ventas (codigo_venta),
        CONSTRAINT FK_Rem_Almacen  FOREIGN KEY (codigo_almacen)  REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_Rem_Timbrado FOREIGN KEY (codigo_timbrado) REFERENCES dbo.Timbrados (codigo_timbrado),
        CONSTRAINT FK_Rem_Usuario  FOREIGN KEY (codusu)          REFERENCES dbo.Usuarios (codusu),

        CONSTRAINT CK_Rem_origen CHECK (origen IN ('DE_VENTA','INDEPENDIENTE')),
        CONSTRAINT CK_Rem_motivo CHECK (motivo_traslado IN
            ('VENTA','TRASLADO','CONSIGNACION','DEVOLUCION','REPARACION','EXPOSICION')),
        CONSTRAINT CK_Rem_estado CHECK (estado IN ('EMITIDA','ENTREGADA','FACTURADA','ANULADA')),

        /* Una remision de venta tiene que decir de que venta es: si no, no
           hay como saber que el stock ya salio. */
        CONSTRAINT CK_Rem_de_venta CHECK (origen <> 'DE_VENTA' OR codigo_venta IS NOT NULL),
        CONSTRAINT CK_Rem_fechas CHECK (fecha_traslado IS NULL OR fecha_traslado >= fecha)
    );
    PRINT 'dbo.Notas_Remision creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Rem_numero' AND object_id = OBJECT_ID('dbo.Notas_Remision'))
    CREATE UNIQUE INDEX UX_Rem_numero ON dbo.Notas_Remision (numero_remision)
        WHERE numero_remision IS NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Rem_venta' AND object_id = OBJECT_ID('dbo.Notas_Remision'))
    CREATE INDEX IX_Rem_venta ON dbo.Notas_Remision (codigo_venta) WHERE fecha_baja IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Rem_estado' AND object_id = OBJECT_ID('dbo.Notas_Remision'))
    CREATE INDEX IX_Rem_estado ON dbo.Notas_Remision (estado, fecha DESC) WHERE fecha_baja IS NULL;
GO


/* =========================================================================
   2. EL DETALLE

   codigo_detalle_venta apunta a la linea de la venta cuando la remision sale
   de una venta: es lo que permite controlar que no se remita mas de lo
   vendido. Ver nota D.
   ========================================================================= */
IF OBJECT_ID('dbo.Notas_Remision_Detalle', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Notas_Remision_Detalle (
        codigo_detalle_remision INT IDENTITY(1,1) NOT NULL,
        codigo_remision         INT           NOT NULL,
        codigo_detalle_venta    INT           NULL,
        codigo_producto         INT           NOT NULL,
        descripcion             VARCHAR(200)  NOT NULL,
        cantidad                DECIMAL(18,4) NOT NULL,
        precio_unitario         DECIMAL(18,4) NULL,   -- para facturar despues
        Codigo_lote             INT           NULL,

        CONSTRAINT PK_RemDet PRIMARY KEY (codigo_detalle_remision),
        CONSTRAINT FK_RemDet_Rem FOREIGN KEY (codigo_remision)
            REFERENCES dbo.Notas_Remision (codigo_remision),
        CONSTRAINT FK_RemDet_Producto FOREIGN KEY (codigo_producto)
            REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT FK_RemDet_LineaVenta FOREIGN KEY (codigo_detalle_venta)
            REFERENCES dbo.Ventas_Detalle (codigo_detalle_venta),
        CONSTRAINT FK_RemDet_Lote FOREIGN KEY (Codigo_lote)
            REFERENCES dbo.lote_productos (Codigo_lote),
        CONSTRAINT CK_RemDet_cantidad CHECK (cantidad > 0)
    );
    PRINT 'dbo.Notas_Remision_Detalle creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_RemDet_rem' AND object_id = OBJECT_ID('dbo.Notas_Remision_Detalle'))
    CREATE INDEX IX_RemDet_rem ON dbo.Notas_Remision_Detalle (codigo_remision);
GO


/* =========================================================================
   3. CUANTO SE PUEDE REMITIR TODAVIA DE UNA LINEA DE VENTA  -  ver nota D
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.RemisibleDeLineaVenta (@codigo_detalle_venta INT)
RETURNS DECIMAL(18,4)
AS
BEGIN
    DECLARE @vendido DECIMAL(18,4) =
        (SELECT vd.cantidad
         FROM dbo.Ventas_Detalle vd
         JOIN dbo.Ventas v ON v.codigo_venta = vd.codigo_venta
         WHERE vd.codigo_detalle_venta = @codigo_detalle_venta
           AND v.fecha_baja IS NULL);

    IF @vendido IS NULL RETURN NULL;

    DECLARE @remitido DECIMAL(18,4) =
        ISNULL((SELECT SUM(rd.cantidad)
                FROM dbo.Notas_Remision_Detalle rd
                JOIN dbo.Notas_Remision r ON r.codigo_remision = rd.codigo_remision
                WHERE rd.codigo_detalle_venta = @codigo_detalle_venta
                  AND r.fecha_baja IS NULL), 0);

    RETURN @vendido - @remitido;
END;
GO


/* =========================================================================
   4. EMITIR LA REMISION

   @lineas si es DE_VENTA:
     [{"codigo_detalle_venta":7,"cantidad":2}, ...]

   @lineas si es INDEPENDIENTE:
     [{"codigo_producto":12,"cantidad":3,"precio_unitario":15000}, ...]
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarRemision
    @UsuarioID           INT,
    @origen              VARCHAR(14),
    @motivo_traslado     VARCHAR(20)  = NULL,
    @codigo_venta        INT          = NULL,
    @codclie             INT          = NULL,
    @codigo_almacen      INT          = NULL,
    @codigo_timbrado     INT          = NULL,
    @fecha               DATE         = NULL,
    @fecha_traslado      DATE         = NULL,
    @direccion_partida   VARCHAR(200) = NULL,
    @direccion_llegada   VARCHAR(200) = NULL,
    @transportista       VARCHAR(120) = NULL,
    @ruc_transportista   VARCHAR(20)  = NULL,
    @chapa_vehiculo      VARCHAR(20)  = NULL,
    @conductor           VARCHAR(120) = NULL,
    @documento_conductor VARCHAR(20)  = NULL,
    @observacion         VARCHAR(255) = NULL,
    @lineas              NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(700);
    SET @fecha  = ISNULL(@fecha, CAST(GETDATE() AS DATE));
    SET @origen = UPPER(LTRIM(RTRIM(ISNULL(@origen, ''))));
    SET @motivo_traslado = UPPER(LTRIM(RTRIM(ISNULL(@motivo_traslado, ''))));

    IF @origen NOT IN ('DE_VENTA','INDEPENDIENTE')
        THROW 50001, N'La remision tiene que ser de una venta o independiente.', 1;

    IF @motivo_traslado = '' SET @motivo_traslado = CASE WHEN @origen = 'DE_VENTA' THEN 'VENTA' ELSE 'TRASLADO' END;

    IF @motivo_traslado NOT IN ('VENTA','TRASLADO','CONSIGNACION','DEVOLUCION','REPARACION','EXPOSICION')
        THROW 50001, N'Ese motivo de traslado no existe.', 1;

    IF @fecha > DATEADD(DAY, 1, CAST(GETDATE() AS DATE))
        THROW 50001, N'La fecha de la remision esta en el futuro.', 1;

    IF @fecha_traslado IS NOT NULL AND @fecha_traslado < @fecha
        THROW 50001, N'El traslado no puede ser antes de la fecha de la remision.', 1;

    /* ---- la venta, si viene de una ---- */
    DECLARE @v_clie INT, @v_baja DATETIME, @v_alm INT, @v_fecha DATETIME;

    IF @origen = 'DE_VENTA'
    BEGIN
        IF @codigo_venta IS NULL
            THROW 50001, N'Una remision de venta tiene que decir de que venta es.', 1;

        SELECT @v_clie = codclie, @v_baja = fecha_baja, @v_alm = codigo_almacen, @v_fecha = fecha
        FROM dbo.Ventas WHERE codigo_venta = @codigo_venta;

        IF @v_clie IS NULL
            THROW 50001, N'La venta no existe.', 1;

        IF @v_baja IS NOT NULL
            THROW 50001, N'Esa venta esta anulada: no se le puede emitir una remision.', 1;

        SET @codclie        = @v_clie;
        SET @codigo_almacen = ISNULL(@codigo_almacen, @v_alm);

        IF @fecha < CAST(@v_fecha AS DATE)
            THROW 50001, N'La remision no puede tener fecha anterior a la venta.', 1;
    END

    IF @codclie IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Clientes WHERE codclie = @codclie AND fecha_baja IS NULL)
        THROW 50001, N'El cliente no existe o esta dado de baja.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'Falta el deposito del que sale la mercaderia, o no existe.', 1;

    IF ISJSON(@lineas) <> 1
        THROW 50001, N'El detalle de la remision llego mal armado.', 1;

    /* ---------------------------------------------------------------------
       LAS LINEAS
       --------------------------------------------------------------------- */
    DECLARE @l TABLE (
        orden                INT IDENTITY(1,1),
        codigo_detalle_venta INT,
        codigo_producto      INT,
        descripcion          VARCHAR(200),
        cantidad             DECIMAL(18,4),
        precio_unitario      DECIMAL(18,4),
        gestiona_stock       BIT
    );

    IF @origen = 'DE_VENTA'
    BEGIN
        INSERT INTO @l (codigo_detalle_venta, codigo_producto, descripcion,
                        cantidad, precio_unitario, gestiona_stock)
        SELECT vd.codigo_detalle_venta, vd.codigo_producto,
               LEFT(ISNULL(p.nombre, N'Producto ' + CAST(vd.codigo_producto AS NVARCHAR(20))), 200),
               j.cantidad, vd.precio_unitario, ISNULL(p.gestiona_stock, 0)
        FROM OPENJSON(@lineas)
             WITH (codigo_detalle_venta INT '$.codigo_detalle_venta',
                   cantidad DECIMAL(18,4)   '$.cantidad') j
        JOIN dbo.Ventas_Detalle vd ON vd.codigo_detalle_venta = j.codigo_detalle_venta
        LEFT JOIN dbo.productos p  ON p.codigo_producto = vd.codigo_producto
        WHERE j.cantidad > 0;

        IF NOT EXISTS (SELECT 1 FROM @l)
            THROW 50001, N'No hay ninguna linea para remitir.', 1;

        SELECT TOP 1 @msg = N'La linea ' + CAST(l.codigo_detalle_venta AS NVARCHAR(20))
                          + N' no es de esa venta.'
        FROM @l l
        WHERE NOT EXISTS (SELECT 1 FROM dbo.Ventas_Detalle vd
                          WHERE vd.codigo_detalle_venta = l.codigo_detalle_venta
                            AND vd.codigo_venta = @codigo_venta);
        IF @msg IS NOT NULL THROW 50001, @msg, 1;

        IF EXISTS (SELECT codigo_detalle_venta FROM @l
                   GROUP BY codigo_detalle_venta HAVING COUNT(*) > 1)
            THROW 50001, N'Una linea de la venta aparece dos veces. Sumá la cantidad en una sola.', 1;

        /* Ver nota D. */
        SELECT TOP 1 @msg = N'De ' + l.descripcion + N' quedan '
                          + FORMAT(dbo.RemisibleDeLineaVenta(l.codigo_detalle_venta), 'G29')
                          + N' por remitir y se están remitiendo ' + FORMAT(l.cantidad, 'G29') + N'.'
        FROM @l l
        WHERE l.cantidad > ISNULL(dbo.RemisibleDeLineaVenta(l.codigo_detalle_venta), 0);
        IF @msg IS NOT NULL THROW 50001, @msg, 1;
    END
    ELSE
    BEGIN
        INSERT INTO @l (codigo_producto, descripcion, cantidad, precio_unitario, gestiona_stock)
        SELECT j.codigo_producto,
               LEFT(ISNULL(p.nombre, N'Producto ' + CAST(j.codigo_producto AS NVARCHAR(20))), 200),
               j.cantidad,
               j.precio_unitario,
               ISNULL(p.gestiona_stock, 0)
        FROM OPENJSON(@lineas)
             WITH (codigo_producto INT           '$.codigo_producto',
                   cantidad DECIMAL(18,4)        '$.cantidad',
                   precio_unitario DECIMAL(18,4) '$.precio_unitario') j
        LEFT JOIN dbo.productos p ON p.codigo_producto = j.codigo_producto
        WHERE j.codigo_producto IS NOT NULL AND j.cantidad > 0;

        IF NOT EXISTS (SELECT 1 FROM @l)
            THROW 50001, N'La remision no tiene ninguna linea.', 1;

        IF EXISTS (SELECT codigo_producto FROM @l GROUP BY codigo_producto HAVING COUNT(*) > 1)
            THROW 50001, N'Un producto aparece dos veces. Sumá la cantidad en una sola linea.', 1;

        SELECT TOP 1 @msg = N'El producto ' + CAST(l.codigo_producto AS NVARCHAR(20))
                          + N' no existe o esta dado de baja.'
        FROM @l l
        WHERE NOT EXISTS (SELECT 1 FROM dbo.productos p
                          WHERE p.codigo_producto = l.codigo_producto AND p.fecha_baja IS NULL);
        IF @msg IS NOT NULL THROW 50001, @msg, 1;
    END

    /* ---------------------------------------------------------------------
       EL NUMERO FISCAL  -  por parametros de salida, igual que las notas
       --------------------------------------------------------------------- */
    DECLARE @codigo_remision INT, @numero VARCHAR(20), @timb VARCHAR(20),
            @ct INT = @codigo_timbrado;

    BEGIN TRY
        BEGIN TRANSACTION;

        EXEC dbo.SiguienteNumeroComprobante
             @tipo_comprobante  = 'NOTA_REMISION',
             @codigo_timbrado   = @ct      OUTPUT,
             @fecha             = @fecha,
             @numero_formateado = @numero  OUTPUT,
             @numero_timbrado   = @timb    OUTPUT;

        IF @numero IS NULL
            THROW 50001, N'No se pudo tomar el numero del comprobante.', 1;

        INSERT INTO dbo.Notas_Remision
            (numero_remision, codigo_timbrado, numero_timbrado, fecha, fecha_traslado,
             origen, motivo_traslado, estado, codclie, codigo_venta, codigo_almacen,
             direccion_partida, direccion_llegada, transportista, ruc_transportista,
             chapa_vehiculo, conductor, documento_conductor,
             observacion, codusu, fecha_alta)
        VALUES
            (@numero, @ct, @timb, @fecha, @fecha_traslado,
             @origen, @motivo_traslado, 'EMITIDA', @codclie, @codigo_venta, @codigo_almacen,
             NULLIF(LTRIM(RTRIM(@direccion_partida)), ''), NULLIF(LTRIM(RTRIM(@direccion_llegada)), ''),
             NULLIF(LTRIM(RTRIM(@transportista)), ''), NULLIF(LTRIM(RTRIM(@ruc_transportista)), ''),
             NULLIF(LTRIM(RTRIM(@chapa_vehiculo)), ''), NULLIF(LTRIM(RTRIM(@conductor)), ''),
             NULLIF(LTRIM(RTRIM(@documento_conductor)), ''),
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_remision = SCOPE_IDENTITY();

        INSERT INTO dbo.Notas_Remision_Detalle
            (codigo_remision, codigo_detalle_venta, codigo_producto, descripcion,
             cantidad, precio_unitario)
        SELECT @codigo_remision, l.codigo_detalle_venta, l.codigo_producto, l.descripcion,
               l.cantidad, l.precio_unitario
        FROM @l l ORDER BY l.orden;

        /* -----------------------------------------------------------------
           EL STOCK  -  ver notas A y B

           Solo la remision INDEPENDIENTE mueve stock. La de venta no:
           ya salio con la venta.
           ----------------------------------------------------------------- */
        IF @origen = 'INDEPENDIENTE'
        BEGIN
            DECLARE @prod INT, @cant DECIMAL(18,4);

            DECLARE cur_r CURSOR LOCAL FAST_FORWARD FOR
                SELECT l.codigo_producto, l.cantidad
                FROM @l l WHERE l.gestiona_stock = 1 ORDER BY l.orden;

            OPEN cur_r;
            FETCH NEXT FROM cur_r INTO @prod, @cant;
            WHILE @@FETCH_STATUS = 0
            BEGIN
                EXEC dbo.RegistrarSalidaStock
                     @UsuarioID        = @UsuarioID,
                     @tipo             = 'TRANSF_SALIDA',
                     @fecha            = NULL,
                     @codigo_producto  = @prod,
                     @codigo_almacen   = @codigo_almacen,
                     @cantidad         = @cant,
                     @Codigo_lote      = NULL,
                     @origen           = 'REMISION',
                     @codigo_origen    = @codigo_remision,
                     @numero_documento = @numero,
                     @observacion      = 'Salida por nota de remision';

                FETCH NEXT FROM cur_r INTO @prod, @cant;
            END
            CLOSE cur_r; DEALLOCATE cur_r;

            /* El lote por el que salio cada linea queda en el kardex; se
               copia al detalle cuando hay una sola salida por producto, que
               es el caso normal. Con reparto en varios lotes se deja en NULL
               y el papel no miente diciendo un lote que no es el unico. */
            UPDATE rd
            SET Codigo_lote = m.Codigo_lote
            FROM dbo.Notas_Remision_Detalle rd
            CROSS APPLY (
                SELECT MIN(x.Codigo_lote) AS Codigo_lote, COUNT(*) AS cuantos
                FROM dbo.Movimientos_Stock x
                WHERE x.origen = 'REMISION' AND x.codigo_origen = @codigo_remision
                  AND x.codigo_producto = rd.codigo_producto) m
            WHERE rd.codigo_remision = @codigo_remision AND m.cuantos = 1;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur_r') >= 0 BEGIN CLOSE cur_r; DEALLOCATE cur_r; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT r.codigo_remision, r.numero_remision, r.origen, r.estado
    FROM dbo.Notas_Remision r WHERE r.codigo_remision = @codigo_remision;
END;
GO


/* =========================================================================
   5. CAMBIAR EL ESTADO Y ANULAR
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.CambiarEstadoRemision
    @UsuarioID       INT,
    @codigo_remision INT,
    @estado          VARCHAR(12)
AS
BEGIN
    SET NOCOUNT ON;

    SET @estado = UPPER(LTRIM(RTRIM(ISNULL(@estado, ''))));

    /* FACTURADA no se pone a mano: la pone la facturacion de la remision.
       Si se pudiera marcar a dedo, la remision diria que se facturo sin que
       exista la factura. */
    IF @estado NOT IN ('EMITIDA','ENTREGADA')
        THROW 50001, N'Desde aca solo se puede marcar EMITIDA o ENTREGADA.', 1;

    DECLARE @actual VARCHAR(12), @baja DATETIME;
    SELECT @actual = estado, @baja = fecha_baja
    FROM dbo.Notas_Remision WHERE codigo_remision = @codigo_remision;

    IF @actual IS NULL
        THROW 50001, N'La remision no existe.', 1;

    IF @baja IS NOT NULL
        THROW 50001, N'Esa remision esta anulada.', 1;

    IF @actual = 'FACTURADA'
        THROW 50001, N'Esa remision ya esta facturada: no se le puede cambiar el estado.', 1;

    UPDATE dbo.Notas_Remision
    SET estado = @estado, fecha_modificacion = GETDATE(), usuario_modificacion = @UsuarioID
    WHERE codigo_remision = @codigo_remision;

    SELECT @codigo_remision AS codigo_remision, @estado AS estado;
END;
GO


CREATE OR ALTER PROCEDURE dbo.AnularRemision
    @UsuarioID       INT,
    @codigo_remision INT,
    @motivo          VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @numero VARCHAR(20), @origen VARCHAR(14), @estado VARCHAR(12), @baja DATETIME;

    SELECT @numero = numero_remision, @origen = origen, @estado = estado, @baja = fecha_baja
    FROM dbo.Notas_Remision WHERE codigo_remision = @codigo_remision;

    IF @numero IS NULL AND NOT EXISTS (SELECT 1 FROM dbo.Notas_Remision WHERE codigo_remision = @codigo_remision)
        THROW 50001, N'La remision no existe.', 1;

    IF @baja IS NOT NULL
        THROW 50001, N'La remision ya estaba anulada.', 1;

    /* Una remision ya facturada no se anula sola: primero hay que anular la
       venta que la facturo, porque el stock salio una sola vez y las dos
       cosas lo explican juntas. */
    IF @estado = 'FACTURADA'
        THROW 50001, N'Esa remision ya se facturo. Anulá primero la venta que la factura.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Notas_Remision
        SET estado           = 'ANULADA',
            fecha_baja       = GETDATE(),
            usuario_baja     = @UsuarioID,
            motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
        WHERE codigo_remision = @codigo_remision;

        /* La mercaderia vuelve solo si habia salido: ver nota A. */
        IF @origen = 'INDEPENDIENTE'
        BEGIN
            DECLARE @prod INT, @alm INT, @lote INT, @cant DECIMAL(18,4), @pos DECIMAL(18,4);

            DECLARE cur_a CURSOR LOCAL FAST_FORWARD FOR
                SELECT m.codigo_producto, m.codigo_almacen, m.Codigo_lote, m.cantidad
                FROM dbo.Movimientos_Stock m
                WHERE m.origen = 'REMISION' AND m.tipo = 'TRANSF_SALIDA'
                  AND m.codigo_origen = @codigo_remision
                ORDER BY m.codigo_movimiento;

            OPEN cur_a;
            FETCH NEXT FROM cur_a INTO @prod, @alm, @lote, @cant;
            WHILE @@FETCH_STATUS = 0
            BEGIN
                SET @pos = -@cant;

                EXEC dbo.RegistrarMovimiento
                     @UsuarioID        = @UsuarioID,
                     @tipo             = 'TRANSF_ENTRADA',
                     @fecha            = NULL,
                     @codigo_producto  = @prod,
                     @codigo_almacen   = @alm,
                     @Codigo_lote      = @lote,
                     @cantidad         = @pos,
                     @origen           = 'ANULA_REMISION',
                     @codigo_origen    = @codigo_remision,
                     @numero_documento = @numero,
                     @observacion      = 'Se anulo la nota de remision';

                FETCH NEXT FROM cur_a INTO @prod, @alm, @lote, @cant;
            END
            CLOSE cur_a; DEALLOCATE cur_a;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur_a') >= 0 BEGIN CLOSE cur_a; DEALLOCATE cur_a; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_remision AS codigo_remision, @numero AS numero_remision;
END;
GO


/* =========================================================================
   6. LEER
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_remisiones
    @estado  VARCHAR(12) = NULL,
    @origen  VARCHAR(14) = NULL,
    @codclie INT         = NULL,
    @desde   DATE        = NULL,
    @hasta   DATE        = NULL,
    @texto   VARCHAR(80) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    SELECT r.codigo_remision, r.numero_remision, r.numero_timbrado,
           r.fecha, r.fecha_traslado, r.origen, r.motivo_traslado, r.estado,
           r.codclie, c.nomclie, c.documento,
           r.codigo_venta, v.numero_venta,
           r.codigo_almacen, a.nombre_almacen AS deposito,
           r.transportista, r.chapa_vehiculo, r.conductor,
           r.direccion_llegada,
           (SELECT COUNT(*) FROM dbo.Notas_Remision_Detalle d
            WHERE d.codigo_remision = r.codigo_remision) AS lineas,
           CAST((SELECT SUM(d.cantidad) FROM dbo.Notas_Remision_Detalle d
                 WHERE d.codigo_remision = r.codigo_remision) AS DECIMAL(18,2)) AS bultos,
           /* La palabra, no solo el color. */
           CASE WHEN r.origen = 'DE_VENTA' THEN 'YA SALIO CON LA VENTA'
                ELSE 'SALIO CON LA REMISION' END AS toca_stock,
           u.nomusu AS emitida_por, r.fecha_alta
    FROM dbo.Notas_Remision r
    LEFT JOIN dbo.Clientes  c ON c.codclie = r.codclie
    LEFT JOIN dbo.Ventas    v ON v.codigo_venta = r.codigo_venta
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = r.codigo_almacen
    LEFT JOIN dbo.Usuarios  u ON u.codusu = r.codusu
    WHERE r.fecha_baja IS NULL
      AND (@estado IS NULL OR @estado = '' OR @estado = 'TODOS' OR r.estado = @estado)
      AND (@origen IS NULL OR @origen = '' OR r.origen = @origen)
      AND (@codclie IS NULL OR r.codclie = @codclie)
      AND (@desde IS NULL OR r.fecha >= @desde)
      AND (@hasta IS NULL OR r.fecha <= @hasta)
      AND (@t IS NULL OR r.numero_remision LIKE @t OR c.nomclie LIKE @t
                      OR v.numero_venta LIKE @t OR r.transportista LIKE @t
                      OR r.chapa_vehiculo LIKE @t)
    ORDER BY r.fecha DESC, r.codigo_remision DESC;
END;
GO


CREATE OR ALTER PROCEDURE dbo.buscar_remision
    @numero_remision VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cr INT = (SELECT TOP 1 codigo_remision FROM dbo.Notas_Remision
                       WHERE numero_remision = @numero_remision ORDER BY codigo_remision);

    SELECT dbo.ObtenerConfiguracion('clinica_nombre',    'VETERINARIA') AS clinica_nombre,
           dbo.ObtenerConfiguracion('clinica_ruc',       '')            AS clinica_ruc,
           dbo.ObtenerConfiguracion('clinica_direccion', '')            AS clinica_direccion,
           dbo.ObtenerConfiguracion('clinica_telefono',  '')            AS clinica_telefono,
           dbo.ObtenerConfiguracion('clinica_ciudad',    '')            AS clinica_ciudad,
           dbo.ObtenerConfiguracion('clinica_pie',       '')            AS clinica_pie;

    SELECT r.codigo_remision, r.numero_remision, r.numero_timbrado,
           t.vigencia_desde AS timbrado_desde, t.vigencia_hasta AS timbrado_hasta,
           r.fecha, r.fecha_traslado, r.origen, r.motivo_traslado, r.estado,
           r.codclie, c.nomclie, c.documento, c.direclie, c.telclie,
           r.codigo_venta, v.numero_venta, v.fecha AS fecha_venta,
           r.codigo_almacen, a.nombre_almacen AS deposito,
           r.direccion_partida, r.direccion_llegada,
           r.transportista, r.ruc_transportista, r.chapa_vehiculo,
           r.conductor, r.documento_conductor,
           r.observacion, u.nomusu AS emitida_por, r.fecha_alta,
           r.fecha_baja, r.motivo_anulacion,
           CASE WHEN r.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulada
    FROM dbo.Notas_Remision r
    LEFT JOIN dbo.Clientes  c ON c.codclie = r.codclie
    LEFT JOIN dbo.Ventas    v ON v.codigo_venta = r.codigo_venta
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = r.codigo_almacen
    LEFT JOIN dbo.Usuarios  u ON u.codusu = r.codusu
    LEFT JOIN dbo.Timbrados t ON t.codigo_timbrado = r.codigo_timbrado
    WHERE r.codigo_remision = @cr;

    SELECT d.codigo_detalle_remision, d.codigo_detalle_venta, d.codigo_producto,
           d.descripcion, d.cantidad, d.precio_unitario,
           d.Codigo_lote, lp.numero_lote, lp.Fecha_vencimiento,
           um.nombre_unidad
    FROM dbo.Notas_Remision_Detalle d
    LEFT JOIN dbo.productos p       ON p.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.unidad_medida um  ON um.codigo_unidad = p.codigo_unidad
    LEFT JOIN dbo.lote_productos lp ON lp.Codigo_lote = d.Codigo_lote
    WHERE d.codigo_remision = @cr
    ORDER BY d.codigo_detalle_remision;
END;
GO


/* Las lineas de una venta con cuanto queda por remitir. */
CREATE OR ALTER PROCEDURE dbo.datos_para_remision
    @numero_venta VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cv INT = (SELECT TOP 1 codigo_venta FROM dbo.Ventas
                       WHERE numero_venta = @numero_venta ORDER BY codigo_venta);

    SELECT v.codigo_venta, v.numero_venta, v.fecha, v.total,
           v.codclie, c.nomclie, c.documento, c.direclie, c.telclie,
           v.codigo_almacen, a.nombre_almacen AS deposito,
           CASE WHEN v.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulada
    FROM dbo.Ventas v
    LEFT JOIN dbo.Clientes  c ON c.codclie = v.codclie
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = v.codigo_almacen
    WHERE v.codigo_venta = @cv;

    SELECT vd.codigo_detalle_venta, vd.codigo_producto, p.nombre AS producto,
           um.nombre_unidad, vd.cantidad, vd.precio_unitario,
           ISNULL(dbo.RemisibleDeLineaVenta(vd.codigo_detalle_venta), 0) AS remisible
    FROM dbo.Ventas_Detalle vd
    LEFT JOIN dbo.productos p      ON p.codigo_producto = vd.codigo_producto
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    WHERE vd.codigo_venta = @cv
    ORDER BY vd.codigo_detalle_venta;

    SELECT r.codigo_remision, r.numero_remision, r.fecha, r.estado
    FROM dbo.Notas_Remision r
    WHERE r.codigo_venta = @cv AND r.fecha_baja IS NULL
    ORDER BY r.fecha DESC, r.codigo_remision DESC;
END;
GO


/* Las remisiones independientes que todavia no se facturaron, para armarles
   la venta. */
CREATE OR ALTER PROCEDURE dbo.buscar_remisiones_sin_facturar
    @codclie INT         = NULL,
    @texto   VARCHAR(80) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    SELECT r.codigo_remision, r.numero_remision, r.fecha, r.fecha_traslado,
           r.motivo_traslado, r.estado,
           r.codclie, c.nomclie, c.documento,
           r.codigo_almacen, a.nombre_almacen AS deposito,
           (SELECT COUNT(*) FROM dbo.Notas_Remision_Detalle d
            WHERE d.codigo_remision = r.codigo_remision) AS lineas,
           CAST(ISNULL((SELECT SUM(d.cantidad * ISNULL(d.precio_unitario, 0))
                        FROM dbo.Notas_Remision_Detalle d
                        WHERE d.codigo_remision = r.codigo_remision), 0) AS DECIMAL(18,2)) AS importe_estimado
    FROM dbo.Notas_Remision r
    LEFT JOIN dbo.Clientes  c ON c.codclie = r.codclie
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = r.codigo_almacen
    WHERE r.fecha_baja IS NULL
      AND r.origen = 'INDEPENDIENTE'
      AND r.estado IN ('EMITIDA','ENTREGADA')
      AND r.codigo_venta IS NULL
      AND (@codclie IS NULL OR r.codclie = @codclie)
      AND (@t IS NULL OR r.numero_remision LIKE @t OR c.nomclie LIKE @t)
    ORDER BY r.fecha, r.codigo_remision;
END;
GO


/* Las lineas de una o varias remisiones, para cargarlas en la venta. */
CREATE OR ALTER PROCEDURE dbo.lineas_de_remisiones
    @remisiones NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;

    IF @remisiones IS NULL OR ISJSON(@remisiones) <> 1
        THROW 50001, N'La lista de remisiones llego mal armada.', 1;

    DECLARE @r TABLE (codigo_remision INT PRIMARY KEY);
    INSERT INTO @r (codigo_remision)
    SELECT DISTINCT TRY_CAST(value AS INT) FROM OPENJSON(@remisiones)
    WHERE TRY_CAST(value AS INT) IS NOT NULL;

    SELECT d.codigo_producto, p.nombre AS producto, um.nombre_unidad,
           SUM(d.cantidad) AS cantidad,
           MAX(ISNULL(d.precio_unitario, 0)) AS precio_unitario,
           ISNULL(ti.porcentaje_impuesto, 0) AS porcentaje_impuesto
    FROM dbo.Notas_Remision_Detalle d
    JOIN @r r ON r.codigo_remision = d.codigo_remision
    LEFT JOIN dbo.productos p      ON p.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    LEFT JOIN dbo.tipo_impuesto ti ON ti.codigo_impuesto = p.codigo_impuesto
    GROUP BY d.codigo_producto, p.nombre, um.nombre_unidad, ti.porcentaje_impuesto
    ORDER BY p.nombre;
END;
GO


/* =========================================================================
   7. GuardarVenta CON LOS DOS PARAMETROS NUEVOS

   ATENCION: esto REEMPLAZA dbo.GuardarVenta. Ver nota C.

   Los dos parametros nuevos van AL FINAL y tienen valor por defecto, asi que
   las ocho posiciones que ya tenia no se corren: modelos/Ventas.php y el
   punto de venta siguen funcionando sin tocar una linea.

     @sin_movimiento_stock = 1  la venta NO descuenta stock, porque ya salio
                                con la remision.
     @remisiones                JSON con los codigos de remision que esta
                                venta factura: se marcan FACTURADA y quedan
                                apuntando a la venta.

   El resto del procedimiento es identico al que estaba.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarVenta
    @UsuarioID      INT,
    @codclie        INT,
    @codmasc        INT           = NULL,
    @codigo_almacen INT,
    @fecha          DATETIME      = NULL,
    @observacion    VARCHAR(255)  = NULL,
    @lineas         NVARCHAR(MAX),
    @pagos          NVARCHAR(MAX),
    @sin_movimiento_stock BIT     = 0,
    @remisiones     NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    SET @fecha = ISNULL(@fecha, GETDATE());

    /* ---- 5.1 validaciones de cabecera ---- */
    IF NOT EXISTS (SELECT 1 FROM dbo.Clientes WHERE codclie = @codclie AND fecha_baja IS NULL)
        THROW 50001, N'El cliente no existe o esta dado de baja.', 1;

    IF @codmasc IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND fecha_baja IS NULL)
            THROW 50001, N'La mascota no existe o esta dada de baja.', 1;

        /* La mascota tiene que ser DE ESE cliente. Sin esto, la venta
           aparece en la historia del animal de otra persona. */
        IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND codclie = @codclie)
        BEGIN
            SET @msg = N'La mascota elegida no es de ese cliente.';
            THROW 50001, @msg, 1;
        END
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'El deposito elegido no existe o esta dado de baja.', 1;

    IF @fecha > DATEADD(MINUTE, 5, GETDATE())
        THROW 50001, N'La fecha de la venta no puede ser futura.', 1;

    IF ISJSON(@lineas) <> 1 THROW 50001, N'El detalle de la venta llego mal armado.', 1;
    IF ISJSON(@pagos)  <> 1 THROW 50001, N'Los pagos de la venta llegaron mal armados.', 1;

    /* ---- LO NUEVO: las remisiones que esta venta factura ---- */
    DECLARE @rem TABLE (codigo_remision INT PRIMARY KEY);

    IF @remisiones IS NOT NULL
    BEGIN
        IF ISJSON(@remisiones) <> 1
            THROW 50001, N'La lista de remisiones llego mal armada.', 1;

        INSERT INTO @rem (codigo_remision)
        SELECT DISTINCT TRY_CAST(value AS INT) FROM OPENJSON(@remisiones)
        WHERE TRY_CAST(value AS INT) IS NOT NULL;

        SELECT TOP 1 @msg = N'La remision ' + CAST(r.codigo_remision AS NVARCHAR(20))
                          + N' no existe, esta anulada o ya se facturo.'
        FROM @rem r
        WHERE NOT EXISTS (SELECT 1 FROM dbo.Notas_Remision x
                          WHERE x.codigo_remision = r.codigo_remision
                            AND x.fecha_baja IS NULL
                            AND x.origen = 'INDEPENDIENTE'
                            AND x.estado IN ('EMITIDA','ENTREGADA')
                            AND x.codigo_venta IS NULL);
        IF @msg IS NOT NULL THROW 50001, @msg, 1;

        /* La remision es de un cliente: facturarla a otro deja el traslado
           documentado a nombre de alguien que no compro. */
        SELECT TOP 1 @msg = N'La remision ' + x.numero_remision + N' es de otro cliente.'
        FROM @rem r JOIN dbo.Notas_Remision x ON x.codigo_remision = r.codigo_remision
        WHERE x.codclie IS NOT NULL AND x.codclie <> @codclie;
        IF @msg IS NOT NULL THROW 50001, @msg, 1;

        /* Facturar una remision sin decir que el stock ya salio descontaria
           dos veces. Mejor rechazarlo que dejar el deposito en negativo. */
        IF @sin_movimiento_stock = 0 AND EXISTS (SELECT 1 FROM @rem)
            THROW 50001, N'Si la venta factura remisiones, la mercaderia ya salio: la venta no puede descontar stock otra vez.', 1;
    END

    /* ---- 5.2 las lineas ---- */
    DECLARE @l TABLE (
        codigo_producto     INT,
        cantidad            DECIMAL(18,4),
        precio_unitario     DECIMAL(18,4),
        descuento           DECIMAL(18,2),
        porcentaje_impuesto DECIMAL(5,2),
        gestiona_stock      BIT,
        total_linea         DECIMAL(18,2),
        iva_linea           DECIMAL(18,2)
    );

    INSERT INTO @l (codigo_producto, cantidad, precio_unitario, descuento)
    SELECT codigo_producto, cantidad, precio_unitario, ISNULL(descuento, 0)
    FROM OPENJSON(@lineas)
    WITH (codigo_producto INT           '$.codigo_producto',
          cantidad        DECIMAL(18,4) '$.cantidad',
          precio_unitario DECIMAL(18,4) '$.precio_unitario',
          descuento       DECIMAL(18,2) '$.descuento');

    DELETE FROM @l WHERE codigo_producto IS NULL OR cantidad IS NULL OR cantidad = 0;

    IF NOT EXISTS (SELECT 1 FROM @l)
        THROW 50001, N'La venta no tiene ninguna linea.', 1;

    IF EXISTS (SELECT 1 FROM @l WHERE cantidad < 0)
        THROW 50001, N'Una cantidad no puede ser negativa.', 1;

    IF EXISTS (SELECT 1 FROM @l WHERE precio_unitario IS NULL OR precio_unitario < 0)
        THROW 50001, N'Hay lineas sin precio. Cargá el precio o saca la linea.', 1;

    IF EXISTS (SELECT codigo_producto FROM @l GROUP BY codigo_producto HAVING COUNT(*) > 1)
        THROW 50001, N'Un producto aparece dos veces en la venta. Sumá la cantidad en una sola linea.', 1;

    /* Los productos tienen que existir y estar vivos. */
    SELECT TOP 1 @msg = N'El producto ' + CAST(l.codigo_producto AS NVARCHAR(20))
                      + N' no existe o esta dado de baja.'
    FROM @l l
    WHERE NOT EXISTS (SELECT 1 FROM dbo.productos p
                      WHERE p.codigo_producto = l.codigo_producto AND p.fecha_baja IS NULL);
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* El descuento no puede ser mayor que la linea: dejaria un total
       negativo y la venta cobraria de menos sin que nadie lo vea. */
    SELECT TOP 1 @msg = N'El descuento de ' + ISNULL(p.nombre, N'una linea')
                      + N' es mayor que el importe de la linea.'
    FROM @l l LEFT JOIN dbo.productos p ON p.codigo_producto = l.codigo_producto
    WHERE l.descuento > l.cantidad * l.precio_unitario;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* ---- 5.3 el IVA, copiado del producto AL MOMENTO DE VENDER ---- */
    UPDATE l
    SET porcentaje_impuesto = ISNULL(ti.porcentaje_impuesto, 0),
        gestiona_stock      = ISNULL(p.gestiona_stock, 0)
    FROM @l l
    JOIN dbo.productos p            ON p.codigo_producto = l.codigo_producto
    LEFT JOIN dbo.tipo_impuesto ti  ON ti.codigo_impuesto = p.codigo_impuesto;

    /* ---- 5.4 los totales, calculados ACA ----

       El precio es CON IVA incluido, asi que el impuesto se saca hacia
       atras: iva = total * pct / (100 + pct). */
    UPDATE @l
    SET total_linea = ROUND(cantidad * precio_unitario - descuento, 2);

    UPDATE @l
    SET iva_linea = ROUND(total_linea * porcentaje_impuesto / (100.0 + porcentaje_impuesto), 2)
    WHERE porcentaje_impuesto > 0;

    UPDATE @l SET iva_linea = 0 WHERE iva_linea IS NULL;

    DECLARE @total       DECIMAL(18,2) = (SELECT SUM(total_linea) FROM @l);
    DECLARE @total_iva   DECIMAL(18,2) = (SELECT SUM(iva_linea)   FROM @l);
    DECLARE @total_desc  DECIMAL(18,2) = (SELECT SUM(descuento)   FROM @l);
    DECLARE @total_exe   DECIMAL(18,2) = (SELECT ISNULL(SUM(total_linea), 0) FROM @l WHERE porcentaje_impuesto = 0);

    IF @total IS NULL OR @total <= 0
        THROW 50001, N'El total de la venta tiene que ser mayor que cero.', 1;

    /* ---- 5.5 los pagos ---- */
    DECLARE @p TABLE (
        codigo_tipo_cobro INT,
        importe           DECIMAL(18,2),
        referencia        VARCHAR(60)
    );

    INSERT INTO @p (codigo_tipo_cobro, importe, referencia)
    SELECT codigo_tipo_cobro, importe, NULLIF(LTRIM(RTRIM(referencia)), '')
    FROM OPENJSON(@pagos)
    WITH (codigo_tipo_cobro INT           '$.codigo_tipo_cobro',
          importe           DECIMAL(18,2) '$.importe',
          referencia        VARCHAR(60)   '$.referencia');

    DELETE FROM @p WHERE codigo_tipo_cobro IS NULL OR importe IS NULL OR importe = 0;

    IF NOT EXISTS (SELECT 1 FROM @p)
        THROW 50001, N'Falta indicar como se cobra la venta.', 1;

    IF EXISTS (SELECT 1 FROM @p WHERE importe < 0)
        THROW 50001, N'Un importe de pago no puede ser negativo.', 1;

    IF EXISTS (SELECT 1 FROM @p p
               WHERE NOT EXISTS (SELECT 1 FROM dbo.tipo_cobros t
                                 WHERE t.codigo_tipo_cobro = p.codigo_tipo_cobro))
        THROW 50001, N'Hay una forma de cobro que no existe.', 1;

    /* LA SUMA DE LOS PAGOS TIENE QUE DAR EXACTO. La venta se cobra entera
       en el acto: no hay saldo pendiente ni pago de mas. El vuelto es
       plata fisica, no un dato del sistema. */
    DECLARE @pagado DECIMAL(18,2) = (SELECT SUM(importe) FROM @p);

    IF @pagado <> @total
    BEGIN
        SET @msg = N'Lo cobrado no coincide con el total. Total '
                 + FORMAT(@total, 'N0', 'es-PY') + N', cobrado '
                 + FORMAT(@pagado, 'N0', 'es-PY') + N': '
                 + CASE WHEN @pagado < @total
                        THEN N'faltan ' + FORMAT(@total - @pagado, 'N0', 'es-PY')
                        ELSE N'sobran '  + FORMAT(@pagado - @total, 'N0', 'es-PY') END
                 + N'.';
        THROW 50001, @msg, 1;
    END

    /* ---- 5.6 escribir ---- */
    DECLARE @codigo_venta INT;
    DECLARE @numero VARCHAR(20);
    DECLARE @lista INT = dbo.ObtenerListaVigente(@codigo_almacen);

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Ventas
            (fecha, codclie, codmasc, codigo_almacen, codigo_lista,
             total_descuento, total_exento, total_iva, total,
             observacion, codusu, fecha_alta)
        VALUES
            (@fecha, @codclie, @codmasc, @codigo_almacen, @lista,
             @total_desc, @total_exe, @total_iva, @total,
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_venta = SCOPE_IDENTITY();
        SET @numero = 'VTA-' + RIGHT('000000' + CAST(@codigo_venta AS VARCHAR(20)), 6);

        UPDATE dbo.Ventas SET numero_venta = @numero WHERE codigo_venta = @codigo_venta;

        INSERT INTO dbo.Ventas_Detalle
            (codigo_venta, codigo_producto, cantidad, precio_unitario, descuento,
             porcentaje_impuesto, total_linea, iva_linea)
        SELECT @codigo_venta, codigo_producto, cantidad, precio_unitario, descuento,
               porcentaje_impuesto, total_linea, iva_linea
        FROM @l;

        INSERT INTO dbo.Ventas_Pagos (codigo_venta, codigo_tipo_cobro, importe, referencia)
        SELECT @codigo_venta, codigo_tipo_cobro, importe, referencia FROM @p;

        /* ---- LO NUEVO: cerrar las remisiones que esta venta factura ---- */
        IF EXISTS (SELECT 1 FROM @rem)
            UPDATE dbo.Notas_Remision
            SET codigo_venta         = @codigo_venta,
                estado               = 'FACTURADA',
                fecha_modificacion   = GETDATE(),
                usuario_modificacion = @UsuarioID
            WHERE codigo_remision IN (SELECT codigo_remision FROM @rem);

        /* ---- 5.7 el stock ----

           Solo los productos que llevan stock. Un servicio -una consulta,
           una aplicacion- se cobra y no mueve nada.

           RegistrarSalidaStock se encarga del reparto por lote: con FEFO
           saca primero el que vence antes y, si uno no alcanza, sigue con
           el siguiente. Si no hay stock suficiente, THROW y se deshace la
           venta ENTERA: no queda una venta cobrada sin mercaderia.

           LO NUEVO: con @sin_movimiento_stock = 1 no se mueve nada, porque
           la mercaderia ya salio con la nota de remision. */
        IF ISNULL(@sin_movimiento_stock, 0) = 0
        BEGIN
            DECLARE @prod INT, @cant DECIMAL(18,4);

            DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
                SELECT codigo_producto, cantidad FROM @l WHERE gestiona_stock = 1;

            OPEN cur;
            FETCH NEXT FROM cur INTO @prod, @cant;
            WHILE @@FETCH_STATUS = 0
            BEGIN
                EXEC dbo.RegistrarSalidaStock
                     @UsuarioID        = @UsuarioID,
                     @tipo             = 'VENTA',
                     @fecha            = @fecha,
                     @codigo_producto  = @prod,
                     @codigo_almacen   = @codigo_almacen,
                     @cantidad         = @cant,
                     @Codigo_lote      = NULL,
                     @origen           = 'VENTA',
                     @codigo_origen    = @codigo_venta,
                     @numero_documento = @numero,
                     @observacion      = NULL;

                FETCH NEXT FROM cur INTO @prod, @cant;
            END
            CLOSE cur; DEALLOCATE cur;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur') >= 0 BEGIN CLOSE cur; DEALLOCATE cur; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT v.codigo_venta, v.numero_venta, v.total, v.total_iva, v.total_exento
    FROM dbo.Ventas v WHERE v.codigo_venta = @codigo_venta;
END;
GO


/* =========================================================================
   8. EL MENU  -  modulo 3 = Ventas
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 3 AND url_menu = '../remisiones/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (3, 'Notas de Remision', 'El papel que viaja con la mercaderia', '../remisiones/');
GO

;WITH sr(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 3 AND url_menu = '../remisiones/'
),
roles_r(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol IN ('Empleado','Cajero')
),
permisos_r(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Actualizar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_r r CROSS JOIN sr s CROSS JOIN permisos_r p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos de Remisiones al dia.';
GO


/* =========================================================================
   9. COMPROBACION
   ========================================================================= */
DECLARE @faltan NVARCHAR(800) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Notas_Remision'), ('dbo.Notas_Remision_Detalle'),
             ('dbo.RemisibleDeLineaVenta'), ('dbo.GuardarRemision'),
             ('dbo.CambiarEstadoRemision'), ('dbo.AnularRemision'),
             ('dbo.buscar_remisiones'), ('dbo.buscar_remision'),
             ('dbo.datos_para_remision'), ('dbo.buscar_remisiones_sin_facturar'),
             ('dbo.lineas_de_remisiones'), ('dbo.GuardarVenta')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan + N'-- busca el error mas arriba en la pestana Messages.';
    THROW 50001, @faltan, 1;
END

/* GuardarVenta se reemplazo: sin los parametros nuevos, facturar una remision
   descontaria el stock dos veces. */
IF NOT EXISTS (SELECT 1 FROM sys.parameters
               WHERE object_id = OBJECT_ID('dbo.GuardarVenta')
                 AND name = '@sin_movimiento_stock')
    THROW 50001, N'dbo.GuardarVenta quedo con la version vieja, sin @sin_movimiento_stock. Volvé a correr el lote 7 de este script.', 1;

/* Y los ocho parametros de antes tienen que seguir en el mismo orden, o el
   punto de venta -que llama por posicion- se rompe. */
IF NOT EXISTS (SELECT 1 FROM sys.parameters
               WHERE object_id = OBJECT_ID('dbo.GuardarVenta')
                 AND name = '@pagos' AND parameter_id = 8)
    THROW 50001, N'Los parametros de dbo.GuardarVenta se corrieron de lugar: el punto de venta va a fallar. Revisá el lote 7.', 1;

PRINT 'Remisiones: 2 tablas, 1 funcion y 8 procedimientos al dia (GuardarVenta reemplazada).';
GO


/* =========================================================================
   10. PENDIENTES CONSCIENTES

   - HAY QUE CARGAR EL TIMBRADO de NOTA_REMISION antes de emitir la primera.

   - EL TIPO DE MOVIMIENTO ES PRESTADO: 'TRANSF_SALIDA' con origen
     'REMISION'. Ver nota B. Un informe de transferencias entre depositos
     tiene que filtrar por origen, o va a contar las remisiones como
     traslados internos.

   - UNA REMISION INDEPENDIENTE SE FACTURA CON UNA SOLA VENTA. Varias
     remisiones se pueden facturar juntas -@remisiones acepta varias- pero
     una remision no se puede repartir entre dos facturas. Para una
     veterinaria alcanza; si algun dia hace falta, el camino es una tabla de
     aplicaciones remision-venta con cantidades, como Pagos_Proveedor_Detalle.

   - NO SE CONTROLA QUE LO FACTURADO SEA EXACTAMENTE LO REMITIDO. La venta
     puede tener lineas que no estaban en la remision, o cantidades
     distintas. Se dejo asi a proposito: en la practica se factura lo que
     llego bien, y forzar la igualdad haria que una rotura en el camino
     bloquee la facturacion. Lo que si se controla es que el stock no se
     descuente dos veces.

   - LA CONSIGNACION NO SE SIGUE. Una remision con motivo CONSIGNACION saca
     el stock y queda esperando: no hay pantalla que diga que esta en poder
     de quien ni que se vendio de eso. Si la veterinaria trabaja asi, eso es
     un modulo propio.
   ========================================================================= */
