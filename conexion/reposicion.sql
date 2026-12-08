/* =========================================================================
   reposicion.sql   -   2026-09-27

   QUE HAY QUE COMPRAR

   La pantalla que contesta una sola pregunta: de todo lo que vendemos y
   usamos, que esta por faltar y cuanto hay que pedir.

   ORDEN DE EJECUCION: despues de stock.sql y de compras_sin_oc.sql. No
   crea ninguna tabla nueva.

   CINCO DECISIONES QUE VALE LA PENA DEJAR ESCRITAS

   A. NO HACE FALTA NINGUN ALTER. dbo.productos ya tiene stock_minimo,
      punto_reorden, stock_maximo y lead_time_dias, y los 25 productos
      vivos los tienen cargados. Lo que faltaba no eran columnas: era la
      consulta que las mira.

   B. SE DESCUENTA LO QUE YA ESTA PEDIDO. Un producto bajo minimo del que
      ya hay una OC en camino no hay que volver a pedirlo. Sin esto, la
      pantalla hace pedir dos veces la misma cosa -es la falla clasica de
      estos listados- asi que la cuenta resta lo pendiente de ordenes de
      compra Y lo pendiente de solicitudes todavia sin OC.

   C. EL CONSUMO SE MIDE, NO SE SUPONE. La sugerencia no sale solo del
      minimo: mira cuanto salio realmente en los ultimos N dias
      (dbo.Movimientos_Stock, VENTA y CONSUMO) y con eso calcula cuantos
      dias de cobertura quedan. Un minimo cargado a ojo hace pedir de mas o
      de menos; el consumo real no.

   D. CADA FILA DICE SU SITUACION CON UNA PALABRA: SIN STOCK, BAJO MINIMO,
      EN PUNTO DE PEDIDO, OK, SIN MINIMO DEFINIDO. El color no alcanza:
      quien imprime el listado lo lee en blanco y negro.

   E. LA PANTALLA NO COMPRA: GENERA UNA SOLICITUD. Reusa el circuito que ya
      existe (GuardarActualizarSolicitud + Detalle), asi que el pedido nace
      en BORRADOR y pasa por las mismas aprobaciones que cualquier otro. Un
      atajo que saltee el circuito seria un agujero, no una comodidad.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. CUANTOS DIAS DE CONSUMO SE MIRAN
   ========================================================================= */
INSERT INTO dbo.Configuracion (clave, valor, descripcion, valores_validos)
SELECT n.clave, n.valor, n.descripcion, NULL
FROM (VALUES
    ('reposicion_dias_consumo', '90',
     'Cuantos dias hacia atras mira la reposicion para calcular el consumo promedio por dia. 90 amortigua un mes raro; 30 reacciona mas rapido.'),
    ('reposicion_dias_cobertura', '30',
     'Cuantos dias de consumo se quiere tener cubiertos. Se usa solo cuando el producto no tiene stock_maximo cargado.')
) n(clave, valor, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Configuracion c WHERE c.clave = n.clave);
GO

PRINT 'Configuracion de reposicion sembrada.';
GO


/* =========================================================================
   2. QUE HAY QUE COMPRAR

   @codigo_almacen NULL = toda la veterinaria. Con un deposito, el stock se
   cuenta solo ahi, pero los minimos siguen siendo del producto: son del
   catalogo, no del deposito.

   @solo_faltantes = 1 devuelve unicamente lo que hay que pedir.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_reposicion
    @codigo_almacen INT = NULL,
    @dias_consumo   INT = NULL,
    @solo_faltantes BIT = 1,
    @texto          VARCHAR(80) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);
    SET @dias_consumo = ISNULL(NULLIF(@dias_consumo, 0),
                               TRY_CAST(dbo.ObtenerConfiguracion('reposicion_dias_consumo', '90') AS INT));
    IF @dias_consumo IS NULL OR @dias_consumo < 7 SET @dias_consumo = 90;

    DECLARE @dias_cobertura INT = TRY_CAST(dbo.ObtenerConfiguracion('reposicion_dias_cobertura', '30') AS INT);
    IF @dias_cobertura IS NULL OR @dias_cobertura <= 0 SET @dias_cobertura = 30;

    DECLARE @desde DATE = DATEADD(DAY, -@dias_consumo, @hoy);
    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    ;WITH stock_p AS (
        SELECT s.codigo_producto, SUM(s.cantidad) AS cantidad
        FROM dbo.Stock s
        WHERE (@codigo_almacen IS NULL OR s.codigo_almacen = @codigo_almacen)
        GROUP BY s.codigo_producto
    ),
    /* Lo que salio de verdad. Las salidas se guardan con cantidad negativa,
       asi que se suma el valor absoluto. */
    salidas AS (
        SELECT m.codigo_producto, SUM(ABS(m.cantidad)) AS salio
        FROM dbo.Movimientos_Stock m
        WHERE m.tipo IN ('VENTA', 'CONSUMO')
          AND m.fecha >= @desde
          AND (@codigo_almacen IS NULL OR m.codigo_almacen = @codigo_almacen)
        GROUP BY m.codigo_producto
    ),
    /* Ver nota B: lo que ya viene en camino no se vuelve a pedir. */
    en_oc AS (
        SELECT dc.codigo_producto, SUM(dc.cantidad) AS pedido
        FROM dbo.Detalles_Compras dc
        JOIN dbo.Compras co ON co.codigo_compras = dc.codigo_compras
        WHERE co.fecha_baja IS NULL
          AND ISNULL(co.estado_recepcion, 'PENDIENTE') <> 'COMPLETA'
          AND (@codigo_almacen IS NULL OR co.codigo_almacen = @codigo_almacen)
        GROUP BY dc.codigo_producto
    ),
    en_sc AS (
        SELECT ds.codigo_producto, SUM(ds.cantidad) AS pedido
        FROM dbo.Detalles_Solicitud_Compra ds
        JOIN dbo.Solicitudes_Compra sc ON sc.codigo_solicitud = ds.codigo_solicitud
        WHERE sc.fecha_baja IS NULL
          AND ISNULL(sc.estado_aprobacion, 'BORRADOR') <> 'RECHAZADA'
          /* Si la solicitud ya se convirtio en OC, la cantidad esta contada
             en en_oc: no se cuenta dos veces. */
          AND NOT EXISTS (SELECT 1 FROM dbo.Compras c2
                          WHERE c2.codigo_solicitud = sc.codigo_solicitud AND c2.fecha_baja IS NULL)
          AND (@codigo_almacen IS NULL OR sc.codigo_almacen = @codigo_almacen)
        GROUP BY ds.codigo_producto
    ),
    base AS (
        SELECT p.codigo_producto, p.nombre AS producto, p.sku, p.codigo_barras,
               u.nombre_unidad,
               CAST(ISNULL(sp.cantidad, 0)                      AS DECIMAL(18,2)) AS stock,
               CAST(ISNULL(p.stock_minimo, 0)                   AS DECIMAL(18,2)) AS stock_minimo,
               CAST(ISNULL(NULLIF(p.punto_reorden, 0), p.stock_minimo) AS DECIMAL(18,2)) AS punto_reorden,
               CAST(ISNULL(p.stock_maximo, 0)                   AS DECIMAL(18,2)) AS stock_maximo,
               ISNULL(p.lead_time_dias, 0)                                        AS lead_time_dias,
               CAST(ISNULL(sa.salio, 0)                         AS DECIMAL(18,2)) AS salio_periodo,
               CAST(ISNULL(sa.salio, 0) / @dias_consumo         AS DECIMAL(18,4)) AS consumo_dia,
               CAST(ISNULL(oc.pedido, 0) + ISNULL(sq.pedido, 0) AS DECIMAL(18,2)) AS ya_pedido,
               CAST(ISNULL(oc.pedido, 0)                        AS DECIMAL(18,2)) AS en_orden,
               CAST(ISNULL(sq.pedido, 0)                        AS DECIMAL(18,2)) AS en_solicitud,
               CAST(p.costo_promedio AS DECIMAL(18,2)) AS costo_promedio
        FROM dbo.productos p
        LEFT JOIN dbo.unidad_medida u ON u.codigo_unidad = p.codigo_unidad
        LEFT JOIN stock_p sp ON sp.codigo_producto = p.codigo_producto
        LEFT JOIN salidas sa ON sa.codigo_producto = p.codigo_producto
        LEFT JOIN en_oc   oc ON oc.codigo_producto = p.codigo_producto
        LEFT JOIN en_sc   sq ON sq.codigo_producto = p.codigo_producto
        WHERE p.fecha_baja IS NULL
          AND ISNULL(p.gestiona_stock, 0) = 1
          AND (@t IS NULL OR p.nombre LIKE @t OR p.sku LIKE @t OR p.codigo_barras LIKE @t)
    ),
    calculada AS (
        SELECT b.*,
               /* A cuanto se quiere llegar: el maximo si esta cargado; si no,
                  los dias de cobertura que pide la configuracion; y si el
                  producto no tuvo movimiento, al menos el punto de pedido. */
               CAST(CASE WHEN b.stock_maximo > 0 THEN b.stock_maximo
                         WHEN b.consumo_dia > 0
                              THEN b.consumo_dia * (@dias_cobertura + b.lead_time_dias)
                         ELSE b.punto_reorden
                    END AS DECIMAL(18,2)) AS objetivo,
               CASE WHEN b.consumo_dia > 0
                    THEN CAST(b.stock / b.consumo_dia AS INT) END AS dias_de_stock
        FROM base b
    )
    SELECT c.codigo_producto, c.producto, c.sku, c.codigo_barras, c.nombre_unidad,
           c.stock, c.stock_minimo, c.punto_reorden, c.stock_maximo,
           c.lead_time_dias, c.salio_periodo, c.consumo_dia, c.dias_de_stock,
           c.en_orden, c.en_solicitud, c.ya_pedido, c.objetivo, c.costo_promedio,

           /* La sugerencia. Nunca negativa: si ya hay de sobra, es cero. */
           CAST(CASE WHEN c.objetivo - c.stock - c.ya_pedido > 0
                     THEN c.objetivo - c.stock - c.ya_pedido ELSE 0 END AS DECIMAL(18,2)) AS sugerido,

           CAST(CASE WHEN c.objetivo - c.stock - c.ya_pedido > 0
                     THEN (c.objetivo - c.stock - c.ya_pedido) * ISNULL(c.costo_promedio, 0)
                     ELSE 0 END AS DECIMAL(18,2)) AS costo_estimado,

           /* Ver nota D: la palabra, no el color. */
           CASE WHEN c.stock <= 0                                THEN 'SIN STOCK'
                WHEN c.stock_minimo <= 0 AND c.punto_reorden <= 0 THEN 'SIN MINIMO DEFINIDO'
                WHEN c.stock < c.stock_minimo                    THEN 'BAJO MINIMO'
                WHEN c.stock <= c.punto_reorden                  THEN 'EN PUNTO DE PEDIDO'
                ELSE 'OK' END AS situacion,

           /* Y por que esta asi, en una linea que se pueda leer de corrido. */
           CASE WHEN c.stock <= 0 AND c.ya_pedido > 0
                     THEN 'Sin stock, pero hay ' + CAST(c.ya_pedido AS VARCHAR(20)) + ' pedidos'
                WHEN c.stock <= 0
                     THEN 'Sin stock y sin nada pedido'
                WHEN c.consumo_dia > 0
                     THEN 'Alcanza para ' + CAST(CAST(c.stock / c.consumo_dia AS INT) AS VARCHAR(10)) + ' dias'
                WHEN c.stock < c.stock_minimo
                     THEN 'Bajo el minimo, sin movimiento en el periodo'
                ELSE 'Sin movimiento en el periodo' END AS por_que
    FROM calculada c
    WHERE @solo_faltantes = 0
       OR c.stock <= 0
       OR (c.punto_reorden > 0 AND c.stock <= c.punto_reorden)
       OR (c.stock_minimo  > 0 AND c.stock <  c.stock_minimo)
    ORDER BY CASE WHEN c.stock <= 0 THEN 0
                  WHEN c.stock_minimo > 0 AND c.stock < c.stock_minimo THEN 1
                  WHEN c.punto_reorden > 0 AND c.stock <= c.punto_reorden THEN 2
                  ELSE 3 END,
             c.dias_de_stock,
             c.producto;
END;
GO


/* =========================================================================
   3. EL RESUMEN DE ARRIBA DE LA PANTALLA
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.resumen_reposicion
    @codigo_almacen INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH stock_p AS (
        SELECT s.codigo_producto, SUM(s.cantidad) AS cantidad
        FROM dbo.Stock s
        WHERE (@codigo_almacen IS NULL OR s.codigo_almacen = @codigo_almacen)
        GROUP BY s.codigo_producto
    ),
    b AS (
        SELECT p.codigo_producto,
               ISNULL(sp.cantidad, 0) AS stock,
               ISNULL(p.stock_minimo, 0) AS minimo,
               ISNULL(NULLIF(p.punto_reorden, 0), p.stock_minimo) AS reorden
        FROM dbo.productos p
        LEFT JOIN stock_p sp ON sp.codigo_producto = p.codigo_producto
        WHERE p.fecha_baja IS NULL AND ISNULL(p.gestiona_stock, 0) = 1
    )
    SELECT COUNT(*)                                                              AS productos,
           SUM(CASE WHEN stock <= 0 THEN 1 ELSE 0 END)                           AS sin_stock,
           SUM(CASE WHEN stock > 0 AND minimo > 0 AND stock < minimo THEN 1 ELSE 0 END) AS bajo_minimo,
           SUM(CASE WHEN stock > 0 AND stock >= minimo AND reorden > 0
                     AND stock <= reorden THEN 1 ELSE 0 END)                      AS en_punto_de_pedido,
           SUM(CASE WHEN minimo <= 0 AND reorden <= 0 THEN 1 ELSE 0 END)          AS sin_minimo_definido
    FROM b;
END;
GO


/* =========================================================================
   4. GENERAR LA SOLICITUD DE COMPRA

   @lineas: [{"codigo_producto":12,"cantidad":30}, ...]

   Ver nota E: no compra, pide. Llama a los dos procedimientos que ya
   existen, asi que el pedido nace en BORRADOR con su numero SC- y entra al
   circuito de aprobacion como cualquier otro.

   El INSERT ... EXEC es para quedarse con el codigo que devuelve el SP de
   arriba. Si devuelve cero filas es porque el usuario no tiene permiso de
   Guardar: ese SP avisa con RAISERROR de severidad 16, que NO corta la
   ejecucion, asi que hay que mirarlo a mano o se armaria un detalle
   colgado de una solicitud que no existe.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GenerarSolicitudReposicion
    @UsuarioID       INT,
    @codigo_almacen  INT,
    @lineas          NVARCHAR(MAX),
    @fecha_requerida DATE         = NULL,
    @prioridad       VARCHAR(10)  = NULL,
    @motivo          VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @msg NVARCHAR(600);
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SET @fecha_requerida = ISNULL(@fecha_requerida, DATEADD(DAY, 7, @hoy));
    SET @prioridad       = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(@prioridad, ''), 'NORMAL'))));
    SET @motivo          = ISNULL(NULLIF(LTRIM(RTRIM(ISNULL(@motivo, ''))), ''),
                                  'Reposicion automatica por stock minimo');

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'El deposito no existe o esta dado de baja.', 1;

    IF @lineas IS NULL OR ISJSON(@lineas) <> 1
        THROW 50001, N'El detalle del pedido llego mal armado.', 1;

    DECLARE @l TABLE (codigo_producto INT PRIMARY KEY, cantidad DECIMAL(18,4), codigo_unidad INT);

    /* MAX(cantidad) agrupado: si la pantalla manda el mismo producto dos
       veces, entra una sola linea. El SP de detalle lo rechazaria en la
       segunda y dejaria el pedido a medias. */
    INSERT INTO @l (codigo_producto, cantidad, codigo_unidad)
    SELECT j.codigo_producto, MAX(j.cantidad), MAX(p.codigo_unidad)
    FROM OPENJSON(@lineas)
         WITH (codigo_producto INT '$.codigo_producto', cantidad DECIMAL(18,4) '$.cantidad') j
    JOIN dbo.productos p ON p.codigo_producto = j.codigo_producto
    WHERE j.cantidad > 0
    GROUP BY j.codigo_producto;

    IF NOT EXISTS (SELECT 1 FROM @l)
        THROW 50001, N'No hay ningun producto con cantidad para pedir.', 1;

    SELECT TOP 1 @msg = N'El producto ' + CAST(l.codigo_producto AS NVARCHAR(20))
                      + N' no existe o esta dado de baja.'
    FROM @l l
    WHERE NOT EXISTS (SELECT 1 FROM dbo.productos p
                      WHERE p.codigo_producto = l.codigo_producto AND p.fecha_baja IS NULL);
    IF @msg IS NOT NULL THROW 50001, @msg, 1;

    /* codigo_unidad es NOT NULL en el detalle. Si el producto no tiene
       unidad cargada se toma la primera viva, y si no hay ninguna se avisa
       claro en vez de reventar con un error de la base. */
    DECLARE @unidad_fallback INT = (SELECT MIN(codigo_unidad) FROM dbo.unidad_medida WHERE fecha_baja IS NULL);

    UPDATE @l SET codigo_unidad = @unidad_fallback WHERE codigo_unidad IS NULL;

    IF EXISTS (SELECT 1 FROM @l WHERE codigo_unidad IS NULL)
        THROW 50001, N'Hay productos sin unidad de medida y no hay ninguna unidad cargada para usar. Cargala en Unidades de Medida.', 1;

    DECLARE @ids TABLE (CodigoSolicitud INT);
    DECLARE @codigo_solicitud INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO @ids (CodigoSolicitud)
        EXEC dbo.GuardarActualizarSolicitud
             @UsuarioID       = @UsuarioID,
             @CodigoSolicitud = NULL,
             @fecha           = @hoy,
             @fecha_requerida = @fecha_requerida,
             @prioridad       = @prioridad,
             @motivo          = @motivo,
             @codigo_almacen  = @codigo_almacen,
             @codesta         = NULL;

        SET @codigo_solicitud = (SELECT TOP 1 CodigoSolicitud FROM @ids);

        IF @codigo_solicitud IS NULL
            THROW 50001, N'No se pudo crear la solicitud. Revisa que tu usuario tenga permiso de Guardar en Solicitud de Compra.', 1;

        DECLARE @cp INT, @cant DECIMAL(18,4), @cu INT;
        DECLARE c CURSOR LOCAL FAST_FORWARD FOR
            SELECT codigo_producto, cantidad, codigo_unidad FROM @l ORDER BY codigo_producto;
        OPEN c;
        FETCH NEXT FROM c INTO @cp, @cant, @cu;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.GuardarActualizarSolicitudDetalle
                 @UsuarioID              = @UsuarioID,
                 @CodigoDetalleSolicitud = NULL,
                 @CodigoSolicitud        = @codigo_solicitud,
                 @codigo_producto        = @cp,
                 @cantidad               = @cant,
                 @codigo_unidad          = @cu;

            FETCH NEXT FROM c INTO @cp, @cant, @cu;
        END
        CLOSE c; DEALLOCATE c;

        /* Si algun detalle no entro, el pedido quedaria incompleto y nadie
           se enteraria hasta el dia que falte la mercaderia. */
        IF (SELECT COUNT(*) FROM dbo.Detalles_Solicitud_Compra
            WHERE codigo_solicitud = @codigo_solicitud) <> (SELECT COUNT(*) FROM @l)
            THROW 50001, N'No se pudieron cargar todas las lineas del pedido. No se guardo nada.', 1;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local', 'c') >= 0 BEGIN CLOSE c; DEALLOCATE c; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT sc.codigo_solicitud, sc.numero_sc, sc.fecha, sc.fecha_requerida,
           sc.prioridad, sc.motivo,
           (SELECT COUNT(*) FROM dbo.Detalles_Solicitud_Compra d
            WHERE d.codigo_solicitud = sc.codigo_solicitud) AS lineas
    FROM dbo.Solicitudes_Compra sc
    WHERE sc.codigo_solicitud = @codigo_solicitud;
END;
GO


/* =========================================================================
   5. EL MENU  -  modulo 5 = Compras
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 5 AND url_menu = '../reposicion/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (5, 'Reposicion', 'Que hay que comprar', '../reposicion/');
GO

;WITH sr(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 5 AND url_menu = '../reposicion/'
),
roles_r(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol IN ('Empleado', 'Compras')
),
permisos_r(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_r r CROSS JOIN sr s CROSS JOIN permisos_r p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos de Reposicion al dia.';
GO


/* =========================================================================
   6. COMPROBACION
   ========================================================================= */
DECLARE @faltan NVARCHAR(600) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.buscar_reposicion'), ('dbo.resumen_reposicion'),
             ('dbo.GenerarSolicitudReposicion')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan + N'-- busca el error mas arriba en la pestana Messages.';
    THROW 50001, @faltan, 1;
END

IF NOT EXISTS (SELECT 1 FROM dbo.Configuracion WHERE clave = 'reposicion_dias_consumo')
    THROW 50001, N'No se sembro la configuracion de reposicion.', 1;

PRINT 'Reposicion: 3 procedimientos y 2 claves de configuracion al dia.';
GO

PRINT '--- asi queda hoy el listado (todos los productos) ---';
EXEC dbo.resumen_reposicion @codigo_almacen = NULL;
GO


/* =========================================================================
   7. PENDIENTES CONSCIENTES

   - REVISAR LOS MINIMOS. Los 25 productos tienen stock_minimo y
     punto_reorden cargados, pero conviene mirarlos con el listado en la
     mano: un minimo mal puesto es lo unico que puede hacer inutil esta
     pantalla.
   - STOCK_MAXIMO casi no esta cargado. Sin el, el objetivo se calcula con
     los dias de cobertura + el lead time. Funciona, pero cargar el maximo
     de los diez o quince productos que mas rotan da sugerencias mejores.
   - LEAD_TIME_DIAS por producto: hoy suma al objetivo. Si esta en cero, se
     ignora; conviene cargarlo al menos en lo que tarda mas en llegar.
   - EL CONSUMO NO SEPARA VENTA DE CONSUMO INTERNO. Para reponer da igual
     -salio del deposito igual- pero si algun dia hace falta distinguirlos,
     el dato ya esta en Movimientos_Stock.tipo.
   - PROVEEDOR SUGERIDO: la solicitud sale sin proveedor, como corresponde
     al circuito -lo elige Compras-. Si se quisiera sugerir el ultimo que
     lo vendio, sale de Detalles_Compras + Compras.codprov.
   ========================================================================= */
