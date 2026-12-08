/* =========================================================================
   vencimientos.sql   -   2026-09-27

   ALERTA DE LOTES POR VENCER

   El stock ya guarda Fecha_vencimiento por lote, y dbo.Configuracion ya
   tiene 'stock_dias_aviso_vencimiento' -hoy en 60-. Lo que faltaba era
   una pantalla que AVISE. Es medicamento: se vence y se tira.

   NO CREA NINGUNA TABLA. Todo sale de lo que ya esta:
     dbo.Stock + dbo.lote_productos + dbo.productos + dbo.almacenes.

   ORDEN DE EJECUCION: despues de stock.sql. Se puede correr cuando sea.

   UNA DECISION QUE VALE LA PENA DEJAR ESCRITA

   Lo que se mira es el STOCK, no los lotes. Un lote vencido con cantidad
   cero no es un problema de nadie: ya se uso. Listarlo llenaria la
   pantalla de ruido viejo y haria que la gente deje de mirarla, que es la
   peor forma de que una alerta falle.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LOS LOTES CON STOCK QUE VENCEN

   @dias: con cuanta anticipacion avisar. NULL toma
   'stock_dias_aviso_vencimiento' de la configuracion, que es el mismo
   numero que usa la consulta de stock para marcar POR VENCER: si los dos
   lugares usaran criterios distintos, uno de los dos estaria mintiendo.

   @incluir_vencidos: los que ya pasaron siguen ocupando lugar en la
   gondola y hay que sacarlos. Por defecto vienen.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_lotes_por_vencer
    @dias             INT = NULL,
    @codigo_almacen   INT = NULL,
    @incluir_vencidos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);
    SET @dias = ISNULL(@dias, TRY_CAST(dbo.ObtenerConfiguracion('stock_dias_aviso_vencimiento', '60') AS INT));
    SET @dias = ISNULL(@dias, 60);

    DECLARE @tope DATE = DATEADD(DAY, @dias, @hoy);

    SELECT s.codigo_producto, p.nombre AS nombre_producto, p.codigo_barras,
           um.nombre_unidad AS unidad,
           s.codigo_almacen, a.nombre_almacen,
           s.Codigo_lote, l.numero_lote, l.Fecha_vencimiento,
           s.cantidad,
           DATEDIFF(DAY, @hoy, l.Fecha_vencimiento) AS dias,
           /* La situacion en PALABRAS, no solo con un color: la pantalla la
              muestra como texto para que se pueda leer, ordenar y filtrar. */
           CASE
             WHEN l.Fecha_vencimiento <  @hoy THEN 'VENCIDO'
             WHEN l.Fecha_vencimiento =  @hoy THEN 'VENCE HOY'
             WHEN DATEDIFF(DAY, @hoy, l.Fecha_vencimiento) <= 7 THEN 'VENCE ESTA SEMANA'
             ELSE 'POR VENCER'
           END AS situacion,
           /* Cuanto vale lo que se va a perder: es el numero que hace que
              alguien reaccione. */
           CAST(s.cantidad * ISNULL(p.costo_promedio, 0) AS DECIMAL(18,2)) AS valor
    FROM dbo.Stock s
    JOIN dbo.lote_productos l ON l.Codigo_lote = s.Codigo_lote
    JOIN dbo.productos      p ON p.codigo_producto = s.codigo_producto
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = s.codigo_almacen
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    /* Solo lo que TODAVIA ESTA. Ver la nota del encabezado. */
    WHERE s.cantidad > 0
      AND l.Fecha_vencimiento IS NOT NULL
      AND l.Fecha_vencimiento <= @tope
      AND (ISNULL(@incluir_vencidos, 1) = 1 OR l.Fecha_vencimiento >= @hoy)
      AND p.fecha_baja IS NULL
      AND (@codigo_almacen IS NULL OR s.codigo_almacen = @codigo_almacen)
    ORDER BY l.Fecha_vencimiento, p.nombre;
END;
GO


/* =========================================================================
   2. EL RESUMEN

   Cuatro numeros para la cabecera de la pantalla y para el tablero:
   cuantos lotes y cuanta plata hay en cada situacion.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.resumen_vencimientos
    @dias           INT = NULL,
    @codigo_almacen INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);
    SET @dias = ISNULL(@dias, TRY_CAST(dbo.ObtenerConfiguracion('stock_dias_aviso_vencimiento', '60') AS INT));
    SET @dias = ISNULL(@dias, 60);

    DECLARE @tope DATE = DATEADD(DAY, @dias, @hoy);

    ;WITH v AS (
        SELECT s.cantidad, l.Fecha_vencimiento,
               s.cantidad * ISNULL(p.costo_promedio, 0) AS valor
        FROM dbo.Stock s
        JOIN dbo.lote_productos l ON l.Codigo_lote = s.Codigo_lote
        JOIN dbo.productos      p ON p.codigo_producto = s.codigo_producto
        WHERE s.cantidad > 0
          AND l.Fecha_vencimiento IS NOT NULL
          AND l.Fecha_vencimiento <= @tope
          AND p.fecha_baja IS NULL
          AND (@codigo_almacen IS NULL OR s.codigo_almacen = @codigo_almacen)
    )
    SELECT @dias AS dias_aviso,
           COUNT(*)                                                              AS lotes,
           SUM(CASE WHEN Fecha_vencimiento <  @hoy THEN 1 ELSE 0 END)            AS vencidos,
           SUM(CASE WHEN Fecha_vencimiento >= @hoy
                     AND DATEDIFF(DAY, @hoy, Fecha_vencimiento) <= 7
                    THEN 1 ELSE 0 END)                                           AS esta_semana,
           CAST(ISNULL(SUM(valor), 0) AS DECIMAL(18,2))                          AS valor_total,
           CAST(ISNULL(SUM(CASE WHEN Fecha_vencimiento < @hoy THEN valor ELSE 0 END), 0)
                AS DECIMAL(18,2))                                                AS valor_vencido
    FROM v;
END;
GO


/* =========================================================================
   3. EL MENU Y LOS PERMISOS

   Va en Logistica (codmod 7), al lado de Stock.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 7 AND url_menu = '../vencimientos/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (7, 'Vencimientos', 'Lotes con stock que estan por vencer o ya vencieron', '../vencimientos/');
GO

;WITH sv(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 7 AND url_menu = '../vencimientos/'
),
roles_v(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Empleado'
),
permisos_v(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper = 'Ver'
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_v r CROSS JOIN sv s CROSS JOIN permisos_v p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos de Vencimientos al dia.';
GO


/* =========================================================================
   4. COMPROBACION
   ========================================================================= */
DECLARE @faltan NVARCHAR(400) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.buscar_lotes_por_vencer'), ('dbo.resumen_vencimientos')) n(nombre);

IF LEN(@faltan) > 0
    THROW 50001, N'FALTAN OBJETOS -- busca el error mas arriba en los mensajes.', 1;

PRINT 'Vencimientos: 2 procedimientos al dia.';
GO

PRINT '--- resumen ---';
EXEC dbo.resumen_vencimientos;
GO

PRINT '--- lotes por vencer ---';
EXEC dbo.buscar_lotes_por_vencer;
GO


/* =========================================================================
   5. PENDIENTES CONSCIENTES

   - DAR DE BAJA LO VENCIDO. La pantalla avisa; sacarlo del stock se hace
     desde Inventarios, con un ajuste. Un boton de "tirar vencido" que
     descuente directo seria comodo, pero conviene que esa salida tenga el
     mismo camino y el mismo motivo que cualquier otro ajuste.
   - AVISO AUTOMATICO (correo diario con lo que vence). Hoy hay que entrar
     a mirar.
   - Los productos SIN LOTE no aparecen nunca aca: no tienen vencimiento
     que controlar. Si un medicamento no esta saliendo en esta lista, lo
     mas probable es que le falte marcar "requiere lote" o "requiere
     caducidad" en su ficha.
   ========================================================================= */
