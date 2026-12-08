/* =========================================================================
   CLINICA: LOS CINCO PROCEDIMIENTOS QUE EL PHP LLAMA Y NO EXISTIAN

   Se corre en SSMS, despues de clinica.sql. Idempotente: son todos
   CREATE OR ALTER y un registro de grillas que no duplica nada.

   QUE PASABA (medido el 2026-10-22, probando el bloque cln del plan)

   El modulo de Clinica no arrancaba: op=arranque contestaba 500 y la
   pantalla quedaba sin veterinarios ni tipos antes de que el usuario
   tocara nada. La base esta completa -las seis tablas existen y tienen
   datos- y el PHP tambien. Lo que no coincidia eran los NOMBRES: el PHP
   llama cinco procedimientos que clinica.sql no crea, y para cuatro de
   ellos existe el equivalente con otro nombre.

   La decision de fondo: MANDA LA BASE. Sus tablas ya tienen datos (8 tipos
   de atencion, 7 tipos de vacuna) y sus nombres de columna no se tocan.
   Lo que se agrega son procedimientos que traducen al vocabulario que el
   front ya usa ("aplicacion" donde la base dice "vacuna"). La traduccion
   vive en UN lugar y no obliga a reescribir tres pantallas.

   LO QUE ESTE SCRIPT NO ARREGLA

   dbo.GuardarAtencion. En la base tiene 16 parametros y guarda solo la
   atencion; el PHP le manda 18 -con el deposito, el turno, la observacion y
   dos arreglos JSON con el consumo y las aplicaciones- porque fue escrito
   para la version que hace todo en una sola transaccion, que es la que
   describen las decisiones del 2026-09-27. Esa pieza mueve stock y se
   escribe aparte, con cuidado. Hasta entonces: las tres pantallas abren,
   los listados y los buscadores andan, los turnos se agendan, las vacunas
   se aplican; lo unico que no se puede es GUARDAR UNA ATENCION.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   1. buscar_tipos_aplicacion

   El catalogo de vacunas y desparasitaciones, con los nombres de campo que
   usa el front. La base los llama codigo_tipo_vacuna / nombre_tipo_vacuna;
   el JS lee codigo_tipo_aplicacion / nombre_tipo_aplicacion.

   dias_proxima es la SUGERENCIA que la pantalla pone en el formulario al
   elegir un tipo. El calculo que vale es dbo.ProximaFechaVacuna, que corre
   al guardar y sabe en que dosis va cada mascota; aca no se sabe, asi que
   se sugiere el intervalo entre dosis iniciales cuando hay esquema inicial
   y, si no, la revacunacion. El campo del formulario queda editable: el
   veterinario manda.

   El procedimiento que ya existia -buscar_catalogos_clinica- devuelve DOS
   resultados (tipos de atencion y tipos de vacuna) y el modelo espera uno
   solo, asi que no servia tal cual.
   ------------------------------------------------------------------------- */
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
           CASE
               WHEN ISNULL(tv.dosis_iniciales, 1) > 1 AND tv.dias_entre_dosis IS NOT NULL
                    THEN tv.dias_entre_dosis
               WHEN tv.meses_revacunacion IS NOT NULL
                    THEN tv.meses_revacunacion * 30
               ELSE NULL
           END                                      AS dias_proxima,
           tv.observacion
    FROM dbo.Tipos_Vacuna tv
    LEFT JOIN dbo.Especies e ON e.codigo_especie = tv.codigo_especie
    WHERE tv.fecha_baja IS NULL
    ORDER BY tv.es_desparasitacion, tv.nombre_tipo_vacuna;
END;
GO


/* -------------------------------------------------------------------------
   2. buscar_historia_mascota

   Renombre puro: misma firma y mismos cuatro resultados -ficha, atenciones,
   aplicaciones y curva de peso- que ya devuelve historia_mascota. Un EXEC
   adentro pasa los resultados tal cual al cliente, asi que no hay que
   repetir las consultas: si manana cambia historia_mascota, este sigue
   devolviendo lo mismo.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.buscar_historia_mascota
    @codmasc INT
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.historia_mascota @codmasc;
END;
GO


/* -------------------------------------------------------------------------
   3. buscar_aplicaciones_pendientes

   El recordatorio: que vacuna le toca a cada mascota. NO es un wrapper de
   buscar_vacunas_pendientes, porque ese filtra por CLIENTE y el modelo le
   pasa una MASCOTA como segundo parametro. Se repite la consulta con el
   filtro correcto.

   Lo importante, que se conserva: ROW_NUMBER deja solo la ULTIMA aplicacion
   de cada par (mascota, tipo). Sin eso la lista mostraria vencimientos
   viejos ya resueltos y la gente dejaria de mirarla.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.buscar_aplicaciones_pendientes
    @dias    INT = 30,
    @codmasc INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy    DATE = CAST(GETDATE() AS DATE);
    DECLARE @limite DATE = DATEADD(DAY, ISNULL(@dias, 30), @hoy);

    ;WITH ultimas AS (
        SELECT ap.*,
               ROW_NUMBER() OVER (PARTITION BY ap.codmasc, ap.codigo_tipo_vacuna
                                  ORDER BY ap.fecha DESC, ap.codigo_aplicacion DESC) AS rn
        FROM dbo.Aplicaciones ap
        WHERE ap.fecha_baja IS NULL AND ap.proxima_fecha IS NOT NULL
    )
    SELECT u.codigo_aplicacion,
           u.codmasc, m.nommasc,
           e.nombre_especie, r.nombre_raza,
           m.codclie, c.nomclie, c.telclie, c.telclie2, c.mailclie,
           u.codigo_tipo_vacuna  AS codigo_tipo_aplicacion,
           tv.nombre_tipo_vacuna AS nombre_tipo_aplicacion,
           tv.es_desparasitacion,
           u.fecha               AS ultima_vez,
           u.fecha               AS ultima_aplicacion,
           u.dosis_numero,
           u.proxima_fecha,
           DATEDIFF(DAY, @hoy, u.proxima_fecha) AS dias,
           CASE WHEN u.proxima_fecha < @hoy THEN 'VENCIDA' ELSE 'POR VENCER' END AS situacion
    FROM ultimas u
    JOIN dbo.Mascotas     m  ON m.codmasc = u.codmasc
    JOIN dbo.Tipos_Vacuna tv ON tv.codigo_tipo_vacuna = u.codigo_tipo_vacuna
    LEFT JOIN dbo.Especies e ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas    r ON r.codigo_raza    = m.codigo_raza
    LEFT JOIN dbo.Clientes c ON c.codclie        = m.codclie
    WHERE u.rn = 1
      AND m.fecha_baja IS NULL
      /* Un animal fallecido no se vacuna. */
      AND ISNULL(m.fallecida, 0) = 0
      AND u.proxima_fecha <= @limite
      AND (@codmasc IS NULL OR u.codmasc = @codmasc)
    ORDER BY u.proxima_fecha;
END;
GO


/* -------------------------------------------------------------------------
   4. buscar_productos_consumo

   El buscador de insumos de la atencion. Es el mismo trabajo que
   buscar_productos_ingreso -que ya existe y anda-, con dos diferencias que
   importan en una consulta:

     - solo trae lo que GESTIONA STOCK: un servicio no se consume de un
       deposito;
     - el stock del deposito elegido viene siempre, porque es el dato que
       decide si se puede aplicar la ampolla o no.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.buscar_productos_consumo
    @texto          VARCHAR(100),
    @codigo_almacen INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @like VARCHAR(102) = '%' + LTRIM(RTRIM(@texto)) + '%';

    SELECT TOP 25
           p.codigo_producto, p.nombre, p.codigo_barras,
           um.nombre_unidad AS unidad,
           CAST(ISNULL(p.gestiona_stock, 0) AS INT) AS gestiona_stock,
           CAST(CASE WHEN ISNULL(p.requiere_lote, 0) = 1 OR ISNULL(p.requiere_caducidad, 0) = 1
                     THEN 1 ELSE 0 END AS INT)      AS pide_lote,
           ISNULL((SELECT SUM(s.cantidad) FROM dbo.Stock s
                   WHERE s.codigo_producto = p.codigo_producto
                     AND (@codigo_almacen IS NULL OR s.codigo_almacen = @codigo_almacen)), 0) AS stock
    FROM dbo.productos p
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    WHERE p.fecha_baja IS NULL
      AND ISNULL(p.gestiona_stock, 0) = 1
      AND (p.nombre LIKE @like OR p.codigo_barras LIKE @like
           OR CAST(p.codigo_producto AS VARCHAR(20)) = LTRIM(RTRIM(@texto)))
    ORDER BY p.nombre;
END;
GO


/* -------------------------------------------------------------------------
   5. EliminarTurno

   No borra: da de baja. En este sistema nada se borra -el kardex, las
   ventas, las recepciones, todo se anula y queda-, asi que un turno
   tampoco. Delega en CambiarEstadoTurno con ANULADO, que es el que ya tiene
   las reglas: entre otras, que un turno ATENDIDO no se toca porque hubo
   consulta de verdad.

   Existe para que el modelo encuentre el nombre que llama. Si manana
   conviene, el modelo pasa a llamar directamente a CambiarEstadoTurno y
   este se borra.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.EliminarTurno
    @UsuarioID    INT,
    @codigo_turno INT,
    @motivo       VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.CambiarEstadoTurno @UsuarioID, @codigo_turno, 'ANULADO', @motivo;
END;
GO


/* -------------------------------------------------------------------------
   6. LAS GRILLAS

   Ninguna pantalla de clinica estaba registrada en dbo.tabla -habia 33
   grillas y ninguna era atenciones, vacunas ni turnos-, asi que
   `exec listar 'atenciones'` fallaba y el listado quedaba en el error de
   Ajax de DataTables.

   Se registran con RegistrarTablaYCampos, igual que las demas. Ver
   claude/campos-configuracion-grillas.md para las reglas de dbo.campos.
   ------------------------------------------------------------------------- */
IF OBJECT_ID('dbo.RegistrarTablaYCampos') IS NULL
BEGIN
    PRINT 'ATENCION: no existe dbo.RegistrarTablaYCampos.';
    PRINT 'Corre campos_admin.sql antes de esta parte. Los cinco';
    PRINT 'procedimientos de arriba ya quedaron creados igual.';
END
ELSE
BEGIN
    PRINT 'Registrando las grillas de clinica...';
    EXEC dbo.RegistrarTablaYCampos 'atenciones';
    EXEC dbo.RegistrarTablaYCampos 'aplicaciones';
    EXEC dbo.RegistrarTablaYCampos 'turnos';
END
GO


/* -------------------------------------------------------------------------
   COMPROBACION
   ------------------------------------------------------------------------- */
PRINT '';
PRINT '--- los cinco procedimientos ---';

SELECT nombre,
       CASE WHEN OBJECT_ID('dbo.' + nombre) IS NULL THEN 'FALTA' ELSE 'ok' END AS estado
FROM (VALUES ('buscar_tipos_aplicacion'), ('buscar_historia_mascota'),
             ('buscar_aplicaciones_pendientes'), ('buscar_productos_consumo'),
             ('EliminarTurno')) AS x(nombre);

PRINT '--- las grillas ---';
SELECT codtab, nomtab FROM dbo.tabla
WHERE nomtab IN ('atenciones','aplicaciones','turnos')
ORDER BY nomtab;

PRINT '--- probar que devuelven algo ---';
PRINT 'EXEC dbo.buscar_tipos_aplicacion;';
PRINT 'EXEC dbo.buscar_productos_consumo ''purina'', 4;';
PRINT 'EXEC dbo.buscar_aplicaciones_pendientes 30, NULL;';
GO
