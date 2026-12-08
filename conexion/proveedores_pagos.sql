/* =========================================================================
   proveedores_pagos.sql   -   2026-09-27

   CUENTAS POR PAGAR: la factura del proveedor y los pagos contra ella.

   ORDEN DE EJECUCION (despues de todos los anteriores):
     ... -> ventas.sql -> ESTE.
   Necesita: dbo.Proveedores, dbo.Compras, dbo.Detalles_Compras,
   dbo.Recepciones_Mercaderia, dbo.Detalles_Recepcion, dbo.tipo_pagos,
   dbo.tipo_de_monedas, dbo.Usuarios.

   LO QUE DECIDIO MARCO (2026-09-27)
     - LA FACTURA SE CARGA A MANO Y TAMBIEN SE PUEDE TRAER DE LAS
       RECEPCIONES. Las dos cosas terminan en el mismo lugar: una factura
       con su numero, su fecha y su vencimiento, opcionalmente enganchada a
       una o varias recepciones.
     - PAGOS PARCIALES: una factura puede recibir varios pagos hasta quedar
       en cero.
     - UN PAGO SE REPARTE ENTRE VARIAS FACTURAS: una transferencia de
       5.000.000 aplicada a tres facturas es UN pago con tres aplicaciones.

   POR QUE NO HAY UN TRIGGER QUE GENERE LA DEUDA AL RECIBIR

   Se penso y se descarto. Una deuda creada sola al recibir mercaderia no
   tiene numero de factura ni timbrado -todavia no llego el papel-, y el
   monto de la factura muchas veces no es el de la recepcion: el proveedor
   junta dos entregas en una factura, o cobra el flete aparte. Un trigger
   dejaria deudas fantasma que despues hay que conciliar a mano, que es
   justo el trabajo que este modulo tiene que evitar.

   En su lugar: la pantalla de factura tiene un boton "traer de una
   recepcion" que lista las recepciones de ese proveedor que todavia no
   estan en ninguna factura, con su valor calculado, y llena el total. Y
   dbo.buscar_recepciones_sin_factura es ademas el aviso de lo que falta
   facturar, asi que no se escapa nada.

   EL SALDO NO SE GUARDA, SE CALCULA

   dbo.SaldoFacturaProveedor = total - lo aplicado por pagos no anulados.
   Guardar el saldo en una columna obliga a mantenerlo al dia en cada alta,
   baja y anulacion, y basta un camino que se olvide de actualizarlo para
   que la deuda que muestra el sistema deje de ser la real. Calculado no
   puede desincronizarse.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. CATALOGO DE FORMAS DE PAGO

   dbo.tipo_pagos tiene tres filas de prueba y nada mas. Se dan de baja las
   que no referencia nadie y se siembran las de verdad.

   Es el espejo de tipo_cobros: desde la veterinaria una compra se PAGA y
   una venta se COBRA, y son dos catalogos distintos porque no coinciden
   (a un proveedor se le paga con cheque; un cliente no paga con cheque).
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM sys.columns
               WHERE object_id = OBJECT_ID('dbo.tipo_pagos') AND name = 'fecha_baja')
    ALTER TABLE dbo.tipo_pagos ADD fecha_baja DATETIME NULL;
GO

/* 'prueba' y 'prueba2' salen de circulacion. No se borran: si alguna vez
   quedaron referenciadas en algun lado, borrarlas rompe esa referencia. */
UPDATE dbo.tipo_pagos
SET fecha_baja = GETDATE()
WHERE fecha_baja IS NULL
  AND nombre_tipo_pago IN ('prueba', 'prueba2');
GO

INSERT INTO dbo.tipo_pagos (nombre_tipo_pago, codesta)
SELECT n.nombre, (SELECT TOP 1 codesta FROM dbo.estados WHERE nomesta = 'Activo')
FROM (VALUES ('EFECTIVO'), ('TRANSFERENCIA'), ('CHEQUE'),
             ('DEBITO AUTOMATICO'), ('TARJETA DE CREDITO')) n(nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.tipo_pagos t WHERE t.nombre_tipo_pago = n.nombre);
GO

PRINT 'dbo.tipo_pagos sembrado.';
GO


/* =========================================================================
   2. LA FACTURA DEL PROVEEDOR

   numero_factura es el numero DEL PROVEEDOR, el que esta impreso en el
   papel. No lo genera el sistema: es la referencia con la que se reclama y
   se concilia. Por eso el unico es (proveedor, numero): un proveedor no
   emite dos veces la misma factura, y cargarla dos veces es la forma mas
   comun de inflar la deuda sin darse cuenta.
   ========================================================================= */
IF OBJECT_ID('dbo.Facturas_Proveedor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Facturas_Proveedor (
        codigo_factura          INT IDENTITY(1,1) NOT NULL,
        codprov                 INT           NOT NULL,
        numero_factura          VARCHAR(30)   NOT NULL,
        timbrado                VARCHAR(20)   NULL,
        fecha                   DATE          NOT NULL,
        fecha_vencimiento       DATE          NULL,   -- NULL = contado
        codigo_tipo_de_monedas  INT           NOT NULL,
        total                   DECIMAL(18,2) NOT NULL,
        total_iva               DECIMAL(18,2) NOT NULL CONSTRAINT DF_FactProv_iva DEFAULT (0),
        total_exento            DECIMAL(18,2) NOT NULL CONSTRAINT DF_FactProv_exe DEFAULT (0),
        origen                  VARCHAR(15)   NOT NULL CONSTRAINT DF_FactProv_origen DEFAULT ('MANUAL'),
        observacion             VARCHAR(255)  NULL,

        codusu                  INT           NOT NULL,
        fecha_alta              DATETIME      NOT NULL CONSTRAINT DF_FactProv_alta DEFAULT (GETDATE()),
        fecha_modificacion      DATETIME      NULL,
        usuario_modificacion    INT           NULL,
        fecha_baja              DATETIME      NULL,
        usuario_baja            INT           NULL,
        motivo_anulacion        VARCHAR(255)  NULL,

        CONSTRAINT PK_Facturas_Proveedor PRIMARY KEY (codigo_factura),
        CONSTRAINT FK_FactProv_Proveedor FOREIGN KEY (codprov) REFERENCES dbo.Proveedores (codprov),
        CONSTRAINT FK_FactProv_Moneda    FOREIGN KEY (codigo_tipo_de_monedas)
                                         REFERENCES dbo.tipo_de_monedas (codigo_tipo_de_monedas),
        CONSTRAINT FK_FactProv_Usuario   FOREIGN KEY (codusu) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_FactProv_total  CHECK (total > 0),
        CONSTRAINT CK_FactProv_origen CHECK (origen IN ('MANUAL', 'RECEPCION'))
    );
    PRINT 'dbo.Facturas_Proveedor creada.';
END
GO

/* Unico FILTRADO: la misma factura anulada y vuelta a cargar tiene que
   poder existir, asi que solo se controlan las vivas. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'UX_FactProv_prov_numero' AND object_id = OBJECT_ID('dbo.Facturas_Proveedor'))
    CREATE UNIQUE INDEX UX_FactProv_prov_numero
        ON dbo.Facturas_Proveedor (codprov, numero_factura)
        WHERE fecha_baja IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'IX_FactProv_vencimiento' AND object_id = OBJECT_ID('dbo.Facturas_Proveedor'))
    CREATE INDEX IX_FactProv_vencimiento ON dbo.Facturas_Proveedor (fecha_vencimiento)
        INCLUDE (codprov, total) WHERE fecha_baja IS NULL;
GO


/* =========================================================================
   3. QUE RECEPCIONES CUBRE LA FACTURA

   N a N a proposito: una factura puede cubrir varias entregas, y una
   entrega muy grande puede venir facturada en partes. Forzar 1 a 1 obliga
   a inventar facturas que no existen.

   El vinculo es informativo -sirve para rastrear y para saber que falta
   facturar-, no define el monto: el monto es el del papel.
   ========================================================================= */
IF OBJECT_ID('dbo.Facturas_Proveedor_Recepcion', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Facturas_Proveedor_Recepcion (
        codigo_factura   INT NOT NULL,
        codigo_recepcion INT NOT NULL,

        CONSTRAINT PK_FactProvRec PRIMARY KEY (codigo_factura, codigo_recepcion),
        CONSTRAINT FK_FactProvRec_Factura FOREIGN KEY (codigo_factura)
            REFERENCES dbo.Facturas_Proveedor (codigo_factura),
        CONSTRAINT FK_FactProvRec_Recepcion FOREIGN KEY (codigo_recepcion)
            REFERENCES dbo.Recepciones_Mercaderia (codigo_recepcion)
    );
    PRINT 'dbo.Facturas_Proveedor_Recepcion creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'IX_FactProvRec_recepcion' AND object_id = OBJECT_ID('dbo.Facturas_Proveedor_Recepcion'))
    CREATE INDEX IX_FactProvRec_recepcion ON dbo.Facturas_Proveedor_Recepcion (codigo_recepcion);
GO


/* =========================================================================
   4. EL PAGO

   Un pago es UNA salida de plata: una transferencia, un cheque, un sobre
   con efectivo. Tiene UN proveedor y UNA moneda, y por dentro se reparte
   entre las facturas que cubre.

   El importe NO se carga a mano: es la suma de las aplicaciones, y lo
   calcula el procedimiento. Un importe escrito aparte de las aplicaciones
   es un numero que puede no coincidir con lo que realmente se imputo, y
   entonces la deuda del proveedor deja de cuadrar con la plata que salio.
   ========================================================================= */
IF OBJECT_ID('dbo.Pagos_Proveedor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Pagos_Proveedor (
        codigo_pago             INT IDENTITY(1,1) NOT NULL,
        numero_pago             VARCHAR(20)   NULL,     -- 'PAG-000001', lo pone el sistema
        fecha                   DATETIME      NOT NULL,
        codprov                 INT           NOT NULL,
        codigo_tipo_pago        INT           NOT NULL,
        codigo_tipo_de_monedas  INT           NOT NULL,
        importe                 DECIMAL(18,2) NOT NULL,
        referencia              VARCHAR(60)   NULL,     -- nro de transferencia, de cheque...
        observacion             VARCHAR(255)  NULL,

        codusu                  INT           NOT NULL,
        fecha_alta              DATETIME      NOT NULL CONSTRAINT DF_PagoProv_alta DEFAULT (GETDATE()),
        fecha_baja              DATETIME      NULL,
        usuario_baja            INT           NULL,
        motivo_anulacion        VARCHAR(255)  NULL,

        CONSTRAINT PK_Pagos_Proveedor PRIMARY KEY (codigo_pago),
        CONSTRAINT FK_PagoProv_Proveedor FOREIGN KEY (codprov) REFERENCES dbo.Proveedores (codprov),
        CONSTRAINT FK_PagoProv_Tipo      FOREIGN KEY (codigo_tipo_pago)
                                         REFERENCES dbo.tipo_pagos (codigo_tipo_pago),
        CONSTRAINT FK_PagoProv_Moneda    FOREIGN KEY (codigo_tipo_de_monedas)
                                         REFERENCES dbo.tipo_de_monedas (codigo_tipo_de_monedas),
        CONSTRAINT FK_PagoProv_Usuario   FOREIGN KEY (codusu) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_PagoProv_importe CHECK (importe > 0)
    );
    PRINT 'dbo.Pagos_Proveedor creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'UX_PagoProv_numero' AND object_id = OBJECT_ID('dbo.Pagos_Proveedor'))
    CREATE UNIQUE INDEX UX_PagoProv_numero ON dbo.Pagos_Proveedor (numero_pago)
        WHERE numero_pago IS NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'IX_PagoProv_prov_fecha' AND object_id = OBJECT_ID('dbo.Pagos_Proveedor'))
    CREATE INDEX IX_PagoProv_prov_fecha ON dbo.Pagos_Proveedor (codprov, fecha) INCLUDE (importe);
GO


/* =========================================================================
   5. A QUE FACTURAS SE IMPUTO EL PAGO
   ========================================================================= */
IF OBJECT_ID('dbo.Pagos_Proveedor_Detalle', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Pagos_Proveedor_Detalle (
        codigo_aplicacion INT IDENTITY(1,1) NOT NULL,
        codigo_pago       INT           NOT NULL,
        codigo_factura    INT           NOT NULL,
        importe_aplicado  DECIMAL(18,2) NOT NULL,

        CONSTRAINT PK_PagoProvDet PRIMARY KEY (codigo_aplicacion),
        CONSTRAINT FK_PagoProvDet_Pago FOREIGN KEY (codigo_pago)
            REFERENCES dbo.Pagos_Proveedor (codigo_pago),
        CONSTRAINT FK_PagoProvDet_Factura FOREIGN KEY (codigo_factura)
            REFERENCES dbo.Facturas_Proveedor (codigo_factura),
        CONSTRAINT CK_PagoProvDet_importe CHECK (importe_aplicado > 0),
        /* Una factura una sola vez por pago: si se paga dos veces la misma
           en el mismo pago, se suma en una linea. */
        CONSTRAINT UX_PagoProvDet UNIQUE (codigo_pago, codigo_factura)
    );
    PRINT 'dbo.Pagos_Proveedor_Detalle creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'IX_PagoProvDet_factura' AND object_id = OBJECT_ID('dbo.Pagos_Proveedor_Detalle'))
    CREATE INDEX IX_PagoProvDet_factura ON dbo.Pagos_Proveedor_Detalle (codigo_factura)
        INCLUDE (importe_aplicado);
GO


/* =========================================================================
   6. EL SALDO

   Calculado, nunca guardado. Ver la nota del encabezado.

   Un pago ANULADO no cuenta: al anularlo, el saldo de sus facturas vuelve
   solo, sin que nadie tenga que acordarse de recalcular nada.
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

    RETURN @total - @pagado;
END;
GO


/* =========================================================================
   7. GUARDAR LA FACTURA

   @recepciones es un json con los codigos de recepcion que cubre; puede
   venir vacio. Es lo que hace que "a mano" y "traido de una recepcion"
   sean el mismo camino: la pantalla llena el total desde la recepcion, o
   lo escribe el usuario, y el procedimiento es siempre este.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarFacturaProveedor
    @UsuarioID         INT,
    @codigo_factura    INT           = NULL,
    @codprov           INT,
    @numero_factura    VARCHAR(30),
    @timbrado          VARCHAR(20)   = NULL,
    @fecha             DATE,
    @fecha_vencimiento DATE          = NULL,
    @codigo_moneda     INT           = NULL,
    @total             DECIMAL(18,2),
    @total_iva         DECIMAL(18,2) = 0,
    @total_exento      DECIMAL(18,2) = 0,
    @observacion       VARCHAR(255)  = NULL,
    @recepciones       NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);

    SET @numero_factura = LTRIM(RTRIM(@numero_factura));
    SET @codigo_moneda  = ISNULL(@codigo_moneda,
                          TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT));

    IF @numero_factura IS NULL OR @numero_factura = ''
        THROW 50001, N'La factura necesita el numero que viene impreso en el papel.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Proveedores WHERE codprov = @codprov AND fecha_baja IS NULL)
        THROW 50001, N'El proveedor no existe o esta dado de baja.', 1;

    IF @total IS NULL OR @total <= 0
        THROW 50001, N'El total de la factura tiene que ser mayor que cero.', 1;

    IF ISNULL(@total_iva, 0) < 0 OR ISNULL(@total_exento, 0) < 0
        THROW 50001, N'El IVA y el exento no pueden ser negativos.', 1;

    IF ISNULL(@total_iva, 0) > @total
        THROW 50001, N'El IVA no puede ser mayor que el total de la factura.', 1;

    IF @fecha > DATEADD(DAY, 1, CAST(GETDATE() AS DATE))
        THROW 50001, N'La fecha de la factura esta en el futuro.', 1;

    IF @fecha_vencimiento IS NOT NULL AND @fecha_vencimiento < @fecha
        THROW 50001, N'El vencimiento no puede ser anterior a la fecha de la factura.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.tipo_de_monedas WHERE codigo_tipo_de_monedas = @codigo_moneda)
        THROW 50001, N'La moneda elegida no existe.', 1;

    /* El mismo numero, del mismo proveedor, dos veces: es la forma mas
       comun de inflar la deuda. Se avisa con nombre y apellido en vez de
       dejar saltar el indice unico, que saldria como un error crudo. */
    SELECT TOP 1 @msg = N'El proveedor ya tiene cargada la factura ' + numero_factura
                      + N' del ' + CONVERT(VARCHAR(10), fecha, 103) + N'.'
    FROM dbo.Facturas_Proveedor
    WHERE codprov = @codprov AND numero_factura = @numero_factura AND fecha_baja IS NULL
      AND (@codigo_factura IS NULL OR codigo_factura <> @codigo_factura);
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    IF @recepciones IS NOT NULL AND ISJSON(@recepciones) <> 1
        THROW 50001, N'Las recepciones llegaron mal armadas.', 1;

    DECLARE @rec TABLE (codigo_recepcion INT PRIMARY KEY);

    IF @recepciones IS NOT NULL
        INSERT INTO @rec (codigo_recepcion)
        SELECT DISTINCT TRY_CAST(value AS INT) FROM OPENJSON(@recepciones)
        WHERE TRY_CAST(value AS INT) IS NOT NULL;

    /* Una recepcion de OTRO proveedor en esta factura es casi siempre un
       clic equivocado, y deja la trazabilidad mintiendo. */
    SELECT TOP 1 @msg = N'La recepcion ' + ISNULL(rm.numero_rm, CAST(rm.codigo_recepcion AS NVARCHAR(10)))
                      + N' no es de este proveedor.'
    FROM @rec r
    JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = r.codigo_recepcion
    JOIN dbo.Compras c ON c.codigo_compras = rm.codigo_compras
    WHERE c.codprov <> @codprov;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* Una recepcion ya facturada en OTRA factura: se estaria pagando dos
       veces la misma mercaderia. */
    SELECT TOP 1 @msg = N'La recepcion ' + ISNULL(rm.numero_rm, CAST(rm.codigo_recepcion AS NVARCHAR(10)))
                      + N' ya esta en la factura ' + f.numero_factura + N'.'
    FROM @rec r
    JOIN dbo.Facturas_Proveedor_Recepcion fr ON fr.codigo_recepcion = r.codigo_recepcion
    JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = fr.codigo_factura
    JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = r.codigo_recepcion
    WHERE f.fecha_baja IS NULL
      AND (@codigo_factura IS NULL OR f.codigo_factura <> @codigo_factura);
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF ISNULL(@codigo_factura, 0) = 0
        BEGIN
            INSERT INTO dbo.Facturas_Proveedor
                (codprov, numero_factura, timbrado, fecha, fecha_vencimiento,
                 codigo_tipo_de_monedas, total, total_iva, total_exento, origen,
                 observacion, codusu, fecha_alta)
            VALUES
                (@codprov, @numero_factura, NULLIF(LTRIM(RTRIM(@timbrado)), ''), @fecha, @fecha_vencimiento,
                 @codigo_moneda, @total, ISNULL(@total_iva, 0), ISNULL(@total_exento, 0),
                 CASE WHEN EXISTS (SELECT 1 FROM @rec) THEN 'RECEPCION' ELSE 'MANUAL' END,
                 NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

            SET @codigo_factura = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.Facturas_Proveedor
                           WHERE codigo_factura = @codigo_factura AND fecha_baja IS NULL)
                THROW 50001, N'La factura no existe o esta anulada.', 1;

            /* El total no puede quedar por debajo de lo YA PAGADO: dejaria
               un saldo negativo, o sea plata que salio y no se sabe contra
               que. Si la factura estaba mal, se anula y se carga de nuevo. */
            DECLARE @pagado DECIMAL(18,2) =
                ISNULL((SELECT SUM(d.importe_aplicado)
                        FROM dbo.Pagos_Proveedor_Detalle d
                        JOIN dbo.Pagos_Proveedor p ON p.codigo_pago = d.codigo_pago
                        WHERE d.codigo_factura = @codigo_factura AND p.fecha_baja IS NULL), 0);

            IF @total < @pagado
            BEGIN
                SET @msg = N'Esta factura ya tiene pagos por ' + FORMAT(@pagado, 'N2')
                         + N'. No se puede dejar el total en ' + FORMAT(@total, 'N2')
                         + N'. Anula los pagos primero, o anula la factura y cargala de nuevo.';
                THROW 50001, @msg, 1;
            END

            UPDATE dbo.Facturas_Proveedor
            SET codprov                = @codprov,
                numero_factura         = @numero_factura,
                timbrado               = NULLIF(LTRIM(RTRIM(@timbrado)), ''),
                fecha                  = @fecha,
                fecha_vencimiento      = @fecha_vencimiento,
                codigo_tipo_de_monedas = @codigo_moneda,
                total                  = @total,
                total_iva              = ISNULL(@total_iva, 0),
                total_exento           = ISNULL(@total_exento, 0),
                observacion            = NULLIF(LTRIM(RTRIM(@observacion)), ''),
                fecha_modificacion     = GETDATE(),
                usuario_modificacion   = @UsuarioID
            WHERE codigo_factura = @codigo_factura;
        END

        /* Los vinculos se rehacen enteros: es mas simple y mas seguro que
           averiguar cuales se agregaron y cuales se sacaron. */
        DELETE FROM dbo.Facturas_Proveedor_Recepcion WHERE codigo_factura = @codigo_factura;

        INSERT INTO dbo.Facturas_Proveedor_Recepcion (codigo_factura, codigo_recepcion)
        SELECT @codigo_factura, r.codigo_recepcion
        FROM @rec r
        WHERE EXISTS (SELECT 1 FROM dbo.Recepciones_Mercaderia rm
                      WHERE rm.codigo_recepcion = r.codigo_recepcion AND rm.fecha_baja IS NULL);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT f.codigo_factura, f.numero_factura, f.total,
           dbo.SaldoFacturaProveedor(f.codigo_factura) AS saldo
    FROM dbo.Facturas_Proveedor f WHERE f.codigo_factura = @codigo_factura;
END;
GO


/* =========================================================================
   8. ANULAR LA FACTURA

   Baja logica. Con pagos aplicados NO se puede: primero se anulan los
   pagos. Si se permitiera, quedaria plata imputada a una factura que el
   sistema dice que no existe.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.AnularFacturaProveedor
    @UsuarioID      INT,
    @codigo_factura INT,
    @motivo         VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);

    IF NOT EXISTS (SELECT 1 FROM dbo.Facturas_Proveedor
                   WHERE codigo_factura = @codigo_factura AND fecha_baja IS NULL)
        THROW 50001, N'La factura no existe o ya esta anulada.', 1;

    SELECT TOP 1 @msg = N'Esta factura tiene ' + CAST(COUNT(*) AS NVARCHAR(10))
                      + N' pago(s) aplicados por ' + FORMAT(SUM(d.importe_aplicado), 'N2')
                      + N'. Anula esos pagos antes de anular la factura.'
    FROM dbo.Pagos_Proveedor_Detalle d
    JOIN dbo.Pagos_Proveedor p ON p.codigo_pago = d.codigo_pago
    WHERE d.codigo_factura = @codigo_factura AND p.fecha_baja IS NULL
    HAVING COUNT(*) > 0;
    IF @msg IS NOT NULL THROW 50001, @msg, 1;

    UPDATE dbo.Facturas_Proveedor
    SET fecha_baja       = GETDATE(),
        usuario_baja     = @UsuarioID,
        motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
    WHERE codigo_factura = @codigo_factura;

    /* Los vinculos con las recepciones se sueltan: esas recepciones vuelven
       a aparecer como "sin facturar", que es la verdad. */
    DELETE FROM dbo.Facturas_Proveedor_Recepcion WHERE codigo_factura = @codigo_factura;

    SELECT @codigo_factura AS codigo_factura;
END;
GO


/* =========================================================================
   9. GUARDAR EL PAGO

   @aplicaciones: [{"codigo_factura":1,"importe_aplicado":500000}, ...]

   El importe del pago es la SUMA de las aplicaciones. No llega del
   navegador: ver la nota de la tabla.

   Un pago no se edita. Si esta mal, se anula y se hace otro: el saldo de
   las facturas vuelve solo y queda el rastro de lo que paso.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarPagoProveedor
    @UsuarioID        INT,
    @codprov          INT,
    @codigo_tipo_pago INT,
    @fecha            DATETIME      = NULL,
    @referencia       VARCHAR(60)   = NULL,
    @observacion      VARCHAR(255)  = NULL,
    @aplicaciones     NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    SET @fecha = ISNULL(@fecha, GETDATE());

    IF NOT EXISTS (SELECT 1 FROM dbo.Proveedores WHERE codprov = @codprov AND fecha_baja IS NULL)
        THROW 50001, N'El proveedor no existe o esta dado de baja.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.tipo_pagos
                   WHERE codigo_tipo_pago = @codigo_tipo_pago AND fecha_baja IS NULL)
        THROW 50001, N'La forma de pago elegida no existe.', 1;

    IF @fecha > DATEADD(MINUTE, 5, GETDATE())
        THROW 50001, N'La fecha del pago esta en el futuro.', 1;

    IF ISJSON(@aplicaciones) <> 1
        THROW 50001, N'El detalle del pago llego mal armado.', 1;

    DECLARE @ap TABLE (codigo_factura INT, importe_aplicado DECIMAL(18,2));

    INSERT INTO @ap (codigo_factura, importe_aplicado)
    SELECT codigo_factura, importe_aplicado
    FROM OPENJSON(@aplicaciones)
    WITH (codigo_factura   INT           '$.codigo_factura',
          importe_aplicado DECIMAL(18,2) '$.importe_aplicado');

    DELETE FROM @ap WHERE codigo_factura IS NULL OR ISNULL(importe_aplicado, 0) = 0;

    IF NOT EXISTS (SELECT 1 FROM @ap)
        THROW 50001, N'El pago no tiene ninguna factura imputada.', 1;

    IF EXISTS (SELECT 1 FROM @ap WHERE importe_aplicado < 0)
        THROW 50001, N'Un importe aplicado no puede ser negativo.', 1;

    IF EXISTS (SELECT codigo_factura FROM @ap GROUP BY codigo_factura HAVING COUNT(*) > 1)
        THROW 50001, N'Una factura aparece dos veces en el mismo pago. Suma el importe en una sola linea.', 1;

    /* Facturas que no existen, estan anuladas, o son de otro proveedor. */
    SELECT TOP 1 @msg = N'La factura ' + CAST(a.codigo_factura AS NVARCHAR(10))
                      + N' no existe, esta anulada, o no es de este proveedor.'
    FROM @ap a
    LEFT JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = a.codigo_factura AND f.fecha_baja IS NULL
    WHERE f.codigo_factura IS NULL OR f.codprov <> @codprov;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* UNA SOLA MONEDA POR PAGO.

       Pagar en guaranies una factura en dolares es una operacion con
       diferencia de cambio, que es un tema contable entero -a que
       cotizacion, y donde va la diferencia-. Mientras eso no este
       resuelto, es preferible rechazarlo que guardar un numero que nadie
       sabe leer. */
    DECLARE @moneda INT = (SELECT TOP 1 f.codigo_tipo_de_monedas
                           FROM @ap a JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = a.codigo_factura);

    IF EXISTS (SELECT 1 FROM @ap a
               JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = a.codigo_factura
               WHERE f.codigo_tipo_de_monedas <> @moneda)
        THROW 50001, N'Las facturas de un mismo pago tienen que ser todas de la misma moneda.', 1;

    /* Ninguna aplicacion puede pasarse del saldo de su factura. */
    SELECT TOP 1 @msg = N'A la factura ' + f.numero_factura + N' le quedan '
                      + FORMAT(dbo.SaldoFacturaProveedor(f.codigo_factura), 'N2')
                      + N' y se le quieren aplicar ' + FORMAT(a.importe_aplicado, 'N2') + N'.'
    FROM @ap a
    JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = a.codigo_factura
    WHERE a.importe_aplicado > dbo.SaldoFacturaProveedor(f.codigo_factura);
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    DECLARE @importe DECIMAL(18,2) = (SELECT SUM(importe_aplicado) FROM @ap);
    DECLARE @codigo_pago INT, @numero VARCHAR(20);

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Pagos_Proveedor
            (fecha, codprov, codigo_tipo_pago, codigo_tipo_de_monedas, importe,
             referencia, observacion, codusu, fecha_alta)
        VALUES
            (@fecha, @codprov, @codigo_tipo_pago, @moneda, @importe,
             NULLIF(LTRIM(RTRIM(@referencia)), ''), NULLIF(LTRIM(RTRIM(@observacion)), ''),
             @UsuarioID, GETDATE());

        SET @codigo_pago = SCOPE_IDENTITY();
        SET @numero = 'PAG-' + RIGHT('000000' + CAST(@codigo_pago AS VARCHAR(10)), 6);

        UPDATE dbo.Pagos_Proveedor SET numero_pago = @numero WHERE codigo_pago = @codigo_pago;

        INSERT INTO dbo.Pagos_Proveedor_Detalle (codigo_pago, codigo_factura, importe_aplicado)
        SELECT @codigo_pago, codigo_factura, importe_aplicado FROM @ap;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT p.codigo_pago, p.numero_pago, p.importe
    FROM dbo.Pagos_Proveedor p WHERE p.codigo_pago = @codigo_pago;
END;
GO


/* =========================================================================
   10. ANULAR EL PAGO

   Baja logica. El saldo de las facturas vuelve SOLO, porque el saldo se
   calcula y la funcion ignora los pagos anulados.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.AnularPagoProveedor
    @UsuarioID    INT,
    @codigo_pago  INT,
    @motivo       VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Pagos_Proveedor
                   WHERE codigo_pago = @codigo_pago AND fecha_baja IS NULL)
        THROW 50001, N'El pago no existe o ya esta anulado.', 1;

    UPDATE dbo.Pagos_Proveedor
    SET fecha_baja       = GETDATE(),
        usuario_baja     = @UsuarioID,
        motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
    WHERE codigo_pago = @codigo_pago;

    SELECT COUNT(*) AS facturas_liberadas
    FROM dbo.Pagos_Proveedor_Detalle WHERE codigo_pago = @codigo_pago;
END;
GO


/* =========================================================================
   11. CONSULTAS
   ========================================================================= */

/* Las facturas, con su saldo y su situacion.
   @estado: 'TODAS' | 'PENDIENTES' | 'VENCIDAS' | 'PAGADAS' */
CREATE OR ALTER PROCEDURE dbo.buscar_facturas_proveedor
    @codprov INT          = NULL,
    @estado  VARCHAR(15)  = 'TODAS'
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT f.codigo_factura, f.codprov, p.nomprov, p.ruc,
           f.numero_factura, f.timbrado, f.fecha, f.fecha_vencimiento,
           m.nombre_tipo_de_monedas AS moneda,
           f.total, f.total_iva, f.total_exento,
           dbo.SaldoFacturaProveedor(f.codigo_factura) AS saldo,
           f.total - dbo.SaldoFacturaProveedor(f.codigo_factura) AS pagado,
           /* La situacion en palabras, no solo con un color: la grilla la
              muestra como texto para que se pueda leer y filtrar. */
           CASE
             WHEN dbo.SaldoFacturaProveedor(f.codigo_factura) <= 0 THEN 'PAGADA'
             WHEN f.fecha_vencimiento IS NOT NULL AND f.fecha_vencimiento < @hoy THEN 'VENCIDA'
             WHEN f.fecha_vencimiento IS NULL THEN 'PENDIENTE'
             ELSE 'AL DIA'
           END AS situacion,
           CASE WHEN f.fecha_vencimiento IS NULL THEN NULL
                ELSE DATEDIFF(DAY, @hoy, f.fecha_vencimiento) END AS dias_para_vencer,
           f.origen, f.observacion, f.fecha_alta, u.nomusu AS cargo
    FROM dbo.Facturas_Proveedor f
    LEFT JOIN dbo.Proveedores     p ON p.codprov = f.codprov
    LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = f.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios        u ON u.codusu = f.codusu
    WHERE f.fecha_baja IS NULL
      AND (@codprov IS NULL OR f.codprov = @codprov)
      AND (ISNULL(@estado, 'TODAS') = 'TODAS'
           OR (@estado = 'PENDIENTES' AND dbo.SaldoFacturaProveedor(f.codigo_factura) > 0)
           OR (@estado = 'PAGADAS'    AND dbo.SaldoFacturaProveedor(f.codigo_factura) <= 0)
           OR (@estado = 'VENCIDAS'   AND dbo.SaldoFacturaProveedor(f.codigo_factura) > 0
                                      AND f.fecha_vencimiento IS NOT NULL
                                      AND f.fecha_vencimiento < @hoy))
    ORDER BY CASE WHEN f.fecha_vencimiento IS NULL THEN 1 ELSE 0 END,
             f.fecha_vencimiento, f.fecha DESC;
END;
GO


/* Una factura entera: cabecera, recepciones que cubre y pagos recibidos. */
CREATE OR ALTER PROCEDURE dbo.buscar_factura_proveedor
    @codigo_factura INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT f.codigo_factura, f.codprov, p.nomprov, p.ruc, p.telefono,
           f.numero_factura, f.timbrado, f.fecha, f.fecha_vencimiento,
           f.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas AS moneda,
           f.total, f.total_iva, f.total_exento,
           dbo.SaldoFacturaProveedor(f.codigo_factura) AS saldo,
           f.origen, f.observacion,
           f.codusu, u.nomusu AS cargo, f.fecha_alta,
           f.fecha_baja, ub.nomusu AS anulo, f.motivo_anulacion,
           CASE WHEN f.fecha_vencimiento IS NOT NULL AND f.fecha_vencimiento < @hoy
                     AND ISNULL(dbo.SaldoFacturaProveedor(f.codigo_factura), 0) > 0
                THEN 1 ELSE 0 END AS vencida
    FROM dbo.Facturas_Proveedor f
    LEFT JOIN dbo.Proveedores     p  ON p.codprov = f.codprov
    LEFT JOIN dbo.tipo_de_monedas m  ON m.codigo_tipo_de_monedas = f.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios        u  ON u.codusu = f.codusu
    LEFT JOIN dbo.Usuarios        ub ON ub.codusu = f.usuario_baja
    WHERE f.codigo_factura = @codigo_factura;

    SELECT rm.codigo_recepcion, rm.numero_rm, rm.fecha, rm.numero_remito,
           c.numero_oc,
           /* El valor de la recepcion: la cantidad recibida por el precio
              de la orden de compra. Detalles_Recepcion no guarda precio. */
           ISNULL((SELECT SUM(dr.cantidad * dc.precio)
                   FROM dbo.Detalles_Recepcion dr
                   JOIN dbo.Detalles_Compras dc ON dc.codigo_detalle_compra = dr.codigo_detalle_compra
                   WHERE dr.codigo_recepcion = rm.codigo_recepcion), 0) AS valor
    FROM dbo.Facturas_Proveedor_Recepcion fr
    JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = fr.codigo_recepcion
    LEFT JOIN dbo.Compras c ON c.codigo_compras = rm.codigo_compras
    WHERE fr.codigo_factura = @codigo_factura
    ORDER BY rm.fecha;

    SELECT p.codigo_pago, p.numero_pago, p.fecha, p.referencia,
           tp.nombre_tipo_pago, d.importe_aplicado,
           p.fecha_baja, p.motivo_anulacion,
           CASE WHEN p.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulado,
           u.nomusu AS pago
    FROM dbo.Pagos_Proveedor_Detalle d
    JOIN dbo.Pagos_Proveedor p  ON p.codigo_pago = d.codigo_pago
    LEFT JOIN dbo.tipo_pagos tp ON tp.codigo_tipo_pago = p.codigo_tipo_pago
    LEFT JOIN dbo.Usuarios   u  ON u.codusu = p.codusu
    WHERE d.codigo_factura = @codigo_factura
    ORDER BY p.fecha DESC;
END;
GO


/* Un pago entero: cabecera y a que facturas se imputo. */
CREATE OR ALTER PROCEDURE dbo.buscar_pago_proveedor
    @numero_pago VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cp INT = (SELECT TOP 1 codigo_pago FROM dbo.Pagos_Proveedor
                       WHERE numero_pago = @numero_pago ORDER BY codigo_pago);

    SELECT p.codigo_pago, p.numero_pago, p.fecha, p.codprov, pr.nomprov, pr.ruc,
           p.codigo_tipo_pago, tp.nombre_tipo_pago,
           p.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas AS moneda,
           p.importe, p.referencia, p.observacion,
           p.codusu, u.nomusu AS pago, p.fecha_alta,
           p.fecha_baja, ub.nomusu AS anulo, p.motivo_anulacion
    FROM dbo.Pagos_Proveedor p
    LEFT JOIN dbo.Proveedores     pr ON pr.codprov = p.codprov
    LEFT JOIN dbo.tipo_pagos      tp ON tp.codigo_tipo_pago = p.codigo_tipo_pago
    LEFT JOIN dbo.tipo_de_monedas m  ON m.codigo_tipo_de_monedas = p.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios        u  ON u.codusu = p.codusu
    LEFT JOIN dbo.Usuarios        ub ON ub.codusu = p.usuario_baja
    WHERE p.codigo_pago = @cp;

    SELECT d.codigo_factura, f.numero_factura, f.fecha, f.fecha_vencimiento,
           f.total, d.importe_aplicado,
           dbo.SaldoFacturaProveedor(f.codigo_factura) AS saldo_actual
    FROM dbo.Pagos_Proveedor_Detalle d
    JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = d.codigo_factura
    WHERE d.codigo_pago = @cp
    ORDER BY f.fecha;
END;
GO


/* Las facturas que le quedan por pagar a un proveedor. Es lo que llena la
   pantalla de pago: se elige el proveedor y aparece lo que se le debe, de
   lo mas viejo a lo mas nuevo. */
CREATE OR ALTER PROCEDURE dbo.buscar_facturas_pendientes_proveedor
    @codprov INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT f.codigo_factura, f.numero_factura, f.fecha, f.fecha_vencimiento,
           f.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas AS moneda,
           f.total,
           dbo.SaldoFacturaProveedor(f.codigo_factura) AS saldo,
           CASE WHEN f.fecha_vencimiento IS NOT NULL AND f.fecha_vencimiento < @hoy
                THEN 1 ELSE 0 END AS vencida,
           CASE WHEN f.fecha_vencimiento IS NULL THEN NULL
                ELSE DATEDIFF(DAY, @hoy, f.fecha_vencimiento) END AS dias_para_vencer
    FROM dbo.Facturas_Proveedor f
    LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = f.codigo_tipo_de_monedas
    WHERE f.fecha_baja IS NULL
      AND f.codprov = @codprov
      AND dbo.SaldoFacturaProveedor(f.codigo_factura) > 0
    /* Lo mas viejo primero: es el orden en que se paga, y el que usa el
       boton "repartir desde la mas vieja". */
    ORDER BY CASE WHEN f.fecha_vencimiento IS NULL THEN 1 ELSE 0 END,
             f.fecha_vencimiento, f.fecha;
END;
GO


/* Cuanto se le debe a cada proveedor, y cuanto de eso esta vencido. Es la
   pantalla que se mira para decidir a quien pagar. */
CREATE OR ALTER PROCEDURE dbo.buscar_saldos_proveedor
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT p.codprov, p.nomprov, p.ruc, p.telefono,
           m.nombre_tipo_de_monedas AS moneda,
           COUNT(*)                                             AS facturas,
           CAST(SUM(dbo.SaldoFacturaProveedor(f.codigo_factura)) AS DECIMAL(18,2)) AS deuda,
           CAST(SUM(CASE WHEN f.fecha_vencimiento IS NOT NULL AND f.fecha_vencimiento < @hoy
                         THEN dbo.SaldoFacturaProveedor(f.codigo_factura) ELSE 0 END)
                AS DECIMAL(18,2))                               AS vencido,
           MIN(f.fecha_vencimiento)                             AS vence_primero
    FROM dbo.Facturas_Proveedor f
    JOIN dbo.Proveedores p ON p.codprov = f.codprov
    LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = f.codigo_tipo_de_monedas
    WHERE f.fecha_baja IS NULL
      AND dbo.SaldoFacturaProveedor(f.codigo_factura) > 0
    /* Agrupado tambien por moneda: sumar guaranies con dolares daria un
       numero que no significa nada. */
    GROUP BY p.codprov, p.nomprov, p.ruc, p.telefono, m.nombre_tipo_de_monedas
    ORDER BY vencido DESC, deuda DESC;
END;
GO


/* Recepciones que todavia no estan en ninguna factura.

   Sirve para dos cosas: llenar una factura nueva desde lo recibido, y
   avisar que hay mercaderia adentro que nadie facturo -que es plata que se
   va a reclamar tarde o temprano-. */
CREATE OR ALTER PROCEDURE dbo.buscar_recepciones_sin_factura
    @codprov INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT rm.codigo_recepcion, rm.numero_rm, rm.fecha, rm.numero_remito,
           c.codprov, p.nomprov, c.numero_oc,
           c.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas AS moneda,
           /* Detalles_Recepcion no guarda precio: el precio esta en la
              orden de compra, atado por codigo_detalle_compra. */
           CAST(ISNULL((SELECT SUM(dr.cantidad * dc.precio)
                        FROM dbo.Detalles_Recepcion dr
                        JOIN dbo.Detalles_Compras dc ON dc.codigo_detalle_compra = dr.codigo_detalle_compra
                        WHERE dr.codigo_recepcion = rm.codigo_recepcion), 0) AS DECIMAL(18,2)) AS valor,
           DATEDIFF(DAY, rm.fecha, CAST(GETDATE() AS DATE)) AS dias_sin_facturar
    FROM dbo.Recepciones_Mercaderia rm
    JOIN dbo.Compras     c ON c.codigo_compras = rm.codigo_compras
    LEFT JOIN dbo.Proveedores p ON p.codprov = c.codprov
    LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = c.codigo_tipo_de_monedas
    WHERE rm.fecha_baja IS NULL
      AND (@codprov IS NULL OR c.codprov = @codprov)
      AND NOT EXISTS (SELECT 1
                      FROM dbo.Facturas_Proveedor_Recepcion fr
                      JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = fr.codigo_factura
                      WHERE fr.codigo_recepcion = rm.codigo_recepcion AND f.fecha_baja IS NULL)
    ORDER BY rm.fecha;
END;
GO


/* Buscador de proveedores por texto, para la pantalla de pago. */
CREATE OR ALTER PROCEDURE dbo.buscar_proveedores_texto
    @texto VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @like VARCHAR(102) = '%' + LTRIM(RTRIM(@texto)) + '%';
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT TOP 20 p.codprov, p.nomprov, p.ruc, p.telefono,
           CAST(ISNULL((SELECT SUM(dbo.SaldoFacturaProveedor(f.codigo_factura))
                        FROM dbo.Facturas_Proveedor f
                        WHERE f.codprov = p.codprov AND f.fecha_baja IS NULL
                          AND dbo.SaldoFacturaProveedor(f.codigo_factura) > 0), 0)
                AS DECIMAL(18,2)) AS deuda
    FROM dbo.Proveedores p
    WHERE p.fecha_baja IS NULL
      AND (p.nomprov LIKE @like OR p.ruc LIKE @like OR p.telefono LIKE @like
           OR CAST(p.codprov AS VARCHAR(20)) = LTRIM(RTRIM(@texto)))
    ORDER BY p.nomprov;
END;
GO


/* =========================================================================
   12. LAS GRILLAS (dbo.campos)

   Las 6 reglas de siempre: un solo orden=1 y con estado='SI', un solo
   camposjoin distinto de 'null', TODAS las filas numeradas, nomcamp con
   prefijo dbo.Tabla.columna o alias, y nomcamp1 con el nombre pelado.

   El SALDO no puede salir en la grilla: es una funcion escalar y `listar`
   arma un SELECT DISTINCT con los nomcamp pegados, sin lugar para una
   llamada por fila. El saldo se ve al abrir la factura y en la pantalla
   de saldos por proveedor.
   ========================================================================= */
DECLARE @ctf INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'facturas_proveedor' ORDER BY codtab);

IF @ctf IS NULL
BEGIN
    INSERT INTO dbo.tabla (nomtab) VALUES ('facturas_proveedor');
    SET @ctf = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'facturas_proveedor' ORDER BY codtab);
END

DELETE FROM dbo.campos WHERE codtab = @ctf;

INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
VALUES
('dbo.Facturas_Proveedor.numero_factura', 'numero_factura', 'Nº FACTURA', 'SI', 'SI', 'SI', 1, @ctf,
 'dbo.Facturas_Proveedor
    LEFT JOIN dbo.Proveedores     ON dbo.Proveedores.codprov = dbo.Facturas_Proveedor.codprov
    LEFT JOIN dbo.tipo_de_monedas ON dbo.tipo_de_monedas.codigo_tipo_de_monedas = dbo.Facturas_Proveedor.codigo_tipo_de_monedas'),

('dbo.Proveedores.nomprov',                    'codprov',                'PROVEEDOR',   'SI', 'SI', 'SI', 2, @ctf, 'null'),
('dbo.Facturas_Proveedor.fecha',               'fecha',                  'FECHA',       'SI', 'SI', 'NO', 3, @ctf, 'null'),
('dbo.Facturas_Proveedor.fecha_vencimiento',   'fecha_vencimiento',      'VENCE',       'SI', 'SI', 'NO', 4, @ctf, 'null'),
('dbo.tipo_de_monedas.nombre_tipo_de_monedas', 'codigo_tipo_de_monedas', 'MONEDA',      'SI', 'SI', 'SI', 5, @ctf, 'null'),
('dbo.Facturas_Proveedor.total',               'total',                  'TOTAL',       'SI', 'SI', 'NO', 6, @ctf, 'null'),
('dbo.Facturas_Proveedor.timbrado',            'timbrado',               'TIMBRADO',    'SI', 'SI', 'SI', 7, @ctf, 'null'),
('dbo.Facturas_Proveedor.codigo_factura',      'codigo_factura',         'CÓDIGO',      'SI', 'NO', 'SI', 8, @ctf, 'null');

PRINT 'Grilla de facturas de proveedor cargada en dbo.campos.';
GO

DECLARE @ctp INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'pagos_proveedor' ORDER BY codtab);

IF @ctp IS NULL
BEGIN
    INSERT INTO dbo.tabla (nomtab) VALUES ('pagos_proveedor');
    SET @ctp = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'pagos_proveedor' ORDER BY codtab);
END

DELETE FROM dbo.campos WHERE codtab = @ctp;

INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
VALUES
('dbo.Pagos_Proveedor.numero_pago', 'numero_pago', 'Nº PAGO', 'SI', 'SI', 'SI', 1, @ctp,
 'dbo.Pagos_Proveedor
    LEFT JOIN dbo.Proveedores     ON dbo.Proveedores.codprov = dbo.Pagos_Proveedor.codprov
    LEFT JOIN dbo.tipo_pagos      ON dbo.tipo_pagos.codigo_tipo_pago = dbo.Pagos_Proveedor.codigo_tipo_pago
    LEFT JOIN dbo.tipo_de_monedas ON dbo.tipo_de_monedas.codigo_tipo_de_monedas = dbo.Pagos_Proveedor.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios AS up  ON up.codusu = dbo.Pagos_Proveedor.codusu'),

('dbo.Pagos_Proveedor.fecha',                  'fecha',                  'FECHA',      'SI', 'SI', 'NO', 2, @ctp, 'null'),
('dbo.Proveedores.nomprov',                    'codprov',                'PROVEEDOR',  'SI', 'SI', 'SI', 3, @ctp, 'null'),
('dbo.tipo_pagos.nombre_tipo_pago',            'codigo_tipo_pago',       'FORMA',      'SI', 'SI', 'SI', 4, @ctp, 'null'),
('dbo.tipo_de_monedas.nombre_tipo_de_monedas', 'codigo_tipo_de_monedas', 'MONEDA',     'SI', 'SI', 'SI', 5, @ctp, 'null'),
('dbo.Pagos_Proveedor.importe',                'importe',                'IMPORTE',    'SI', 'SI', 'NO', 6, @ctp, 'null'),
('dbo.Pagos_Proveedor.referencia',             'referencia',             'REFERENCIA', 'SI', 'SI', 'SI', 7, @ctp, 'null'),
('up.nomusu',                                  'codusu',                 'PAGÓ',       'SI', 'SI', 'SI', 8, @ctp, 'null');

PRINT 'Grilla de pagos a proveedores cargada en dbo.campos.';
GO


/* =========================================================================
   13. EL MENU Y LOS PERMISOS

   Las dos pantallas van en Compras (codmod 5), que es donde ya estan
   Proveedores, Compras y Recepcion de Mercaderias.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 5 AND url_menu = '../facturas_proveedor/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (5, 'Facturas de Proveedor', 'Lo que se le debe a cada proveedor', '../facturas_proveedor/');
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 5 AND url_menu = '../pagos_proveedor/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (5, 'Pagos a Proveedores', 'Pagar facturas, total o parcialmente', '../pagos_proveedor/');
GO

/* Solo Administrador: son las dos pantallas que dicen cuanto se debe y
   registran que salio plata. */
;WITH sp(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos
    WHERE codmod = 5 AND url_menu IN ('../facturas_proveedor/', '../pagos_proveedor/')
),
permisos_p(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Actualizar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT 1, s.codsubmod, p.codper, 'SI'
FROM sp s CROSS JOIN permisos_p p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = 1 AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulos y permisos de proveedores al dia.';
GO


/* =========================================================================
   14. COMPROBACION

   LO PRIMERO: que este TODO creado.

   SSMS corre lote por lote y sigue aunque uno falle. Un CREATE TABLE que
   revienta deja el script terminando "bien", con una tabla menos, y el
   error recien aparece meses despues en pantalla. Este bloque tira un
   error ruidoso al final si falta algo.
   ========================================================================= */
DECLARE @faltan NVARCHAR(1000) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Facturas_Proveedor'), ('dbo.Facturas_Proveedor_Recepcion'),
             ('dbo.Pagos_Proveedor'), ('dbo.Pagos_Proveedor_Detalle'),
             ('dbo.SaldoFacturaProveedor'),
             ('dbo.GuardarFacturaProveedor'), ('dbo.AnularFacturaProveedor'),
             ('dbo.GuardarPagoProveedor'), ('dbo.AnularPagoProveedor'),
             ('dbo.buscar_facturas_proveedor'), ('dbo.buscar_factura_proveedor'),
             ('dbo.buscar_pago_proveedor'), ('dbo.buscar_facturas_pendientes_proveedor'),
             ('dbo.buscar_saldos_proveedor'), ('dbo.buscar_recepciones_sin_factura'),
             ('dbo.buscar_proveedores_texto')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan
                + N'-- busca el error mas arriba en la pestana de mensajes.';
    THROW 50001, @faltan, 1;
END

PRINT 'Todo creado: 4 tablas, 1 funcion y 11 procedimientos.';
GO

PRINT '--- formas de pago ---';
SELECT codigo_tipo_pago, nombre_tipo_pago, fecha_baja FROM dbo.tipo_pagos ORDER BY codigo_tipo_pago;
GO

PRINT '--- recepciones que nadie facturo ---';
EXEC dbo.buscar_recepciones_sin_factura;
GO

PRINT '--- deuda por proveedor ---';
EXEC dbo.buscar_saldos_proveedor;
GO

PRINT '--- LA GRILLA DE FACTURAS ---';
EXEC dbo.listar 'facturas_proveedor';
GO

PRINT '--- LA GRILLA DE PAGOS ---';
EXEC dbo.listar 'pagos_proveedor';
GO


/* =========================================================================
   15. PENDIENTES CONSCIENTES

   - DIFERENCIA DE CAMBIO. Un pago y sus facturas tienen que ser de la
     misma moneda. Pagar en guaranies una factura en dolares necesita
     decidir a que cotizacion y donde va la diferencia: es un tema
     contable, no de pantalla.
   - RETENCIONES (IVA, renta). Hoy el pago aplica el importe completo. Una
     retencion es un pago parcial mas un comprobante de retencion, y ese
     comprobante no existe en el sistema.
   - NOTAS DE CREDITO del proveedor. Hoy una devolucion se maneja anulando
     la factura y cargandola de nuevo por el monto correcto.
   - CHEQUES DIFERIDOS como cartera: hoy un cheque es una forma de pago y
     nada mas; no se sigue si se cobro.
   - ORDEN DE PAGO IMPRIMIBLE para firmar.
   - El vinculo factura-recepcion no controla que el monto coincida con lo
     recibido. Es informativo a proposito: el monto que manda es el del
     papel.
   ========================================================================= */
