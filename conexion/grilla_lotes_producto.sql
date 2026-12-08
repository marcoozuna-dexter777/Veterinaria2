/* =========================================================================
   LA GRILLA DE LOTES NO DECIA DE QUE PRODUCTO ES CADA LOTE

   Se corre en SSMS. Idempotente: se puede volver a correr, no duplica
   campos y no borra nada.

   QUE PASABA: la pantalla de Lotes mostraba codigo de lote, fecha de
   emision, fecha de vencimiento y estado. Nada mas. Con 51 lotes cargados,
   saber que el lote 56 vence el 30/10 no sirve de nada si no se sabe de que
   producto es. Era un pendiente anotado desde que se armo el modulo de
   stock: stock.sql le agrego a dbo.lote_productos las columnas
   codigo_producto y numero_lote, pero nadie las registro en dbo.campos, que
   es lo que decide que columnas salen en la grilla.

   POR QUE EL NOMBRE DEL PRODUCTO VA EN UNA SUBCONSULTA Y NO EN UN JOIN

   El FROM de cada grilla vive en la columna camposjoin, cargado en UNA sola
   fila -la del codcamp mas bajo-. Agregarle un JOIN a dbo.productos obliga
   a reescribir ese texto completo, y si queda mal la grilla de Lotes deja
   de cargar entera. Una subconsulta correlacionada da el mismo resultado,
   entra en el SELECT DISTINCT que arma dbo.listar y no toca el FROM: el
   riesgo de romper lo que ya funciona es cero.

   Si algun dia se necesita filtrar u ordenar por el nombre del producto
   desde la base, ahi si conviene pasarlo a JOIN.
   ========================================================================= */

SET NOCOUNT ON;
GO

DECLARE @codtab INT = (SELECT TOP 1 codtab FROM dbo.tabla
                       WHERE nomtab = 'lote_productos' ORDER BY codtab);

IF @codtab IS NULL
BEGIN
    PRINT 'ERROR: la tabla lote_productos no esta registrada en dbo.tabla.';
    PRINT 'Las grillas registradas son:';
    SELECT codtab, nomtab FROM dbo.tabla ORDER BY nomtab;
    RETURN;
END

/* -------------------------------------------------------------------------
   1. EL PRODUCTO

   Subconsulta correlacionada: no toca el camposjoin. LEFT por naturaleza
   -devuelve NULL si el lote no tiene producto cargado-, que es lo correcto:
   los lotes viejos, de antes de que la columna existiera, lo tienen en NULL
   y tienen que seguir apareciendo en la lista.
   ------------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM dbo.campos
               WHERE codtab = @codtab AND nomcamp1 = 'nombre_producto')
BEGIN
    INSERT INTO dbo.campos (codtab, nomcamp, nomcamp1, nomcampver,
                            estado, visible, filtro, orden)
    VALUES (@codtab,
            '(SELECT TOP 1 p.nombre FROM dbo.productos p WHERE p.codigo_producto = dbo.lote_productos.codigo_producto)',
            'nombre_producto', 'PRODUCTO',
            'SI', 'SI', 'NO', 2);
    PRINT 'Campo PRODUCTO agregado.';
END
ELSE
    PRINT 'El campo PRODUCTO ya estaba.';

/* -------------------------------------------------------------------------
   2. EL NUMERO DE LOTE

   Es el numero que viene impreso en la caja -'INI-20-D', 'VTO-20261030'-,
   distinto del codigo interno del lote. Es el que la gente lee.
   ------------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM dbo.campos
               WHERE codtab = @codtab AND nomcamp1 = 'numero_lote')
BEGIN
    INSERT INTO dbo.campos (codtab, nomcamp, nomcamp1, nomcampver,
                            estado, visible, filtro, orden)
    VALUES (@codtab, 'dbo.lote_productos.numero_lote',
            'numero_lote', 'NUMERO DE LOTE',
            'SI', 'SI', 'SI', 3);
    PRINT 'Campo NUMERO DE LOTE agregado.';
END
ELSE
    PRINT 'El campo NUMERO DE LOTE ya estaba.';
GO

/* -------------------------------------------------------------------------
   3. EL ORDEN DE LAS COLUMNAS

   Los dos campos nuevos entran en 2 y 3, asi que los que estaban se corren.
   Se numeran TODOS por su nombre y no por su codcamp: el criterio del resto
   del sistema es ISNULL(orden, codcamp), y dejar algunos en NULL los manda
   al final sin avisar.

   PRODUCTO va segundo, pegado al codigo: es el dato que se busca primero.
   ------------------------------------------------------------------------- */
DECLARE @t INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'lote_productos' ORDER BY codtab);

UPDATE dbo.campos SET orden = 1  WHERE codtab = @t AND nomcamp1 = 'Codigo_lote';
UPDATE dbo.campos SET orden = 2  WHERE codtab = @t AND nomcamp1 = 'nombre_producto';
UPDATE dbo.campos SET orden = 3  WHERE codtab = @t AND nomcamp1 = 'numero_lote';
UPDATE dbo.campos SET orden = 4  WHERE codtab = @t AND nomcamp1 = 'Fecha_emision';
UPDATE dbo.campos SET orden = 5  WHERE codtab = @t AND nomcamp1 = 'Fecha_vencimiento';
UPDATE dbo.campos SET orden = 6  WHERE codtab = @t AND nomcamp1 = 'codesta';
UPDATE dbo.campos SET orden = 7  WHERE codtab = @t AND nomcamp1 = 'fecha_alta';
UPDATE dbo.campos SET orden = 8  WHERE codtab = @t AND nomcamp1 = 'codusu';
UPDATE dbo.campos SET orden = 9  WHERE codtab = @t AND nomcamp1 = 'fecha_modificacion';
UPDATE dbo.campos SET orden = 10 WHERE codtab = @t AND nomcamp1 = 'usuario_modificacion';
UPDATE dbo.campos SET orden = 11 WHERE codtab = @t AND nomcamp1 = 'fecha_baja';
GO

/* -------------------------------------------------------------------------
   4. COMPROBACION

   Lo que importa es que las columnas que SE VEN (estado='SI') sean
   exactamente las que devuelve el listado, y en el mismo orden: el <thead>
   y los datos se mapean POR POSICION, asi que una de mas o de menos corre
   todas las celdas una columna.
   ------------------------------------------------------------------------- */
DECLARE @t2 INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'lote_productos' ORDER BY codtab);

PRINT '--- columnas que va a mostrar la grilla de Lotes ---';
SELECT orden, nomcampver, nomcamp1, estado, visible
FROM dbo.campos
WHERE codtab = @t2 AND estado = 'SI'
ORDER BY ISNULL(orden, codcamp), codcamp;

PRINT '--- probar que el listado sale sin error ---';
PRINT 'Corre esto y compara la cantidad de columnas con la lista de arriba:';
PRINT '    EXEC listar ''lote_productos'';';
GO
