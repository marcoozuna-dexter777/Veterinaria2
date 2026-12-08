/* ===========================================================================
   EL ESTADO QUE VIENE ELEGIDO AL ABRIR EL FORMULARIO

   Hoy el combo abre en "Seleccione un estado" y hay que elegir a mano, aun
   cuando la respuesta es obvia: un almacen nuevo esta Activo, una solicitud
   nueva es un Borrador. Son dos clics por cada alta y un `required` que
   rebota si alguien se olvida.

   Va DESPUES de conexion/estados_por_tabla.sql.

   POR QUE EL DEFECTO VIVE EN LA BASE Y NO EN LA PANTALLA. Si cada
   formulario escribiera su propio "6", habria quince lugares que decir lo
   mismo y quince para olvidarse el dia que cambie. Aca es una columna al
   lado de la correspondencia que ya decide que estados se ofrecen.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Estados_Tabla') IS NULL
BEGIN
    PRINT 'ERROR: falta dbo.Estados_Tabla. Corre antes conexion/estados_por_tabla.sql.';
    THROW 60000, 'Falta dbo.Estados_Tabla. No se cambio nada.', 1;
END
GO


/* ===========================================================================
   LOTE 1 - LA COLUMNA
   =========================================================================== */
IF COL_LENGTH('dbo.Estados_Tabla', 'por_defecto') IS NULL
BEGIN
    ALTER TABLE dbo.Estados_Tabla
        ADD por_defecto BIT NOT NULL CONSTRAINT DF_EstTab_defecto DEFAULT (0);
    PRINT 'Columna por_defecto agregada.';
END
ELSE PRINT 'La columna por_defecto ya estaba.';
GO

/* Uno solo por tabla. Sin este indice, dos filas marcadas harian que el
   formulario eligiera una u otra segun el orden, y eso no se nota mirando:
   se nota meses despues, cuando alguien encuentra altas con el estado
   equivocado y no hay forma de saber cuales. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UQ_EstTab_un_defecto')
    CREATE UNIQUE INDEX UQ_EstTab_un_defecto
        ON dbo.Estados_Tabla (tabla)
        WHERE por_defecto = 1;
GO


/* ===========================================================================
   LOTE 2 - CUAL ES EL DEFECTO DE CADA UNO
   =========================================================================== */
UPDATE dbo.Estados_Tabla SET por_defecto = 0;

/* Catalogos y maestros: Activo. Nadie da de alta algo para dejarlo apagado. */
UPDATE dbo.Estados_Tabla SET por_defecto = 1
 WHERE codesta = 6 AND tabla NOT IN ('Solicitudes_Compra','Compras','Inventarios','Turnos');

/* Documentos: BORRADOR, no "En aprobacion".
   Un documento nace a medio cargar. Si naciera en aprobacion, el circuito
   arrancaria antes de que el detalle este completo y alguien tendria que
   aprobar algo que todavia se esta escribiendo. */
UPDATE dbo.Estados_Tabla SET por_defecto = 1
 WHERE tabla IN ('Solicitudes_Compra','Compras') AND codesta = 39;

/* Un inventario nace Abierto: se crea justamente para empezar a contar. */
UPDATE dbo.Estados_Tabla SET por_defecto = 1
 WHERE tabla = 'Inventarios' AND codesta = 10;

/* Un turno nace Pendiente: se agenda para el futuro. */
UPDATE dbo.Estados_Tabla SET por_defecto = 1
 WHERE tabla = 'Turnos' AND codesta = 1;

DECLARE @sin INT = (SELECT COUNT(DISTINCT tabla) FROM dbo.Estados_Tabla t
                     WHERE NOT EXISTS (SELECT 1 FROM dbo.Estados_Tabla d
                                        WHERE d.tabla = t.tabla AND d.por_defecto = 1));
PRINT 'Tablas sin defecto = ' + CAST(@sin AS VARCHAR(10));
GO


/* ===========================================================================
   LOTE 3 - EL PROCEDIMIENTO DEVUELVE CUAL ES EL DEFECTO
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.estados_de
    @tabla VARCHAR(60) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @tabla = NULLIF(LTRIM(RTRIM(ISNULL(@tabla, ''))), '');

    IF @tabla IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Estados_Tabla WHERE tabla = @tabla)
        SET @tabla = '_CATALOGO';

    SELECT  id = e.codesta, texto = e.nomesta, por_defecto = t.por_defecto
    FROM    dbo.Estados_Tabla t
    JOIN    dbo.estados e ON e.codesta = t.codesta
    WHERE   t.tabla = @tabla
      AND   e.activo = 1
    ORDER   BY t.orden, e.nomesta;
END;
GO


/* ===========================================================================
   LOTE 4 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(70), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'TABLA SIN ESTADO POR DEFECTO', t.tabla
FROM   (SELECT DISTINCT tabla FROM dbo.Estados_Tabla) t
WHERE  NOT EXISTS (SELECT 1 FROM dbo.Estados_Tabla d
                    WHERE d.tabla = t.tabla AND d.por_defecto = 1);

/* El defecto tiene que estar entre los que se ofrecen Y prendido: marcar
   como defecto un estado apagado dejaria el combo igual que antes, sin
   ningun error que lo explique. */
INSERT INTO @e
SELECT 'EL DEFECTO ESTA APAGADO', t.tabla + ' -> ' + e.nomesta
FROM   dbo.Estados_Tabla t
JOIN   dbo.estados e ON e.codesta = t.codesta
WHERE  t.por_defecto = 1 AND e.activo = 0;

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN PRINT ''; PRINT '=== TODO BIEN ==='; END
GO

PRINT '';
PRINT '--- QUE VA A VENIR ELEGIDO EN CADA FORMULARIO ---';
SELECT  t.tabla,
        viene_elegido = MAX(CASE WHEN t.por_defecto = 1 THEN e.nomesta END),
        opciones = STRING_AGG(e.nomesta, '  |  ') WITHIN GROUP (ORDER BY t.orden)
FROM    dbo.Estados_Tabla t
JOIN    dbo.estados e ON e.codesta = t.codesta AND e.activo = 1
GROUP   BY t.tabla
ORDER   BY CASE WHEN t.tabla = '_CATALOGO' THEN 0 ELSE 1 END, t.tabla;
GO
