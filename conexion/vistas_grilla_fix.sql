/* =========================================================================
   VISTAS GUARDADAS: QUE LA GRILLA DE VERDAD SE FILTRE  -  2026-12-08

   QUE ESTABA MAL
   --------------
   vistas_grilla.sql guarda y restaura bien las filas de
   dbo.TablaTemporalFiltros, pero eso NO alcanza para que la grilla se vea
   filtrada, y yo supuse que si.

   Medido en el navegador: con la vista aplicada -dos filtros, una sola fila
   esperada- la grilla seguia mostrando las cuatro.

   El motivo es que la grilla carga con op=listar, y dbo.listar NO lee
   TablaTemporalFiltros. Lo dice el propio Filtro.js:

       "Parametros del filtro vigente. En null la tabla se comporta como el
        listado normal."

   O sea: los filtros se GUARDAN por usuario, pero nada los vuelve a APLICAR
   al cargar la pagina. Se guardan para que el modal muestre lo que elegiste
   la vez pasada y para que varias columnas se combinen entre si. Quien
   filtra es filtrar_todo, y a ese hay que llamarlo.

   COMO SE ARREGLA
   ---------------
   filtrar_todo aplica TODOS los filtros guardados del usuario para esa
   tabla, no solo la columna que se le manda -verificado: Ciudad=Asuncion
   dio 3 filas, despues Cargo=Veterinario dio 1-. Asi que alcanza con que,
   al entrar, la pantalla llame a filtrar una vez con CUALQUIERA de las
   columnas de la vista, y el resto se aplica solo.

   Para eso los dos procedimientos de abajo devuelven ahora, ademas de si
   hubo cambio, UNA COLUMNA DE REFERENCIA: los datos de uno de los filtros
   de la vista, para que el JS tenga con que hacer esa llamada.

   Y se agrega hay_vista: la grilla arranca SIEMPRE sin filtrar, asi que
   hay que volver a filtrarla en CADA carga, haya cambiado algo o no.
   'cambio' sirve para otra cosa -saber si hubo que tocar lo guardado- y
   usarlo para decidir si filtrar fue el error.

   COMO CORRERLO: entero, en SSMS, despues de vistas_grilla.sql.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   1. AplicarVistaGrilla: ahora devuelve con que columna volver a filtrar.

   La columna de referencia es la primera por nombre, nada mas que para que
   sea siempre la misma y el comportamiento no dependa del orden en que SQL
   Server devuelva las filas.
   ------------------------------------------------------------------------- */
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

    /* Hubo cambio? Se compara en los dos sentidos: EXCEPT solo encuentra
       lo que sobra de un lado, asi que con una sola direccion quitar un
       filtro no se notaria. */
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

    /* La columna de referencia, para que el JS pueda pedirle a filtrar_todo
       que aplique la vista entera. */
    SELECT TOP 1
           cambio      = @cambio,
           codvista    = @codvista,
           hay_vista   = CAST(1 AS BIT),
           nombretabla = d.nombretabla,
           filtro      = d.filtro,
           valor       = d.valor,
           valor2      = d.valor2,
           orden       = d.orden,
           tipo        = d.tipo
    FROM   dbo.VistasGrillaDetalle d
    WHERE  d.codvista = @codvista
    ORDER BY d.nombretabla;
END;
GO

PRINT '1. dbo.AplicarVistaGrilla: devuelve la columna de referencia.';
GO


/* -------------------------------------------------------------------------
   2. AplicarVistaPredeterminada

   Cuando NO hay predeterminada devuelve una fila con hay_vista = 0 y el
   resto en NULL, con las MISMAS columnas que el caso con vista. Asi el JS
   lee siempre la misma forma y no tiene que distinguir entre "no hay
   vista" y "la consulta no devolvio nada", que son cosas distintas y se
   confunden facil.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.AplicarVistaPredeterminada
    @codusu INT,
    @nomtab VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @codigotabla INT = dbo.CodigoDeTabla(@nomtab);

    DECLARE @codvista INT = (SELECT codvista FROM dbo.VistasGrilla
                             WHERE codusu = @codusu
                               AND codigotabla = @codigotabla
                               AND predeterminada = 1);

    IF @codvista IS NULL
    BEGIN
        SELECT cambio      = CAST(0 AS BIT),
               codvista    = CAST(NULL AS INT),
               hay_vista   = CAST(0 AS BIT),
               nombretabla = CAST(NULL AS VARCHAR(200)),
               filtro      = CAST(NULL AS VARCHAR(10)),
               valor       = CAST(NULL AS VARCHAR(MAX)),
               valor2      = CAST(NULL AS VARCHAR(100)),
               orden       = CAST(NULL AS VARCHAR(100)),
               tipo        = CAST(NULL AS VARCHAR(100));
        RETURN;
    END

    /* El result set de AplicarVistaGrilla sale directo al que llamo a este
       procedimiento: no hay que volver a seleccionarlo. */
    EXEC dbo.AplicarVistaGrilla @codusu = @codusu, @codvista = @codvista;
END;
GO

PRINT '2. dbo.AplicarVistaPredeterminada: misma forma haya o no vista.';
GO

PRINT '';
PRINT 'Listo. Falta nada en la base: el resto del arreglo es Filtro.js y';
PRINT 'vistas_grilla.js, que ya estan en la carpeta.';
GO
