/* =========================================================================
   INTERNACION: LAS LINEAS ANULADAS, QUE SE ANULABAN BIEN Y NO SE VEIAN

   Se corre en SSMS. Es un solo procedimiento (CREATE OR ALTER), no toca
   datos ni mueve stock.

   QUE PASABA (medido el 2026-10-23, probando int-05)

   Quite un tratamiento que habia descontado 2 unidades de Purina castrado.
   El stock volvio bien -de 98 a 100, con el costo promedio intacto- pero la
   LINEA DESAPARECIO de la tabla. Y el cartel que acababa de aceptar decia,
   con todas las letras:

       "La linea queda anulada, no se borra."

   Las dos cosas son ciertas a medias: la linea efectivamente no se borra
   -queda en Internaciones_Tratamiento con su fecha_baja- pero
   buscar_internacion la filtra con "AND tr.fecha_baja IS NULL", asi que
   nadie la vuelve a ver nunca. Lo mismo con los controles de evolucion.

   Esto no es un detalle de presentacion. Las decisiones del 2026-09-27
   dicen: "Un tratamiento anulado devuelve el stock pero deja la linea, para
   que quede el rastro de que se habia cargado y despues se corrigio. En una
   internacion eso importa mas que en cualquier otra parte del sistema." Una
   ampolla que se cargo, se puso o no se puso, y se dio de baja, es
   exactamente el renglon que alguien va a necesitar leer despues.

   COMO QUEDA

   Los dos conjuntos -controles y tratamientos- devuelven ahora tambien las
   lineas anuladas, con los datos de la baja (fecha, quien) y una columna
   "anulado" para que la pantalla las pinte tachadas y sin boton de quitar.

   El total estimado NO cambia: sigue sumando solo las lineas vivas y
   facturables. Una linea anulada no se le cobra a nadie.

   DE PASO: UNA PALABRA QUE DECIA LO CONTRARIO

   afecto_stock devolvia 'SIN STOCK' para un tratamiento sin producto. Pero
   "sin stock" es, en todo el resto del sistema, lo que se dice cuando NO
   HAY mercaderia y algo no puede salir. Una curacion sin producto no es un
   problema de stock: simplemente no mueve el deposito. Ahora dice
   'NO MUEVE STOCK', que es lo que pasa.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* Una internacion completa: cabecera, controles, tratamientos y el total
   de lo que se le uso. Cuatro conjuntos. */
CREATE OR ALTER PROCEDURE dbo.buscar_internacion
    @numero_internacion VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ci INT = (SELECT TOP 1 codigo_internacion FROM dbo.Internaciones
                       WHERE numero_internacion = @numero_internacion ORDER BY codigo_internacion);

    SELECT i.codigo_internacion, i.numero_internacion, i.estado,
           i.fecha_ingreso, i.fecha_egreso,
           DATEDIFF(DAY, i.fecha_ingreso, ISNULL(i.fecha_egreso, GETDATE())) AS dias,
           i.jaula, i.motivo, i.diagnostico, i.indicaciones_alta, i.observacion,
           i.peso_ingreso, i.peso_egreso,
           i.codmasc, m.nommasc, m.sexo, m.color, m.microchip, m.FechaNacimiento,
           ISNULL(e.nombre_especie, m.Especie) AS nombre_especie,
           ISNULL(r.nombre_raza,    m.Raza)    AS nombre_raza,
           i.codclie, c.nomclie, c.documento, c.telclie,
           i.codigo_veterinario, uv.nomusu AS veterinario,
           i.codigo_atencion, a.numero_atencion,
           i.fecha_baja, i.motivo_anulacion,
           CASE WHEN i.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulada
    FROM dbo.Internaciones i
    LEFT JOIN dbo.Mascotas   m  ON m.codmasc = i.codmasc
    LEFT JOIN dbo.Especies   e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas      r  ON r.codigo_raza    = m.codigo_raza
    LEFT JOIN dbo.Clientes   c  ON c.codclie = i.codclie
    LEFT JOIN dbo.Usuarios   uv ON uv.codusu = i.codigo_veterinario
    LEFT JOIN dbo.Atenciones a  ON a.codigo_atencion = i.codigo_atencion
    WHERE i.codigo_internacion = @ci;

    /* LOS CONTROLES, lo anulado tambien. Lo vivo primero no: el orden es
       cronologico, porque un control anulado en medio de la noche explica
       por que el siguiente dice otra cosa. */
    SELECT ev.codigo_evolucion, ev.fecha_hora, ev.temperatura, ev.peso,
           ev.frecuencia_cardiaca, ev.frecuencia_respiratoria,
           ev.come, ev.animo, ev.notas, uv.nomusu AS veterinario, u.nomusu AS cargo,
           ev.fecha_baja, ub.nomusu AS anulo,
           CASE WHEN ev.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulado
    FROM dbo.Internaciones_Evolucion ev
    LEFT JOIN dbo.Usuarios uv ON uv.codusu = ev.codigo_veterinario
    LEFT JOIN dbo.Usuarios u  ON u.codusu  = ev.codusu
    LEFT JOIN dbo.Usuarios ub ON ub.codusu = ev.usuario_baja
    WHERE ev.codigo_internacion = @ci
    ORDER BY ev.fecha_hora DESC;

    /* LOS TRATAMIENTOS, lo anulado tambien. */
    SELECT tr.codigo_tratamiento, tr.fecha_hora, tr.descripcion,
           tr.codigo_producto, p.nombre AS producto,
           tr.codigo_almacen, al.nombre_almacen AS deposito,
           tr.cantidad, tr.dosis, tr.via, tr.facturable, tr.precio,
           uv.nomusu AS veterinario, tr.observacion,
           CASE WHEN tr.codigo_producto IS NULL THEN 'NO MUEVE STOCK'
                ELSE 'DESCONTADO DEL DEPOSITO' END AS afecto_stock,
           tr.fecha_baja, ub.nomusu AS anulo,
           CASE WHEN tr.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulado
    FROM dbo.Internaciones_Tratamiento tr
    LEFT JOIN dbo.productos p   ON p.codigo_producto = tr.codigo_producto
    LEFT JOIN dbo.almacenes al  ON al.codigo_almacen = tr.codigo_almacen
    LEFT JOIN dbo.Usuarios  uv  ON uv.codusu = tr.codigo_veterinario
    LEFT JOIN dbo.Usuarios  ub  ON ub.codusu = tr.usuario_baja
    WHERE tr.codigo_internacion = @ci
    ORDER BY tr.fecha_hora DESC;

    /* Lo que hay para cobrar. Solo lo facturable Y VIVO: un control de
       temperatura no se le cobra a nadie, y una linea anulada tampoco. */
    SELECT COUNT(*) AS lineas_facturables,
           CAST(SUM(ISNULL(tr.precio, 0) * ISNULL(tr.cantidad, 1)) AS DECIMAL(18,2)) AS total_estimado
    FROM dbo.Internaciones_Tratamiento tr
    WHERE tr.codigo_internacion = @ci AND tr.fecha_baja IS NULL AND tr.facturable = 1;
END;
GO


/* -------------------------------------------------------------------------
   COMPROBACION: el tratamiento que quite probando int-05 tiene que volver a
   aparecer, con su fecha de baja
   ------------------------------------------------------------------------- */
PRINT '--- la internacion INT-000002 ---';
EXEC dbo.buscar_internacion @numero_internacion = 'INT-000002';
GO
