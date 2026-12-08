/* =========================================================================
   CLINICA: EL CATALOGO DE VACUNAS - clase Y LOS DOS INTERVALOS

   Se corre en SSMS. Idempotente (CREATE OR ALTER).

   QUE PASABA (medido el 2026-10-23, probando cln-08)

   En "Aplicar" el combo de que se aplica mostraba los nombres con un
   parentesis vacio al lado:

       ANTIRRABICA CANINA ()
       DESPARASITACION INTERNA ()

   El JS arma cada opcion con nombre + ' (' + clase + ')', y
   buscar_tipos_aplicacion no devolvia ninguna columna llamada clase. No
   rompia nada -el combo funcionaba, la proxima fecha se proponia bien-,
   pero el parentesis vacio hace pensar que falta un dato.

   COMO QUEDA

   clase es para que el veterinario distinga de un golpe de vista dos cosas
   que la pantalla mezcla en la misma lista: vacunas y desparasitaciones, y
   para que especie es cada una. Sale de es_desparasitacion y de la especie;
   cuando el tipo sirve para cualquier especie, se dice asi en lugar de
   dejarlo en blanco.

       ANTIRRABICA CANINA (vacuna · PERRO)
       DESPARASITACION INTERNA (desparasitacion · toda especie)

   LO OTRO QUE CAMBIA: LOS CINCO DIAS QUE SE PERDIAN

   dias_proxima era una sola columna que servia para los dos intervalos del
   catalogo, y para lograrlo convertia los meses de revacunacion a dias
   multiplicando por 30. La base no hace eso: dbo.ProximaFechaVacuna usa
   DATEADD(MONTH, meses_revacunacion, fecha). Una antirrabica cargada el 23
   de octubre de 2026 tiene que volver el 23 de octubre de 2027, y la
   pantalla proponia el 18: doce veces treinta son 360, no un ano. Como la
   pantalla manda la fecha que propuso, esa era la que quedaba guardada.

   Ahora van los dos intervalos por separado -dias_proxima en dias y
   meses_proxima en meses- y la pantalla suma con la misma cuenta que la
   base. dias_proxima queda en NULL para los tipos de una sola dosis, que
   son justamente los que se rigen por meses.
   ========================================================================= */

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.buscar_tipos_aplicacion
AS
BEGIN
    SET NOCOUNT ON;

    SELECT tv.codigo_tipo_vacuna                    AS codigo_tipo_aplicacion,
           tv.nombre_tipo_vacuna                    AS nombre_tipo_aplicacion,
           tv.es_desparasitacion,
           tv.codigo_especie,
           e.nombre_especie,
           tv.dosis_iniciales,
           tv.dias_entre_dosis,
           tv.meses_revacunacion,
           /* Los dos intervalos, cada uno en su unidad y sin convertir uno
              en el otro: dias mientras falten dosis iniciales, meses para
              el refuerzo. La pantalla elige cual usar y suma igual que la
              base (DATEADD DAY / DATEADD MONTH). */
           CASE WHEN ISNULL(tv.dosis_iniciales, 1) > 1 AND tv.dias_entre_dosis IS NOT NULL
                THEN tv.dias_entre_dosis END        AS dias_proxima,
           tv.meses_revacunacion                    AS meses_proxima,
           /* Lo que la pantalla pone entre parentesis al lado del nombre. */
           CASE WHEN tv.es_desparasitacion = 1 THEN 'desparasitacion' ELSE 'vacuna' END
             + ' - ' + ISNULL(e.nombre_especie, 'toda especie')  AS clase,
           tv.observacion
    FROM dbo.Tipos_Vacuna tv
    LEFT JOIN dbo.Especies e ON e.codigo_especie = tv.codigo_especie
    WHERE tv.fecha_baja IS NULL
    ORDER BY tv.es_desparasitacion, tv.nombre_tipo_vacuna;
END;
GO


/* -------------------------------------------------------------------------
   COMPROBACION: tiene que salir una clase escrita al lado de cada nombre
   ------------------------------------------------------------------------- */
EXEC dbo.buscar_tipos_aplicacion;
GO
