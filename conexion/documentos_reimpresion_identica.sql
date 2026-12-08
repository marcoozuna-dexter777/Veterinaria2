/* =========================================================================
   RECETAS Y CERTIFICADOS: QUE REIMPRIMIR SEA DE VERDAD IDENTICO

   Se corre en SSMS. Un solo procedimiento (CREATE OR ALTER), no toca datos.

   QUE PASABA (medido el 2026-10-24, probando doc-03)

   Emiti el certificado de vacunacion DOC-000002 con fecha 01/06/2026. En ese
   momento NEMO tenia UNA aplicacion anterior a esa fecha, y el papel salio
   con una sola linea: ANTIRRABICA CANINA del 01/05/2026.

   Despues cargue otra aplicacion -TRIPLE FELINA- con fecha 15/05/2026, es
   decir ANTERIOR a la del certificado pero cargada DESPUES de emitirlo. Al
   reimprimir DOC-000002, el papel salio con DOS lineas.

   El papel que el dueno se llevo decia una cosa y la reimpresion dice otra.
   Es exactamente lo que las decisiones del 2026-09-27 querian evitar: "si se
   armara leyendo las aplicaciones de hoy, reimprimir el del mes pasado
   mostraria vacunas que en ese momento no estaban puestas".

   POR QUE NO ALCANZABA LA LINEA QUE YA ESTABA

   La condicion era:

       AND ap.fecha <= d.fecha

   Eso filtra por la fecha en que se APLICO la vacuna, y protege del caso
   obvio: una vacuna puesta despues no entra en un certificado viejo. Pero no
   dice nada de CUANDO SE CARGO el dato. Una aplicacion con fecha retroactiva
   -que es lo normal cuando el animal llega con la libreta de otra
   veterinaria- se cuela en todos los certificados ya emitidos.

   COMO QUEDA

   Se agregan las dos condiciones que faltaban, las dos sobre el MOMENTO DE
   EMISION del documento (d.fecha_alta), no sobre su fecha:

       AND ap.fecha_alta <= d.fecha_alta                      -- ya estaba cargada
       AND (ap.fecha_baja IS NULL OR ap.fecha_baja > d.fecha_alta)  -- y seguia viva

   La segunda es el mismo problema al reves: una aplicacion anulada hoy
   desaparecia de un certificado emitido cuando todavia estaba viva. El papel
   firmado no cambia porque despues se corrija la ficha.

   Las tres juntas dicen lo que el documento tiene que decir: lo que estaba
   cargado y vivo cuando se emitio, con fecha de aplicacion anterior o igual
   a la del documento.

   LO QUE ESTO NO ES

   No es una copia congelada. Si manana alguien EDITA una aplicacion vieja
   -le cambia el lote o la proxima fecha- la reimpresion va a mostrar el
   valor nuevo. Congelar de verdad pide guardar las lineas del certificado al
   emitirlo, como ya se hace con el detalle de las recetas. Se puede hacer
   despues; esto tapa el agujero que se puede abrir sin querer, que es cargar
   una vacuna con fecha retroactiva.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* =========================================================================
   5. LEER UN DOCUMENTO PARA IMPRIMIRLO

   Devuelve CUATRO conjuntos: datos de la clinica, cabecera, detalle, y las
   aplicaciones que la mascota tenia AL MOMENTO DE EMITIRLO.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_documento_clinico
    @numero_documento VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cd INT = (SELECT TOP 1 codigo_documento FROM dbo.Documentos_Clinicos
                       WHERE numero_documento = @numero_documento ORDER BY codigo_documento);

    SELECT dbo.ObtenerConfiguracion('clinica_nombre',    'VETERINARIA') AS clinica_nombre,
           dbo.ObtenerConfiguracion('clinica_ruc',       '')            AS clinica_ruc,
           dbo.ObtenerConfiguracion('clinica_direccion', '')            AS clinica_direccion,
           dbo.ObtenerConfiguracion('clinica_telefono',  '')            AS clinica_telefono,
           dbo.ObtenerConfiguracion('clinica_ciudad',    '')            AS clinica_ciudad,
           dbo.ObtenerConfiguracion('clinica_pie',       '')            AS clinica_pie;

    SELECT d.codigo_documento, d.numero_documento, d.tipo, d.fecha,
           d.codmasc, m.nommasc, m.sexo, m.color, m.microchip, m.FechaNacimiento,
           m.peso_actual, m.castrado,
           ISNULL(e.nombre_especie, m.Especie) AS nombre_especie,
           ISNULL(r.nombre_raza,    m.Raza)    AS nombre_raza,
           CASE WHEN m.FechaNacimiento IS NULL THEN NULL
                ELSE DATEDIFF(MONTH, m.FechaNacimiento, d.fecha) END AS edad_meses,
           d.codclie, c.nomclie, c.documento, c.direclie, c.telclie,
           d.codigo_atencion, a.numero_atencion,
           d.codigo_veterinario, uv.nomusu AS veterinario, d.matricula,
           d.diagnostico, d.cuerpo, d.vigencia_hasta, d.observacion,
           d.fecha_alta, u.nomusu AS emitido_por,
           d.fecha_baja, d.motivo_anulacion,
           CASE WHEN d.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulado
    FROM dbo.Documentos_Clinicos d
    LEFT JOIN dbo.Mascotas   m  ON m.codmasc = d.codmasc
    LEFT JOIN dbo.Especies   e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas      r  ON r.codigo_raza    = m.codigo_raza
    LEFT JOIN dbo.Clientes   c  ON c.codclie = d.codclie
    LEFT JOIN dbo.Atenciones a  ON a.codigo_atencion = d.codigo_atencion
    LEFT JOIN dbo.Usuarios   uv ON uv.codusu = d.codigo_veterinario
    LEFT JOIN dbo.Usuarios   u  ON u.codusu  = d.codusu
    WHERE d.codigo_documento = @cd;

    SELECT dd.codigo_detalle, dd.orden, dd.codigo_producto, dd.descripcion,
           dd.dosis, dd.frecuencia, dd.duracion, dd.indicaciones
    FROM dbo.Documentos_Clinicos_Detalle dd
    WHERE dd.codigo_documento = @cd
    ORDER BY dd.orden;

    /* Las vacunas que la mascota tenia AL MOMENTO de emitir el documento.

       Las tres condiciones, y cada una tapa un agujero distinto:
         - ap.fecha <= d.fecha            : no entra algo aplicado despues de
                                            la fecha del certificado;
         - ap.fecha_alta <= d.fecha_alta  : no entra algo CARGADO despues de
                                            emitirlo, aunque tenga fecha
                                            retroactiva (el caso de la
                                            libreta de otra veterinaria);
         - fecha_baja NULL o posterior    : no desaparece algo que estaba
                                            vivo cuando se firmo el papel y
                                            se anulo despues. */
    SELECT tv.nombre_tipo_vacuna,
           CASE WHEN tv.es_desparasitacion = 1 THEN 'DESPARASITACION' ELSE 'VACUNA' END AS clase,
           ap.fecha, ap.dosis_numero, ap.proxima_fecha, ap.numero_lote,
           uv.nomusu AS veterinario
    FROM dbo.Documentos_Clinicos d
    JOIN dbo.Aplicaciones ap ON ap.codmasc = d.codmasc
                            AND ap.fecha      <= d.fecha
                            AND ap.fecha_alta <= d.fecha_alta
                            AND (ap.fecha_baja IS NULL OR ap.fecha_baja > d.fecha_alta)
    LEFT JOIN dbo.Tipos_Vacuna tv ON tv.codigo_tipo_vacuna = ap.codigo_tipo_vacuna
    LEFT JOIN dbo.Usuarios     uv ON uv.codusu = ap.codigo_veterinario
    WHERE d.codigo_documento = @cd
    ORDER BY ap.fecha DESC, tv.nombre_tipo_vacuna;
END;
GO


/* -------------------------------------------------------------------------
   COMPROBACION: DOC-000002 tiene que volver a salir con UNA sola linea, la
   antirrabica del 01/05/2026. La triple felina se cargo despues de emitirlo.
   ------------------------------------------------------------------------- */
PRINT '--- DOC-000002 ---';
EXEC dbo.buscar_documento_clinico @numero_documento = 'DOC-000002';
GO
