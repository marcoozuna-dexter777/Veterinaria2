/* =========================================================================
   INTERNACION: ANULAR UN EGRESO "FALLECIDO" TIENE QUE DESMARCAR LA FICHA

   Se corre en SSMS. Es un solo procedimiento (CREATE OR ALTER), no mueve
   stock.

   QUE PASABA (medido el 2026-10-24, limpiando int-08)

   Anule una internacion que habia egresado a NEMO como FALLECIDO y la
   mascota QUEDO MARCADA MUERTA: fallecida = 1 y fecha_fallecimiento
   cargadas. La anulacion deshacia la internacion pero no el efecto que esa
   internacion habia tenido sobre la ficha.

   El caso que importa no es raro: dos mascotas del mismo dueno con nombres
   parecidos, se carga la internacion en el animal equivocado, se egresa como
   fallecido, alguien se da cuenta y anula la internacion. El animal VIVO
   queda marcado muerto y, de paso, deja de aparecer en los avisos de
   vacunas -eso es lo que hace la marca- sin que nadie lo note. No hay ningun
   cartel: simplemente no vuelve a salir en la lista de llamadas.

   COMO QUEDA

   Al anular, si el egreso habia sido FALLECIDO, se desmarca la ficha. Es la
   misma simetria que ya tiene AnularAtencion con el turno: la anulacion
   deshace lo que la operacion habia dejado hecho afuera.

   CON UNA CONDICION, PARA NO BORRAR UN DATO QUE NO ES NUESTRO

   DarAltaInternacion marca la ficha solo "WHERE fallecida = 0": nunca pisa
   un fallecimiento que ya estaba cargado. La vuelta tiene que ser igual de
   prudente, asi que solo se desmarca cuando la fecha que tiene la ficha es
   la del egreso de ESTA internacion. Si la fecha es otra, el fallecimiento
   se cargo por otro lado -a mano, o por otra internacion- y no se toca.

   Es una comprobacion por fecha, no una prueba de autoria: la tabla no
   guarda quien puso la marca. Alcanza porque el unico caso que quedaria sin
   desmarcar es que la ficha ya estuviera marcada con exactamente la misma
   fecha de egreso antes de la internacion, y en ese caso no desmarcar es
   justamente lo correcto.

   LO QUE ESTE ARREGLO NO HACE: DEVOLVER EL PESO

   El alta tambien escribe Mascotas.peso_actual con el peso de egreso, y la
   anulacion no lo devuelve. No es por descuido: peso_actual no tiene
   historia, es un solo valor, asi que el procedimiento NO PUEDE saber cual
   era antes. Se arregla solo en el proximo control o atencion, que vuelve a
   medir. Si alguna vez hace falta de verdad, el camino es que peso_actual se
   calcule de la ultima medicion registrada en vez de guardarse suelto.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* Anular la internacion entera. Se exige que no queden tratamientos vivos:
   cada uno movio stock y tiene que volver por su propio camino, para que
   el kardex quede explicado linea por linea. */
CREATE OR ALTER PROCEDURE dbo.AnularInternacion
    @UsuarioID          INT,
    @codigo_internacion INT,
    @motivo             VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Internaciones
                   WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL)
        THROW 50001, N'La internacion no existe o ya esta anulada.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Internaciones_Tratamiento
               WHERE codigo_internacion = @codigo_internacion
                 AND fecha_baja IS NULL AND codigo_producto IS NOT NULL)
        THROW 50001, N'Quita primero los tratamientos que descontaron stock: cada uno tiene que devolver su mercaderia.', 1;

    DECLARE @codmasc      INT,
            @estado       VARCHAR(12),
            @fecha_egreso DATETIME,
            @desmarcada   BIT = 0;

    SELECT @codmasc      = codmasc,
           @estado       = estado,
           @fecha_egreso = fecha_egreso
    FROM dbo.Internaciones
    WHERE codigo_internacion = @codigo_internacion;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Internaciones_Evolucion
        SET fecha_baja = GETDATE(), usuario_baja = @UsuarioID
        WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL;

        UPDATE dbo.Internaciones_Tratamiento
        SET fecha_baja = GETDATE(), usuario_baja = @UsuarioID
        WHERE codigo_internacion = @codigo_internacion AND fecha_baja IS NULL;

        UPDATE dbo.Internaciones
        SET fecha_baja        = GETDATE(),
            usuario_baja      = @UsuarioID,
            motivo_anulacion  = NULLIF(LTRIM(RTRIM(@motivo)), '')
        WHERE codigo_internacion = @codigo_internacion;

        /* Si esta internacion habia marcado la ficha como fallecida, la
           anulacion la desmarca. Solo si la fecha coincide con su propio
           egreso: un fallecimiento cargado por otro lado no es nuestro para
           borrarlo. Ver la nota de arriba. */
        IF @estado = 'FALLECIDO' AND @codmasc IS NOT NULL AND @fecha_egreso IS NOT NULL
        BEGIN
            UPDATE dbo.Mascotas
            SET fallecida           = 0,
                fecha_fallecimiento = NULL
            WHERE codmasc = @codmasc
              AND fallecida = 1
              AND fecha_fallecimiento = CAST(@fecha_egreso AS DATE);

            SET @desmarcada = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    /* codigo_internacion es lo que ya devolvia; desmarcada se agrega para
       que la pantalla pueda decirlo, y no rompe a quien no la lea. */
    SELECT @codigo_internacion AS codigo_internacion,
           @desmarcada         AS desmarcada;
END;
GO


/* -------------------------------------------------------------------------
   COMPROBACION: no tiene que quedar ninguna mascota marcada fallecida cuya
   unica internacion FALLECIDO este anulada
   ------------------------------------------------------------------------- */
PRINT '--- fichas marcadas fallecidas y de donde salio la marca ---';
SELECT m.codmasc, m.nommasc, m.fecha_fallecimiento,
       i.numero_internacion, i.estado, i.fecha_egreso,
       CASE WHEN i.fecha_baja IS NULL THEN 'internacion viva'
            ELSE 'internacion ANULADA' END AS situacion
FROM dbo.Mascotas m
LEFT JOIN dbo.Internaciones i
       ON i.codmasc = m.codmasc
      AND i.estado = 'FALLECIDO'
      AND CAST(i.fecha_egreso AS DATE) = m.fecha_fallecimiento
WHERE m.fallecida = 1
ORDER BY m.nommasc;
GO
