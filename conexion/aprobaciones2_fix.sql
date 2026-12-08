/* =========================================================================
   aprobaciones2_fix.sql   -   2026-09-20

   QUE ARREGLA

   aprobaciones2.sql renombro dbo.Aprobaciones_Solicitud a dbo.Aprobaciones y
   le agrego (origen, codigo_origen) para que la misma tabla sirva a las
   Solicitudes y a las Compras. Lo que quedo a medio camino es la columna
   VIEJA `codigo_solicitud`: sigue siendo NOT NULL y sin default, pero el
   INSERT nuevo de EnviarAprobacion ya no la carga. Resultado:

     No se puede insertar el valor NULL en la columna 'codigo_solicitud',
     tabla 'Veterinaria.dbo.Aprobaciones'.

   O sea: ninguna solicitud se puede enviar a aprobacion.

   Se BORRA la columna en vez de dejarla nullable. Esta muerta: ninguno de
   los procedimientos nuevos -EnviarAprobacion, ResponderAprobacion,
   buscar_aprobaciones- la lee ni la escribe; todos van por
   (origen, codigo_origen). Dejarla solo invita a que alguien la lea y se
   lleve la mitad de las filas.

   Las dos filas que ya estan tienen origen='SOLICITUD_COMPRA' y
   codigo_origen cargado, asi que no se pierde nada. Igual, el paso 1
   comprueba que sea cierto ANTES de borrar y aborta si no lo es.

   Es idempotente: se puede correr las veces que haga falta.
   Va por SSMS: el usuario de la aplicacion no tiene permiso de DDL.
   ========================================================================= */

SET NOCOUNT ON;

IF OBJECT_ID('dbo.Aprobaciones', 'U') IS NULL
BEGIN
    RAISERROR('dbo.Aprobaciones no existe: corre primero conexion/aprobaciones2.sql', 16, 1);
    RETURN;
END

/* ---------------------------------------------------------------------
   1. Red de seguridad: nadie se queda sin origen/codigo_origen.
   --------------------------------------------------------------------- */
/* El UPDATE va dentro de sp_executesql y NO escrito derecho.

   Why: SQL Server COMPILA EL LOTE ENTERO antes de ejecutar una sola linea.
   Un UPDATE que nombra codigo_solicitud no compila si esa columna ya no
   existe -Msg 207, "El nombre de columna 'codigo_solicitud' no es valido"-
   aunque el IF de afuera nunca lo fuera a ejecutar. El IF decide que se
   CORRE, no que se COMPILA.

   Esto es justo lo que rompe los scripts idempotentes: la primera corrida
   anda, borra la columna, y la segunda ni arranca. Dentro de una cadena, el
   texto se compila recien cuando se ejecuta, que es cuando ya sabemos que la
   columna esta.

   La regla, para la proxima: si un script toca una columna que el mismo
   script puede llegar a borrar (o que todavia no creo), esa parte va por
   sp_executesql. Vale igual para un ALTER TABLE ... DROP COLUMN, que no se
   valida en compilacion y por eso si se puede escribir derecho. */
IF COL_LENGTH('dbo.Aprobaciones', 'codigo_solicitud') IS NOT NULL
BEGIN
    /* Por si quedo alguna fila vieja sin migrar. */
    EXEC sp_executesql N'
        UPDATE dbo.Aprobaciones
        SET    origen = ''SOLICITUD_COMPRA'', codigo_origen = codigo_solicitud
        WHERE  origen IS NULL OR codigo_origen IS NULL;';

    PRINT 'Filas viejas migradas a origen/codigo_origen.';
END

IF EXISTS (SELECT 1 FROM dbo.Aprobaciones WHERE origen IS NULL OR codigo_origen IS NULL)
BEGIN
    RAISERROR('Hay filas sin origen/codigo_origen. Reviselas antes de seguir.', 16, 1);
    RETURN;
END

/* El COUNT va a una variable y no adentro del PRINT: PRINT recibe una
   EXPRESION, no una consulta, y un SELECT entre parentesis ahi adentro muere
   con "No se permiten subconsultas en este contexto. Solo se admiten
   expresiones escalares." (Msg 1046). */
DECLARE @cuantas INT = (SELECT COUNT(*) FROM dbo.Aprobaciones);
PRINT 'Filas en dbo.Aprobaciones: ' + CAST(@cuantas AS VARCHAR(20));

/* ---------------------------------------------------------------------
   2. Fuera la clave foranea vieja (apunta a Solicitudes_Compra) y todo
      indice o constraint que se apoye en la columna.
   --------------------------------------------------------------------- */
DECLARE @sql NVARCHAR(MAX) = N'';

SELECT @sql = @sql + N'ALTER TABLE dbo.Aprobaciones DROP CONSTRAINT ' + QUOTENAME(fk.name) + N';' + CHAR(10)
FROM   sys.foreign_keys fk
JOIN   sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
JOIN   sys.columns c ON c.object_id = fk.parent_object_id AND c.column_id = fkc.parent_column_id
WHERE  fk.parent_object_id = OBJECT_ID('dbo.Aprobaciones')
  AND  c.name = 'codigo_solicitud';

SELECT @sql = @sql + N'ALTER TABLE dbo.Aprobaciones DROP CONSTRAINT ' + QUOTENAME(dc.name) + N';' + CHAR(10)
FROM   sys.default_constraints dc
JOIN   sys.columns c ON c.object_id = dc.parent_object_id AND c.column_id = dc.parent_column_id
WHERE  dc.parent_object_id = OBJECT_ID('dbo.Aprobaciones')
  AND  c.name = 'codigo_solicitud';

SELECT @sql = @sql + N'DROP INDEX ' + QUOTENAME(i.name) + N' ON dbo.Aprobaciones;' + CHAR(10)
FROM   sys.indexes i
JOIN   sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN   sys.columns c ON c.object_id = i.object_id AND c.column_id = ic.column_id
WHERE  i.object_id = OBJECT_ID('dbo.Aprobaciones')
  AND  c.name = 'codigo_solicitud'
  AND  i.is_primary_key = 0
  AND  i.type > 0;

IF @sql <> N'' BEGIN PRINT @sql; EXEC sp_executesql @sql; END

/* ---------------------------------------------------------------------
   3. Fuera la columna.
   --------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Aprobaciones', 'codigo_solicitud') IS NOT NULL
BEGIN
    ALTER TABLE dbo.Aprobaciones DROP COLUMN codigo_solicitud;
    PRINT 'Columna codigo_solicitud borrada.';
END
ELSE
    PRINT 'La columna codigo_solicitud ya no estaba.';

/* ---------------------------------------------------------------------
   4. Que (origen, codigo_origen) sea obligatorio de verdad. Hasta ahora
      admitian NULL porque se agregaron sobre una tabla que ya tenia datos.

      OJO: aprobaciones2.sql ya creo UX_Aprobaciones_nivel, que es UNIQUE
      sobre (origen, codigo_origen, intento, nivel). Una columna que forma
      parte de un indice NO se puede alterar:

        Msg 5074 - El objeto 'UX_Aprobaciones_nivel' de tipo indice es
        dependiente de columna 'origen'.

      Asi que el indice se BORRA, se alteran las dos columnas y se vuelve a
      crear igual. No se pierde nada: un indice unico no guarda datos
      propios, se reconstruye a partir de la tabla.

      Y no hace falta ningun indice mas: ese mismo UX es el que usan
      EnviarAprobacion y ResponderAprobacion para buscar por documento.
   --------------------------------------------------------------------- */
DECLARE @hay_que_alterar BIT = 0;

IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID('dbo.Aprobaciones')
             AND name IN ('origen','codigo_origen') AND is_nullable = 1)
    SET @hay_que_alterar = 1;

IF @hay_que_alterar = 1
BEGIN
    IF EXISTS (SELECT 1 FROM sys.indexes
               WHERE object_id = OBJECT_ID('dbo.Aprobaciones') AND name = 'UX_Aprobaciones_nivel')
    BEGIN
        DROP INDEX UX_Aprobaciones_nivel ON dbo.Aprobaciones;
        PRINT 'UX_Aprobaciones_nivel borrado para poder alterar las columnas.';
    END

    ALTER TABLE dbo.Aprobaciones ALTER COLUMN origen        VARCHAR(20) NOT NULL;
    ALTER TABLE dbo.Aprobaciones ALTER COLUMN codigo_origen INT         NOT NULL;
    PRINT 'origen y codigo_origen ahora son NOT NULL.';
END

/* Se recrea siempre que falte: si el bloque de arriba lo borro, o si alguna
   corrida anterior murio justo en el medio. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE object_id = OBJECT_ID('dbo.Aprobaciones') AND name = 'UX_Aprobaciones_nivel')
BEGIN
    CREATE UNIQUE INDEX UX_Aprobaciones_nivel
        ON dbo.Aprobaciones (origen, codigo_origen, intento, nivel);
    PRINT 'UX_Aprobaciones_nivel recreado.';
END

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE parent_object_id = OBJECT_ID('dbo.Aprobaciones') AND name = 'CK_Aprobaciones_origen')
    ALTER TABLE dbo.Aprobaciones ADD CONSTRAINT CK_Aprobaciones_origen
        CHECK (origen IN ('SOLICITUD_COMPRA','COMPRA'));

/* ---------------------------------------------------------------------
   5. Como quedo.
   --------------------------------------------------------------------- */
SELECT c.name, TYPE_NAME(c.user_type_id) tipo, c.is_nullable
FROM   sys.columns c
WHERE  c.object_id = OBJECT_ID('dbo.Aprobaciones')
ORDER BY c.column_id;

SELECT i.name, i.type_desc, i.is_unique
FROM   sys.indexes i
WHERE  i.object_id = OBJECT_ID('dbo.Aprobaciones') AND i.type > 0;

SELECT * FROM dbo.Aprobaciones ORDER BY codigo_aprobacion;
