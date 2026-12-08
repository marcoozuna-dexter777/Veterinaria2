/* ===========================================================================
   DOS ARREGLOS DE CONTABILIDAD

   1. La nota de credito acreditaba SIEMPRE "Deudores por Ventas", sin mirar
      como se habia cobrado la venta original.
   2. El tipo de cobro "prueba" sin cuenta ni uso.

   El tercer punto -los tipos de producto sin cuenta- NO esta aca: el
   catalogo de tipos resulto ser casi todo de prueba ("tttt", "ggg",
   "Tonto", "popo") y mapearlos no arreglaria nada. Ese hay que decidirlo.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.DetalleAsientoNotaVenta') IS NULL
BEGIN
    PRINT 'ERROR: faltan los asientos automaticos. Corre antes conexion/asientos_automaticos.sql.';
    THROW 58000, 'Faltan los asientos automaticos. No se cambio nada.', 1;
END
GO


/* ===========================================================================
   LOTE 1 - LA NOTA DE CREDITO TIENE QUE ACREDITAR LO QUE LA VENTA DEBITO

   EL PROBLEMA, MEDIDO. La venta 14 se cobro entera en EFECTIVO: el asiento
   debito Caja por 15.539,06. La nota de credito 2, que devuelve 10.359,38
   de esa misma venta, acreditaba "Deudores por Ventas", una cuenta que
   nunca se habia tocado. Resultado: el activo quedo con Deudores en
   -10.359,38, un saldo acreedor en una cuenta del activo, que es
   imposible. El Balance General cuadraba igual, porque el error estaba
   dentro del activo.

   LA REGLA CORRECTA: la nota acredita lo mismo que la venta debito.
   - La parte de la venta que estaba COBRADA se devuelve por donde entro
     (caja, banco, tarjeta), en la misma proporcion en que se cobro.
   - La parte que seguia a credito baja de "Deudores por Ventas".
   - Si la nota no apunta a ninguna venta, o la venta no tiene cobros
     registrados, se mantiene el comportamiento viejo: todo a Deudores. Es
     lo unico que se puede saber en ese caso.

   EL RESTO SE PONE EN LA LINEA MAS GRANDE. Repartir en proporcion deja
   centavos sueltos; si se los dejara afuera el asiento no cuadraria y
   GuardarAsiento lo rechazaria sin explicar por que.
   =========================================================================== */
CREATE OR ALTER FUNCTION dbo.DetalleAsientoNotaVenta(@codigo_nota INT)
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @clase VARCHAR(30), @total DECIMAL(18,4), @venta INT;
    SELECT @clase = UPPER(LTRIM(RTRIM(ISNULL(clase, '')))),
           @total = total, @venta = codigo_venta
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

    /* ---- LA CONTRAPARTIDA ----
       Se calcula como el resto y no como el "total" de la cabecera: asi el
       asiento cuadra aunque la cabecera y el detalle difieran por redondeo,
       y la diferencia queda a la vista en vez de hacer fallar todo. */
    DECLARE @d DECIMAL(18,4) = ISNULL((SELECT SUM(debe)  FROM @l), 0);
    DECLARE @h DECIMAL(18,4) = ISNULL((SELECT SUM(haber) FROM @l), 0);
    DECLARE @resto DECIMAL(18,4) = ABS(@d - @h);

    IF @resto > 0.004
    BEGIN
        /* Como se habia cobrado la venta de origen */
        DECLARE @venta_total DECIMAL(18,4) = 0, @cobrado DECIMAL(18,4) = 0;

        IF @venta IS NOT NULL
        BEGIN
            SELECT @venta_total = ISNULL(total, 0) FROM dbo.Ventas WHERE codigo_venta = @venta;
            SELECT @cobrado = ISNULL(SUM(importe), 0)
              FROM dbo.Ventas_Pagos WHERE codigo_venta = @venta;
        END

        DECLARE @cob TABLE (orden INT IDENTITY(1,1), cuenta INT,
                            importe DECIMAL(18,4), parte DECIMAL(18,4));

        /* Un medio de cobro sin cuenta mapeada invalida el reparto entero:
           mejor caer al comportamiento viejo que inventar la mitad. */
        DECLARE @sin_cuenta INT = 0;

        IF @venta IS NOT NULL AND @cobrado > 0.004 AND @venta_total > 0.004
        BEGIN
            INSERT INTO @cob (cuenta, importe, parte)
            SELECT dbo.CuentaDeCatalogo('TIPO_COBRO', p.codigo_tipo_cobro, 'UNICA'),
                   SUM(p.importe), 0
              FROM dbo.Ventas_Pagos p
             WHERE p.codigo_venta = @venta
             GROUP BY p.codigo_tipo_cobro
             HAVING SUM(p.importe) > 0.004;

            SELECT @sin_cuenta = COUNT(*) FROM @cob WHERE cuenta IS NULL;
        END

        IF @sin_cuenta > 0 DELETE FROM @cob;

        /* Cuanto de la nota vuelve por donde entro la plata */
        DECLARE @al_contado DECIMAL(18,4) = 0;

        IF EXISTS (SELECT 1 FROM @cob)
        BEGIN
            /* Si la venta estaba cobrada a medias, solo esa proporcion
               vuelve por caja; el resto baja del saldo del cliente. */
            SET @al_contado = ROUND(@resto *
                CASE WHEN @cobrado >= @venta_total THEN 1
                     ELSE @cobrado / @venta_total END, 4);

            UPDATE @cob SET parte = ROUND(@al_contado * importe / @cobrado, 4);

            /* El resto del redondeo va a la linea mas grande. Se la busca
               por importe y no por el orden del IDENTITY: el orden en que
               un INSERT ... SELECT numera las filas no esta garantizado. */
            DECLARE @repartido DECIMAL(18,4) = (SELECT SUM(parte) FROM @cob);
            UPDATE @cob SET parte = parte + (@al_contado - @repartido)
             WHERE orden = (SELECT TOP 1 orden FROM @cob ORDER BY importe DESC, orden);

            INSERT INTO @l (cuenta, debe, haber, concepto)
            SELECT c.cuenta,
                   CASE WHEN @h > @d THEN c.parte ELSE 0 END,
                   CASE WHEN @d > @h THEN c.parte ELSE 0 END,
                   CASE WHEN @credito = 1 THEN 'Devuelto al cliente' ELSE 'Cobrado al cliente' END
              FROM @cob c
             WHERE ABS(c.parte) > 0.004;
        END

        /* Lo que quede: el saldo del cliente */
        DECLARE @a_clientes DECIMAL(18,4) = @resto - ISNULL((SELECT SUM(parte) FROM @cob), 0);

        IF ABS(@a_clientes) > 0.004
            INSERT INTO @l
            SELECT dbo.CuentaDe('CLIENTES'),
                   CASE WHEN @h > @d THEN @a_clientes ELSE 0 END,
                   CASE WHEN @d > @h THEN @a_clientes ELSE 0 END,
                   CASE WHEN @credito = 1 THEN 'Menos saldo del cliente'
                                          ELSE 'Mas saldo del cliente' END;
    END

    RETURN (SELECT cuenta, debe, haber, concepto FROM @l WHERE cuenta IS NOT NULL FOR JSON PATH);
END;
GO


/* ===========================================================================
   LOTE 2 - EL TIPO DE COBRO "prueba"

   Cero usos y sin cuenta: era la unica correspondencia obligatoria sin
   mapear. Se le da de baja en vez de mapearlo, porque no es un medio de
   cobro real. No se borra: hay pantallas que lo pueden tener referenciado.
   =========================================================================== */
UPDATE dbo.tipo_cobros
   SET fecha_baja = SYSDATETIME()
 WHERE nombre_tipo_cobro = 'prueba'
   AND fecha_baja IS NULL
   AND NOT EXISTS (SELECT 1 FROM dbo.Ventas_Pagos p
                    WHERE p.codigo_tipo_cobro = tipo_cobros.codigo_tipo_cobro);

PRINT 'Tipos de cobro dados de baja = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO


/* ===========================================================================
   LOTE 3 - COMO QUEDARIA AHORA LA NOTA 2 (NO GRABA NADA)

   Esto solo MUESTRA lo que armaria la funcion nueva. El asiento que ya esta
   grabado con la cuenta equivocada NO se corrige solo: hay que anularlo
   desde Asientos y volver a generar. No se puede editar un asiento
   (Ley 1034/83, art. 77).
   =========================================================================== */
PRINT '';
PRINT '--- LA NOTA DE CREDITO, RECALCULADA ---';

DECLARE @n INT = (SELECT TOP 1 codigo_nota FROM dbo.Notas_Venta
                   WHERE fecha_baja IS NULL ORDER BY codigo_nota);

IF @n IS NULL PRINT '  no hay ninguna nota viva';
ELSE
BEGIN
    SELECT nota = @n, p.codigo, p.nombre, j.debe, j.haber, j.concepto
      FROM OPENJSON(dbo.DetalleAsientoNotaVenta(@n))
           WITH (cuenta INT '$.cuenta', debe DECIMAL(18,4) '$.debe',
                 haber DECIMAL(18,4) '$.haber', concepto VARCHAR(255) '$.concepto') j
      JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = j.cuenta;

    SELECT cuadra = CASE WHEN ABS(SUM(j.debe) - SUM(j.haber)) < 0.005 THEN 'SI' ELSE 'NO' END,
           total_debe = SUM(j.debe), total_haber = SUM(j.haber)
      FROM OPENJSON(dbo.DetalleAsientoNotaVenta(@n))
           WITH (debe DECIMAL(18,4) '$.debe', haber DECIMAL(18,4) '$.haber') j;
END
GO

PRINT '';
PRINT '--- LOS TIPOS DE PRODUCTO, CON CUANTO SE USAN DE VERDAD ---';
PRINT '--- (para decidir cuales valen la pena mapear) ---';
SELECT  t.codtip, t.nomtip,
        productos = (SELECT COUNT(*) FROM dbo.productos p WHERE p.codtip = t.codtip),
        vendidos  = (SELECT COUNT(*) FROM dbo.Ventas_Detalle d
                      JOIN dbo.productos p2 ON p2.codigo_producto = d.codigo_producto
                     WHERE p2.codtip = t.codtip),
        baja = CASE WHEN t.fecha_baja IS NULL THEN 'no' ELSE 'SI' END
FROM    dbo.tipodeproducto t
ORDER   BY productos DESC, vendidos DESC, t.codtip;
GO
