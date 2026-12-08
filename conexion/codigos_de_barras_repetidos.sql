/* =========================================================================
   LOS CODIGOS DE BARRAS ESTAN REPETIDOS Y POR ESO EL LECTOR NO SIRVE

   Se corre en SSMS. Este script NO BORRA NI CAMBIA NADA: solo mide y
   muestra. Al final deja, comentado, el candado para que no vuelva a pasar.

   QUE SE MIDIO (2026-10-21, probando pos-02 del plan de pruebas):
   de los 25 productos que la pantalla de venta encuentra, hay solo TRES
   codigos de barras distintos. Veinte productos comparten el mismo
   (3245451515), tres comparten otro y dos comparten el tercero.

   POR QUE ROMPE EL LECTOR: el punto de venta agrega el producto solo cuando
   lo leido identifica a UNO. Es la regla correcta. Con el codigo repetido
   veinte veces, pasar el lector muestra una lista de veinte opciones para
   elegir a mano, que es exactamente lo que el lector venia a evitar.

   El codigo del punto de venta esta bien: lo que esta mal son los datos.
   ========================================================================= */

SET NOCOUNT ON;
GO

PRINT '--- 1. codigos de barras usados por mas de un producto ---';

SELECT  codigo_barras,
        COUNT(*)                        AS cuantos_productos,
        MIN(codigo_producto)            AS primer_codigo,
        MAX(codigo_producto)            AS ultimo_codigo
FROM    dbo.productos
WHERE   codigo_barras IS NOT NULL
  AND   LTRIM(RTRIM(codigo_barras)) <> ''
GROUP BY codigo_barras
HAVING  COUNT(*) > 1
ORDER BY COUNT(*) DESC;
GO

PRINT '';
PRINT '--- 2. que productos son, para decidir cual se queda con el codigo ---';

/* Se muestra el estado y si tiene stock o movimientos: un producto de
   prueba sin stock y sin ventas se puede dar de baja sin pensarlo mucho;
   uno con movimientos hay que mirarlo. */
SELECT  p.codigo_barras,
        p.codigo_producto,
        p.nombre,
        p.codesta,
        ISNULL(s.saldo, 0)       AS stock_total,
        ISNULL(m.movimientos, 0) AS movimientos_de_stock
FROM    dbo.productos p
        LEFT JOIN (SELECT codigo_producto, SUM(cantidad) AS saldo
                   FROM dbo.Stock GROUP BY codigo_producto) s
               ON s.codigo_producto = p.codigo_producto
        LEFT JOIN (SELECT codigo_producto, COUNT(*) AS movimientos
                   FROM dbo.Movimientos_Stock GROUP BY codigo_producto) m
               ON m.codigo_producto = p.codigo_producto
WHERE   p.codigo_barras IN (SELECT codigo_barras
                            FROM dbo.productos
                            WHERE codigo_barras IS NOT NULL
                              AND LTRIM(RTRIM(codigo_barras)) <> ''
                            GROUP BY codigo_barras
                            HAVING COUNT(*) > 1)
ORDER BY p.codigo_barras, ISNULL(m.movimientos, 0) DESC, p.codigo_producto;
GO

PRINT '';
PRINT '--- 3. productos sin codigo de barras ---';
PRINT 'Estos no se pueden pasar con el lector, pero no molestan a nadie:';
PRINT 'se buscan por nombre o por codigo interno.';

SELECT  COUNT(*) AS sin_codigo_de_barras
FROM    dbo.productos
WHERE   codigo_barras IS NULL
   OR   LTRIM(RTRIM(codigo_barras)) = '';
GO

/* =========================================================================
   EL CANDADO, PARA DESPUES

   Una vez que no queden repetidos, este indice impide que vuelvan a
   entrar. Es FILTRADO a proposito: un UNIQUE comun de SQL Server trata dos
   NULL como iguales, asi que sin el WHERE no se podria tener mas de un
   producto sin codigo de barras.

   NO se crea solo: mientras haya repetidos falla, y fallar a mitad de un
   script es peor que no intentarlo. Se descomenta y se corre cuando la
   consulta 1 no devuelva ninguna fila.
   ========================================================================= */

/*
CREATE UNIQUE INDEX UQ_productos_codigo_barras
    ON dbo.productos (codigo_barras)
    WHERE codigo_barras IS NOT NULL;
GO
*/

PRINT '';
PRINT 'Si la consulta 1 no devolvio ninguna fila, descomenta el CREATE UNIQUE';
PRINT 'INDEX del final y volve a correr este script.';
GO
