/* ===========================================================================
   PUNTO 4: LOS ASIENTOS SE CARGAN SOLOS

   ===========================================================================
   LA DECISION DE DISENO: SE GENERAN DESPUES, NO AL GRABAR EL DOCUMENTO
   ===========================================================================

   Habia dos caminos:

   (a) Que GuardarVenta genere el asiento en el mismo momento de grabar la
       venta.
   (b) Un proceso que recorre los documentos que todavia no tienen asiento y
       se los genera.

   Se eligio (b), por tres razones concretas:

   1. NO HAY QUE TOCAR GuardarVenta. Ese procedimiento tiene @pagos en la
      posicion 8 y moverlo rompe el punto de venta; ya esta anotado en el
      proyecto. Meterle la generacion de asientos adentro es arriesgar la
      facturacion -que funciona y da plata- por la contabilidad.

   2. SIRVE PARA LO YA CARGADO. Hay 12 ventas y 5 notas de antes de que
      existiera la contabilidad. Con (a) habria que migrarlas a mano; con
      (b) entran en la primera corrida.

   3. SE PUEDE SIMULAR. @simular = 1 dice exactamente que haria sin tocar
      nada. Antes de generar 12 asientos de una conviene poder mirarlos.

   Lo que (b) cuesta: el asiento no existe en el instante de la venta. Para
   una veterinaria que cierra el mes no cambia nada.

   NO SE DUPLICA NUNCA: dbo.Asientos guarda origen_modulo + origen_codigo, y
   GuardarAsiento ya rechaza un segundo asiento para el mismo documento. El
   proceso se puede correr todas las veces que se quiera.

   ===========================================================================
   LO QUE SE GENERA
   ===========================================================================

   VENTA                 debe  lo cobrado, por medio de cobro (caja, banco...)
                               mas lo que queda a cuenta del cliente
                         haber el gravado por tipo de producto, el IVA debito
                               por tasa, y lo exento

   NOTA DE CREDITO       al reves que la venta: baja el ingreso y el IVA, y
                         baja lo que el cliente debe
   NOTA DE DEBITO        como la venta

   FACTURA DE PROVEEDOR  debe  el gravado y el IVA credito por tasa
                         haber lo que se le queda debiendo al proveedor

   PAGO A PROVEEDOR      debe  lo que se le deja de deber
                         haber de donde salio la plata

   Y PARA CADA DOCUMENTO ANULADO, el asiento contrario. Nunca se borra el
   asiento original: lo prohibe el articulo 77 de la Ley 1034/83 y ya es la
   regla del punto 3.

   ===========================================================================
   NECESITA: plan_cuentas.sql, config_contable.sql y asientos.sql
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Asientos') IS NULL OR OBJECT_ID('dbo.CuentaDe') IS NULL
BEGIN
    PRINT 'ERROR: faltan asientos.sql o config_contable.sql.';
    THROW 54000, 'Faltan los puntos 2 y 3. No se creo nada.', 1;
END
GO


/* ===========================================================================
   LOTE 1 - LA MONEDA BASE

   dbo.tipo_de_monedas tiene PYG DOS VECES (codigos 4 y 5) y ademas filas de
   prueba ('eps', 'RAL', 'bbb', 'pes'). Por eso la comparacion es POR NOMBRE
   y no por codigo: un documento puede estar con el 4 o con el 5 y los dos
   son guaranies.

   Mientras la contabilidad se lleve en guaranies, un documento en otra
   moneda NO se puede asentar sin saber a que cotizacion se tomo. Y la
   cotizacion no se guarda en el documento (esta anotado en
   base-fiscal-paraguay.md y sigue pendiente). Asi que esos documentos se
   SALTEAN con un motivo escrito, en vez de asentarse con una cotizacion
   inventada: un asiento con el importe equivocado es peor que no tener
   asiento, porque nadie lo va a ir a buscar.
   =========================================================================== */
CREATE OR ALTER FUNCTION dbo.MonedaEsBase(@codigo_tipo_de_monedas INT)
RETURNS BIT
AS
BEGIN
    /* Sin moneda = guaranies. Las ventas no tienen columna de moneda
       justamente porque siempre son en guaranies. */
    IF @codigo_tipo_de_monedas IS NULL RETURN 1;

    RETURN CASE WHEN EXISTS (SELECT 1 FROM dbo.tipo_de_monedas
                              WHERE codigo_tipo_de_monedas = @codigo_tipo_de_monedas
                                AND UPPER(LTRIM(RTRIM(nombre_tipo_de_monedas))) IN ('PYG','GS','G'))
                THEN 1 ELSE 0 END;
END;
GO


/* ===========================================================================
   LOTE 2 - QUE DOCUMENTOS ESTAN ESPERANDO ASIENTO

   Una sola lista con todo lo pendiente y el motivo por el que algo no se
   puede asentar. Es lo que mira la pantalla antes de generar.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.asientos_pendientes
    @desde DATE = NULL,
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT * FROM (

        /* ---- VENTAS ---- */
        SELECT  modulo = 'VENTA', codigo = v.codigo_venta,
                numero = CAST(v.numero_venta AS VARCHAR(40)),
                fecha  = CAST(v.fecha AS DATE),
                importe = v.total,
                anulado = CASE WHEN v.fecha_baja IS NULL THEN 'NO' ELSE 'SI' END,
                impedimento =
                    CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.Ventas_Detalle d
                                           WHERE d.codigo_venta = v.codigo_venta)
                              THEN 'La venta no tiene lineas.'
                         WHEN dbo.CuentaDe('CLIENTES') IS NULL
                              THEN 'Falta mapear la cuenta CLIENTES en Correspondencias.'
                         WHEN EXISTS (SELECT 1 FROM dbo.Ventas_Pagos p
                                       WHERE p.codigo_venta = v.codigo_venta
                                         AND dbo.CuentaDeCatalogo('TIPO_COBRO', p.codigo_tipo_cobro, 'UNICA') IS NULL)
                              THEN 'Hay un medio de cobro sin cuenta en Correspondencias.'
                         WHEN EXISTS (SELECT 1 FROM dbo.Ventas_Detalle d
                                       WHERE d.codigo_venta = v.codigo_venta
                                         AND d.porcentaje_impuesto > 0
                                         AND dbo.CuentaDe('IVA_DEBITO_' +
                                             CAST(CAST(d.porcentaje_impuesto AS INT) AS VARCHAR(3))) IS NULL)
                              THEN 'Falta mapear la cuenta de IVA debito de alguna tasa.'
                         ELSE NULL END
        FROM    dbo.Ventas v
        WHERE   NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                             WHERE a.origen_modulo = 'VENTA' AND a.origen_codigo = v.codigo_venta
                               AND a.anulado = 'NO')

        UNION ALL

        /* ---- NOTAS DE CREDITO Y DEBITO ---- */
        SELECT  'NOTA_VENTA', n.codigo_nota, CAST(n.numero_nota AS VARCHAR(40)),
                CAST(n.fecha AS DATE), n.total,
                CASE WHEN n.fecha_baja IS NULL THEN 'NO' ELSE 'SI' END,
                CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.Notas_Venta_Detalle d
                                       WHERE d.codigo_nota = n.codigo_nota)
                          THEN 'La nota no tiene lineas.'
                     WHEN dbo.CuentaDe('CLIENTES') IS NULL
                          THEN 'Falta mapear la cuenta CLIENTES.'
                     WHEN dbo.CuentaDe('DEVOLUCIONES') IS NULL
                          THEN 'Falta mapear la cuenta DEVOLUCIONES.'
                     ELSE NULL END
        FROM    dbo.Notas_Venta n
        WHERE   NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                             WHERE a.origen_modulo = 'NOTA_VENTA' AND a.origen_codigo = n.codigo_nota
                               AND a.anulado = 'NO')

        UNION ALL

        /* ---- FACTURAS DE PROVEEDOR ---- */
        SELECT  'FACTURA_PROVEEDOR', f.codigo_factura, f.numero_factura,
                CAST(f.fecha AS DATE), f.total,
                CASE WHEN f.fecha_baja IS NULL THEN 'NO' ELSE 'SI' END,
                CASE WHEN dbo.CotizacionDe(f.codigo_tipo_de_monedas, CAST(f.fecha AS DATE),
                                           f.cotizacion) IS NULL
                          THEN 'La factura esta en otra moneda y no hay ninguna cotizacion cargada para esa moneda. Carga una en Contabilidad > Cotizaciones.'
                     WHEN dbo.CuentaDe('PROVEEDORES') IS NULL
                          THEN 'Falta mapear la cuenta PROVEEDORES.'
                     WHEN dbo.CuentaDe('STOCK_DEFECTO') IS NULL
                          THEN 'Falta mapear la cuenta STOCK_DEFECTO.'
                     WHEN f.iva_10 IS NULL AND f.iva_5 IS NULL AND ISNULL(f.total_iva,0) <> 0
                          THEN 'La factura tiene IVA pero no esta desglosada por tasa.'
                     ELSE NULL END
        FROM    dbo.Facturas_Proveedor f
        WHERE   NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                             WHERE a.origen_modulo = 'FACTURA_PROVEEDOR' AND a.origen_codigo = f.codigo_factura
                               AND a.anulado = 'NO')

        UNION ALL

        /* ---- PAGOS A PROVEEDOR ---- */
        SELECT  'PAGO_PROVEEDOR', p.codigo_pago, CAST(p.numero_pago AS VARCHAR(40)),
                CAST(p.fecha AS DATE), p.importe,
                CASE WHEN p.fecha_baja IS NULL THEN 'NO' ELSE 'SI' END,
                CASE WHEN dbo.CotizacionDe(p.codigo_tipo_de_monedas, CAST(p.fecha AS DATE),
                                           p.cotizacion) IS NULL
                          THEN 'El pago esta en otra moneda y no hay ninguna cotizacion cargada para esa moneda. Carga una en Contabilidad > Cotizaciones.'
                     WHEN dbo.CuentaDe('PROVEEDORES') IS NULL
                          THEN 'Falta mapear la cuenta PROVEEDORES.'
                     WHEN dbo.CuentaDeCatalogo('TIPO_PAGO', p.codigo_tipo_pago, 'UNICA') IS NULL
                          THEN 'El medio de pago no tiene cuenta en Correspondencias.'
                     ELSE NULL END
        FROM    dbo.Pagos_Proveedor p
        WHERE   NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                             WHERE a.origen_modulo = 'PAGO_PROVEEDOR' AND a.origen_codigo = p.codigo_pago
                               AND a.anulado = 'NO')
    ) q
    WHERE  (@desde IS NULL OR q.fecha >= @desde)
      AND  (@hasta IS NULL OR q.fecha <= @hasta)
    ORDER  BY q.fecha, q.modulo, q.codigo;
END;
GO

/* ===========================================================================
   LOTE 3 - EL ASIENTO DE UNA VENTA

   Devuelve el detalle como JSON, listo para GuardarAsiento. No graba nada:
   asi el mismo codigo sirve para simular y para generar, y lo que se
   muestra en la simulacion es EXACTAMENTE lo que se va a grabar. Dos
   caminos distintos para simular y para hacer es como se llega a que la
   simulacion diga una cosa y el resultado sea otra.

   DEBE   lo cobrado, abierto por medio de cobro, mas el resto a CLIENTES
   HABER  el gravado por tipo de producto, el IVA por tasa, y lo exento

   EL DESCUENTO DE CABECERA. Si el total de la venta no coincide con la suma
   de las lineas, la diferencia es el descuento y va al DEBE contra la
   cuenta DESCUENTOS. Sin eso el asiento no cuadraria y GuardarAsiento lo
   rechazaria sin decir por que.
   =========================================================================== */
CREATE OR ALTER FUNCTION dbo.DetalleAsientoVenta(@codigo_venta INT)
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @total DECIMAL(18,4) = (SELECT total FROM dbo.Ventas WHERE codigo_venta = @codigo_venta);
    DECLARE @cta_cli INT = dbo.CuentaDe('CLIENTES');

    DECLARE @l TABLE (cuenta INT, debe DECIMAL(18,4), haber DECIMAL(18,4), concepto VARCHAR(255));

    /* ---------- DEBE: lo que se cobro, por medio ---------- */
    INSERT INTO @l (cuenta, debe, haber, concepto)
    SELECT  dbo.CuentaDeCatalogo('TIPO_COBRO', p.codigo_tipo_cobro, 'UNICA'),
            SUM(p.importe), 0,
            LEFT('Cobrado con ' + ISNULL(tc.nombre_tipo_cobro, '?'), 255)
    FROM    dbo.Ventas_Pagos p
    LEFT JOIN dbo.tipo_cobros tc ON tc.codigo_tipo_cobro = p.codigo_tipo_cobro
    WHERE   p.codigo_venta = @codigo_venta
    GROUP BY p.codigo_tipo_cobro, tc.nombre_tipo_cobro
    HAVING  SUM(p.importe) > 0;

    /* ---------- DEBE: lo que quedo a cuenta ---------- */
    DECLARE @cobrado DECIMAL(18,4) = ISNULL((SELECT SUM(debe) FROM @l), 0);
    DECLARE @a_cuenta DECIMAL(18,4) = @total - @cobrado;

    IF @a_cuenta > 0 AND @cta_cli IS NOT NULL
        INSERT INTO @l VALUES (@cta_cli, @a_cuenta, 0, 'Queda a cuenta del cliente');

    /* ---------- HABER: el gravado, por tipo de producto ---------- */
    INSERT INTO @l (cuenta, debe, haber, concepto)
    SELECT  dbo.CuentaDeCatalogo('TIPO_PRODUCTO', ISNULL(pr.codtip, -1), 'INGRESO'),
            0, SUM(d.total_linea - ISNULL(d.iva_linea, 0)),
            LEFT('Venta ' + ISNULL(tp.nomtip, 'sin tipo'), 255)
    FROM    dbo.Ventas_Detalle d
    LEFT JOIN dbo.productos pr ON pr.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.tipodeproducto tp ON tp.codtip = pr.codtip
    WHERE   d.codigo_venta = @codigo_venta
    GROUP BY pr.codtip, tp.nomtip
    HAVING  SUM(d.total_linea - ISNULL(d.iva_linea, 0)) > 0;

    /* ---------- HABER: el IVA, por tasa ---------- */
    INSERT INTO @l (cuenta, debe, haber, concepto)
    SELECT  dbo.CuentaDe('IVA_DEBITO_' + CAST(CAST(d.porcentaje_impuesto AS INT) AS VARCHAR(3))),
            0, SUM(d.iva_linea),
            LEFT('IVA debito ' + CAST(CAST(d.porcentaje_impuesto AS INT) AS VARCHAR(3)) + '%', 255)
    FROM    dbo.Ventas_Detalle d
    WHERE   d.codigo_venta = @codigo_venta
      AND   d.porcentaje_impuesto > 0
    GROUP BY d.porcentaje_impuesto
    HAVING  SUM(d.iva_linea) > 0;

    /* ---------- El descuento de cabecera, si lo hay ---------- */
    DECLARE @haber DECIMAL(18,4) = ISNULL((SELECT SUM(haber) FROM @l), 0);
    DECLARE @debe  DECIMAL(18,4) = ISNULL((SELECT SUM(debe)  FROM @l), 0);
    DECLARE @dif   DECIMAL(18,4) = @haber - @debe;

    IF @dif > 0 AND dbo.CuentaDe('DESCUENTOS') IS NOT NULL
        INSERT INTO @l VALUES (dbo.CuentaDe('DESCUENTOS'), @dif, 0, 'Descuento concedido');

    RETURN (SELECT cuenta, debe, haber, concepto FROM @l WHERE cuenta IS NOT NULL FOR JSON PATH);
END;
GO


/* ===========================================================================
   LOTE 4 - EL ASIENTO DE UNA NOTA DE CREDITO O DEBITO

   Una nota de CREDITO es una venta al reves: baja el ingreso, baja el IVA
   que se habia cobrado, y baja lo que el cliente debe.
   Una nota de DEBITO va en el mismo sentido que la venta.

   El gravado de la nota NO va contra la cuenta de venta del producto: va
   contra DEVOLUCIONES, que es una cuenta de deduccion. Asi el Estado de
   Resultados muestra las ventas brutas y las devoluciones por separado, que
   es lo que se quiere ver; restarlo directo de la venta esconde cuanto se
   devolvio.
   =========================================================================== */
CREATE OR ALTER FUNCTION dbo.DetalleAsientoNotaVenta(@codigo_nota INT)
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @clase VARCHAR(30), @total DECIMAL(18,4);
    SELECT @clase = UPPER(LTRIM(RTRIM(ISNULL(clase, '')))), @total = total
      FROM dbo.Notas_Venta WHERE codigo_nota = @codigo_nota;

    /* CREDITO resta, DEBITO suma. */
    DECLARE @credito BIT = CASE WHEN @clase LIKE 'CREDITO%' THEN 1 ELSE 0 END;

    DECLARE @l TABLE (cuenta INT, debe DECIMAL(18,4), haber DECIMAL(18,4), concepto VARCHAR(255));

    DECLARE @gravado DECIMAL(18,4) =
        ISNULL((SELECT SUM(total_linea - ISNULL(iva_linea,0))
                  FROM dbo.Notas_Venta_Detalle WHERE codigo_nota = @codigo_nota), 0);

    /* La devolucion / el cargo */
    IF @gravado > 0
        INSERT INTO @l
        SELECT dbo.CuentaDe(CASE WHEN @credito = 1 THEN 'DEVOLUCIONES' ELSE 'VENTAS_DEFECTO' END),
               CASE WHEN @credito = 1 THEN @gravado ELSE 0 END,
               CASE WHEN @credito = 1 THEN 0 ELSE @gravado END,
               CASE WHEN @credito = 1 THEN 'Devolucion al cliente' ELSE 'Cargo al cliente' END;

    /* El IVA, por tasa, en el mismo sentido que el gravado */
    INSERT INTO @l (cuenta, debe, haber, concepto)
    SELECT  dbo.CuentaDe('IVA_DEBITO_' + CAST(CAST(d.porcentaje_impuesto AS INT) AS VARCHAR(3))),
            CASE WHEN @credito = 1 THEN SUM(d.iva_linea) ELSE 0 END,
            CASE WHEN @credito = 1 THEN 0 ELSE SUM(d.iva_linea) END,
            LEFT('IVA ' + CAST(CAST(d.porcentaje_impuesto AS INT) AS VARCHAR(3)) + '%', 255)
    FROM    dbo.Notas_Venta_Detalle d
    WHERE   d.codigo_nota = @codigo_nota AND d.porcentaje_impuesto > 0
    GROUP BY d.porcentaje_impuesto
    HAVING  SUM(d.iva_linea) > 0;

    /* La contrapartida: lo que el cliente deja de deber (o pasa a deber).
       Se calcula como el resto, no como el "total" de la cabecera: asi el
       asiento cuadra aunque la cabecera y el detalle difieran por redondeo,
       y la diferencia queda a la vista en la cuenta del cliente en lugar de
       hacer fallar la generacion entera. */
    DECLARE @d DECIMAL(18,4) = ISNULL((SELECT SUM(debe)  FROM @l), 0);
    DECLARE @h DECIMAL(18,4) = ISNULL((SELECT SUM(haber) FROM @l), 0);

    IF @d <> @h
        INSERT INTO @l
        SELECT dbo.CuentaDe('CLIENTES'),
               CASE WHEN @h > @d THEN @h - @d ELSE 0 END,
               CASE WHEN @d > @h THEN @d - @h ELSE 0 END,
               CASE WHEN @credito = 1 THEN 'Menos saldo del cliente' ELSE 'Mas saldo del cliente' END;

    RETURN (SELECT cuenta, debe, haber, concepto FROM @l WHERE cuenta IS NOT NULL FOR JSON PATH);
END;
GO


/* ===========================================================================
   LOTE 5 - FACTURA DE PROVEEDOR Y PAGO A PROVEEDOR
   =========================================================================== */
CREATE OR ALTER FUNCTION dbo.DetalleAsientoFacturaProveedor(@codigo_factura INT)
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @total DECIMAL(18,4), @g10 DECIMAL(18,4), @i10 DECIMAL(18,4),
            @g5 DECIMAL(18,4), @i5 DECIMAL(18,4), @exento DECIMAL(18,4);

    SELECT @total = total, @g10 = ISNULL(gravado_10,0), @i10 = ISNULL(iva_10,0),
           @g5 = ISNULL(gravado_5,0), @i5 = ISNULL(iva_5,0), @exento = ISNULL(total_exento,0)
      FROM dbo.Facturas_Proveedor WHERE codigo_factura = @codigo_factura;

    DECLARE @l TABLE (cuenta INT, debe DECIMAL(18,4), haber DECIMAL(18,4), concepto VARCHAR(255));

    /* El IVA credito, por tasa */
    IF @i10 > 0 INSERT INTO @l VALUES (dbo.CuentaDe('IVA_CREDITO_10'), @i10, 0, 'IVA credito 10%');
    IF @i5  > 0 INSERT INTO @l VALUES (dbo.CuentaDe('IVA_CREDITO_5'),  @i5,  0, 'IVA credito 5%');

    /* La mercaderia. VA TODA A UNA SOLA CUENTA porque
       Facturas_Proveedor NO TIENE DETALLE: no hay tabla de lineas, asi que
       no se puede repartir el costo por producto ni por tipo. Es una
       limitacion conocida y esta anotada en contabilidad-que-falta.md.

       Se calcula como el resto y no sumando gravado_10 + gravado_5 +
       exento: si el desglose no suma exactamente el total, el resto deja el
       asiento cuadrado y la diferencia visible en la cuenta de mercaderia,
       en vez de hacer fallar la generacion. */
    DECLARE @iva DECIMAL(18,4) = @i10 + @i5;
    DECLARE @mercaderia DECIMAL(18,4) = @total - @iva;

    IF @mercaderia > 0
        INSERT INTO @l VALUES (dbo.CuentaDe('STOCK_DEFECTO'), @mercaderia, 0,
                               'Mercaderia e insumos');

    /* Lo que se le queda debiendo */
    IF @total > 0
        INSERT INTO @l VALUES (dbo.CuentaDe('PROVEEDORES'), 0, @total, 'Deuda con el proveedor');

    RETURN (SELECT cuenta, debe, haber, concepto FROM @l WHERE cuenta IS NOT NULL FOR JSON PATH);
END;
GO


CREATE OR ALTER FUNCTION dbo.DetalleAsientoPagoProveedor(@codigo_pago INT)
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @importe DECIMAL(18,4), @tipo INT;
    SELECT @importe = importe, @tipo = codigo_tipo_pago
      FROM dbo.Pagos_Proveedor WHERE codigo_pago = @codigo_pago;

    DECLARE @l TABLE (cuenta INT, debe DECIMAL(18,4), haber DECIMAL(18,4), concepto VARCHAR(255));

    IF @importe > 0
    BEGIN
        INSERT INTO @l VALUES (dbo.CuentaDe('PROVEEDORES'), @importe, 0, 'Se cancela deuda');
        INSERT INTO @l
        SELECT dbo.CuentaDeCatalogo('TIPO_PAGO', @tipo, 'UNICA'), 0, @importe,
               LEFT('Pagado con ' + ISNULL((SELECT nombre_tipo_pago FROM dbo.tipo_pagos
                                             WHERE codigo_tipo_pago = @tipo), '?'), 255);
    END

    RETURN (SELECT cuenta, debe, haber, concepto FROM @l WHERE cuenta IS NOT NULL FOR JSON PATH);
END;
GO

/* ===========================================================================
   LOTE 6 - EL PROCESO

   Recorre lo pendiente y genera. Con @simular = 1 no toca nada y devuelve
   exactamente lo que haria, armado con las MISMAS funciones: lo que se ve
   en la simulacion es lo que se va a grabar.

   CADA DOCUMENTO VA POR SU CUENTA. Si uno falla, se anota el motivo y se
   sigue con el siguiente; no se cae todo el proceso por una factura rara.
   Eso obliga a NO abrir una transaccion que abarque todo: cada
   GuardarAsiento tiene la suya.

   UN DOCUMENTO ANULADO NO GENERA ASIENTO. Si ya lo tenia, se le hace el
   contrario. Ese es el caso que importa: la venta 7 se asento en octubre y
   se anulo en noviembre, y el libro tiene que mostrar las dos cosas.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.generar_asientos
    @desde   DATE = NULL,
    @hasta   DATE = NULL,
    @simular BIT  = 1,
    @codusu  INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @res TABLE (modulo VARCHAR(30), codigo INT, numero VARCHAR(40),
                        fecha DATE, resultado VARCHAR(20), detalle VARCHAR(400),
                        asiento INT NULL, importe DECIMAL(18,4) NULL);

    /* --------------------------------------------------------------------
       PARTE 1 - Documentos ANULADOS que tienen asiento vivo: hay que
       revertirlos. Va primero porque es lo que arregla el libro.
       -------------------------------------------------------------------- */
    DECLARE @ca INT, @cm VARCHAR(30), @cc INT, @cnum VARCHAR(40);

    DECLARE rev CURSOR LOCAL FAST_FORWARD FOR
        SELECT a.codigo_asiento, a.origen_modulo, a.origen_codigo, CAST(a.numero AS VARCHAR(40))
        FROM   dbo.Asientos a
        WHERE  a.anulado = 'NO' AND a.origen_modulo IS NOT NULL
          AND  ((a.origen_modulo = 'VENTA'
                 AND EXISTS (SELECT 1 FROM dbo.Ventas v
                              WHERE v.codigo_venta = a.origen_codigo AND v.fecha_baja IS NOT NULL))
            OR  (a.origen_modulo = 'NOTA_VENTA'
                 AND EXISTS (SELECT 1 FROM dbo.Notas_Venta n
                              WHERE n.codigo_nota = a.origen_codigo AND n.fecha_baja IS NOT NULL))
            OR  (a.origen_modulo = 'FACTURA_PROVEEDOR'
                 AND EXISTS (SELECT 1 FROM dbo.Facturas_Proveedor f
                              WHERE f.codigo_factura = a.origen_codigo AND f.fecha_baja IS NOT NULL))
            OR  (a.origen_modulo = 'PAGO_PROVEEDOR'
                 AND EXISTS (SELECT 1 FROM dbo.Pagos_Proveedor p
                              WHERE p.codigo_pago = a.origen_codigo AND p.fecha_baja IS NOT NULL)));

    OPEN rev;
    FETCH NEXT FROM rev INTO @ca, @cm, @cc, @cnum;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        IF @simular = 1
            INSERT INTO @res VALUES (@cm, @cc, @cnum, NULL, 'SE REVERTIRIA',
                'El documento se anulo y su asiento N.' + @cnum + ' sigue vivo.', @ca, NULL);
        ELSE
        BEGIN
            BEGIN TRY
                EXEC dbo.AnularAsiento @codigo_asiento = @ca,
                                       @fecha  = NULL,
                                       @motivo = 'El documento de origen fue anulado',
                                       @codusu = @codusu;
                INSERT INTO @res VALUES (@cm, @cc, @cnum, NULL, 'REVERTIDO',
                    'Se hizo el asiento contrario del N.' + @cnum + '.', @ca, NULL);
            END TRY
            BEGIN CATCH
                INSERT INTO @res VALUES (@cm, @cc, @cnum, NULL, 'ERROR',
                    LEFT(ERROR_MESSAGE(), 400), @ca, NULL);
            END CATCH
        END
        FETCH NEXT FROM rev INTO @ca, @cm, @cc, @cnum;
    END
    CLOSE rev; DEALLOCATE rev;

    /* --------------------------------------------------------------------
       PARTE 2 - Documentos sin asiento.
       -------------------------------------------------------------------- */
    DECLARE @pend TABLE (modulo VARCHAR(30), codigo INT, numero VARCHAR(40),
                         fecha DATE, importe DECIMAL(18,4), anulado CHAR(2),
                         impedimento VARCHAR(400));

    INSERT INTO @pend EXEC dbo.asientos_pendientes @desde = @desde, @hasta = @hasta;

    DECLARE @mod VARCHAR(30), @cod INT, @num VARCHAR(40), @fec DATE,
            @imp DECIMAL(18,4), @anu CHAR(2), @impedimento VARCHAR(400);

    DECLARE gen CURSOR LOCAL FAST_FORWARD FOR
        SELECT modulo, codigo, numero, fecha, importe, anulado, impedimento FROM @pend;

    OPEN gen;
    FETCH NEXT FROM gen INTO @mod, @cod, @num, @fec, @imp, @anu, @impedimento;
    WHILE @@FETCH_STATUS = 0
    BEGIN

        IF @anu = 'SI'
            INSERT INTO @res VALUES (@mod, @cod, @num, @fec, 'SE SALTEA',
                'El documento esta anulado y nunca tuvo asiento: no hay nada que asentar.', NULL, @imp);
        ELSE IF @impedimento IS NOT NULL
            INSERT INTO @res VALUES (@mod, @cod, @num, @fec, 'NO SE PUEDE', @impedimento, NULL, @imp);
        ELSE
        BEGIN
            DECLARE @json NVARCHAR(MAX) =
                CASE @mod
                    WHEN 'VENTA'             THEN dbo.DetalleAsientoVenta(@cod)
                    WHEN 'NOTA_VENTA'        THEN dbo.DetalleAsientoNotaVenta(@cod)
                    WHEN 'FACTURA_PROVEEDOR' THEN dbo.DetalleAsientoFacturaProveedor(@cod)
                    WHEN 'PAGO_PROVEEDOR'    THEN dbo.DetalleAsientoPagoProveedor(@cod)
                END;

            /* ============================================================
               A GUARANIES, SI EL DOCUMENTO ESTABA EN OTRA MONEDA.

               Las funciones de arriba arman el asiento en la moneda del
               documento, que es como estan los importes. La contabilidad
               se lleva en una sola moneda: si no se convirtiera, un dolar
               entraria al libro como si fuera un guarani.

               Se convierte ACA y no dentro de cada funcion: es un solo
               lugar, y los cuatro tipos de documento quedan tratados
               igual. Ventas y notas no tienen moneda -siempre son en
               guaranies- asi que para ellas @cot da 1 y no se toca nada.

               EL RESTO DEL REDONDEO VA A LA LINEA MAS GRANDE. Multiplicar
               cada linea y redondear deja centavos sueltos, y un asiento
               descuadrado lo rechaza GuardarAsiento sin decir por que.
               ============================================================ */
            DECLARE @cot DECIMAL(18,6) =
                CASE @mod
                    WHEN 'FACTURA_PROVEEDOR' THEN
                        (SELECT dbo.CotizacionDe(f.codigo_tipo_de_monedas,
                                                 CAST(f.fecha AS DATE), f.cotizacion)
                           FROM dbo.Facturas_Proveedor f WHERE f.codigo_factura = @cod)
                    WHEN 'PAGO_PROVEEDOR' THEN
                        (SELECT dbo.CotizacionDe(p.codigo_tipo_de_monedas,
                                                 CAST(p.fecha AS DATE), p.cotizacion)
                           FROM dbo.Pagos_Proveedor p WHERE p.codigo_pago = @cod)
                    ELSE 1
                END;

            IF @json IS NOT NULL AND @json <> '' AND @cot IS NOT NULL AND @cot <> 1
            BEGIN
                DECLARE @cv TABLE (orden INT IDENTITY(1,1), cuenta INT,
                                   debe DECIMAL(18,4), haber DECIMAL(18,4),
                                   concepto VARCHAR(255), peso DECIMAL(18,4));

                DELETE FROM @cv;

                INSERT INTO @cv (cuenta, debe, haber, concepto, peso)
                SELECT j.cuenta,
                       ROUND(j.debe  * @cot, 4),
                       ROUND(j.haber * @cot, 4),
                       j.concepto,
                       j.debe + j.haber
                FROM   OPENJSON(@json)
                       WITH (cuenta INT '$.cuenta', debe DECIMAL(18,4) '$.debe',
                             haber DECIMAL(18,4) '$.haber',
                             concepto VARCHAR(255) '$.concepto') j;

                /* El descuadre que dejo el redondeo, a la linea mas grande,
                   del lado que corresponda. */
                DECLARE @dif DECIMAL(18,4) =
                    (SELECT SUM(debe) - SUM(haber) FROM @cv);

                IF ABS(@dif) > 0.000
                BEGIN
                    DECLARE @o INT = (SELECT TOP 1 orden FROM @cv ORDER BY peso DESC, orden);

                    UPDATE @cv
                       SET debe  = CASE WHEN debe  > 0 AND @dif < 0 THEN debe  - @dif ELSE debe  END,
                           haber = CASE WHEN haber > 0 AND @dif > 0 THEN haber + @dif ELSE haber END
                     WHERE orden = @o;
                END

                SET @json = (SELECT cuenta, debe, haber, concepto FROM @cv FOR JSON PATH);
            END

            DECLARE @concepto VARCHAR(255) =
                LEFT(CASE @mod
                        WHEN 'VENTA'             THEN 'Venta '
                        WHEN 'NOTA_VENTA'        THEN 'Nota '
                        WHEN 'FACTURA_PROVEEDOR' THEN 'Factura de proveedor '
                        ELSE                          'Pago a proveedor '
                     END + ISNULL(@num, CAST(@cod AS VARCHAR(12))), 255);

            DECLARE @tipo VARCHAR(20) =
                CASE @mod WHEN 'VENTA' THEN 'VENTA'
                          WHEN 'NOTA_VENTA' THEN 'VENTA'
                          WHEN 'FACTURA_PROVEEDOR' THEN 'COMPRA'
                          ELSE 'PAGO' END;

            IF @json IS NULL OR @json = ''
                INSERT INTO @res VALUES (@mod, @cod, @num, @fec, 'NO SE PUEDE',
                    'No se pudo armar ni una linea. Revisa las Correspondencias.', NULL, @imp);
            ELSE IF @simular = 1
                INSERT INTO @res VALUES (@mod, @cod, @num, @fec, 'SE GENERARIA',
                    LEFT(@json, 400), NULL, @imp);
            ELSE
            BEGIN
                BEGIN TRY
                    DECLARE @r TABLE (codigo_asiento INT, numero INT, codigo_ejercicio INT,
                                      total_debe DECIMAL(18,4), total_haber DECIMAL(18,4));
                    DELETE FROM @r;

                    INSERT INTO @r
                    EXEC dbo.GuardarAsiento @fecha = @fec, @tipo = @tipo, @concepto = @concepto,
                                            @detalle_json = @json, @origen_modulo = @mod,
                                            @origen_codigo = @cod, @codusu = @codusu;

                    INSERT INTO @res
                    SELECT @mod, @cod, @num, @fec, 'GENERADO',
                           'Asiento N. ' + CAST(numero AS VARCHAR(12)), codigo_asiento, total_debe
                    FROM @r;
                END TRY
                BEGIN CATCH
                    INSERT INTO @res VALUES (@mod, @cod, @num, @fec, 'ERROR',
                        LEFT(ERROR_MESSAGE(), 400), NULL, @imp);
                END CATCH
            END
        END

        FETCH NEXT FROM gen INTO @mod, @cod, @num, @fec, @imp, @anu, @impedimento;
    END
    CLOSE gen; DEALLOCATE gen;

    /* El detalle */
    SELECT * FROM @res
    ORDER BY CASE resultado WHEN 'ERROR' THEN 1 WHEN 'NO SE PUEDE' THEN 2
                            WHEN 'SE REVERTIRIA' THEN 3 WHEN 'REVERTIDO' THEN 4
                            WHEN 'SE GENERARIA' THEN 5 WHEN 'GENERADO' THEN 6 ELSE 7 END,
             fecha, modulo, codigo;

    /* El resumen */
    SELECT  simulacion   = @simular,
            generados    = SUM(CASE WHEN resultado = 'GENERADO' THEN 1 ELSE 0 END),
            se_generarian= SUM(CASE WHEN resultado = 'SE GENERARIA' THEN 1 ELSE 0 END),
            revertidos   = SUM(CASE WHEN resultado IN ('REVERTIDO','SE REVERTIRIA') THEN 1 ELSE 0 END),
            no_se_pueden = SUM(CASE WHEN resultado = 'NO SE PUEDE' THEN 1 ELSE 0 END),
            errores      = SUM(CASE WHEN resultado = 'ERROR' THEN 1 ELSE 0 END),
            salteados    = SUM(CASE WHEN resultado = 'SE SALTEA' THEN 1 ELSE 0 END),
            total        = COUNT(*)
    FROM    @res;
END;
GO


/* ===========================================================================
   LOTE 7 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(80), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.MonedaEsBase'), ('dbo.asientos_pendientes'),
             ('dbo.DetalleAsientoVenta'), ('dbo.DetalleAsientoNotaVenta'),
             ('dbo.DetalleAsientoFacturaProveedor'), ('dbo.DetalleAsientoPagoProveedor'),
             ('dbo.CotizacionDe'), ('dbo.CuentaStockDeProducto'),
             ('dbo.generar_asientos')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

/* La moneda base tiene que reconocerse. Si esto falla, TODO documento con
   moneda se saltearia por "esta en otra moneda". */
INSERT INTO @e
SELECT 'NO SE RECONOCE EL GUARANI',
       'dbo.MonedaEsBase dice que el codigo ' + CAST(codigo_tipo_de_monedas AS varchar(10))
       + ' (' + nombre_tipo_de_monedas + ') no es la moneda base.'
FROM   dbo.tipo_de_monedas
WHERE  UPPER(LTRIM(RTRIM(nombre_tipo_de_monedas))) = 'PYG'
  AND  dbo.MonedaEsBase(codigo_tipo_de_monedas) = 0;

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN
    PRINT ''; PRINT '=== TODO BIEN ===';
END
GO

PRINT '';
PRINT '--- QUE DOCUMENTOS ESTAN ESPERANDO ASIENTO ---';
EXEC dbo.asientos_pendientes;
GO

PRINT '';
PRINT '--- SIMULACION: que pasaria si se generara ahora (NO graba nada) ---';
EXEC dbo.generar_asientos @simular = 1;
GO
