/* =========================================================================
   CLINICA: LA LISTA DE LO QUE YA SE LE APLICO A UNA MASCOTA

   Se corre en SSMS. Es un solo procedimiento (CREATE OR ALTER), no toca
   datos ni mueve stock.

   PARA QUE

   Faltaba poder sacar una vacuna cargada por error. dbo.AnularAplicacion
   existe, el modelo lo llama y el controlador tiene op=anular -todo eso ya
   andaba-, pero no habia ninguna pantalla que listara las aplicaciones de
   una mascota, asi que no habia de donde elegir cual anular. El recordatorio
   no sirve para eso: muestra lo que TOCA, una fila por par (mascota, tipo),
   y justamente la aplicacion equivocada es la que tapa a la verdadera.

   Esto devuelve el historial completo de una mascota, lo vivo y lo anulado,
   de lo mas nuevo a lo mas viejo. Lo anulado se muestra -no se esconde-
   porque en este sistema nada se borra: quien mira el historial tiene que
   poder ver que hubo una aplicacion y que se dio de baja, con el motivo y
   quien la dio.

   NO es lo mismo que el tercer resultado de historia_mascota, que trae solo
   las vivas y sin los datos de la baja.
   ========================================================================= */

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.buscar_aplicaciones_mascota
    @codmasc INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @codmasc IS NULL
        THROW 50001, N'Falta la mascota.', 1;

    SELECT a.codigo_aplicacion,
           a.codmasc,
           m.nommasc,
           a.codigo_tipo_vacuna          AS codigo_tipo_aplicacion,
           tv.nombre_tipo_vacuna         AS nombre_tipo_aplicacion,
           tv.es_desparasitacion,
           a.fecha,
           a.dosis_numero,
           a.proxima_fecha,
           a.numero_lote,
           a.codigo_veterinario,
           v.nomusu                      AS veterinario,
           a.observacion,
           at.numero_atencion,
           /* La baja, para que el historial pueda mostrarla en vez de
              esconder la fila. */
           a.fecha_baja,
           a.motivo_anulacion,
           ub.nomusu                     AS anulo,
           CASE WHEN a.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulada
    FROM dbo.Aplicaciones a
    JOIN dbo.Tipos_Vacuna tv ON tv.codigo_tipo_vacuna = a.codigo_tipo_vacuna
    LEFT JOIN dbo.Mascotas  m  ON m.codmasc           = a.codmasc
    LEFT JOIN dbo.Usuarios  v  ON v.codusu            = a.codigo_veterinario
    LEFT JOIN dbo.Usuarios  ub ON ub.codusu           = a.usuario_baja
    LEFT JOIN dbo.Atenciones at ON at.codigo_atencion = a.codigo_atencion
    WHERE a.codmasc = @codmasc
    ORDER BY a.fecha DESC, a.codigo_aplicacion DESC;
END;
GO


/* -------------------------------------------------------------------------
   COMPROBACION
   ------------------------------------------------------------------------- */
PRINT '--- las aplicaciones de la mascota 2 ---';
EXEC dbo.buscar_aplicaciones_mascota @codmasc = 2;
GO
