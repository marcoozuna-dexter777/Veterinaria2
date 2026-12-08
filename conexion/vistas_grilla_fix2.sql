/* =========================================================================
   VISTAS GUARDADAS: LA COLUMNA DE REFERENCIA IBA CON EL NOMBRE EQUIVOCADO
   2026-12-08

   QUE PASO
   --------
   Con la vista aplicada, la grilla quedaba en CERO filas y la consola
   mostraba "DataTables warning: Ajax error".

   Probando el endpoint a mano:

       filtrar13 -> HTTP 500  {"error":"No se pudo aplicar el filtro."}

   El motivo es que una columna tiene DOS nombres en dbo.campos:

       nomcamp     = 'dbo.ciudad.nomciu'    <- prefijado, para el SELECT
       nomcampver  = 'CIUDAD'               <- el titulo que se ve

   Filtro.js manda el que se VE -lo saca de $('#campos').text(), que es el
   texto de la cabecera- y filtrar_todo lo traduce al prefijado antes de
   guardarlo. O sea: entra 'CIUDAD', se guarda 'dbo.ciudad.nomciu'.

   Mi procedimiento devolvia lo GUARDADO, que es el prefijado, y el JS se
   lo mandaba de vuelta a filtrar como si fuera un titulo. filtrar_todo no
   encontraba ninguna columna que se llamara asi y reventaba.

   Es el mismo tipo de error que ya esta documentado en las seis reglas de
   dbo.campos: nomcamp y nomcamp1 existen justamente porque el nombre para
   consultar y el nombre para filtrar no son el mismo, y confundirlos falla
   en silencio o con un error que no explica nada.

   EL ARREGLO
   ----------
   Devolver el titulo visible, traduciendo con dbo.campos. Y si por algo no
   se encuentra la traduccion, devolver el guardado como estaba: peor es no
   devolver nada.

   COMO CORRERLO: entero, en SSMS, despues de vistas_grilla_fix.sql.
   ========================================================================= */

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.AplicarVistaGrilla
    @codusu   INT,
    @codvista INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @codigotabla INT;

    SELECT @codigotabla = codigotabla
    FROM   dbo.VistasGrilla
    WHERE  codvista = @codvista AND codusu = @codusu;

    IF @codigotabla IS NULL
        THROW 50001, N'Esa vista no existe o no es tuya.', 1;

    DECLARE @cambio BIT = 0;

    IF EXISTS (
        SELECT nombretabla, filtro, valor, valor2, orden, tipo
        FROM   dbo.TablaTemporalFiltros
        WHERE  codusu = @codusu AND codigotabla = @codigotabla AND ISNULL(valor,'') <> ''
        EXCEPT
        SELECT nombretabla, filtro, valor, valor2, orden, tipo
        FROM   dbo.VistasGrillaDetalle WHERE codvista = @codvista
    ) OR EXISTS (
        SELECT nombretabla, filtro, valor, valor2, orden, tipo
        FROM   dbo.VistasGrillaDetalle WHERE codvista = @codvista
        EXCEPT
        SELECT nombretabla, filtro, valor, valor2, orden, tipo
        FROM   dbo.TablaTemporalFiltros
        WHERE  codusu = @codusu AND codigotabla = @codigotabla AND ISNULL(valor,'') <> ''
    )
        SET @cambio = 1;

    IF @cambio = 1
    BEGIN
        BEGIN TRANSACTION;

            DELETE FROM dbo.TablaTemporalFiltros
            WHERE codusu = @codusu AND codigotabla = @codigotabla;

            INSERT INTO dbo.TablaTemporalFiltros
                   (codusu, codigotabla, nombretabla, filtro, valor, valor2, orden, tipo, fijado)
            SELECT @codusu, @codigotabla, nombretabla, filtro, valor, valor2, orden, tipo, 0
            FROM   dbo.VistasGrillaDetalle
            WHERE  codvista = @codvista;

        COMMIT TRANSACTION;
    END

    /* LA COLUMNA DE REFERENCIA, con el nombre que filtrar_todo ESPERA.

       Se devuelve nomcampver -el titulo que se ve en la cabecera- y no lo
       guardado, que es el prefijado. El JS se lo manda a filtrar tal cual,
       igual que haria el modal.

       El ISNULL es la red: si la columna ya no esta en dbo.campos -se
       borro, se renombro la tabla-, va lo guardado. Puede fallar igual,
       pero fallar distinto es mejor que mandar NULL, que falla seguro.

       TOP 1 con ORDER BY para que, con varias columnas filtradas, siempre
       salga la misma y el comportamiento no dependa del orden en que SQL
       Server devuelva las filas. */
    SELECT TOP 1
           cambio      = @cambio,
           codvista    = @codvista,
           hay_vista   = CAST(1 AS BIT),
           nombretabla = ISNULL(c.nomcampver, d.nombretabla),
           filtro      = d.filtro,
           valor       = d.valor,
           valor2      = d.valor2,
           orden       = d.orden,
           tipo        = d.tipo
    FROM   dbo.VistasGrillaDetalle d
    LEFT JOIN dbo.campos c
           ON c.codtab = @codigotabla
          AND c.nomcamp = d.nombretabla
    WHERE  d.codvista = @codvista
    ORDER BY d.nombretabla;
END;
GO

PRINT 'dbo.AplicarVistaGrilla: devuelve el titulo visible de la columna.';
GO


/* -------------------------------------------------------------------------
   CONTROL: como se traduce cada filtro guardado.

   La columna "se_manda_como" es la que el JS le pasa a filtrar. Si sale
   igual que "guardado_como" y tiene puntos, es que no se encontro la
   traduccion y ese filtro va a fallar.
   ------------------------------------------------------------------------- */
PRINT '';
PRINT '--- Traduccion de las columnas de cada vista ---';
GO

SELECT v.nombre            AS vista,
       t.nomtab            AS pantalla,
       d.nombretabla       AS guardado_como,
       ISNULL(c.nomcampver, d.nombretabla) AS se_manda_como,
       d.valor
FROM   dbo.VistasGrilla v
JOIN   dbo.VistasGrillaDetalle d ON d.codvista = v.codvista
LEFT JOIN dbo.tabla  t ON t.codtab  = v.codigotabla
LEFT JOIN dbo.campos c ON c.codtab  = v.codigotabla AND c.nomcamp = d.nombretabla
ORDER BY v.nombre, d.nombretabla;
GO
