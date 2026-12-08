/* =========================================================================
   RECETAS Y CERTIFICADOS: PODER VOLVER A VER UN DOCUMENTO ANULADO

   Se corre en SSMS. Un solo procedimiento (CREATE OR ALTER), no toca datos.

   QUE PASABA (medido el 2026-10-24, probando doc-05)

   Anule DOC-000001 con su motivo. La anulacion funciono bien -el papel
   reimpreso sale con la franja DOCUMENTO ANULADO- pero el documento
   DESAPARECIO de la grilla y no habia forma de volver a verlo desde la
   pantalla: los filtros son tipo, desde, hasta y texto, ninguno de estado, y
   este procedimiento filtraba "WHERE d.fecha_baja IS NULL" sin excepcion.
   Solo se llegaba por la URL de impresion, sabiendo el numero de memoria.

   El caso real es el dueno que vuelve con el papel en la mano y hay que
   mirar si sigue valiendo. Y choca con la regla de la casa -nada se borra,
   queda el rastro- que si se respeta en la internacion y en las vacunas.

   COMO QUEDA

   Un parametro @estado opcional con tres valores:

       VIGENTES (por defecto)  los que no estan anulados, como hasta ahora
       ANULADOS                solo los anulados
       TODOS                   los dos juntos

   El defecto es VIGENTES a proposito: quien abre la pantalla quiere ver lo
   que vale, no el historial. Lo anulado esta a un clic, no a la vista.

   Se agregan tres columnas -fecha_baja, motivo_anulacion y anulado- para que
   la grilla pueda pintar la fila tachada con el motivo, igual que la
   internacion y el historial de vacunas. Quien no las lea no se entera de
   que estan.
   ========================================================================= */

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.buscar_documentos_clinicos
    @codmasc INT          = NULL,
    @tipo    VARCHAR(20)  = NULL,
    @desde   DATE         = NULL,
    @hasta   DATE         = NULL,
    @texto   VARCHAR(80)  = NULL,
    @estado  VARCHAR(10)  = NULL   -- VIGENTES (defecto) | ANULADOS | TODOS
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);
    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    /* Cualquier cosa que no sea ANULADOS o TODOS se trata como VIGENTES: un
       valor raro no tiene que abrir la lista entera sin querer. */
    SET @estado = UPPER(LTRIM(RTRIM(ISNULL(@estado, 'VIGENTES'))));
    IF @estado NOT IN ('VIGENTES','ANULADOS','TODOS') SET @estado = 'VIGENTES';

    SELECT d.codigo_documento, d.numero_documento, d.tipo, d.fecha,
           d.codmasc, m.nommasc, ISNULL(e.nombre_especie, m.Especie) AS nombre_especie,
           d.codclie, c.nomclie, c.telclie,
           uv.nomusu AS veterinario, d.matricula,
           d.diagnostico, d.vigencia_hasta,
           (SELECT COUNT(*) FROM dbo.Documentos_Clinicos_Detalle dd
            WHERE dd.codigo_documento = d.codigo_documento) AS lineas,
           /* La palabra, no solo el color: la vigencia se lee, no se adivina. */
           CASE WHEN d.vigencia_hasta IS NULL                   THEN 'SIN VENCIMIENTO'
                WHEN d.vigencia_hasta <  @hoy                   THEN 'VENCIDO'
                WHEN d.vigencia_hasta <= DATEADD(DAY, 15, @hoy) THEN 'POR VENCER'
                ELSE 'VIGENTE' END AS vigencia,
           a.numero_atencion,
           /* Para que la grilla pueda mostrar la fila anulada tachada y con
              el motivo, en vez de esconderla. */
           d.fecha_baja, d.motivo_anulacion, ub.nomusu AS anulo,
           CASE WHEN d.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulado
    FROM dbo.Documentos_Clinicos d
    LEFT JOIN dbo.Mascotas   m  ON m.codmasc = d.codmasc
    LEFT JOIN dbo.Especies   e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Clientes   c  ON c.codclie = d.codclie
    LEFT JOIN dbo.Usuarios   uv ON uv.codusu = d.codigo_veterinario
    LEFT JOIN dbo.Usuarios   ub ON ub.codusu = d.usuario_baja
    LEFT JOIN dbo.Atenciones a  ON a.codigo_atencion = d.codigo_atencion
    WHERE (   (@estado = 'VIGENTES' AND d.fecha_baja IS NULL)
           OR (@estado = 'ANULADOS' AND d.fecha_baja IS NOT NULL)
           OR (@estado = 'TODOS'))
      AND (@codmasc IS NULL OR d.codmasc = @codmasc)
      AND (@tipo IS NULL OR @tipo = '' OR d.tipo = @tipo)
      AND (@desde IS NULL OR d.fecha >= @desde)
      AND (@hasta IS NULL OR d.fecha <= @hasta)
      AND (@t IS NULL OR d.numero_documento LIKE @t OR m.nommasc LIKE @t
                      OR c.nomclie LIKE @t OR d.diagnostico LIKE @t)
    ORDER BY d.fecha DESC, d.codigo_documento DESC;
END;
GO


/* -------------------------------------------------------------------------
   COMPROBACION: los de prueba quedaron todos anulados, asi que VIGENTES
   tiene que venir vacio y ANULADOS traerlos con su motivo
   ------------------------------------------------------------------------- */
PRINT '--- VIGENTES (deberia venir vacio) ---';
EXEC dbo.buscar_documentos_clinicos;
PRINT '--- ANULADOS ---';
EXEC dbo.buscar_documentos_clinicos @estado = 'ANULADOS';
GO
