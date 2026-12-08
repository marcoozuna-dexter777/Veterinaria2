/* =========================================================================
   URGENTE - DEVOLVER LA COLUMNA coddep PARA QUE COMPRAS VUELVA A FUNCIONAR
   -------------------------------------------------------------------------
   Ejecutar entero en SSMS. Son 10 segundos.

   =========================================================================
   QUE PASO
   =========================================================================
   Abrir cualquier compra falla con:

       El nombre de columna 'coddep' no es valido.

   La columna se borro, pero buscar_comp -el procedimiento que lee una compra
   para el modal- todavia la SELECCIONA. Sin columna, ese procedimiento no
   compila y no se puede abrir ninguna compra.

   =========================================================================
   POR QUE NO LO EVITO EL CONTROL DEL SCRIPT: ERROR MIO
   =========================================================================
   quitar_deposito.sql arrancaba con un control que buscaba en
   sys.sql_modules que procedimientos nombraban coddep, y hacia RAISERROR +
   RETURN para frenar. El control detecto bien el problema; lo que esta mal
   es como escribi el freno.

   RETURN corta el LOTE actual, no el script. Y yo separe los pasos con GO,
   que es justamente lo que divide un script en lotes. Resultado: el control
   grito, corto su propio lote de dos lineas... y los lotes siguientes -el
   respaldo, la clave foranea y el DROP COLUMN- se ejecutaron igual.

   Un control que avisa y no frena no es un control. La version corregida
   esta abajo, en el paso 3.

   =========================================================================
   QUE HACE ESTE SCRIPT
   =========================================================================
   Devuelve la columna, vacia y sin clave foranea. Con eso buscar_comp vuelve
   a compilar y el sistema funciona de nuevo. La columna queda ahi sin que
   nadie la escriba -el procedimiento de guardar ya no la manda- hasta que
   arreglemos buscar_comp y la podamos borrar en serio.

   Los datos NO se pierden: quedaron en dbo.Compras_coddep_respaldo. El paso
   2 los devuelve por si preferis dejar todo como estaba mientras tanto.
   ========================================================================= */

USE [Veterinaria];
GO


/* -------------------------------------------------------------------------
   PASO 1 - La columna, para que buscar_comp vuelva a compilar
   ------------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Compras', 'coddep') IS NULL
BEGIN
    ALTER TABLE dbo.Compras ADD coddep INT NULL;
    PRINT 'Columna coddep restaurada. Compras vuelve a funcionar.';
END
ELSE
    PRINT 'La columna ya estaba, no habia nada que restaurar.';
GO


/* -------------------------------------------------------------------------
   PASO 2 - Los valores viejos (opcional)

   Solo si preferis que las 16 compras vuelvan a mostrar su deposito mientras
   terminamos de sacarlo. Si no, salteate este paso: la columna queda en NULL
   y nadie la muestra, porque el formulario ya no tiene ese campo.
   ------------------------------------------------------------------------- */
IF OBJECT_ID('dbo.Compras_coddep_respaldo', 'U') IS NOT NULL
BEGIN
    UPDATE c
    SET    c.coddep = r.coddep
    FROM   dbo.Compras c
    JOIN   dbo.Compras_coddep_respaldo r ON r.codigo_compras = c.codigo_compras;

    PRINT 'Valores restaurados desde el respaldo: ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' compras.';
END
ELSE
    PRINT 'No hay respaldo. La columna queda en NULL, que igual alcanza para que el sistema funcione.';
GO


/* =========================================================================
   PASO 3 - COMO SEGUIMOS, EN ORDEN

   1. Corre este script. Compras vuelve a andar.

   2. Pasame buscar_comp:

          SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.buscar_comp'));

      Te lo devuelvo sin coddep ni nomdep.

   3. Recien ahi borramos la columna, con el control ARREGLADO: sin GO en el
      medio, para que el freno frene de verdad.

   Este es el bloque corregido, todo en un solo lote. Guardalo para cuando
   toque; no lo corras ahora.

-------------------------------------------------------------------------
USE [Veterinaria];
GO

BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @usan NVARCHAR(MAX);

    SELECT @usan = STRING_AGG(o.name, ', ')
    FROM   sys.sql_modules m
    JOIN   sys.objects o ON o.object_id = m.object_id
    WHERE  m.definition LIKE '%coddep%'
      AND  o.name NOT LIKE '%Departamento%'
      AND  o.name NOT LIKE '%Distrito%';

    IF @usan IS NOT NULL
        THROW 50001, 'Hay procedimientos que todavia nombran coddep. No se borro nada.', 1;

    -- respaldo
    IF OBJECT_ID('dbo.Compras_coddep_respaldo','U') IS NULL
        SELECT codigo_compras, coddep, GETDATE() AS fecha_respaldo
        INTO   dbo.Compras_coddep_respaldo
        FROM   dbo.Compras WHERE coddep IS NOT NULL;

    -- clave foranea, que no tiene nombre propio
    DECLARE @fk SYSNAME, @sql NVARCHAR(MAX);
    SELECT @fk = fk.name
    FROM   sys.foreign_keys fk
    JOIN   sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
    JOIN   sys.columns c ON c.object_id = fkc.parent_object_id AND c.column_id = fkc.parent_column_id
    WHERE  fk.parent_object_id = OBJECT_ID('dbo.Compras') AND c.name = 'coddep';

    IF @fk IS NOT NULL
    BEGIN
        SET @sql = N'ALTER TABLE dbo.Compras DROP CONSTRAINT ' + QUOTENAME(@fk);
        EXEC sp_executesql @sql;
    END

    IF COL_LENGTH('dbo.Compras','coddep') IS NOT NULL
        ALTER TABLE dbo.Compras DROP COLUMN coddep;

    COMMIT TRANSACTION;
    PRINT 'Listo: coddep eliminada.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT 'NO SE BORRO NADA: ' + ERROR_MESSAGE();
END CATCH;
-------------------------------------------------------------------------

   Dos diferencias con el que te pase antes, y son las que importan:

     - Un solo lote, sin GO. El THROW corta de verdad porque no hay otro
       lote esperando su turno.
     - Todo adentro de una transaccion. Si algo falla en el medio, se
       deshace entero en vez de quedar a mitad de camino.
   ========================================================================= */


/* =========================================================================
   VERIFICACION
   ========================================================================= */
SELECT 'columna coddep' AS control,
       CASE WHEN COL_LENGTH('dbo.Compras','coddep') IS NULL
            THEN 'SIGUE FALTANDO' ELSE 'restaurada' END AS resultado;

SELECT 'compras con deposito' AS control, COUNT(coddep) AS cuantas FROM dbo.Compras;

/* Prueba final: abri cualquier compra desde la pantalla. Tiene que abrir. */
