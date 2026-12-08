/* ===========================================================================
   LOS ESTADOS: DEJAR LOS QUE SIRVEN Y QUE CADA TABLA MUESTRE LOS SUYOS

   De que se parte, medido en la base:

   - Los 40 estados vienen de una plantilla de e-commerce. Hay "Enviado",
     "Entregado", "En Transito", "En Produccion", "Certificado", "Favorito".
     Nada de eso pasa en una veterinaria.
   - 31 de los 40 no los usa ninguna fila.
   - Los que si se usan estan mal puestos: Asuncion figura "Pendiente", el
     guarani "Entregado" y los 31 departamentos "Pendiente".
   - Hay dos nombres repetidos: Inactivo es 7 y 17, Archivado es 14 y 16.
     Dos opciones con el mismo texto en un combo no se pueden distinguir.

   ===========================================================================
   NO SE RENUMERA NADA
   ===========================================================================

   Cambiar los codigos obligaria a tocar cada fila que los nombra, y
   cualquiera que quedara afuera apuntaria en silencio a otro estado. Los
   codigos quedan como estan: lo que cambia es CUALES se ofrecen y DONDE.

   ===========================================================================
   LO QUE NO ES ESTO
   ===========================================================================

   Hay tres columnas que se llaman "estado" y NO tienen nada que ver:

       campos.estado          'SI' / 'NO'          configuracion de grillas
       PermisosRoles.estado   'SI' / 'NO'          permisos
       Ejercicios.estado      'ABIERTO'/'CERRADO'  contabilidad

   Mismo nombre, otro significado. Este script no las toca.

   ===========================================================================
   Y EL ESTADO NO ES LA BAJA
   ===========================================================================

   El que saca un registro de circulacion es fecha_baja. Inactivo sigue en
   la lista y no se usa; dado de baja no aparece mas. Es la misma distincion
   que ya se tomo en Empleados. Por eso a los catalogos les alcanza con dos
   estados: si el estado tambien pudiera borrar, habria dos verdades sobre
   lo mismo y ninguna mandaria.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO


/* ===========================================================================
   LOTE 1 - QUE ESTADOS PUEDE USAR CADA TABLA

   Una tabla de correspondencia y no una columna "grupo" en estados: Activo
   e Inactivo los usan veinte tablas, y con una columna habria que repetir
   la fila una vez por grupo.
   =========================================================================== */
IF OBJECT_ID('dbo.Estados_Tabla') IS NULL
BEGIN
    CREATE TABLE dbo.Estados_Tabla (
        tabla   VARCHAR(60) NOT NULL,
        codesta INT         NOT NULL,
        orden   INT         NOT NULL CONSTRAINT DF_EstTab_orden DEFAULT (1),
        CONSTRAINT PK_Estados_Tabla PRIMARY KEY (tabla, codesta),
        CONSTRAINT FK_EstTab_estado FOREIGN KEY (codesta) REFERENCES dbo.estados(codesta)
    );
    PRINT 'Tabla dbo.Estados_Tabla creada.';
END
ELSE PRINT 'La tabla dbo.Estados_Tabla ya estaba.';
GO

DELETE FROM dbo.Estados_Tabla;

/* El juego que usan casi todas: Activo / Inactivo.
   '_CATALOGO' es el que se devuelve cuando una pantalla no dice su tabla. */
INSERT INTO dbo.Estados_Tabla (tabla, codesta, orden)
SELECT t.tabla, e.codesta, e.orden
FROM (VALUES ('_CATALOGO'), ('almacenes'), ('centro_costo'), ('ciudad'),
             ('departamentos'), ('distritos'), ('Clientes'), ('Proveedores'),
             ('marca'), ('medida'), ('unidad_medida'), ('tipodeproducto'),
             ('tipo_cobros'), ('tipo_pagos'), ('tipo_de_monedas'),
             ('tipo_impuesto'), ('Roles'), ('lote_productos'),
             ('Especies'), ('Razas'), ('cargo'), ('empleados')) t(tabla)
CROSS JOIN (VALUES (6, 1), (7, 2)) e(codesta, orden);

/* Productos: Descontinuado gana su lugar porque NO es lo mismo que
   inactivo. Inactivo puede volver; descontinuado no, y es lo que evita que
   Reposicion lo siga sugiriendo.

   NO se agregan "Agotado" ni "Vencido": agotado sale de la cantidad y
   vencido de la fecha del lote. Un estado guardado que repite algo ya
   calculado se desactualiza el dia que nadie lo toca, y entonces hay dos
   respuestas distintas a la misma pregunta. */
INSERT INTO dbo.Estados_Tabla (tabla, codesta, orden) VALUES
    ('productos', 6, 1), ('productos', 7, 2), ('productos', 23, 3);

/* Documentos con circuito de aprobacion.
   Rechazado y Cancelado no se pisan: rechazado lo decide quien aprueba,
   cancelado quien pidio. Saber cual de las dos paso es la mitad del valor
   de tener el circuito. */
INSERT INTO dbo.Estados_Tabla (tabla, codesta, orden) VALUES
    ('Solicitudes_Compra', 39, 1), ('Solicitudes_Compra', 40, 2),
    ('Solicitudes_Compra', 32, 3), ('Solicitudes_Compra', 33, 4),
    ('Solicitudes_Compra',  5, 5),
    ('Compras', 39, 1), ('Compras', 40, 2), ('Compras', 32, 3),
    ('Compras', 33, 4), ('Compras',  5, 5), ('Compras', 12, 6);

/* Inventario y turnos */
INSERT INTO dbo.Estados_Tabla (tabla, codesta, orden) VALUES
    ('Inventarios', 10, 1), ('Inventarios', 12, 2), ('Inventarios', 5, 3),
    ('Turnos', 1, 1), ('Turnos', 11, 2), ('Turnos', 12, 3), ('Turnos', 5, 4);

/* PRINT no admite subconsultas, solo expresiones escalares: el COUNT va
   antes, a una variable. */
DECLARE @n INT = (SELECT COUNT(*) FROM dbo.Estados_Tabla);
PRINT 'Correspondencias cargadas = ' + CAST(@n AS VARCHAR(10));
GO


/* ===========================================================================
   LOTE 2 - EL QUE LLENA LOS COMBOS

   Devuelve id/texto, que es la forma que ya esperan las pantallas.

   Una tabla sin correspondencia cae en '_CATALOGO' en vez de volver vacia:
   un combo vacio no deja guardar y no explica por que, y seria el
   resultado de haberme olvidado de una tabla, no de una decision.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.estados_de
    @tabla VARCHAR(60) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @tabla = NULLIF(LTRIM(RTRIM(ISNULL(@tabla, ''))), '');

    IF @tabla IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Estados_Tabla WHERE tabla = @tabla)
        SET @tabla = '_CATALOGO';

    SELECT  id = e.codesta, texto = e.nomesta
    FROM    dbo.Estados_Tabla t
    JOIN    dbo.estados e ON e.codesta = t.codesta
    WHERE   t.tabla = @tabla
      AND   e.activo = 1
    ORDER   BY t.orden, e.nomesta;
END;
GO


/* ===========================================================================
   LOTE 3 - PONER EN ORDEN LAS FILAS QUE HOY APUNTAN A CUALQUIER COSA

   ESTE LOTE VA ANTES DEL QUE DESACTIVA, Y EL ORDEN NO ES CASUAL.

   Cuatro de los estados que se van a desactivar (2, 3, 4 y 18) estan HOY en
   uso. Si se desactivaran primero, esas filas quedarian apuntando a un
   estado que ya no aparece en ningun combo: la pantalla abriria con el
   campo vacio y al guardar pisaria el valor sin que nadie lo decidiera.

   Todo lo que hoy es Pendiente, Procesando, Enviado, Entregado o
   Deshabilitado en un catalogo pasa a Activo. Son datos de relleno, no
   decisiones de nadie: una ciudad no esta "pendiente".
   =========================================================================== */
DECLARE @cambios TABLE (tabla VARCHAR(40), filas INT);

UPDATE dbo.ciudad          SET codesta = 6 WHERE ISNULL(codesta, 0) NOT IN (6, 7);
INSERT INTO @cambios VALUES ('ciudad', @@ROWCOUNT);

UPDATE dbo.departamentos   SET codesta = 6 WHERE ISNULL(codesta, 0) NOT IN (6, 7);
INSERT INTO @cambios VALUES ('departamentos', @@ROWCOUNT);

UPDATE dbo.distritos       SET codesta = 6 WHERE ISNULL(codesta, 0) NOT IN (6, 7);
INSERT INTO @cambios VALUES ('distritos', @@ROWCOUNT);

UPDATE dbo.Roles           SET codesta = 6 WHERE ISNULL(codesta, 0) NOT IN (6, 7);
INSERT INTO @cambios VALUES ('Roles', @@ROWCOUNT);

UPDATE dbo.tipo_de_monedas SET codesta = 6 WHERE ISNULL(codesta, 0) NOT IN (6, 7);
INSERT INTO @cambios VALUES ('tipo_de_monedas', @@ROWCOUNT);

UPDATE dbo.tipo_impuesto   SET codesta = 6 WHERE ISNULL(codesta, 0) NOT IN (6, 7);
INSERT INTO @cambios VALUES ('tipo_impuesto', @@ROWCOUNT);

UPDATE dbo.tipo_pagos      SET codesta = 6 WHERE ISNULL(codesta, 0) NOT IN (6, 7);
INSERT INTO @cambios VALUES ('tipo_pagos', @@ROWCOUNT);

UPDATE dbo.tipo_cobros     SET codesta = 6 WHERE ISNULL(codesta, 0) NOT IN (6, 7);
INSERT INTO @cambios VALUES ('tipo_cobros', @@ROWCOUNT);

PRINT '';
PRINT '--- FILAS REASIGNADAS A "Activo" ---';
SELECT * FROM @cambios WHERE filas > 0;
GO


/* ===========================================================================
   LOTE 4 - DESACTIVAR LOS QUE NO SE USAN

   activo = 0, NO se borran. Borrarlos romperia cualquier fila vieja que los
   nombre, y el historico es justamente lo que no se puede reescribir.

   Se desactiva TODO lo que no este en la correspondencia, en vez de una
   lista escrita a mano de 28 numeros: asi, el dia que se agregue un estado
   a una tabla, este script lo deja prendido solo.
   =========================================================================== */
UPDATE dbo.estados
   SET activo = 0
 WHERE activo = 1
   AND codesta NOT IN (SELECT codesta FROM dbo.Estados_Tabla);
PRINT 'Estados desactivados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));

/* Y al reves: uno que este en la correspondencia tiene que estar prendido.
   El 23 "Descontinuado" venia con activo = 0 de fabrica. */
UPDATE dbo.estados
   SET activo = 1
 WHERE activo = 0
   AND codesta IN (SELECT codesta FROM dbo.Estados_Tabla);
PRINT 'Estados reactivados  = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO


/* ===========================================================================
   LOTE 5 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(70), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.Estados_Tabla'), ('dbo.estados_de')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

/* Lo que de verdad importa: que no quede una fila apuntando a un estado
   apagado. Esa es la unica forma de que un combo abra vacio. */
INSERT INTO @e
SELECT 'FILA CON ESTADO APAGADO', x.t + ': ' + CAST(x.n AS VARCHAR(10)) + ' fila(s)'
FROM (
    SELECT t = 'ciudad',          n = COUNT(*) FROM dbo.ciudad c
     WHERE c.codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados e
           WHERE e.codesta = c.codesta AND e.activo = 1)
    UNION ALL
    SELECT 'departamentos', COUNT(*) FROM dbo.departamentos c
     WHERE c.codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados e
           WHERE e.codesta = c.codesta AND e.activo = 1)
    UNION ALL
    SELECT 'distritos', COUNT(*) FROM dbo.distritos c
     WHERE c.codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados e
           WHERE e.codesta = c.codesta AND e.activo = 1)
    UNION ALL
    SELECT 'Roles', COUNT(*) FROM dbo.Roles c
     WHERE c.codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados e
           WHERE e.codesta = c.codesta AND e.activo = 1)
    UNION ALL
    SELECT 'tipo_de_monedas', COUNT(*) FROM dbo.tipo_de_monedas c
     WHERE c.codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados e
           WHERE e.codesta = c.codesta AND e.activo = 1)
    UNION ALL
    SELECT 'tipo_impuesto', COUNT(*) FROM dbo.tipo_impuesto c
     WHERE c.codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados e
           WHERE e.codesta = c.codesta AND e.activo = 1)
    UNION ALL
    SELECT 'tipo_pagos', COUNT(*) FROM dbo.tipo_pagos c
     WHERE c.codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados e
           WHERE e.codesta = c.codesta AND e.activo = 1)
    UNION ALL
    SELECT 'tipo_cobros', COUNT(*) FROM dbo.tipo_cobros c
     WHERE c.codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados e
           WHERE e.codesta = c.codesta AND e.activo = 1)
) x
WHERE x.n > 0;

/* Dos opciones con el mismo texto en un combo no se pueden distinguir. */
INSERT INTO @e
SELECT 'DOS ESTADOS ACTIVOS CON EL MISMO NOMBRE',
       nomesta + ' -> ' + STRING_AGG(CAST(codesta AS VARCHAR(5)), ', ')
FROM   dbo.estados WHERE activo = 1
GROUP  BY nomesta HAVING COUNT(*) > 1;

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN PRINT ''; PRINT '=== TODO BIEN ==='; END
GO

PRINT '';
PRINT '--- LOS ESTADOS QUE QUEDARON PRENDIDOS ---';
SELECT  e.codesta, e.nomesta,
        usado_en = STRING_AGG(t.tabla, ', ') WITHIN GROUP (ORDER BY t.tabla)
FROM    dbo.estados e
LEFT    JOIN dbo.Estados_Tabla t ON t.codesta = e.codesta
WHERE   e.activo = 1
GROUP   BY e.codesta, e.nomesta
ORDER   BY e.codesta;
GO

PRINT '';
PRINT '--- QUE VA A MOSTRAR CADA COMBO ---';
SELECT  t.tabla,
        opciones = STRING_AGG(e.nomesta, '  |  ') WITHIN GROUP (ORDER BY t.orden)
FROM    dbo.Estados_Tabla t
JOIN    dbo.estados e ON e.codesta = t.codesta AND e.activo = 1
GROUP   BY t.tabla
ORDER   BY CASE WHEN t.tabla = '_CATALOGO' THEN 0 ELSE 1 END, t.tabla;
GO
