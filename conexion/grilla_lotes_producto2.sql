/* =========================================================================
   LA COLUMNA PRODUCTO DE LA GRILLA DE LOTES  (segundo intento)

   Se corre en SSMS. Idempotente.

   QUE PASO CON EL PRIMER SCRIPT: agrego bien NUMERO DE LOTE, pero el campo
   PRODUCTO no entro y el script no lo dijo. El motivo es que los dos INSERT
   estaban en el mismo lote y sin SET XACT_ABORT ON: un error de sentencia
   -la expresion del producto no entraba en dbo.campos.nomcamp- aborta SOLO
   esa sentencia y el lote sigue como si nada. Resultado: media columna
   agregada y un script que parecia haber andado.

   Dos cosas cambian aca:

     1. SET XACT_ABORT ON, para que un error corte en serio en vez de dejar
        el trabajo a medias.
     2. La expresion se mide ANTES de insertarla. Si no entra en la columna,
        el script lo dice y no intenta: un INSERT que trunca no es algo que
        se quiera "intentar igual".

   Y la expresion es mas corta: sin el alias p y sin el TOP 1 en una
   subconsulta que por clave primaria devuelve una fila sola.
   ========================================================================= */

SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

DECLARE @codtab INT = (SELECT TOP 1 codtab FROM dbo.tabla
                       WHERE nomtab = 'lote_productos' ORDER BY codtab);

IF @codtab IS NULL
BEGIN
    PRINT 'ERROR: lote_productos no esta registrada en dbo.tabla.';
    RETURN;
END

/* El largo real de la columna, para no adivinar. */
DECLARE @largo INT = (SELECT CAST(character_maximum_length AS INT)
                      FROM INFORMATION_SCHEMA.COLUMNS
                      WHERE table_schema = 'dbo' AND table_name = 'campos'
                        AND column_name = 'nomcamp');

DECLARE @expr VARCHAR(400) =
    '(SELECT nombre FROM dbo.productos WHERE codigo_producto=dbo.lote_productos.codigo_producto)';

PRINT 'dbo.campos.nomcamp admite ' + ISNULL(CAST(@largo AS VARCHAR(10)), '?') + ' caracteres.';
PRINT 'La expresion del producto mide ' + CAST(LEN(@expr) AS VARCHAR(10)) + '.';

IF EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @codtab AND nomcamp1 = 'nombre_producto')
BEGIN
    PRINT 'El campo PRODUCTO ya estaba. No se toca.';
END
ELSE IF @largo IS NOT NULL AND LEN(@expr) > @largo
BEGIN
    /* No entra. Se avisa con la salida, en vez de insertar algo truncado
       que despues deja la grilla sin cargar con un error de sintaxis. */
    PRINT '';
    PRINT 'NO SE PUEDE INSERTAR: la expresion no entra en la columna.';
    PRINT 'Dos salidas, las dos a mano:';
    PRINT '  a) agrandar la columna:';
    PRINT '     ALTER TABLE dbo.campos ALTER COLUMN nomcamp VARCHAR(200) NULL;';
    PRINT '     y despues volver a correr este script;';
    PRINT '  b) o dejar la grilla con NUMERO DE LOTE, que ya es suficiente';
    PRINT '     para saber de que es cada lote si los numeros son claros.';
END
ELSE
BEGIN
    INSERT INTO dbo.campos (codtab, nomcamp, nomcamp1, nomcampver,
                            estado, visible, filtro, orden)
    VALUES (@codtab, @expr, 'nombre_producto', 'PRODUCTO',
            'SI', 'SI', 'NO', 2);
    PRINT 'Campo PRODUCTO agregado.';
END
GO

/* -------------------------------------------------------------------------
   EL ORDEN, otra vez: con el producto adentro las columnas se corren.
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
   COMPROBACION: estas columnas, en este orden, son las que tiene que
   imprimir el <thead> y las que tiene que devolver el listado. Si no
   coinciden en cantidad, las celdas salen corridas.
   ------------------------------------------------------------------------- */
DECLARE @t2 INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'lote_productos' ORDER BY codtab);

PRINT '--- columnas de la grilla de Lotes ---';
SELECT ISNULL(orden, codcamp) AS posicion, nomcampver, nomcamp1
FROM dbo.campos
WHERE codtab = @t2 AND estado = 'SI'
ORDER BY ISNULL(orden, codcamp), codcamp;

PRINT 'Probar que el listado sigue saliendo:  EXEC listar ''lote_productos'';';
GO
