/* =========================================================================
   notas_venta.sql   -   2026-09-27

   NOTAS DE CREDITO Y DE DEBITO A CLIENTES

   La nota de credito baja lo que el cliente debe -o le devuelve plata-; la
   nota de debito lo sube. Y segun el motivo, la mercaderia vuelve al
   deposito o no.

   ORDEN DE EJECUCION: despues de comprobantes.sql y de ventas.sql.

   SEIS DECISIONES QUE VALE LA PENA DEJAR ESCRITAS

   A. EL MOTIVO DECIDE SI VUELVE EL STOCK, y no una casilla aparte. Una nota
      con motivo DEVOLUCION mueve mercaderia; una con motivo DESCUENTO o
      ERROR es solo plata. Dejar que el usuario marque "afecta stock" a mano
      sobre cualquier motivo es pedirle que se acuerde de algo que el sistema
      ya sabe.

   B. LA MERCADERIA VUELVE AL LOTE DEL QUE SALIO. Con FEFO, una linea de
      venta puede haber salido de tres lotes distintos. Devolver todo al
      primero que aparezca arruina el vencimiento del deposito: el frasco que
      vence en marzo volveria como si venciera en diciembre. El SP recorre
      los movimientos originales de esa venta, del ultimo al primero, y
      devuelve a cada lote lo que salio de ahi.

   C. NO SE PUEDE DEVOLVER MAS DE LO VENDIDO, contando las notas anteriores.
      Sin este control, tres notas de credito por la misma venta dejan stock
      que nunca existio y un cliente con saldo a favor inventado.

   D. NO SE USA UN TIPO DE MOVIMIENTO NUEVO. dbo.RegistrarMovimiento tiene la
      lista de tipos validos escrita a mano adentro (@entradas / @salidas) y
      rechaza cualquier otro, asi que agregar 'DEVOLUCION' obligaria a
      reemplazar ese procedimiento entero -el corazon del stock-. La
      devolucion entra como 'ANULA_VENTA' con origen = 'NOTA_CREDITO', que es
      el campo con el que el sistema ya distingue una cosa de la otra
      (AnularVenta filtra por origen = 'VENTA'). Ver los pendientes.

   E. UNA NOTA EMITIDA NO SE EDITA: se anula y se hace otra. Lleva numero
      fiscal; cambiarle el contenido es cambiar un comprobante ya entregado.

   F. UNA VENTA CON NOTAS VIVAS NO SE PUEDE ANULAR. AnularVenta devuelve al
      stock TODO lo que salio, leyendo los movimientos originales: si una
      parte ya volvio con una nota de credito, volveria dos veces. Por eso
      este script reemplaza AnularVenta para agregarle ese control -es el
      mismo procedimiento con una comprobacion mas al principio-.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LA NOTA
   ========================================================================= */
IF OBJECT_ID('dbo.Notas_Venta', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Notas_Venta (
        codigo_nota      INT IDENTITY(1,1) NOT NULL,
        numero_nota      VARCHAR(20)  NULL,       -- '001-001-0000123'
        codigo_timbrado  INT          NULL,
        numero_timbrado  VARCHAR(20)  NULL,       -- copiado al emitir
        clase            VARCHAR(8)   NOT NULL,   -- CREDITO | DEBITO
        motivo           VARCHAR(20)  NOT NULL,
        fecha            DATE         NOT NULL,
        codclie          INT          NOT NULL,
        codigo_venta     INT          NULL,       -- la venta que corrige
        codigo_almacen   INT          NULL,       -- a donde vuelve la mercaderia
        afecta_stock     BIT          NOT NULL CONSTRAINT DF_NotaV_stock DEFAULT (0),
        total_exento     DECIMAL(18,2) NOT NULL CONSTRAINT DF_NotaV_exe DEFAULT (0),
        total_iva        DECIMAL(18,2) NOT NULL CONSTRAINT DF_NotaV_iva DEFAULT (0),
        total            DECIMAL(18,2) NOT NULL,
        observacion      VARCHAR(255) NULL,

        codusu           INT      NOT NULL,
        fecha_alta       DATETIME NOT NULL CONSTRAINT DF_NotaV_alta DEFAULT (GETDATE()),
        fecha_baja       DATETIME NULL,
        usuario_baja     INT      NULL,
        motivo_anulacion VARCHAR(255) NULL,

        CONSTRAINT PK_Notas_Venta PRIMARY KEY (codigo_nota),
        CONSTRAINT FK_NotaV_Cliente  FOREIGN KEY (codclie)         REFERENCES dbo.Clientes (codclie),
        CONSTRAINT FK_NotaV_Venta    FOREIGN KEY (codigo_venta)    REFERENCES dbo.Ventas (codigo_venta),
        CONSTRAINT FK_NotaV_Almacen  FOREIGN KEY (codigo_almacen)  REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_NotaV_Timbrado FOREIGN KEY (codigo_timbrado) REFERENCES dbo.Timbrados (codigo_timbrado),
        CONSTRAINT FK_NotaV_Usuario  FOREIGN KEY (codusu)          REFERENCES dbo.Usuarios (codusu),

        CONSTRAINT CK_NotaV_clase CHECK (clase IN ('CREDITO','DEBITO')),

        /* Ver nota A: cada clase tiene sus motivos. Un interes no es una
           nota de credito y una devolucion no es una nota de debito. */
        CONSTRAINT CK_NotaV_motivo CHECK (
            (clase = 'CREDITO' AND motivo IN ('DEVOLUCION','DESCUENTO','ERROR','ANULACION')) OR
            (clase = 'DEBITO'  AND motivo IN ('INTERES','GASTO','AJUSTE_PRECIO','ERROR'))),

        /* Solo la devolucion mueve stock, y para mover stock hacen falta la
           venta de origen y el deposito. */
        CONSTRAINT CK_NotaV_devolucion CHECK (
            (motivo = 'DEVOLUCION' AND codigo_venta IS NOT NULL AND codigo_almacen IS NOT NULL)
            OR motivo <> 'DEVOLUCION'),

        CONSTRAINT CK_NotaV_afecta CHECK (afecta_stock = 0 OR motivo = 'DEVOLUCION'),
        CONSTRAINT CK_NotaV_total CHECK (total > 0)
    );
    PRINT 'dbo.Notas_Venta creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_NotaV_numero' AND object_id = OBJECT_ID('dbo.Notas_Venta'))
    CREATE UNIQUE INDEX UX_NotaV_numero ON dbo.Notas_Venta (numero_nota)
        WHERE numero_nota IS NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_NotaV_venta' AND object_id = OBJECT_ID('dbo.Notas_Venta'))
    CREATE INDEX IX_NotaV_venta ON dbo.Notas_Venta (codigo_venta)
        INCLUDE (clase, total) WHERE fecha_baja IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_NotaV_cliente' AND object_id = OBJECT_ID('dbo.Notas_Venta'))
    CREATE INDEX IX_NotaV_cliente ON dbo.Notas_Venta (codclie, fecha DESC) WHERE fecha_baja IS NULL;
GO


/* =========================================================================
   2. EL DETALLE

   descripcion es NOT NULL y codigo_producto es opcional: una nota por
   descuento o por intereses no tiene producto, tiene un concepto.
   ========================================================================= */
IF OBJECT_ID('dbo.Notas_Venta_Detalle', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Notas_Venta_Detalle (
        codigo_detalle_nota  INT IDENTITY(1,1) NOT NULL,
        codigo_nota          INT           NOT NULL,
        codigo_detalle_venta INT           NULL,      -- la linea de la venta que corrige
        codigo_producto      INT           NULL,
        descripcion          VARCHAR(200)  NOT NULL,
        cantidad             DECIMAL(18,4) NOT NULL CONSTRAINT DF_NotaVDet_cant DEFAULT (1),
        precio_unitario      DECIMAL(18,4) NOT NULL,
        porcentaje_impuesto  DECIMAL(5,2)  NOT NULL CONSTRAINT DF_NotaVDet_pct DEFAULT (0),
        total_linea          DECIMAL(18,2) NOT NULL,
        iva_linea            DECIMAL(18,2) NOT NULL CONSTRAINT DF_NotaVDet_iva DEFAULT (0),

        CONSTRAINT PK_NotaVDet PRIMARY KEY (codigo_detalle_nota),
        CONSTRAINT FK_NotaVDet_Nota FOREIGN KEY (codigo_nota)
            REFERENCES dbo.Notas_Venta (codigo_nota),
        CONSTRAINT FK_NotaVDet_Producto FOREIGN KEY (codigo_producto)
            REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT FK_NotaVDet_LineaVenta FOREIGN KEY (codigo_detalle_venta)
            REFERENCES dbo.Ventas_Detalle (codigo_detalle_venta),
        CONSTRAINT CK_NotaVDet_cantidad CHECK (cantidad > 0),
        CONSTRAINT CK_NotaVDet_precio CHECK (precio_unitario >= 0)
    );
    PRINT 'dbo.Notas_Venta_Detalle creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_NotaVDet_nota' AND object_id = OBJECT_ID('dbo.Notas_Venta_Detalle'))
    CREATE INDEX IX_NotaVDet_nota ON dbo.Notas_Venta_Detalle (codigo_nota);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_NotaVDet_linea' AND object_id = OBJECT_ID('dbo.Notas_Venta_Detalle'))
    CREATE INDEX IX_NotaVDet_linea ON dbo.Notas_Venta_Detalle (codigo_detalle_venta)
        WHERE codigo_detalle_venta IS NOT NULL;
GO


/* =========================================================================
   3. CUANTO SE PUEDE DEVOLVER TODAVIA DE UNA LINEA DE VENTA

   Calculado, nunca guardado: la respuesta cambia sola cuando se emite o se
   anula una nota. Ver nota C.
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.DevolubleDeLineaVenta (@codigo_detalle_venta INT)
RETURNS DECIMAL(18,4)
AS
BEGIN
    DECLARE @vendido DECIMAL(18,4) =
        (SELECT vd.cantidad
         FROM dbo.Ventas_Detalle vd
         JOIN dbo.Ventas v ON v.codigo_venta = vd.codigo_venta
         WHERE vd.codigo_detalle_venta = @codigo_detalle_venta
           AND v.fecha_baja IS NULL);

    IF @vendido IS NULL RETURN NULL;   -- no existe, o la venta esta anulada

    DECLARE @devuelto DECIMAL(18,4) =
        ISNULL((SELECT SUM(nd.cantidad)
                FROM dbo.Notas_Venta_Detalle nd
                JOIN dbo.Notas_Venta n ON n.codigo_nota = nd.codigo_nota
                WHERE nd.codigo_detalle_venta = @codigo_detalle_venta
                  AND n.motivo = 'DEVOLUCION'
                  AND n.fecha_baja IS NULL), 0);

    RETURN @vendido - @devuelto;
END;
GO


/* Lo que una venta ya tiene acreditado, para no acreditar mas que el total. */
CREATE OR ALTER FUNCTION dbo.AcreditadoDeVenta (@codigo_venta INT)
RETURNS DECIMAL(18,2)
AS
BEGIN
    RETURN ISNULL((SELECT SUM(n.total) FROM dbo.Notas_Venta n
                   WHERE n.codigo_venta = @codigo_venta
                     AND n.clase = 'CREDITO'
                     AND n.fecha_baja IS NULL), 0);
END;
GO


/* =========================================================================
   4. EMITIR LA NOTA

   @lineas para una DEVOLUCION:
     [{"codigo_detalle_venta":7,"cantidad":2}, ...]
     el producto, el precio y el IVA se copian de la linea de venta: son los
     de ese dia, no los de hoy.

   @lineas para las demas (DESCUENTO, ERROR, INTERES, GASTO, AJUSTE_PRECIO):
     [{"descripcion":"Descuento por acuerdo","importe":50000,
       "porcentaje_impuesto":10}, ...]

   LOS TOTALES NO VIENEN DE AFUERA, igual que en GuardarVenta: de la pantalla
   llega cantidad e importe, las sumas y el IVA los calcula este
   procedimiento. Y el IVA se saca hacia atras, porque el precio lo incluye:
   iva = total * pct / (100 + pct).
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarNotaVenta
    @UsuarioID       INT,
    @clase           VARCHAR(8),
    @motivo          VARCHAR(20),
    @codclie         INT           = NULL,
    @codigo_venta    INT           = NULL,
    @codigo_almacen  INT           = NULL,
    @codigo_timbrado INT           = NULL,
    @fecha           DATE          = NULL,
    @observacion     VARCHAR(255)  = NULL,
    @lineas          NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(700);
    SET @fecha  = ISNULL(@fecha, CAST(GETDATE() AS DATE));
    SET @clase  = UPPER(LTRIM(RTRIM(ISNULL(@clase, ''))));
    SET @motivo = UPPER(LTRIM(RTRIM(ISNULL(@motivo, ''))));

    IF @clase NOT IN ('CREDITO','DEBITO')
        THROW 50001, N'La nota tiene que ser de credito o de debito.', 1;

    IF (@clase = 'CREDITO' AND @motivo NOT IN ('DEVOLUCION','DESCUENTO','ERROR','ANULACION'))
    OR (@clase = 'DEBITO'  AND @motivo NOT IN ('INTERES','GASTO','AJUSTE_PRECIO','ERROR'))
    BEGIN
        SET @msg = N'El motivo "' + @motivo + N'" no corresponde a una nota de ' + @clase + N'.';
        THROW 50001, @msg, 1;
    END

    IF @fecha > DATEADD(DAY, 1, CAST(GETDATE() AS DATE))
        THROW 50001, N'La fecha de la nota esta en el futuro.', 1;

    /* ---- la venta que corrige ---- */
    IF @codigo_venta IS NOT NULL
    BEGIN
        DECLARE @v_clie INT, @v_baja DATETIME, @v_total DECIMAL(18,2), @v_alm INT, @v_fecha DATETIME;

        SELECT @v_clie = codclie, @v_baja = fecha_baja, @v_total = total,
               @v_alm = codigo_almacen, @v_fecha = fecha
        FROM dbo.Ventas WHERE codigo_venta = @codigo_venta;

        IF @v_clie IS NULL
            THROW 50001, N'La venta no existe.', 1;

        IF @v_baja IS NOT NULL
            THROW 50001, N'Esa venta esta anulada: no se le puede emitir una nota.', 1;

        /* Una nota a nombre de otro cliente no corrige nada: corrige la
           cuenta de una persona que no compro. */
        IF @codclie IS NOT NULL AND @codclie <> @v_clie
            THROW 50001, N'El cliente de la nota no es el de la venta.', 1;

        SET @codclie = @v_clie;

        IF @fecha < CAST(@v_fecha AS DATE)
            THROW 50001, N'La nota no puede tener fecha anterior a la venta.', 1;

        /* El deposito al que vuelve la mercaderia: por defecto el de la
           venta, que es de donde salio. */
        IF @motivo = 'DEVOLUCION' SET @codigo_almacen = ISNULL(@codigo_almacen, @v_alm);
    END

    IF @codclie IS NULL
        THROW 50001, N'Falta el cliente.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Clientes WHERE codclie = @codclie AND fecha_baja IS NULL)
        THROW 50001, N'El cliente no existe o esta dado de baja.', 1;

    IF @motivo = 'DEVOLUCION' AND @codigo_venta IS NULL
        THROW 50001, N'Una devolucion tiene que decir de que venta es.', 1;

    IF @motivo = 'DEVOLUCION'
       AND NOT EXISTS (SELECT 1 FROM dbo.almacenes
                       WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'Falta el deposito al que vuelve la mercaderia, o no existe.', 1;

    IF ISJSON(@lineas) <> 1
        THROW 50001, N'El detalle de la nota llego mal armado.', 1;

    DECLARE @afecta BIT = CASE WHEN @motivo = 'DEVOLUCION' THEN 1 ELSE 0 END;   -- ver nota A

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
        porcentaje_impuesto  DECIMAL(5,2),
        gestiona_stock       BIT,
        total_linea          DECIMAL(18,2),
        iva_linea            DECIMAL(18,2)
    );

    IF @motivo = 'DEVOLUCION'
    BEGIN
        /* El producto, el precio y el IVA se COPIAN de la linea de venta.
           Tomarlos de hoy haria que una devolucion devuelva un importe
           distinto del que se cobro. */
        INSERT INTO @l (codigo_detalle_venta, codigo_producto, descripcion,
                        cantidad, precio_unitario, porcentaje_impuesto, gestiona_stock)
        SELECT vd.codigo_detalle_venta,
               vd.codigo_producto,
               LEFT(ISNULL(p.nombre, N'Producto ' + CAST(vd.codigo_producto AS NVARCHAR(20))), 200),
               j.cantidad,
               vd.precio_unitario,
               vd.porcentaje_impuesto,
               ISNULL(p.gestiona_stock, 0)
        FROM OPENJSON(@lineas)
             WITH (codigo_detalle_venta INT '$.codigo_detalle_venta',
                   cantidad DECIMAL(18,4)   '$.cantidad') j
        JOIN dbo.Ventas_Detalle vd ON vd.codigo_detalle_venta = j.codigo_detalle_venta
        LEFT JOIN dbo.productos p  ON p.codigo_producto = vd.codigo_producto
        WHERE j.cantidad > 0;

        IF NOT EXISTS (SELECT 1 FROM @l)
            THROW 50001, N'No hay ninguna linea para devolver.', 1;

        /* Las lineas tienen que ser DE ESA venta. */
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

        /* Ver nota C. */
        SELECT TOP 1 @msg = N'De ' + l.descripcion + N' se pueden devolver '
                          + FORMAT(dbo.DevolubleDeLineaVenta(l.codigo_detalle_venta), 'G29')
                          + N' y se están devolviendo ' + FORMAT(l.cantidad, 'G29') + N'.'
        FROM @l l
        WHERE l.cantidad > ISNULL(dbo.DevolubleDeLineaVenta(l.codigo_detalle_venta), 0);
        IF @msg IS NOT NULL THROW 50001, @msg, 1;
    END
    ELSE
    BEGIN
        INSERT INTO @l (descripcion, cantidad, precio_unitario, porcentaje_impuesto, gestiona_stock)
        SELECT NULLIF(LTRIM(RTRIM(j.descripcion)), ''),
               1,
               j.importe,
               ISNULL(j.porcentaje_impuesto, 0),
               0
        FROM OPENJSON(@lineas)
             WITH (descripcion VARCHAR(200)          '$.descripcion',
                   importe DECIMAL(18,4)            '$.importe',
                   porcentaje_impuesto DECIMAL(5,2) '$.porcentaje_impuesto') j
        WHERE j.importe > 0;

        DELETE FROM @l WHERE descripcion IS NULL;

        IF NOT EXISTS (SELECT 1 FROM @l)
            THROW 50001, N'La nota necesita al menos un concepto con importe.', 1;

        IF EXISTS (SELECT 1 FROM @l WHERE porcentaje_impuesto < 0 OR porcentaje_impuesto > 99)
            THROW 50001, N'Un porcentaje de IVA tiene que estar entre 0 y 99.', 1;
    END

    /* ---- los totales, calculados ACA ---- */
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

    /* Una nota de credito por mas que la venta deja al cliente con saldo a
       favor que nadie le debe. */
    IF @clase = 'CREDITO' AND @codigo_venta IS NOT NULL
    BEGIN
        DECLARE @ya DECIMAL(18,2) = dbo.AcreditadoDeVenta(@codigo_venta);

        IF @ya + @total > @v_total
        BEGIN
            SET @msg = N'La venta es de ' + FORMAT(@v_total, 'N0', 'es-PY')
                     + CASE WHEN @ya > 0 THEN N' y ya tiene acreditado ' + FORMAT(@ya, 'N0', 'es-PY') ELSE N'' END
                     + N': no se puede acreditar ' + FORMAT(@total, 'N0', 'es-PY') + N' mas.';
            THROW 50001, @msg, 1;
        END
    END

    /* ---------------------------------------------------------------------
       EL NUMERO FISCAL

       Se pide por parametros de salida, no capturando el conjunto de
       resultados: ese procedimiento usa UPDATE ... OUTPUT INTO adentro y
       envolverlo en un INSERT ... EXEC es justo lo que SQL Server no admite.

       Si el timbrado esta vencido, agotado o no esta cargado, ese
       procedimiento tira el error y no se emite nada.
       --------------------------------------------------------------------- */
    DECLARE @tipo_comp VARCHAR(20) =
        CASE WHEN @clase = 'CREDITO' THEN 'NOTA_CREDITO' ELSE 'NOTA_DEBITO' END;

    DECLARE @codigo_nota INT, @numero_nota VARCHAR(20), @timb VARCHAR(20), @ct INT = @codigo_timbrado;

    BEGIN TRY
        BEGIN TRANSACTION;

        EXEC dbo.SiguienteNumeroComprobante
             @tipo_comprobante  = @tipo_comp,
             @codigo_timbrado   = @ct           OUTPUT,
             @fecha             = @fecha,
             @numero_formateado = @numero_nota  OUTPUT,
             @numero_timbrado   = @timb         OUTPUT;

        IF @numero_nota IS NULL
            THROW 50001, N'No se pudo tomar el numero del comprobante.', 1;

        INSERT INTO dbo.Notas_Venta
            (numero_nota, codigo_timbrado, numero_timbrado, clase, motivo, fecha,
             codclie, codigo_venta, codigo_almacen, afecta_stock,
             total_exento, total_iva, total, observacion, codusu, fecha_alta)
        VALUES
            (@numero_nota, @ct, @timb, @clase, @motivo, @fecha,
             @codclie, @codigo_venta, CASE WHEN @afecta = 1 THEN @codigo_almacen END, @afecta,
             @total_exe, @total_iva, @total,
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_nota = SCOPE_IDENTITY();

        INSERT INTO dbo.Notas_Venta_Detalle
            (codigo_nota, codigo_detalle_venta, codigo_producto, descripcion,
             cantidad, precio_unitario, porcentaje_impuesto, total_linea, iva_linea)
        SELECT @codigo_nota, l.codigo_detalle_venta, l.codigo_producto, l.descripcion,
               l.cantidad, l.precio_unitario, l.porcentaje_impuesto, l.total_linea, l.iva_linea
        FROM @l l ORDER BY l.orden;

        /* -----------------------------------------------------------------
           EL STOCK  -  ver notas A, B y D

           Para cada producto que vuelve, se recorren los movimientos de la
           venta DEL ULTIMO AL PRIMERO y se devuelve a cada lote lo que
           salio de ahi, descontando lo que ya volvio con notas anteriores.
           ----------------------------------------------------------------- */
        IF @afecta = 1
        BEGIN
            DECLARE @nv VARCHAR(20) = (SELECT numero_venta FROM dbo.Ventas WHERE codigo_venta = @codigo_venta);
            DECLARE @prod INT, @falta DECIMAL(18,4);

            DECLARE cur_p CURSOR LOCAL FAST_FORWARD FOR
                SELECT l.codigo_producto, SUM(l.cantidad)
                FROM @l l
                WHERE l.codigo_producto IS NOT NULL AND l.gestiona_stock = 1
                GROUP BY l.codigo_producto;

            OPEN cur_p;
            FETCH NEXT FROM cur_p INTO @prod, @falta;
            WHILE @@FETCH_STATUS = 0
            BEGIN
                DECLARE @lote INT, @salio DECIMAL(18,4), @vuelto DECIMAL(18,4),
                        @disp DECIMAL(18,4), @pone DECIMAL(18,4), @alm_mov INT, @mov INT;

                DECLARE cur_m CURSOR LOCAL FAST_FORWARD FOR
                    SELECT m.Codigo_lote, m.codigo_almacen, SUM(-m.cantidad) AS salio
                    FROM dbo.Movimientos_Stock m
                    WHERE m.origen = 'VENTA' AND m.tipo = 'VENTA'
                      AND m.codigo_origen = @codigo_venta
                      AND m.codigo_producto = @prod
                    GROUP BY m.Codigo_lote, m.codigo_almacen
                    /* Del ultimo al primero: se devuelve primero lo que
                       salio ultimo, que es lo que el cliente se llevo
                       encima. */
                    ORDER BY MAX(m.codigo_movimiento) DESC;

                OPEN cur_m;
                FETCH NEXT FROM cur_m INTO @lote, @alm_mov, @salio;
                WHILE @@FETCH_STATUS = 0 AND @falta > 0
                BEGIN
                    /* Lo que ya volvio de ESE lote por notas anteriores de
                       esta misma venta. */
                    SET @vuelto = ISNULL((
                        SELECT SUM(x.cantidad)
                        FROM dbo.Movimientos_Stock x
                        WHERE x.origen = 'NOTA_CREDITO'
                          AND x.codigo_producto = @prod
                          AND x.codigo_almacen  = @alm_mov
                          AND ISNULL(x.Codigo_lote, -1) = ISNULL(@lote, -1)
                          AND x.codigo_origen IN (
                              SELECT n.codigo_nota FROM dbo.Notas_Venta n
                              WHERE n.codigo_venta = @codigo_venta
                                AND n.motivo = 'DEVOLUCION'
                                AND n.fecha_baja IS NULL
                                AND n.codigo_nota <> @codigo_nota)), 0);

                    SET @disp = @salio - @vuelto;

                    IF @disp > 0
                    BEGIN
                        SET @pone = CASE WHEN @disp < @falta THEN @disp ELSE @falta END;
                        SET @mov  = NULL;

                        /* Ver nota D: 'ANULA_VENTA' con origen
                           'NOTA_CREDITO'. Sin costo, igual que cualquier
                           vuelta: la salida no habia tocado el costo
                           promedio, asi que la vuelta tampoco. */
                        EXEC dbo.RegistrarMovimiento
                             @UsuarioID         = @UsuarioID,
                             @tipo              = 'ANULA_VENTA',
                             @fecha             = NULL,
                             @codigo_producto   = @prod,
                             @codigo_almacen    = @alm_mov,
                             @Codigo_lote       = @lote,
                             @cantidad          = @pone,
                             @origen            = 'NOTA_CREDITO',
                             @codigo_origen     = @codigo_nota,
                             @numero_documento  = @numero_nota,
                             @observacion       = 'Devolucion del cliente',
                             @codigo_movimiento = @mov OUTPUT;

                        SET @falta = @falta - @pone;
                    END

                    FETCH NEXT FROM cur_m INTO @lote, @alm_mov, @salio;
                END
                CLOSE cur_m; DEALLOCATE cur_m;

                /* Si quedo algo sin ubicar, la cuenta de arriba y los
                   movimientos no coinciden: mejor no guardar nada que dejar
                   stock a medias. */
                IF @falta > 0
                BEGIN
                    SET @msg = N'No se pudo ubicar la devolucion de '
                             + ISNULL((SELECT nombre FROM dbo.productos WHERE codigo_producto = @prod), N'un producto')
                             + N' en los lotes de los que salio. Revisá los movimientos de esa venta.';
                    THROW 50001, @msg, 1;
                END

                FETCH NEXT FROM cur_p INTO @prod, @falta;
            END
            CLOSE cur_p; DEALLOCATE cur_p;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur_m') >= 0 BEGIN CLOSE cur_m; DEALLOCATE cur_m; END
        IF CURSOR_STATUS('local','cur_p') >= 0 BEGIN CLOSE cur_p; DEALLOCATE cur_p; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT n.codigo_nota, n.numero_nota, n.clase, n.motivo, n.total, n.afecta_stock
    FROM dbo.Notas_Venta n WHERE n.codigo_nota = @codigo_nota;
END;
GO


/* =========================================================================
   5. ANULAR LA NOTA

   Si habia devuelto mercaderia, la mercaderia vuelve a salir: por el mismo
   deposito y el mismo lote, leyendo los movimientos de la nota. Ver nota E:
   la nota no se edita, se anula.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.AnularNotaVenta
    @UsuarioID   INT,
    @codigo_nota INT,
    @motivo      VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @numero VARCHAR(20), @afecta BIT, @baja DATETIME;

    SELECT @numero = numero_nota, @afecta = afecta_stock, @baja = fecha_baja
    FROM dbo.Notas_Venta WHERE codigo_nota = @codigo_nota;

    IF @numero IS NULL AND NOT EXISTS (SELECT 1 FROM dbo.Notas_Venta WHERE codigo_nota = @codigo_nota)
        THROW 50001, N'La nota no existe.', 1;

    IF @baja IS NOT NULL
        THROW 50001, N'La nota ya estaba anulada.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Notas_Venta
        SET fecha_baja       = GETDATE(),
            usuario_baja     = @UsuarioID,
            motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
        WHERE codigo_nota = @codigo_nota;

        IF @afecta = 1
        BEGIN
            DECLARE @prod INT, @alm INT, @lote INT, @cant DECIMAL(18,4), @neg DECIMAL(18,4);

            DECLARE cur_a CURSOR LOCAL FAST_FORWARD FOR
                SELECT m.codigo_producto, m.codigo_almacen, m.Codigo_lote, m.cantidad
                FROM dbo.Movimientos_Stock m
                WHERE m.origen = 'NOTA_CREDITO' AND m.tipo = 'ANULA_VENTA'
                  AND m.codigo_origen = @codigo_nota
                ORDER BY m.codigo_movimiento;

            OPEN cur_a;
            FETCH NEXT FROM cur_a INTO @prod, @alm, @lote, @cant;
            WHILE @@FETCH_STATUS = 0
            BEGIN
                SET @neg = -@cant;   -- la entrada fue positiva; sale negativa

                /* 'VENTA' es el tipo de salida que el motor acepta; el
                   origen dice de verdad que es esto. Ver nota D. */
                EXEC dbo.RegistrarMovimiento
                     @UsuarioID        = @UsuarioID,
                     @tipo             = 'VENTA',
                     @fecha            = NULL,
                     @codigo_producto  = @prod,
                     @codigo_almacen   = @alm,
                     @Codigo_lote      = @lote,
                     @cantidad         = @neg,
                     @origen           = 'ANULA_NOTA_CREDITO',
                     @codigo_origen    = @codigo_nota,
                     @numero_documento = @numero,
                     @observacion      = 'Se anulo la nota de credito';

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

    SELECT @codigo_nota AS codigo_nota, @numero AS numero_nota;
END;
GO


/* =========================================================================
   6. LEER
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_notas_venta
    @clase   VARCHAR(8)  = NULL,
    @motivo  VARCHAR(20) = NULL,
    @codclie INT         = NULL,
    @desde   DATE        = NULL,
    @hasta   DATE        = NULL,
    @texto   VARCHAR(80) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    SELECT n.codigo_nota, n.numero_nota, n.numero_timbrado, n.clase, n.motivo, n.fecha,
           n.codclie, c.nomclie, c.documento,
           n.codigo_venta, v.numero_venta, v.fecha AS fecha_venta, v.total AS total_venta,
           n.codigo_almacen, a.nombre_almacen AS deposito,
           n.total_exento, n.total_iva, n.total, n.observacion,
           /* La palabra, no solo el color. */
           CASE WHEN n.afecta_stock = 1 THEN 'VOLVIO AL DEPOSITO' ELSE 'SOLO IMPORTE' END AS toca_stock,
           (SELECT COUNT(*) FROM dbo.Notas_Venta_Detalle d WHERE d.codigo_nota = n.codigo_nota) AS lineas,
           u.nomusu AS emitida_por, n.fecha_alta
    FROM dbo.Notas_Venta n
    LEFT JOIN dbo.Clientes  c ON c.codclie = n.codclie
    LEFT JOIN dbo.Ventas    v ON v.codigo_venta = n.codigo_venta
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = n.codigo_almacen
    LEFT JOIN dbo.Usuarios  u ON u.codusu = n.codusu
    WHERE n.fecha_baja IS NULL
      AND (@clase  IS NULL OR @clase  = '' OR n.clase  = @clase)
      AND (@motivo IS NULL OR @motivo = '' OR n.motivo = @motivo)
      AND (@codclie IS NULL OR n.codclie = @codclie)
      AND (@desde IS NULL OR n.fecha >= @desde)
      AND (@hasta IS NULL OR n.fecha <= @hasta)
      AND (@t IS NULL OR n.numero_nota LIKE @t OR c.nomclie LIKE @t
                      OR v.numero_venta LIKE @t OR n.observacion LIKE @t)
    ORDER BY n.fecha DESC, n.codigo_nota DESC;
END;
GO


/* Una nota completa, para verla o imprimirla. Tres conjuntos: los datos de
   la clinica, la cabecera y el detalle. */
CREATE OR ALTER PROCEDURE dbo.buscar_nota_venta
    @numero_nota VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cn INT = (SELECT TOP 1 codigo_nota FROM dbo.Notas_Venta
                       WHERE numero_nota = @numero_nota ORDER BY codigo_nota);

    SELECT dbo.ObtenerConfiguracion('clinica_nombre',    'VETERINARIA') AS clinica_nombre,
           dbo.ObtenerConfiguracion('clinica_ruc',       '')            AS clinica_ruc,
           dbo.ObtenerConfiguracion('clinica_direccion', '')            AS clinica_direccion,
           dbo.ObtenerConfiguracion('clinica_telefono',  '')            AS clinica_telefono,
           dbo.ObtenerConfiguracion('clinica_ciudad',    '')            AS clinica_ciudad,
           dbo.ObtenerConfiguracion('clinica_pie',       '')            AS clinica_pie;

    SELECT n.codigo_nota, n.numero_nota, n.numero_timbrado, n.clase, n.motivo, n.fecha,
           t.vigencia_desde AS timbrado_desde, t.vigencia_hasta AS timbrado_hasta,
           n.codclie, c.nomclie, c.documento, c.direclie, c.telclie,
           n.codigo_venta, v.numero_venta, v.fecha AS fecha_venta,
           n.codigo_almacen, a.nombre_almacen AS deposito,
           n.total_exento, n.total_iva, n.total, n.observacion, n.afecta_stock,
           u.nomusu AS emitida_por, n.fecha_alta,
           n.fecha_baja, n.motivo_anulacion,
           CASE WHEN n.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulada
    FROM dbo.Notas_Venta n
    LEFT JOIN dbo.Clientes  c ON c.codclie = n.codclie
    LEFT JOIN dbo.Ventas    v ON v.codigo_venta = n.codigo_venta
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = n.codigo_almacen
    LEFT JOIN dbo.Usuarios  u ON u.codusu = n.codusu
    LEFT JOIN dbo.Timbrados t ON t.codigo_timbrado = n.codigo_timbrado
    WHERE n.codigo_nota = @cn;

    SELECT d.codigo_detalle_nota, d.codigo_detalle_venta, d.codigo_producto,
           d.descripcion, d.cantidad, d.precio_unitario, d.porcentaje_impuesto,
           d.total_linea, d.iva_linea, um.nombre_unidad
    FROM dbo.Notas_Venta_Detalle d
    LEFT JOIN dbo.productos p      ON p.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    WHERE d.codigo_nota = @cn
    ORDER BY d.codigo_detalle_nota;
END;
GO


/* Lo que hace falta para armar una nota sobre una venta: la venta, sus
   lineas y cuanto queda por devolver de cada una. */
CREATE OR ALTER PROCEDURE dbo.datos_para_nota_venta
    @numero_venta VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cv INT = (SELECT TOP 1 codigo_venta FROM dbo.Ventas
                       WHERE numero_venta = @numero_venta ORDER BY codigo_venta);

    SELECT v.codigo_venta, v.numero_venta, v.fecha, v.total, v.total_iva, v.total_exento,
           v.codclie, c.nomclie, c.documento, c.direclie, c.telclie,
           v.codigo_almacen, a.nombre_almacen AS deposito,
           v.codmasc, m.nommasc,
           dbo.AcreditadoDeVenta(v.codigo_venta) AS ya_acreditado,
           v.total - dbo.AcreditadoDeVenta(v.codigo_venta) AS acreditable,
           CASE WHEN v.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulada
    FROM dbo.Ventas v
    LEFT JOIN dbo.Clientes  c ON c.codclie = v.codclie
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = v.codigo_almacen
    LEFT JOIN dbo.Mascotas  m ON m.codmasc = v.codmasc
    WHERE v.codigo_venta = @cv;

    SELECT vd.codigo_detalle_venta, vd.codigo_producto, p.nombre AS producto,
           um.nombre_unidad, vd.cantidad, vd.precio_unitario, vd.descuento,
           vd.porcentaje_impuesto, vd.total_linea, vd.iva_linea,
           ISNULL(p.gestiona_stock, 0) AS gestiona_stock,
           ISNULL(dbo.DevolubleDeLineaVenta(vd.codigo_detalle_venta), 0) AS devoluble
    FROM dbo.Ventas_Detalle vd
    LEFT JOIN dbo.productos p      ON p.codigo_producto = vd.codigo_producto
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    WHERE vd.codigo_venta = @cv
    ORDER BY vd.codigo_detalle_venta;

    /* Las notas que ya tiene, para no emitir la misma dos veces. */
    SELECT n.codigo_nota, n.numero_nota, n.clase, n.motivo, n.fecha, n.total
    FROM dbo.Notas_Venta n
    WHERE n.codigo_venta = @cv AND n.fecha_baja IS NULL
    ORDER BY n.fecha DESC, n.codigo_nota DESC;
END;
GO


/* Buscar una venta para emitirle una nota. */
CREATE OR ALTER PROCEDURE dbo.buscar_ventas_para_nota
    @texto VARCHAR(80) = NULL,
    @dias  INT         = 180
AS
BEGIN
    SET NOCOUNT ON;
    SET @dias = ISNULL(NULLIF(@dias, 0), 180);

    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    SELECT TOP 25
           v.codigo_venta, v.numero_venta, v.fecha, v.total,
           v.codclie, c.nomclie, c.documento,
           dbo.AcreditadoDeVenta(v.codigo_venta) AS ya_acreditado,
           v.total - dbo.AcreditadoDeVenta(v.codigo_venta) AS acreditable
    FROM dbo.Ventas v
    LEFT JOIN dbo.Clientes c ON c.codclie = v.codclie
    WHERE v.fecha_baja IS NULL
      AND v.fecha >= DATEADD(DAY, -@dias, GETDATE())
      AND (@t IS NULL OR v.numero_venta LIKE @t OR c.nomclie LIKE @t OR c.documento LIKE @t)
    ORDER BY v.fecha DESC, v.codigo_venta DESC;
END;
GO


/* =========================================================================
   7. AnularVenta CON EL CONTROL DE LAS NOTAS

   ATENCION: esto REEMPLAZA dbo.AnularVenta. Es el mismo procedimiento que ya
   estaba, con una sola comprobacion agregada al principio -la de la nota F
   del encabezado-. El resto es identico, linea por linea.

   Por que hace falta: AnularVenta devuelve al stock TODO lo que salio,
   leyendo los movimientos originales. Si una parte ya volvio con una nota de
   credito, volveria dos veces y el deposito quedaria con mercaderia que no
   existe.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.AnularVenta
    @UsuarioID    INT,
    @codigo_venta INT,
    @motivo       VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500), @numero VARCHAR(20), @baja DATETIME, @almacen INT;

    SELECT @numero = numero_venta, @baja = fecha_baja, @almacen = codigo_almacen
    FROM dbo.Ventas WHERE codigo_venta = @codigo_venta;

    IF @numero IS NULL AND NOT EXISTS (SELECT 1 FROM dbo.Ventas WHERE codigo_venta = @codigo_venta)
        THROW 50001, N'La venta no existe.', 1;

    IF @baja IS NOT NULL
        THROW 50001, N'La venta ya estaba anulada.', 1;

    /* ---- LO UNICO NUEVO: ver la nota F del encabezado ---- */
    IF EXISTS (SELECT 1 FROM dbo.Notas_Venta n
               WHERE n.codigo_venta = @codigo_venta AND n.fecha_baja IS NULL)
    BEGIN
        SET @msg = N'Esa venta tiene notas vivas ('
                 + ISNULL(STUFF((SELECT N', ' + n.numero_nota
                                 FROM dbo.Notas_Venta n
                                 WHERE n.codigo_venta = @codigo_venta AND n.fecha_baja IS NULL
                                 ORDER BY n.codigo_nota
                                 FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'')
                 + N'). Anulá primero las notas y despues la venta.';
        THROW 50001, @msg, 1;
    END
    /* ---- fin de lo nuevo ---- */

    DECLARE @devueltos INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* Cada movimiento de esta venta, al revés. La cantidad original es
           NEGATIVA (era una salida), asi que -cantidad es positiva. */
        DECLARE @prod INT, @lote INT, @cant DECIMAL(18,4), @costo DECIMAL(18,4), @alm INT;
        DECLARE @mov INT;

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT m.codigo_producto, m.Codigo_lote, -m.cantidad, m.costo_unitario, m.codigo_almacen
            FROM dbo.Movimientos_Stock m
            WHERE m.origen = 'VENTA' AND m.codigo_origen = @codigo_venta AND m.tipo = 'VENTA';

        OPEN cur;
        FETCH NEXT FROM cur INTO @prod, @lote, @cant, @costo, @alm;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @mov = NULL;

            EXEC dbo.RegistrarMovimiento
                 @UsuarioID        = @UsuarioID,
                 @tipo             = 'ANULA_VENTA',
                 @fecha            = NULL,
                 @codigo_producto  = @prod,
                 @codigo_almacen   = @alm,
                 @Codigo_lote      = @lote,
                 @cantidad         = @cant,
                 @origen           = 'ANULA_VENTA',
                 @codigo_origen    = @codigo_venta,
                 @numero_documento = @numero,
                 @observacion      = @motivo,
                 @codigo_movimiento = @mov OUTPUT;

            SET @devueltos = @devueltos + 1;
            FETCH NEXT FROM cur INTO @prod, @lote, @cant, @costo, @alm;
        END
        CLOSE cur; DEALLOCATE cur;

        UPDATE dbo.Ventas
        SET fecha_baja       = GETDATE(),
            usuario_baja     = @UsuarioID,
            motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
        WHERE codigo_venta = @codigo_venta;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur') >= 0 BEGIN CLOSE cur; DEALLOCATE cur; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_venta AS codigo_venta, @numero AS numero_venta,
           @devueltos AS movimientos_devueltos;
END;
GO


/* =========================================================================
   8. EL MENU  -  modulo 3 = Ventas
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 3 AND url_menu = '../notas_venta/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (3, 'Notas de Credito y Debito', 'Devoluciones y ajustes a clientes', '../notas_venta/');
GO

;WITH sn(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 3 AND url_menu = '../notas_venta/'
),
roles_n(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol IN ('Empleado','Cajero')
),
permisos_n(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_n r CROSS JOIN sn s CROSS JOIN permisos_n p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos de Notas de Venta al dia.';
GO


/* =========================================================================
   9. COMPROBACION
   ========================================================================= */
DECLARE @faltan NVARCHAR(800) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Notas_Venta'), ('dbo.Notas_Venta_Detalle'),
             ('dbo.DevolubleDeLineaVenta'), ('dbo.AcreditadoDeVenta'),
             ('dbo.GuardarNotaVenta'), ('dbo.AnularNotaVenta'),
             ('dbo.buscar_notas_venta'), ('dbo.buscar_nota_venta'),
             ('dbo.datos_para_nota_venta'), ('dbo.buscar_ventas_para_nota'),
             ('dbo.AnularVenta')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan + N'-- busca el error mas arriba en la pestana Messages.';
    THROW 50001, @faltan, 1;
END

/* AnularVenta se reemplazo: si el control de las notas no quedo, la
   anulacion de una venta con devoluciones devolveria el stock dos veces. */
IF NOT EXISTS (SELECT 1 FROM sys.sql_modules
               WHERE object_id = OBJECT_ID('dbo.AnularVenta')
                 AND definition LIKE '%Notas_Venta%')
    THROW 50001, N'dbo.AnularVenta quedo con la version vieja, sin el control de las notas. Volvé a correr el lote 7 de este script.', 1;

PRINT 'Notas de venta: 2 tablas, 2 funciones y 7 procedimientos al dia (AnularVenta reemplazado).';
GO


/* =========================================================================
   10. PENDIENTES CONSCIENTES

   - HAY QUE CARGAR LOS TIMBRADOS de NOTA_CREDITO y NOTA_DEBITO antes de
     emitir la primera nota. Se hace en Configuracion > Timbrados.

   - LA NOTA NO DEVUELVE PLATA. Baja lo que el cliente debe, pero la venta en
     este sistema se cobra entera en el acto (GuardarVenta exige que los
     pagos den exacto), asi que una nota de credito no tiene un saldo de
     cliente contra el que aplicarse: el reintegro es plata fisica de la
     caja. El dia que haya cuenta corriente de clientes, la nota se aplica
     igual que un pago de proveedor se aplica a una factura.

   - EL TIPO DE MOVIMIENTO ES PRESTADO. Ver nota D: la devolucion entra como
     'ANULA_VENTA' con origen 'NOTA_CREDITO'. Cualquier informe de stock
     tiene que agrupar por tipo Y origen, no por tipo solo -que ya era asi
     antes de esto-. Si algun dia se quiere un tipo propio
     ('DEVOLUCION_VENTA'), hay que tocar la lista de @entradas / @salidas
     adentro de dbo.RegistrarMovimiento y reemplazar ese procedimiento
     entero: son 11.873 caracteres y es el corazon del stock, asi que
     conviene hacerlo solo, en su propio script, y probarlo aparte.

   - NO HAY LIBRO DE VENTAS NI DE IVA. Las notas guardan total, IVA y exento,
     que es lo que hace falta para armarlo, pero el informe no esta.

   - LA VENTA SIGUE SIN TIMBRADO: ver los pendientes de comprobantes.sql.
   ========================================================================= */
