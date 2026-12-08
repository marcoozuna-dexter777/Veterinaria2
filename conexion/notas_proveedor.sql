/* =========================================================================
   notas_proveedor.sql   -   2026-09-27

   NOTAS DE CREDITO Y DE DEBITO DE PROVEEDORES

   La nota de credito del proveedor baja lo que le debemos; la de debito lo
   sube. Y si es por devolucion, la mercaderia SALE de nuestro deposito,
   porque vuelve a el.

   ORDEN DE EJECUCION: despues de proveedores_pagos.sql y de
   compras_sin_oc.sql. No necesita comprobantes.sql.

   CINCO DECISIONES QUE VALE LA PENA DEJAR ESCRITAS

   A. EL NUMERO Y EL TIMBRADO LOS PONE EL PROVEEDOR. Nosotros no emitimos
      nada: recibimos su comprobante y lo cargamos, igual que
      dbo.Facturas_Proveedor. Por eso esta tabla NO usa dbo.Timbrados y
      numero_nota es NOT NULL: si no vino el numero, no hay nota que cargar.

   B. LA NOTA VA CONTRA EL SALDO DE LA FACTURA, y para eso hay que cambiar
      dbo.SaldoFacturaProveedor. Sin ese cambio, la nota de credito quedaria
      cargada de adorno: el saldo seguiria mostrando la deuda completa y
      alguien terminaria pagando de mas. Este script la reemplaza.

   C. LA DEVOLUCION SACA STOCK, y el usuario puede elegir de que lote. Si no
      elige, sale por FEFO -el que vence antes-, que para una devolucion al
      proveedor suele ser justo lo que se quiere devolver. Pero cuando se
      devuelve un lote fallado en particular, hay que poder decirlo.

   D. NO SE USA UN TIPO DE MOVIMIENTO NUEVO. dbo.RegistrarMovimiento tiene la
      lista de tipos validos escrita a mano adentro y rechaza cualquier otro.
      La devolucion sale como 'ANULA_RECEPCION' con origen
      'NOTA_CREDITO_PROV', y la vuelta atras entra como 'RECEPCION' con
      origen 'ANULA_NOTA_CREDITO_PROV' y SIN costo, para no mover el costo
      promedio. Ver los pendientes.

   E. NO SE PUEDE DEVOLVER MAS DE LO RECIBIDO, cuando se sabe cuanto se
      recibio. Si la factura tiene recepciones enganchadas, el tope sale de
      ahi. Si la factura se cargó suelta -sin recepcion ni OC- no hay contra
      que comparar, y el SP lo deja pasar avisando en el comentario: inventar
      un tope seria peor que no tenerlo.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LA NOTA
   ========================================================================= */
IF OBJECT_ID('dbo.Notas_Proveedor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Notas_Proveedor (
        codigo_nota_prov       INT IDENTITY(1,1) NOT NULL,
        codprov                INT           NOT NULL,
        numero_nota            VARCHAR(30)   NOT NULL,   -- el del proveedor; ver nota A
        timbrado               VARCHAR(20)   NULL,
        clase                  VARCHAR(8)    NOT NULL,   -- CREDITO | DEBITO
        motivo                 VARCHAR(20)   NOT NULL,
        fecha                  DATE          NOT NULL,
        codigo_factura         INT           NULL,       -- la factura que corrige
        codigo_tipo_de_monedas INT           NOT NULL,
        codigo_almacen         INT           NULL,       -- de donde sale la mercaderia
        afecta_stock           BIT           NOT NULL CONSTRAINT DF_NotaP_stock DEFAULT (0),
        total_exento           DECIMAL(18,2) NOT NULL CONSTRAINT DF_NotaP_exe DEFAULT (0),
        total_iva              DECIMAL(18,2) NOT NULL CONSTRAINT DF_NotaP_iva DEFAULT (0),
        total                  DECIMAL(18,2) NOT NULL,
        observacion            VARCHAR(255)  NULL,

        codusu           INT      NOT NULL,
        fecha_alta       DATETIME NOT NULL CONSTRAINT DF_NotaP_alta DEFAULT (GETDATE()),
        fecha_baja       DATETIME NULL,
        usuario_baja     INT      NULL,
        motivo_anulacion VARCHAR(255) NULL,

        CONSTRAINT PK_Notas_Proveedor PRIMARY KEY (codigo_nota_prov),
        CONSTRAINT FK_NotaP_Proveedor FOREIGN KEY (codprov)        REFERENCES dbo.Proveedores (codprov),
        CONSTRAINT FK_NotaP_Factura   FOREIGN KEY (codigo_factura) REFERENCES dbo.Facturas_Proveedor (codigo_factura),
        CONSTRAINT FK_NotaP_Almacen   FOREIGN KEY (codigo_almacen) REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_NotaP_Moneda    FOREIGN KEY (codigo_tipo_de_monedas) REFERENCES dbo.tipo_de_monedas (codigo_tipo_de_monedas),
        CONSTRAINT FK_NotaP_Usuario   FOREIGN KEY (codusu)         REFERENCES dbo.Usuarios (codusu),

        CONSTRAINT CK_NotaP_clase CHECK (clase IN ('CREDITO','DEBITO')),
        CONSTRAINT CK_NotaP_motivo CHECK (
            (clase = 'CREDITO' AND motivo IN ('DEVOLUCION','DESCUENTO','ERROR','ANULACION')) OR
            (clase = 'DEBITO'  AND motivo IN ('INTERES','GASTO','AJUSTE_PRECIO','ERROR'))),
        CONSTRAINT CK_NotaP_devolucion CHECK (
            (motivo = 'DEVOLUCION' AND codigo_almacen IS NOT NULL) OR motivo <> 'DEVOLUCION'),
        CONSTRAINT CK_NotaP_afecta CHECK (afecta_stock = 0 OR motivo = 'DEVOLUCION'),
        CONSTRAINT CK_NotaP_total CHECK (total > 0)
    );
    PRINT 'dbo.Notas_Proveedor creada.';
END
GO

/* Un proveedor no manda dos veces la misma nota. El unico va FILTRADO: una
   nota anulada no tiene que impedir cargar la correcta con el mismo numero,
   que es lo que pasa cuando el proveedor la reemite. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_NotaP_numero' AND object_id = OBJECT_ID('dbo.Notas_Proveedor'))
    CREATE UNIQUE INDEX UX_NotaP_numero ON dbo.Notas_Proveedor (codprov, numero_nota)
        WHERE fecha_baja IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_NotaP_factura' AND object_id = OBJECT_ID('dbo.Notas_Proveedor'))
    CREATE INDEX IX_NotaP_factura ON dbo.Notas_Proveedor (codigo_factura)
        INCLUDE (clase, total) WHERE fecha_baja IS NULL;
GO


/* =========================================================================
   2. EL DETALLE

   Codigo_lote: de que lote sale la mercaderia devuelta. NULL = que decida
   FEFO. Ver nota C.
   ========================================================================= */
IF OBJECT_ID('dbo.Notas_Proveedor_Detalle', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Notas_Proveedor_Detalle (
        codigo_detalle_nota INT IDENTITY(1,1) NOT NULL,
        codigo_nota_prov    INT           NOT NULL,
        codigo_producto     INT           NULL,
        descripcion         VARCHAR(200)  NOT NULL,
        cantidad            DECIMAL(18,4) NOT NULL CONSTRAINT DF_NotaPDet_cant DEFAULT (1),
        precio_unitario     DECIMAL(18,4) NOT NULL,
        porcentaje_impuesto DECIMAL(5,2)  NOT NULL CONSTRAINT DF_NotaPDet_pct DEFAULT (0),
        total_linea         DECIMAL(18,2) NOT NULL,
        iva_linea           DECIMAL(18,2) NOT NULL CONSTRAINT DF_NotaPDet_iva DEFAULT (0),
        Codigo_lote         INT           NULL,

        CONSTRAINT PK_NotaPDet PRIMARY KEY (codigo_detalle_nota),
        CONSTRAINT FK_NotaPDet_Nota FOREIGN KEY (codigo_nota_prov)
            REFERENCES dbo.Notas_Proveedor (codigo_nota_prov),
        CONSTRAINT FK_NotaPDet_Producto FOREIGN KEY (codigo_producto)
            REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT FK_NotaPDet_Lote FOREIGN KEY (Codigo_lote)
            REFERENCES dbo.lote_productos (Codigo_lote),
        CONSTRAINT CK_NotaPDet_cantidad CHECK (cantidad > 0),
        CONSTRAINT CK_NotaPDet_precio CHECK (precio_unitario >= 0)
    );
    PRINT 'dbo.Notas_Proveedor_Detalle creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_NotaPDet_nota' AND object_id = OBJECT_ID('dbo.Notas_Proveedor_Detalle'))
    CREATE INDEX IX_NotaPDet_nota ON dbo.Notas_Proveedor_Detalle (codigo_nota_prov);
GO


/* =========================================================================
   3. EL SALDO DE LA FACTURA, AHORA CON LAS NOTAS

   ATENCION: esto REEMPLAZA dbo.SaldoFacturaProveedor. Ver nota B.

   saldo = total - pagos - notas de credito + notas de debito

   Calculado, nunca guardado, igual que antes: anular una nota o un pago
   corrige el saldo solo, sin que nadie tenga que acordarse de recalcular.
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.SaldoFacturaProveedor (@codigo_factura INT)
RETURNS DECIMAL(18,2)
AS
BEGIN
    DECLARE @total DECIMAL(18,2) =
        (SELECT total FROM dbo.Facturas_Proveedor
         WHERE codigo_factura = @codigo_factura AND fecha_baja IS NULL);

    IF @total IS NULL RETURN NULL;   -- no existe o esta anulada

    DECLARE @pagado DECIMAL(18,2) =
        ISNULL((SELECT SUM(d.importe_aplicado)
                FROM dbo.Pagos_Proveedor_Detalle d
                JOIN dbo.Pagos_Proveedor p ON p.codigo_pago = d.codigo_pago
                WHERE d.codigo_factura = @codigo_factura
                  AND p.fecha_baja IS NULL), 0);

    /* Lo nuevo: las notas del proveedor contra esta factura. */
    DECLARE @credito DECIMAL(18,2) =
        ISNULL((SELECT SUM(n.total) FROM dbo.Notas_Proveedor n
                WHERE n.codigo_factura = @codigo_factura
                  AND n.clase = 'CREDITO' AND n.fecha_baja IS NULL), 0);

    DECLARE @debito DECIMAL(18,2) =
        ISNULL((SELECT SUM(n.total) FROM dbo.Notas_Proveedor n
                WHERE n.codigo_factura = @codigo_factura
                  AND n.clase = 'DEBITO' AND n.fecha_baja IS NULL), 0);

    RETURN @total - @pagado - @credito + @debito;
END;
GO


/* Cuanto se puede devolver todavia de un producto de una factura. Ver nota E:
   devuelve NULL cuando no hay recepciones enganchadas, o sea cuando no se
   sabe cuanto se recibio. NULL significa "no hay tope conocido", no cero. */
CREATE OR ALTER FUNCTION dbo.DevolubleDeFacturaProveedor
    (@codigo_factura INT, @codigo_producto INT)
RETURNS DECIMAL(18,4)
AS
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Facturas_Proveedor_Recepcion
                   WHERE codigo_factura = @codigo_factura)
        RETURN NULL;

    DECLARE @recibido DECIMAL(18,4) =
        ISNULL((SELECT SUM(dr.cantidad)
                FROM dbo.Facturas_Proveedor_Recepcion fr
                JOIN dbo.Detalles_Recepcion dr ON dr.codigo_recepcion = fr.codigo_recepcion
                JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = fr.codigo_recepcion
                WHERE fr.codigo_factura = @codigo_factura
                  AND dr.codigo_producto = @codigo_producto
                  AND rm.fecha_baja IS NULL), 0);

    DECLARE @devuelto DECIMAL(18,4) =
        ISNULL((SELECT SUM(nd.cantidad)
                FROM dbo.Notas_Proveedor_Detalle nd
                JOIN dbo.Notas_Proveedor n ON n.codigo_nota_prov = nd.codigo_nota_prov
                WHERE n.codigo_factura = @codigo_factura
                  AND n.motivo = 'DEVOLUCION'
                  AND n.fecha_baja IS NULL
                  AND nd.codigo_producto = @codigo_producto), 0);

    RETURN @recibido - @devuelto;
END;
GO


/* =========================================================================
   4. CARGAR LA NOTA DEL PROVEEDOR

   @lineas, si es DEVOLUCION:
     [{"codigo_producto":12,"cantidad":3,"precio_unitario":15000,
       "porcentaje_impuesto":10,"Codigo_lote":null}, ...]

   @lineas, si no:
     [{"descripcion":"Descuento por acuerdo","importe":50000,
       "porcentaje_impuesto":10}, ...]

   Los totales los calcula este procedimiento, igual que en las ventas. El
   IVA se saca hacia atras porque el precio lo incluye.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarNotaProveedor
    @UsuarioID      INT,
    @clase          VARCHAR(8),
    @motivo         VARCHAR(20),
    @codprov        INT           = NULL,
    @numero_nota    VARCHAR(30),
    @timbrado       VARCHAR(20)   = NULL,
    @fecha          DATE          = NULL,
    @codigo_factura INT           = NULL,
    @codigo_moneda  INT           = NULL,
    @codigo_almacen INT           = NULL,
    @observacion    VARCHAR(255)  = NULL,
    @lineas         NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(700);
    SET @fecha       = ISNULL(@fecha, CAST(GETDATE() AS DATE));
    SET @clase       = UPPER(LTRIM(RTRIM(ISNULL(@clase, ''))));
    SET @motivo      = UPPER(LTRIM(RTRIM(ISNULL(@motivo, ''))));
    SET @numero_nota = NULLIF(LTRIM(RTRIM(ISNULL(@numero_nota, ''))), '');

    IF @clase NOT IN ('CREDITO','DEBITO')
        THROW 50001, N'La nota tiene que ser de credito o de debito.', 1;

    IF (@clase = 'CREDITO' AND @motivo NOT IN ('DEVOLUCION','DESCUENTO','ERROR','ANULACION'))
    OR (@clase = 'DEBITO'  AND @motivo NOT IN ('INTERES','GASTO','AJUSTE_PRECIO','ERROR'))
    BEGIN
        SET @msg = N'El motivo "' + @motivo + N'" no corresponde a una nota de ' + @clase + N'.';
        THROW 50001, @msg, 1;
    END

    /* Ver nota A: sin numero no hay comprobante que cargar. */
    IF @numero_nota IS NULL
        THROW 50001, N'Falta el numero de la nota que mandó el proveedor.', 1;

    IF @fecha > DATEADD(DAY, 1, CAST(GETDATE() AS DATE))
        THROW 50001, N'La fecha de la nota esta en el futuro.', 1;

    /* ---- la factura que corrige ---- */
    DECLARE @f_prov INT, @f_baja DATETIME, @f_total DECIMAL(18,2),
            @f_moneda INT, @f_fecha DATE;

    IF @codigo_factura IS NOT NULL
    BEGIN
        SELECT @f_prov = codprov, @f_baja = fecha_baja, @f_total = total,
               @f_moneda = codigo_tipo_de_monedas, @f_fecha = fecha
        FROM dbo.Facturas_Proveedor WHERE codigo_factura = @codigo_factura;

        IF @f_prov IS NULL
            THROW 50001, N'La factura no existe.', 1;

        IF @f_baja IS NOT NULL
            THROW 50001, N'Esa factura esta anulada: no se le puede cargar una nota.', 1;

        IF @codprov IS NOT NULL AND @codprov <> @f_prov
            THROW 50001, N'El proveedor de la nota no es el de la factura.', 1;

        SET @codprov = @f_prov;

        /* Una nota en otra moneda que la factura no se puede restar del
           saldo sin cotizarla, y el saldo se lleva en la moneda de la
           factura: mezclarlas daria un numero que no es plata de nada. */
        IF @codigo_moneda IS NOT NULL AND @codigo_moneda <> @f_moneda
            THROW 50001, N'La nota tiene que estar en la misma moneda que la factura.', 1;

        SET @codigo_moneda = @f_moneda;

        IF @fecha < @f_fecha
            THROW 50001, N'La nota no puede tener fecha anterior a la factura.', 1;
    END

    IF @codprov IS NULL
        THROW 50001, N'Falta el proveedor.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Proveedores WHERE codprov = @codprov AND fecha_baja IS NULL)
        THROW 50001, N'El proveedor no existe o esta dado de baja.', 1;

    SET @codigo_moneda = ISNULL(@codigo_moneda,
        TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT));

    IF NOT EXISTS (SELECT 1 FROM dbo.tipo_de_monedas
                   WHERE codigo_tipo_de_monedas = @codigo_moneda AND fecha_baja IS NULL)
        THROW 50001, N'La moneda de la nota no existe o esta dada de baja.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Notas_Proveedor
               WHERE codprov = @codprov AND numero_nota = @numero_nota AND fecha_baja IS NULL)
    BEGIN
        SET @msg = N'Ese proveedor ya tiene cargada la nota ' + @numero_nota + N'.';
        THROW 50001, @msg, 1;
    END

    IF @motivo = 'DEVOLUCION'
       AND NOT EXISTS (SELECT 1 FROM dbo.almacenes
                       WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'Falta el deposito del que sale la mercaderia, o no existe.', 1;

    IF ISJSON(@lineas) <> 1
        THROW 50001, N'El detalle de la nota llego mal armado.', 1;

    DECLARE @afecta BIT = CASE WHEN @motivo = 'DEVOLUCION' THEN 1 ELSE 0 END;

    /* ---------------------------------------------------------------------
       LAS LINEAS
       --------------------------------------------------------------------- */
    DECLARE @l TABLE (
        orden               INT IDENTITY(1,1),
        codigo_producto     INT,
        descripcion         VARCHAR(200),
        cantidad            DECIMAL(18,4),
        precio_unitario     DECIMAL(18,4),
        porcentaje_impuesto DECIMAL(5,2),
        Codigo_lote         INT,
        gestiona_stock      BIT,
        total_linea         DECIMAL(18,2),
        iva_linea           DECIMAL(18,2)
    );

    IF @afecta = 1
    BEGIN
        INSERT INTO @l (codigo_producto, descripcion, cantidad, precio_unitario,
                        porcentaje_impuesto, Codigo_lote, gestiona_stock)
        SELECT j.codigo_producto,
               LEFT(ISNULL(p.nombre, N'Producto ' + CAST(j.codigo_producto AS NVARCHAR(20))), 200),
               j.cantidad,
               j.precio_unitario,
               ISNULL(j.porcentaje_impuesto, 0),
               j.Codigo_lote,
               ISNULL(p.gestiona_stock, 0)
        FROM OPENJSON(@lineas)
             WITH (codigo_producto INT              '$.codigo_producto',
                   cantidad DECIMAL(18,4)           '$.cantidad',
                   precio_unitario DECIMAL(18,4)    '$.precio_unitario',
                   porcentaje_impuesto DECIMAL(5,2) '$.porcentaje_impuesto',
                   Codigo_lote INT                  '$.Codigo_lote') j
        LEFT JOIN dbo.productos p ON p.codigo_producto = j.codigo_producto
        WHERE j.codigo_producto IS NOT NULL AND j.cantidad > 0;

        IF NOT EXISTS (SELECT 1 FROM @l)
            THROW 50001, N'No hay ninguna linea para devolver.', 1;

        IF EXISTS (SELECT 1 FROM @l WHERE precio_unitario IS NULL OR precio_unitario < 0)
            THROW 50001, N'Hay lineas sin precio. El precio es el de la factura del proveedor.', 1;

        SELECT TOP 1 @msg = N'El producto ' + CAST(l.codigo_producto AS NVARCHAR(20))
                          + N' no existe o esta dado de baja.'
        FROM @l l
        WHERE NOT EXISTS (SELECT 1 FROM dbo.productos p
                          WHERE p.codigo_producto = l.codigo_producto AND p.fecha_baja IS NULL);
        IF @msg IS NOT NULL THROW 50001, @msg, 1;

        /* El lote elegido tiene que ser de ese producto: si no, el
           movimiento saldria del lote de otra cosa. */
        SELECT TOP 1 @msg = N'El lote elegido para ' + l.descripcion + N' no es de ese producto.'
        FROM @l l
        WHERE l.Codigo_lote IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM dbo.lote_productos lp
                          WHERE lp.Codigo_lote = l.Codigo_lote
                            AND lp.codigo_producto = l.codigo_producto);
        IF @msg IS NOT NULL THROW 50001, @msg, 1;

        /* Ver nota E: solo se controla cuando hay recepciones enganchadas. */
        IF @codigo_factura IS NOT NULL
        BEGIN
            SELECT TOP 1 @msg = N'De ' + l.descripcion + N' se recibieron '
                              + FORMAT(dbo.DevolubleDeFacturaProveedor(@codigo_factura, l.codigo_producto), 'G29')
                              + N' sin devolver, y se están devolviendo ' + FORMAT(l.cantidad, 'G29') + N'.'
            FROM (SELECT codigo_producto, descripcion, SUM(cantidad) AS cantidad
                  FROM @l GROUP BY codigo_producto, descripcion) l
            WHERE dbo.DevolubleDeFacturaProveedor(@codigo_factura, l.codigo_producto) IS NOT NULL
              AND l.cantidad > dbo.DevolubleDeFacturaProveedor(@codigo_factura, l.codigo_producto);
            IF @msg IS NOT NULL THROW 50001, @msg, 1;
        END
    END
    ELSE
    BEGIN
        INSERT INTO @l (descripcion, cantidad, precio_unitario, porcentaje_impuesto, gestiona_stock)
        SELECT NULLIF(LTRIM(RTRIM(j.descripcion)), ''), 1, j.importe,
               ISNULL(j.porcentaje_impuesto, 0), 0
        FROM OPENJSON(@lineas)
             WITH (descripcion VARCHAR(200)          '$.descripcion',
                   importe DECIMAL(18,4)            '$.importe',
                   porcentaje_impuesto DECIMAL(5,2) '$.porcentaje_impuesto') j
        WHERE j.importe > 0;

        DELETE FROM @l WHERE descripcion IS NULL;

        IF NOT EXISTS (SELECT 1 FROM @l)
            THROW 50001, N'La nota necesita al menos un concepto con importe.', 1;
    END

    IF EXISTS (SELECT 1 FROM @l WHERE porcentaje_impuesto < 0 OR porcentaje_impuesto > 99)
        THROW 50001, N'Un porcentaje de IVA tiene que estar entre 0 y 99.', 1;

    /* ---- los totales ---- */
    UPDATE @l SET total_linea = ROUND(cantidad * precio_unitario, 2);

    UPDATE @l
    SET iva_linea = ROUND(total_linea * porcentaje_impuesto / (100.0 + porcentaje_impuesto), 2)
    WHERE porcentaje_impuesto > 0;

    UPDATE @l SET iva_linea = 0 WHERE iva_linea IS NULL;

    DECLARE @total     DECIMAL(18,2) = (SELECT SUM(total_linea) FROM @l);
    DECLARE @total_iva DECIMAL(18,2) = (SELECT SUM(iva_linea)   FROM @l);
    DECLARE @total_exe DECIMAL(18,2) = (SELECT ISNULL(SUM(total_linea), 0) FROM @l WHERE porcentaje_impuesto = 0);

    IF @total IS NULL OR @total <= 0
        THROW 50001, N'El total de la nota tiene que ser mayor que cero.', 1;

    /* Una nota de credito por mas que el saldo deja la factura en negativo:
       el proveedor nos deberia plata que nunca le pagamos. */
    IF @clase = 'CREDITO' AND @codigo_factura IS NOT NULL
    BEGIN
        DECLARE @saldo DECIMAL(18,2) = dbo.SaldoFacturaProveedor(@codigo_factura);

        IF @saldo IS NOT NULL AND @total > @saldo
        BEGIN
            SET @msg = N'El saldo de esa factura es ' + FORMAT(@saldo, 'N0', 'es-PY')
                     + N' y la nota de credito es de ' + FORMAT(@total, 'N0', 'es-PY')
                     + N'. Si la nota es correcta, revisá los pagos ya aplicados.';
            THROW 50001, @msg, 1;
        END
    END

    DECLARE @codigo_nota_prov INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Notas_Proveedor
            (codprov, numero_nota, timbrado, clase, motivo, fecha, codigo_factura,
             codigo_tipo_de_monedas, codigo_almacen, afecta_stock,
             total_exento, total_iva, total, observacion, codusu, fecha_alta)
        VALUES
            (@codprov, @numero_nota, NULLIF(LTRIM(RTRIM(@timbrado)), ''), @clase, @motivo,
             @fecha, @codigo_factura, @codigo_moneda,
             CASE WHEN @afecta = 1 THEN @codigo_almacen END, @afecta,
             @total_exe, @total_iva, @total,
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_nota_prov = SCOPE_IDENTITY();

        INSERT INTO dbo.Notas_Proveedor_Detalle
            (codigo_nota_prov, codigo_producto, descripcion, cantidad, precio_unitario,
             porcentaje_impuesto, total_linea, iva_linea, Codigo_lote)
        SELECT @codigo_nota_prov, l.codigo_producto, l.descripcion, l.cantidad, l.precio_unitario,
               l.porcentaje_impuesto, l.total_linea, l.iva_linea, l.Codigo_lote
        FROM @l l ORDER BY l.orden;

        /* -----------------------------------------------------------------
           EL STOCK  -  la mercaderia SALE, vuelve al proveedor

           Ver notas C y D. RegistrarSalidaStock reparte por lote con FEFO si
           no se eligio uno, y si no hay stock tira error: la nota no se
           guarda a medias.
           ----------------------------------------------------------------- */
        IF @afecta = 1
        BEGIN
            DECLARE @prod INT, @cant DECIMAL(18,4), @lote INT;

            DECLARE cur_s CURSOR LOCAL FAST_FORWARD FOR
                SELECT l.codigo_producto, l.cantidad, l.Codigo_lote
                FROM @l l
                WHERE l.codigo_producto IS NOT NULL AND l.gestiona_stock = 1
                ORDER BY l.orden;

            OPEN cur_s;
            FETCH NEXT FROM cur_s INTO @prod, @cant, @lote;
            WHILE @@FETCH_STATUS = 0
            BEGIN
                EXEC dbo.RegistrarSalidaStock
                     @UsuarioID        = @UsuarioID,
                     @tipo             = 'ANULA_RECEPCION',
                     @fecha            = NULL,
                     @codigo_producto  = @prod,
                     @codigo_almacen   = @codigo_almacen,
                     @cantidad         = @cant,
                     @Codigo_lote      = @lote,
                     @origen           = 'NOTA_CREDITO_PROV',
                     @codigo_origen    = @codigo_nota_prov,
                     @numero_documento = @numero_nota,
                     @observacion      = 'Devolucion al proveedor';

                FETCH NEXT FROM cur_s INTO @prod, @cant, @lote;
            END
            CLOSE cur_s; DEALLOCATE cur_s;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur_s') >= 0 BEGIN CLOSE cur_s; DEALLOCATE cur_s; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT n.codigo_nota_prov, n.numero_nota, n.clase, n.motivo, n.total, n.afecta_stock,
           CASE WHEN n.codigo_factura IS NULL THEN NULL
                ELSE dbo.SaldoFacturaProveedor(n.codigo_factura) END AS saldo_factura
    FROM dbo.Notas_Proveedor n WHERE n.codigo_nota_prov = @codigo_nota_prov;
END;
GO


/* =========================================================================
   5. ANULAR

   Si habia sacado mercaderia, la mercaderia vuelve a entrar: mismo deposito,
   mismo lote, SIN costo -para no mover el costo promedio-. Leyendo los
   movimientos de la nota, no recalculando del detalle: con FEFO una linea
   puede haber salido de varios lotes.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.AnularNotaProveedor
    @UsuarioID        INT,
    @codigo_nota_prov INT,
    @motivo           VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @numero VARCHAR(30), @afecta BIT, @baja DATETIME;

    SELECT @numero = numero_nota, @afecta = afecta_stock, @baja = fecha_baja
    FROM dbo.Notas_Proveedor WHERE codigo_nota_prov = @codigo_nota_prov;

    IF @numero IS NULL
        THROW 50001, N'La nota no existe.', 1;

    IF @baja IS NOT NULL
        THROW 50001, N'La nota ya estaba anulada.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Notas_Proveedor
        SET fecha_baja       = GETDATE(),
            usuario_baja     = @UsuarioID,
            motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
        WHERE codigo_nota_prov = @codigo_nota_prov;

        IF @afecta = 1
        BEGIN
            DECLARE @prod INT, @alm INT, @lote INT, @cant DECIMAL(18,4), @pos DECIMAL(18,4);

            DECLARE cur_a CURSOR LOCAL FAST_FORWARD FOR
                SELECT m.codigo_producto, m.codigo_almacen, m.Codigo_lote, m.cantidad
                FROM dbo.Movimientos_Stock m
                WHERE m.origen = 'NOTA_CREDITO_PROV' AND m.tipo = 'ANULA_RECEPCION'
                  AND m.codigo_origen = @codigo_nota_prov
                ORDER BY m.codigo_movimiento;

            OPEN cur_a;
            FETCH NEXT FROM cur_a INTO @prod, @alm, @lote, @cant;
            WHILE @@FETCH_STATUS = 0
            BEGIN
                SET @pos = -@cant;   -- la salida quedo negativa; vuelve positiva

                EXEC dbo.RegistrarMovimiento
                     @UsuarioID        = @UsuarioID,
                     @tipo             = 'RECEPCION',
                     @fecha            = NULL,
                     @codigo_producto  = @prod,
                     @codigo_almacen   = @alm,
                     @Codigo_lote      = @lote,
                     @cantidad         = @pos,
                     @origen           = 'ANULA_NOTA_CREDITO_PROV',
                     @codigo_origen    = @codigo_nota_prov,
                     @numero_documento = @numero,
                     @observacion      = 'Se anulo la nota de credito del proveedor';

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

    SELECT @codigo_nota_prov AS codigo_nota_prov, @numero AS numero_nota;
END;
GO


/* =========================================================================
   6. LEER
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_notas_proveedor
    @clase   VARCHAR(8)  = NULL,
    @motivo  VARCHAR(20) = NULL,
    @codprov INT         = NULL,
    @desde   DATE        = NULL,
    @hasta   DATE        = NULL,
    @texto   VARCHAR(80) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    SELECT n.codigo_nota_prov, n.numero_nota, n.timbrado, n.clase, n.motivo, n.fecha,
           n.codprov, pr.nomprov, pr.ruc,
           n.codigo_factura, f.numero_factura, f.total AS total_factura,
           CASE WHEN n.codigo_factura IS NULL THEN NULL
                ELSE dbo.SaldoFacturaProveedor(n.codigo_factura) END AS saldo_factura,
           mo.nombre_tipo_de_monedas AS moneda,
           n.codigo_almacen, a.nombre_almacen AS deposito,
           n.total_exento, n.total_iva, n.total, n.observacion,
           CASE WHEN n.afecta_stock = 1 THEN 'SALIO DEL DEPOSITO' ELSE 'SOLO IMPORTE' END AS toca_stock,
           (SELECT COUNT(*) FROM dbo.Notas_Proveedor_Detalle d
            WHERE d.codigo_nota_prov = n.codigo_nota_prov) AS lineas,
           u.nomusu AS cargada_por, n.fecha_alta
    FROM dbo.Notas_Proveedor n
    LEFT JOIN dbo.Proveedores pr ON pr.codprov = n.codprov
    LEFT JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = n.codigo_factura
    LEFT JOIN dbo.tipo_de_monedas mo ON mo.codigo_tipo_de_monedas = n.codigo_tipo_de_monedas
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = n.codigo_almacen
    LEFT JOIN dbo.Usuarios u ON u.codusu = n.codusu
    WHERE n.fecha_baja IS NULL
      AND (@clase  IS NULL OR @clase  = '' OR n.clase  = @clase)
      AND (@motivo IS NULL OR @motivo = '' OR n.motivo = @motivo)
      AND (@codprov IS NULL OR n.codprov = @codprov)
      AND (@desde IS NULL OR n.fecha >= @desde)
      AND (@hasta IS NULL OR n.fecha <= @hasta)
      AND (@t IS NULL OR n.numero_nota LIKE @t OR pr.nomprov LIKE @t
                      OR f.numero_factura LIKE @t OR n.observacion LIKE @t)
    ORDER BY n.fecha DESC, n.codigo_nota_prov DESC;
END;
GO


CREATE OR ALTER PROCEDURE dbo.buscar_nota_proveedor
    @codigo_nota_prov INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT n.codigo_nota_prov, n.numero_nota, n.timbrado, n.clase, n.motivo, n.fecha,
           n.codprov, pr.nomprov, pr.ruc, pr.telefono,
           n.codigo_factura, f.numero_factura, f.fecha AS fecha_factura, f.total AS total_factura,
           CASE WHEN n.codigo_factura IS NULL THEN NULL
                ELSE dbo.SaldoFacturaProveedor(n.codigo_factura) END AS saldo_factura,
           n.codigo_tipo_de_monedas, mo.nombre_tipo_de_monedas AS moneda,
           n.codigo_almacen, a.nombre_almacen AS deposito,
           n.total_exento, n.total_iva, n.total, n.observacion, n.afecta_stock,
           u.nomusu AS cargada_por, n.fecha_alta,
           n.fecha_baja, n.motivo_anulacion,
           CASE WHEN n.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulada
    FROM dbo.Notas_Proveedor n
    LEFT JOIN dbo.Proveedores pr ON pr.codprov = n.codprov
    LEFT JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = n.codigo_factura
    LEFT JOIN dbo.tipo_de_monedas mo ON mo.codigo_tipo_de_monedas = n.codigo_tipo_de_monedas
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = n.codigo_almacen
    LEFT JOIN dbo.Usuarios u ON u.codusu = n.codusu
    WHERE n.codigo_nota_prov = @codigo_nota_prov;

    SELECT d.codigo_detalle_nota, d.codigo_producto, d.descripcion, d.cantidad,
           d.precio_unitario, d.porcentaje_impuesto, d.total_linea, d.iva_linea,
           d.Codigo_lote, lp.numero_lote, lp.Fecha_vencimiento,
           um.nombre_unidad
    FROM dbo.Notas_Proveedor_Detalle d
    LEFT JOIN dbo.productos p       ON p.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.unidad_medida um  ON um.codigo_unidad = p.codigo_unidad
    LEFT JOIN dbo.lote_productos lp ON lp.Codigo_lote = d.Codigo_lote
    WHERE d.codigo_nota_prov = @codigo_nota_prov
    ORDER BY d.codigo_detalle_nota;
END;
GO


/* Las facturas de un proveedor a las que se les puede cargar una nota, con su
   saldo. Sin saldo no se puede acreditar nada. */
CREATE OR ALTER PROCEDURE dbo.buscar_facturas_para_nota
    @codprov INT,
    @texto   VARCHAR(80) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    SELECT f.codigo_factura, f.numero_factura, f.timbrado, f.fecha, f.fecha_vencimiento,
           f.total, f.codigo_tipo_de_monedas, mo.nombre_tipo_de_monedas AS moneda,
           dbo.SaldoFacturaProveedor(f.codigo_factura) AS saldo,
           (SELECT COUNT(*) FROM dbo.Facturas_Proveedor_Recepcion fr
            WHERE fr.codigo_factura = f.codigo_factura) AS recepciones
    FROM dbo.Facturas_Proveedor f
    LEFT JOIN dbo.tipo_de_monedas mo ON mo.codigo_tipo_de_monedas = f.codigo_tipo_de_monedas
    WHERE f.fecha_baja IS NULL
      AND f.codprov = @codprov
      AND (@t IS NULL OR f.numero_factura LIKE @t)
    ORDER BY f.fecha DESC, f.codigo_factura DESC;
END;
GO


/* Los productos que se recibieron por una factura, con cuanto queda por
   devolver y de que lotes hay stock. Es lo que la pantalla necesita para
   armar una devolucion sin que el usuario adivine. */
CREATE OR ALTER PROCEDURE dbo.productos_para_nota_proveedor
    @codigo_factura INT,
    @codigo_almacen INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT dr.codigo_producto, p.nombre AS producto, um.nombre_unidad,
           SUM(dr.cantidad) AS recibido,
           MAX(ISNULL(dr.precio, 0)) AS precio_unitario,
           ISNULL(ti.porcentaje_impuesto, 0) AS porcentaje_impuesto,
           dbo.DevolubleDeFacturaProveedor(@codigo_factura, dr.codigo_producto) AS devoluble,
           ISNULL(p.gestiona_stock, 0) AS gestiona_stock,
           CAST(ISNULL((SELECT SUM(s.cantidad) FROM dbo.Stock s
                        WHERE s.codigo_producto = dr.codigo_producto
                          AND (@codigo_almacen IS NULL OR s.codigo_almacen = @codigo_almacen)), 0)
                AS DECIMAL(18,2)) AS hay
    FROM dbo.Facturas_Proveedor_Recepcion fr
    JOIN dbo.Detalles_Recepcion dr ON dr.codigo_recepcion = fr.codigo_recepcion
    JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = fr.codigo_recepcion
    LEFT JOIN dbo.productos p ON p.codigo_producto = dr.codigo_producto
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    LEFT JOIN dbo.tipo_impuesto ti ON ti.codigo_impuesto = p.codigo_impuesto
    WHERE fr.codigo_factura = @codigo_factura
      AND rm.fecha_baja IS NULL
    GROUP BY dr.codigo_producto, p.nombre, um.nombre_unidad,
             ti.porcentaje_impuesto, p.gestiona_stock
    ORDER BY p.nombre;

    /* Los lotes con stock de esos productos, para poder elegir. */
    SELECT s.codigo_producto, s.Codigo_lote, lp.numero_lote, lp.Fecha_vencimiento,
           CAST(s.cantidad AS DECIMAL(18,2)) AS hay,
           s.codigo_almacen, a.nombre_almacen AS deposito
    FROM dbo.Stock s
    JOIN dbo.lote_productos lp ON lp.Codigo_lote = s.Codigo_lote
    LEFT JOIN dbo.almacenes a  ON a.codigo_almacen = s.codigo_almacen
    WHERE s.cantidad > 0
      AND (@codigo_almacen IS NULL OR s.codigo_almacen = @codigo_almacen)
      AND s.codigo_producto IN (
          SELECT dr.codigo_producto
          FROM dbo.Facturas_Proveedor_Recepcion fr
          JOIN dbo.Detalles_Recepcion dr ON dr.codigo_recepcion = fr.codigo_recepcion
          WHERE fr.codigo_factura = @codigo_factura)
    ORDER BY s.codigo_producto,
             CASE WHEN lp.Fecha_vencimiento IS NULL THEN 1 ELSE 0 END,
             lp.Fecha_vencimiento;
END;
GO


/* =========================================================================
   7. EL MENU  -  modulo 5 = Compras
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 5 AND url_menu = '../notas_proveedor/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (5, 'Notas de Proveedor', 'Notas de credito y debito de proveedores', '../notas_proveedor/');
GO

;WITH sp(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 5 AND url_menu = '../notas_proveedor/'
),
roles_p(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol IN ('Compras')
),
permisos_p(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_p r CROSS JOIN sp s CROSS JOIN permisos_p p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos de Notas de Proveedor al dia.';
GO


/* =========================================================================
   8. COMPROBACION
   ========================================================================= */
DECLARE @faltan NVARCHAR(800) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Notas_Proveedor'), ('dbo.Notas_Proveedor_Detalle'),
             ('dbo.SaldoFacturaProveedor'), ('dbo.DevolubleDeFacturaProveedor'),
             ('dbo.GuardarNotaProveedor'), ('dbo.AnularNotaProveedor'),
             ('dbo.buscar_notas_proveedor'), ('dbo.buscar_nota_proveedor'),
             ('dbo.buscar_facturas_para_nota'), ('dbo.productos_para_nota_proveedor')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan + N'-- busca el error mas arriba en la pestana Messages.';
    THROW 50001, @faltan, 1;
END

/* Ver nota B: sin este cambio la nota de credito queda de adorno y alguien
   paga de mas. */
IF NOT EXISTS (SELECT 1 FROM sys.sql_modules
               WHERE object_id = OBJECT_ID('dbo.SaldoFacturaProveedor')
                 AND definition LIKE '%Notas_Proveedor%')
    THROW 50001, N'dbo.SaldoFacturaProveedor quedo con la version vieja, sin las notas. Volvé a correr el lote 3 de este script.', 1;

PRINT 'Notas de proveedor: 2 tablas, 2 funciones y 6 procedimientos al dia (SaldoFacturaProveedor reemplazada).';
GO


/* =========================================================================
   9. PENDIENTES CONSCIENTES

   - EL SALDO CAMBIO DE SIGNIFICADO. Ahora resta las notas de credito y suma
     las de debito. Las pantallas de Facturas de Proveedor y Pagos a
     Proveedores usan dbo.SaldoFacturaProveedor, asi que muestran el saldo
     nuevo sin tocar nada. Conviene mirar una factura con nota cargada la
     primera vez, para confirmar que el numero es el esperado.

   - LA NOTA NO SE APLICA A VARIAS FACTURAS. Va contra una sola, o contra
     ninguna. Un proveedor que manda una nota de credito global -por volumen
     del mes, por ejemplo- se carga sin factura y queda como credito suelto:
     hoy no hay donde aplicarlo. El dia que haga falta, el camino es el mismo
     que Pagos_Proveedor_Detalle: una tabla de aplicaciones nota-factura.

   - EL TIPO DE MOVIMIENTO ES PRESTADO: 'ANULA_RECEPCION' con origen
     'NOTA_CREDITO_PROV'. Ver nota D y los pendientes de notas_venta.sql.

   - EL TOPE DE DEVOLUCION solo existe cuando la factura tiene recepciones
     enganchadas. Una factura cargada suelta no tiene contra que compararse.

   - NO SE CONTROLA EL COSTO. La devolucion sale al costo promedio del
     momento, como cualquier salida. Si el proveedor acredita un importe
     distinto del que costo, la diferencia queda en el resultado, que es
     donde corresponde.
   ========================================================================= */
