/* =========================================================================
   CLINICA: EL BOTON DE BORRAR UN TURNO

   Se corre en SSMS. Es un solo procedimiento (CREATE OR ALTER), idempotente.

   QUE PASABA (medido el 2026-10-23, limpiando los turnos de prueba)

   El boton "Borrar" del formulario de turnos contestaba siempre
   "Ese estado no existe." y no borraba nada. dbo.EliminarTurno delega en
   CambiarEstadoTurno, y le pasaba dos cosas mal:

     EXEC dbo.CambiarEstadoTurno @UsuarioID, @codigo_turno, 'ANULADO', @motivo;

   1. 'ANULADO' no es uno de los estados que CambiarEstadoTurno acepta
      (PENDIENTE, CONFIRMADO, ATENDIDO, AUSENTE, CANCELADO). De ahi el
      mensaje.
   2. El cuarto parametro de CambiarEstadoTurno es @codigo_atencion, un INT.
      El motivo iba ahi, por posicion. Si el estado hubiera sido valido,
      habria reventado igual con un error de conversion.

   COMO QUEDA

   Un turno que se borra queda CANCELADO -en este sistema nada se borra de
   verdad: el kardex, las ventas y las recepciones se anulan y quedan, y un
   turno tampoco es una excepcion-, y los parametros van por nombre. El
   motivo no se pasa: CambiarEstadoTurno no tiene donde guardarlo. Si manana
   hace falta dejar escrito por que se cancelo un turno, hay que agregarle
   la columna y el parametro a ese procedimiento, no colarlo por el
   @codigo_atencion.

   Las reglas que ya estaban siguen valiendo: un turno ATENDIDO no se toca,
   porque hubo consulta de verdad.
   ========================================================================= */

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.EliminarTurno
    @UsuarioID    INT,
    @codigo_turno INT,
    @motivo       VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    EXEC dbo.CambiarEstadoTurno
         @UsuarioID    = @UsuarioID,
         @codigo_turno = @codigo_turno,
         @estado       = 'CANCELADO';
END;
GO


/* -------------------------------------------------------------------------
   COMPROBACION: no tiene que quedar ni 'ANULADO' ni un cuarto parametro
   posicional en el cuerpo
   ------------------------------------------------------------------------- */
PRINT '--- cuerpo de EliminarTurno ---';
SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.EliminarTurno')) AS cuerpo;
GO
