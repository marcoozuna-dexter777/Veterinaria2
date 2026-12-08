/* =========================================================================
   CLINICA: AnularAtencion TIENE QUE DEVOLVER EL STOCK

   Se corre en SSMS despues de clinica_guardar_atencion.sql. Idempotente.

   QUE PASABA (medido el 2026-10-22, probando cln-07)

   Se anulo una atencion que habia consumido 1 unidad y la pantalla dijo
   "Volvieron 0 movimiento(s) al deposito". Era cierto: no volvio nada. El
   stock quedo en 99 y la unidad afuera, sin ningun documento que la
   justifique -la atencion que la habia sacado estaba anulada-.

   Dos cosas separadas, las dos del mismo origen (el procedimiento es de una
   version anterior al PHP):

   1. dbo.AnularAtencion anulaba la atencion, soltaba las aplicaciones y
      liberaba el turno, pero NO tocaba el consumo: las lineas quedaban
      vivas y el stock afuera. Las decisiones del 2026-09-27 dicen lo
      contrario: "Anular la atencion emite ANULA_CONSUMO leyendo los
      movimientos originales".

   2. Devolvia una columna llamada consumos_vivos y el PHP lee devueltos.
      Por eso el cartel decia 0 incluso cuando habia una linea.

   COMO QUEDA

   Se recorren las lineas de consumo vivas y se llama a
   dbo.AnularConsumoAtencion, que ya existe y ya hace lo correcto: devuelve
   cada salida al MISMO deposito y al MISMO lote, y SIN COSTO, para no mover
   el costo promedio. La salida no lo habia tocado; la vuelta tampoco debe.

   LAS VACUNAS NO SE ANULAN, Y ESO NO SE TOCO

   El procedimiento suelta las aplicaciones de la atencion pero no las da de
   baja, con este razonamiento escrito al lado: "la vacuna se le puso al
   animal igual". El comentario de modelos/Atenciones.php dice lo contrario
   ("da de baja las aplicaciones de esa atencion: si la consulta no existio,
   la vacuna tampoco"). Son dos criterios distintos y la decision es de
   negocio, no tecnica: se dejo como estaba -soltarlas- y queda anotado para
   que Marco decida.
   ========================================================================= */

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.AnularAtencion
    @UsuarioID       INT,
    @codigo_atencion INT,
    @motivo          VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                   WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL)
        THROW 50001, N'La atencion no existe o ya esta anulada.', 1;

    DECLARE @devueltos INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* -----------------------------------------------------------------
           PRIMERO EL STOCK, DESPUES LA ATENCION

           AnularConsumoAtencion necesita leer el numero de la atencion por
           un JOIN, asi que se la llama mientras la atencion todavia esta
           sana. Si algo no puede volver, hace THROW y no se anula nada.
           ----------------------------------------------------------------- */
        DECLARE @codigo_consumo INT;

        DECLARE cur_at CURSOR LOCAL FAST_FORWARD FOR
            SELECT codigo_consumo
            FROM dbo.Atenciones_Consumos
            WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL
            ORDER BY codigo_consumo;

        OPEN cur_at;
        FETCH NEXT FROM cur_at INTO @codigo_consumo;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.AnularConsumoAtencion
                 @UsuarioID      = @UsuarioID,
                 @codigo_consumo = @codigo_consumo;

            SET @devueltos = @devueltos + 1;
            FETCH NEXT FROM cur_at INTO @codigo_consumo;
        END
        CLOSE cur_at;
        DEALLOCATE cur_at;

        UPDATE dbo.Atenciones
        SET fecha_baja       = GETDATE(),
            usuario_baja     = @UsuarioID,
            motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
        WHERE codigo_atencion = @codigo_atencion;

        /* Las vacunas aplicadas en esta atencion se sueltan de ella, pero
           NO se anulan: la vacuna se le puso al animal igual. */
        UPDATE dbo.Aplicaciones SET codigo_atencion = NULL
        WHERE codigo_atencion = @codigo_atencion;

        /* El turno vuelve a quedar pendiente. */
        UPDATE dbo.Turnos SET codigo_atencion = NULL, estado = 'PENDIENTE'
        WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local', 'cur_at') >= 0
        BEGIN
            CLOSE cur_at;
            DEALLOCATE cur_at;
        END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    /* El nombre de la columna es el que lee el PHP. */
    SELECT @devueltos AS devueltos;
END;
GO


/* =========================================================================
   ARREGLO DE UNA VEZ: EL STOCK QUE QUEDO AFUERA

   Las atenciones que se anularon ANTES de este arreglo dejaron su consumo
   vivo y su mercaderia afuera. Se devuelve ahora, por el mismo camino
   -AnularConsumoAtencion-, asi queda el movimiento ANULA_CONSUMO en el
   kardex y no un ajuste a mano que nadie puede explicar despues.

   Es idempotente: cuando no quedan lineas vivas de atenciones anuladas, no
   hace nada.
   ========================================================================= */
DECLARE @pendientes INT =
    (SELECT COUNT(*)
     FROM dbo.Atenciones_Consumos c
     JOIN dbo.Atenciones a ON a.codigo_atencion = c.codigo_atencion
     WHERE c.fecha_baja IS NULL AND a.fecha_baja IS NOT NULL);

PRINT '';
PRINT 'Lineas de consumo vivas en atenciones ya anuladas: ' + CAST(@pendientes AS VARCHAR(10));

IF @pendientes > 0
BEGIN
    DECLARE @cc INT, @usuario INT, @hechos INT = 0;

    /* El usuario que anulo la atencion, para que el movimiento quede a
       nombre de quien tomo la decision. */
    DECLARE cur_fix CURSOR LOCAL FAST_FORWARD FOR
        SELECT c.codigo_consumo, ISNULL(a.usuario_baja, a.codusu)
        FROM dbo.Atenciones_Consumos c
        JOIN dbo.Atenciones a ON a.codigo_atencion = c.codigo_atencion
        WHERE c.fecha_baja IS NULL AND a.fecha_baja IS NOT NULL
        ORDER BY c.codigo_consumo;

    OPEN cur_fix;
    FETCH NEXT FROM cur_fix INTO @cc, @usuario;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        EXEC dbo.AnularConsumoAtencion @UsuarioID = @usuario, @codigo_consumo = @cc;
        SET @hechos = @hechos + 1;
        FETCH NEXT FROM cur_fix INTO @cc, @usuario;
    END
    CLOSE cur_fix;
    DEALLOCATE cur_fix;

    PRINT 'Devueltas al deposito: ' + CAST(@hechos AS VARCHAR(10)) + ' linea(s).';
END
ELSE
    PRINT 'No hay nada que devolver.';
GO


/* -------------------------------------------------------------------------
   COMPROBACION
   ------------------------------------------------------------------------- */
PRINT '';
PRINT '--- tiene que devolver una columna llamada devueltos ---';
SELECT name FROM sys.columns
WHERE object_id IN (SELECT object_id FROM sys.objects WHERE name = 'AnularAtencion');

PRINT '--- no deberia quedar consumo vivo en atenciones anuladas ---';
SELECT COUNT(*) AS lineas_colgadas
FROM dbo.Atenciones_Consumos c
JOIN dbo.Atenciones a ON a.codigo_atencion = c.codigo_atencion
WHERE c.fecha_baja IS NULL AND a.fecha_baja IS NOT NULL;
GO
