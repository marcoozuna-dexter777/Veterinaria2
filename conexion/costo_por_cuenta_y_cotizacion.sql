/* ===========================================================================
   PUNTO 8: EL COSTO REPARTIDO POR CUENTA, Y LA COTIZACION

   Dos limitaciones que venian juntas en contabilidad-que-falta.md:

   1. El asiento de una compra manda TODA la mercaderia a una sola cuenta,
      porque Facturas_Proveedor no tiene lineas.
   2. Un documento en otra moneda no se asienta: se saltea con el motivo
      escrito, porque no se sabe a que cotizacion tomarlo.

   ===========================================================================
   1. EL COSTO: NO HACE FALTA UNA TABLA DE LINEAS
   ===========================================================================

   La solucion obvia era crear Facturas_Proveedor_Detalle y rehacer la
   pantalla de facturas para cargar lineas. Es mucho trabajo y, sobre todo,
   seria pedirle al usuario que vuelva a escribir algo que el sistema YA
   TIENE: la factura se engancha a sus recepciones, y las recepciones si
   tienen detalle, con producto y cantidad.

   Asi que el reparto sale de ahi. Ventajas de hacerlo de este lado:
   - no hay datos nuevos que cargar ni pantalla que cambiar;
   - no hay dos verdades: el costo por producto es el que entro al deposito,
     el mismo que ya movio el stock;
   - una factura cargada a mano, sin recepcion, sigue andando como hasta
     ahora, contra la cuenta por defecto.

   ===========================================================================
   2. LA COTIZACION: USAR LA DEL DIA EN VEZ DE NO ASENTAR
   ===========================================================================

   Lo correcto a futuro es congelar la cotizacion EN el documento al
   grabarlo, y para eso se agrega la columna. Pero mientras la pantalla no
   la cargue, saltear el documento es peor que tomarlo a la cotizacion de su
   propia fecha: un documento sin asentar no aparece en ningun libro.

   El orden es: la guardada en el documento, si esta; si no, la de esa
   fecha; si no, la ultima anterior. Y si no hay ninguna, recien ahi se
   saltea, con el motivo escrito. Nunca se inventa un 1.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO


/* ===========================================================================
   LOTE 1 - COMPROBAR LOS NOMBRES ANTES DE ESCRIBIR NADA

   Las dos tablas que enganchan factura con recepcion estaban vacias, asi
   que sus nombres de columna no se podian deducir mirando datos. Se
   verificaron contra INFORMATION_SCHEMA el 2026-11-12: el detalle de
   recepcion usa 'cantidad' y 'precio', no 'cantidad_recibida' ni
   'precio_unitario', que es con lo que fallo el primer intento.

   QUE PASA SI IGUAL ALGUNO NO COINCIDE. Este lote lo avisa con el nombre
   exacto, pero NO PUEDE FRENAR EL RESTO DEL SCRIPT: un THROW corta su lote
   y SQL Server sigue con el siguiente, y un guard tampoco sirve porque
   'CREATE FUNCTION' tiene que ser la primera instruccion de su lote.

   Lo que pasaria entonces, y por que no rompe nada:
   - las funciones fallan al crearse y queda la version anterior, que es la
     que esta funcionando hoy;
   - las dos columnas 'cotizacion' se agregan igual, y sobran sin molestar.

   O sea: el script no habria hecho su trabajo, pero tampoco deja el
   sistema peor. Si ves el aviso, mandame la lista de columnas que imprime
   y lo corrijo.
   =========================================================================== */
/* La marca de corte va en una tabla temporal y no en una variable: una
   variable NO SOBREVIVE a un GO, y por eso la version anterior aviso que no
   iba a aplicar nada y despues aplico igual los lotes siguientes. Una
   #temporal vive hasta que termina la sesion, asi que cada lote la puede
   mirar. */
IF OBJECT_ID('tempdb..#cortar') IS NOT NULL DROP TABLE #cortar;

DECLARE @falta VARCHAR(500) = NULL;

IF OBJECT_ID('dbo.Facturas_Proveedor_Recepcion') IS NULL
    SET @falta = 'No existe dbo.Facturas_Proveedor_Recepcion.';
ELSE IF COL_LENGTH('dbo.Facturas_Proveedor_Recepcion','codigo_factura') IS NULL
     OR COL_LENGTH('dbo.Facturas_Proveedor_Recepcion','codigo_recepcion') IS NULL
    SET @falta = 'dbo.Facturas_Proveedor_Recepcion no tiene codigo_factura y codigo_recepcion.';
ELSE IF COL_LENGTH('dbo.Detalles_Recepcion','codigo_recepcion') IS NULL
     OR COL_LENGTH('dbo.Detalles_Recepcion','codigo_producto') IS NULL
    SET @falta = 'dbo.Detalles_Recepcion no tiene codigo_recepcion y codigo_producto.';
ELSE IF COL_LENGTH('dbo.productos','codtip') IS NULL
    SET @falta = 'dbo.productos no tiene codtip.';
ELSE IF COL_LENGTH('dbo.Detalles_Recepcion','cantidad') IS NULL
     OR COL_LENGTH('dbo.Detalles_Recepcion','precio') IS NULL
    SET @falta = 'dbo.Detalles_Recepcion no tiene cantidad y precio.';
ELSE IF COL_LENGTH('dbo.Cotizaciones','valor') IS NULL
     OR COL_LENGTH('dbo.Cotizaciones','fecha') IS NULL
     OR COL_LENGTH('dbo.Cotizaciones','codigo_tipo_de_monedas') IS NULL
    SET @falta = 'dbo.Cotizaciones no tiene valor, fecha y codigo_tipo_de_monedas.';

IF @falta IS NOT NULL
BEGIN
    CREATE TABLE #cortar (motivo VARCHAR(500));
    INSERT INTO #cortar VALUES (@falta);

    PRINT '*** UN NOMBRE DE COLUMNA NO COINCIDE. Mandame lo que imprime abajo. ***';
    PRINT '*** Las funciones no se van a poder crear; queda la version anterior. ***';
    PRINT @falta;

    SELECT tabla = TABLE_NAME, columna = COLUMN_NAME, tipo = DATA_TYPE
    FROM   INFORMATION_SCHEMA.COLUMNS
    WHERE  TABLE_NAME IN ('Facturas_Proveedor_Recepcion','Facturas_Proveedor_Compra',
                          'Detalles_Recepcion','Cotizaciones')
    ORDER  BY TABLE_NAME, ORDINAL_POSITION;

    THROW 61000, 'Faltan columnas esperadas. No se cambio nada.', 1;
END

PRINT 'Los nombres de columna son los esperados.';

GO


/* ===========================================================================
   LOTE 2 - A QUE CUENTA DE STOCK VA UN PRODUCTO

   Por su tipo, en Correspondencias. Si el tipo no esta mapeado cae en
   STOCK_DEFECTO: es mejor que el asiento salga, aunque sea a la cuenta
   general, a que no salga.
   =========================================================================== */
CREATE OR ALTER FUNCTION dbo.CuentaStockDeProducto(@codigo_producto INT)
RETURNS INT
AS
BEGIN
    DECLARE @cuenta INT;

    SELECT TOP 1 @cuenta = c.codigo_cuenta
    FROM   dbo.productos p
    JOIN   dbo.Cuentas_Catalogo c
           ON c.catalogo = 'TIPO_PRODUCTO'
          AND c.codigo_registro = p.codtip
          AND c.rol = 'STOCK'
    WHERE  p.codigo_producto = @codigo_producto
      AND  c.codigo_cuenta IS NOT NULL;

    RETURN ISNULL(@cuenta, dbo.CuentaDe('STOCK_DEFECTO'));
END;
GO


/* ===========================================================================
   LOTE 3 - EL ASIENTO DE LA COMPRA, REPARTIDO

   El reparto es PROPORCIONAL al valor de lo recibido, no por partes
   iguales: una caja de antibioticos y una bolsa de alimento no valen lo
   mismo.

   EL RESTO DEL REDONDEO VA A LA LINEA MAS GRANDE. Repartir en proporcion
   deja centavos sueltos; si se los dejara afuera el asiento no cuadraria y
   GuardarAsiento lo rechazaria sin explicar por que.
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

    /* La mercaderia se calcula como el resto y no sumando gravado + exento:
       si el desglose no suma exactamente el total, el resto deja el asiento
       cuadrado y la diferencia visible, en vez de hacer fallar todo. */
    DECLARE @iva DECIMAL(18,4) = @i10 + @i5;
    DECLARE @mercaderia DECIMAL(18,4) = @total - @iva;

    IF @mercaderia > 0.004
    BEGIN
        /* Lo recibido en esta factura, agrupado por la cuenta que le toca a
           cada producto. El valor sale del detalle de recepcion. */
        DECLARE @rep TABLE (orden INT IDENTITY(1,1), cuenta INT,
                            valor DECIMAL(18,4), parte DECIMAL(18,4));

        INSERT INTO @rep (cuenta, valor, parte)
        SELECT  dbo.CuentaStockDeProducto(d.codigo_producto),
                SUM(ISNULL(d.cantidad, 0) * ISNULL(d.precio, 0)),
                0
        FROM    dbo.Facturas_Proveedor_Recepcion fr
        JOIN    dbo.Detalles_Recepcion d ON d.codigo_recepcion = fr.codigo_recepcion
        WHERE   fr.codigo_factura = @codigo_factura
        GROUP   BY dbo.CuentaStockDeProducto(d.codigo_producto)
        HAVING  SUM(ISNULL(d.cantidad, 0) * ISNULL(d.precio, 0)) > 0.004;

        DECLARE @base DECIMAL(18,4) = ISNULL((SELECT SUM(valor) FROM @rep), 0);

        IF @base > 0.004 AND NOT EXISTS (SELECT 1 FROM @rep WHERE cuenta IS NULL)
        BEGIN
            /* Proporcional al valor recibido */
            UPDATE @rep SET parte = ROUND(@mercaderia * valor / @base, 4);

            DECLARE @repartido DECIMAL(18,4) = (SELECT SUM(parte) FROM @rep);

            /* El resto, a la linea mas grande. Se la busca por valor y no
               por el orden del IDENTITY: el orden en que un INSERT ...
               SELECT numera las filas no esta garantizado. */
            UPDATE @rep SET parte = parte + (@mercaderia - @repartido)
             WHERE orden = (SELECT TOP 1 orden FROM @rep ORDER BY valor DESC, orden);

            INSERT INTO @l (cuenta, debe, haber, concepto)
            SELECT r.cuenta, r.parte, 0,
                   LEFT('Mercaderia - ' + ISNULL(p.nombre, 'sin cuenta'), 255)
            FROM   @rep r
            LEFT   JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = r.cuenta
            WHERE  ABS(r.parte) > 0.004;
        END
        ELSE
        BEGIN
            /* Factura sin recepciones enganchadas -cargada a mano-, o con
               algun producto cuya cuenta no se pudo resolver. Va entera a la
               cuenta por defecto, que es como venia funcionando. */
            INSERT INTO @l VALUES (dbo.CuentaDe('STOCK_DEFECTO'), @mercaderia, 0,
                                   'Mercaderia e insumos');
        END
    END

    /* Lo que se le queda debiendo */
    IF @total > 0
        INSERT INTO @l VALUES (dbo.CuentaDe('PROVEEDORES'), 0, @total, 'Deuda con el proveedor');

    RETURN (SELECT cuenta, debe, haber, concepto FROM @l WHERE cuenta IS NOT NULL FOR JSON PATH);
END;
GO


/* ===========================================================================
   LOTE 4 - LA COTIZACION

   La columna en el documento es para cuando la pantalla la cargue: ahi se
   congela al grabar y deja de depender de lo que diga la tabla despues.
   Mientras tanto, CotizacionDe cae en la del dia.
   =========================================================================== */
IF COL_LENGTH('dbo.Facturas_Proveedor', 'cotizacion') IS NULL
BEGIN
    ALTER TABLE dbo.Facturas_Proveedor ADD cotizacion DECIMAL(18,6) NULL;
    PRINT 'Facturas_Proveedor.cotizacion agregada.';
END
ELSE PRINT 'Facturas_Proveedor.cotizacion ya estaba.';
GO

IF COL_LENGTH('dbo.Pagos_Proveedor', 'cotizacion') IS NULL
BEGIN
    ALTER TABLE dbo.Pagos_Proveedor ADD cotizacion DECIMAL(18,6) NULL;
    PRINT 'Pagos_Proveedor.cotizacion agregada.';
END
ELSE PRINT 'Pagos_Proveedor.cotizacion ya estaba.';
GO

/* Devuelve NULL si no hay ninguna. NULL es "no se", y el que llama lo
   trata como motivo para saltear el documento. Devolver 1 seria peor que
   no asentar: dejaria un asiento con numeros inventados que cuadra y
   miente. */
CREATE OR ALTER FUNCTION dbo.CotizacionDe
    (@codigo_tipo_de_monedas INT, @fecha DATE, @guardada DECIMAL(18,6))
RETURNS DECIMAL(18,6)
AS
BEGIN
    /* Moneda base: no hay nada que convertir. */
    IF dbo.MonedaEsBase(@codigo_tipo_de_monedas) = 1 RETURN 1;

    /* 1. La del documento, si alguien la congelo al grabar. */
    IF @guardada IS NOT NULL AND @guardada > 0 RETURN @guardada;

    DECLARE @c DECIMAL(18,6);

    /* 2. La de esa misma fecha. */
    SELECT TOP 1 @c = valor
    FROM   dbo.Cotizaciones
    WHERE  codigo_tipo_de_monedas = @codigo_tipo_de_monedas
      AND  CAST(fecha AS DATE) = @fecha
    ORDER  BY fecha DESC;

    /* 3. La ultima anterior. Una cotizacion vieja es una aproximacion y hay
          que saberlo; que no haya asiento no ayuda a nadie. */
    IF @c IS NULL
        SELECT TOP 1 @c = valor
        FROM   dbo.Cotizaciones
        WHERE  codigo_tipo_de_monedas = @codigo_tipo_de_monedas
          AND  CAST(fecha AS DATE) <= @fecha
        ORDER  BY fecha DESC;

    RETURN @c;
END;
GO


/* ===========================================================================
   LOTE 5 - COMPROBAR
   =========================================================================== */
IF OBJECT_ID('tempdb..#cortar') IS NOT NULL
BEGIN
    PRINT '';
    PRINT '*** EL SCRIPT NO HIZO SU TRABAJO: un nombre de columna no coincide. ***';
    PRINT '*** Quedo la version anterior de las funciones. Mandame esto: ***';
    SELECT * FROM #cortar;
    DROP TABLE #cortar;
    RETURN;
END

DECLARE @e TABLE (que VARCHAR(70), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.CuentaStockDeProducto'), ('dbo.CotizacionDe'),
             ('dbo.DetalleAsientoFacturaProveedor')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

INSERT INTO @e
SELECT 'FALTA LA COLUMNA', t.n + '.cotizacion'
FROM (VALUES ('dbo.Facturas_Proveedor'), ('dbo.Pagos_Proveedor')) t(n)
WHERE COL_LENGTH(t.n, 'cotizacion') IS NULL;

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN PRINT ''; PRINT '=== TODO BIEN ==='; END
GO

PRINT '';
PRINT '--- A QUE CUENTA IRIA CADA PRODUCTO ---';
SELECT  p.codigo_producto, p.nombre,
        tipo = t.nomtip,
        cuenta = (SELECT c.codigo + ' ' + c.nombre FROM dbo.Plan_Cuentas c
                   WHERE c.codigo_cuenta = dbo.CuentaStockDeProducto(p.codigo_producto))
FROM    dbo.productos p
LEFT    JOIN dbo.tipodeproducto t ON t.codtip = p.codtip
WHERE   p.fecha_baja IS NULL;
GO

PRINT '';
PRINT '--- COTIZACIONES QUE SE VAN A PODER USAR ---';
SELECT  m.nombre_tipo_de_monedas,
        cotizaciones = COUNT(c.codigo_cotizacion),
        ultima = MAX(c.fecha),
        es_base = dbo.MonedaEsBase(m.codigo_tipo_de_monedas)
FROM    dbo.tipo_de_monedas m
LEFT    JOIN dbo.Cotizaciones c ON c.codigo_tipo_de_monedas = m.codigo_tipo_de_monedas
                               AND c.fecha_baja IS NULL
WHERE   m.fecha_baja IS NULL
GROUP   BY m.nombre_tipo_de_monedas, m.codigo_tipo_de_monedas
ORDER   BY m.nombre_tipo_de_monedas;
GO
