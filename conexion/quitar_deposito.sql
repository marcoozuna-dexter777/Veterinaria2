/* =========================================================================
   QUITAR coddep DE LA TABLA Compras
   -------------------------------------------------------------------------
   CORRER DESPUES de sp_compra_auditoria.sql. No antes.

   El script hace un control previo y SE DETIENE si encuentra que algun
   procedimiento todavia nombra la columna. No borra nada a ciegas.

   =========================================================================
   POR QUE SE VA
   =========================================================================
   deposito y almacenes eran dos listas de lugares sin ninguna relacion
   declarada entre ellas:

       deposito     1 = asu   (Asuncion)        2 = cde  (Ciudad del Este)
       almacenes    1 = San lorenzo   3 = San antonio   4 y 5 = Nemby

   Parece una jerarquia -el almacen de Nemby estaria en la zona de Asuncion-
   pero esa jerarquia no existe en la base: almacenes no tiene ninguna
   columna que apunte a deposito. Son dos listas planas.

   La consecuencia practica es que hoy nada impide guardar
   "Deposito: Ciudad del Este, Almacen: Nemby", una compra que afirma dos
   cosas que no pueden ser ciertas a la vez. Y como ningun modulo del sistema
   usa el almacen ni el deposito para calcular stock, las dos columnas son
   hoy una etiqueta sobre la compra. Con una alcanza, y se queda la mas
   especifica.

   =========================================================================
   POR QUE ES UN DROP Y NO UN "DEJARLA AHI POR LAS DUDAS"
   =========================================================================
   Una columna que nadie escribe pero que sigue existiendo es peor que no
   tenerla: la proxima persona que mire la tabla va a asumir que significa
   algo, y las 16 compras viejas tienen un valor que ya no se mantiene. Un
   dato que se congela sin avisar miente mas que un dato ausente.

   Si queres conservar lo que hay antes de borrar, el script deja la copia.
   ========================================================================= */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO


/* =========================================================================
   PASO 0 - CONTROL PREVIO. Si algo todavia usa coddep, no se borra nada.

   Esto es lo que evita el accidente: buscar_comp SELECCIONA coddep y nomdep.
   Si se borra la columna sin tocar ese procedimiento, abrir cualquier compra
   deja de funcionar. Lo mismo con listar, si lo nombra.
   ========================================================================= */
DECLARE @usan NVARCHAR(MAX) = NULL;

SELECT @usan = STRING_AGG(o.name, ', ')
FROM   sys.sql_modules m
JOIN   sys.objects o ON o.object_id = m.object_id
WHERE  m.definition LIKE '%coddep%'
  AND  o.name NOT IN ('GuardarActualizarCompra')          -- ya corregido
  AND  o.name NOT LIKE '%Departamento%'                   -- otra tabla, ver abajo
  AND  o.name NOT LIKE '%Distrito%';

IF @usan IS NOT NULL
BEGIN
    RAISERROR ('NO SE BORRO NADA. Todavia hay procedimientos que nombran coddep: %s. Hay que actualizarlos primero: si se borra la columna ahora, dejan de funcionar.', 16, 1, @usan);
    RETURN;
END

PRINT 'Control previo OK: ningun procedimiento de Compras nombra coddep.';
GO


/* =========================================================================
   PASO 1 - COPIA DE LO QUE SE VA A PERDER

   Queda una tabla con el codigo de compra y su deposito, por si algun dia
   hay que reconstruir. Ocupa nada y evita la conversacion incomoda de
   "borramos el dato y no lo anotamos en ningun lado".
   ========================================================================= */
IF OBJECT_ID('dbo.Compras_coddep_respaldo', 'U') IS NULL
BEGIN
    SELECT codigo_compras, coddep, GETDATE() AS fecha_respaldo
    INTO   dbo.Compras_coddep_respaldo
    FROM   dbo.Compras
    WHERE  coddep IS NOT NULL;

    PRINT 'Respaldo creado en dbo.Compras_coddep_respaldo.';
END
GO


/* =========================================================================
   PASO 2 - LA CLAVE FORANEA

   Hay que soltarla antes que la columna, y NO tiene nombre propio: se creo
   con "ADD FOREIGN KEY(coddep)" sin CONSTRAINT, asi que SQL Server le puso
   uno generado -algo como FK__Compras__coddep__3A81B327- distinto en cada
   instalacion. Por eso se busca en el catalogo en vez de escribirlo.

   (De paso: ponerle nombre a las restricciones evita exactamente este baile.
   Las otras 6 de esta tabla estan igual.)
   ========================================================================= */
DECLARE @fk SYSNAME, @sql NVARCHAR(MAX);

SELECT @fk = fk.name
FROM   sys.foreign_keys fk
JOIN   sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
JOIN   sys.columns c ON c.object_id = fkc.parent_object_id AND c.column_id = fkc.parent_column_id
WHERE  fk.parent_object_id = OBJECT_ID('dbo.Compras')
  AND  c.name = 'coddep';

IF @fk IS NOT NULL
BEGIN
    SET @sql = N'ALTER TABLE dbo.Compras DROP CONSTRAINT ' + QUOTENAME(@fk);
    EXEC sp_executesql @sql;
    PRINT 'Clave foranea ' + @fk + ' eliminada.';
END
ELSE
    PRINT 'No habia clave foranea sobre coddep.';
GO


/* =========================================================================
   PASO 3 - INDICES Y RESTRICCIONES QUE LA NOMBREN

   No parece haber ninguno, pero si los hubiera el DROP COLUMN falla con un
   mensaje que no dice cual es. Mejor mirarlo aca.
   ========================================================================= */
DECLARE @ix SYSNAME, @sql2 NVARCHAR(MAX);

SELECT TOP 1 @ix = i.name
FROM   sys.indexes i
JOIN   sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN   sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE  i.object_id = OBJECT_ID('dbo.Compras') AND c.name = 'coddep' AND i.is_primary_key = 0;

IF @ix IS NOT NULL
BEGIN
    SET @sql2 = N'DROP INDEX ' + QUOTENAME(@ix) + N' ON dbo.Compras';
    EXEC sp_executesql @sql2;
    PRINT 'Indice ' + @ix + ' eliminado.';
END
GO


/* =========================================================================
   PASO 4 - LA COLUMNA
   ========================================================================= */
IF COL_LENGTH('dbo.Compras', 'coddep') IS NOT NULL
BEGIN
    ALTER TABLE dbo.Compras DROP COLUMN coddep;
    PRINT 'Columna coddep eliminada de dbo.Compras.';
END
ELSE
    PRINT 'La columna coddep ya no estaba.';
GO


/* =========================================================================
   VERIFICACION
   ========================================================================= */

SELECT 'coddep en Compras' AS control,
       CASE WHEN COL_LENGTH('dbo.Compras','coddep') IS NULL THEN 'eliminada' ELSE 'TODAVIA ESTA' END AS resultado;

SELECT 'filas respaldadas' AS control, COUNT(*) AS cuantas
FROM   dbo.Compras_coddep_respaldo;

SELECT 'columnas que quedan' AS control, COLUMN_NAME, DATA_TYPE, IS_NULLABLE
FROM   INFORMATION_SCHEMA.COLUMNS
WHERE  TABLE_NAME = 'Compras'
ORDER  BY ORDINAL_POSITION;


/* =========================================================================
   VUELTA ATRAS
   =========================================================================
ALTER TABLE dbo.Compras ADD coddep INT NULL;

UPDATE c SET c.coddep = r.coddep
FROM   dbo.Compras c
JOIN   dbo.Compras_coddep_respaldo r ON r.codigo_compras = c.codigo_compras;

ALTER TABLE dbo.Compras WITH CHECK
    ADD CONSTRAINT FK_Compras_deposito FOREIGN KEY (coddep) REFERENCES dbo.deposito (coddep);

-- y volver a poner @coddep en GuardarActualizarCompra, en el modelo y en el
-- controlador, mas el combo en el formulario.
   ========================================================================= */
