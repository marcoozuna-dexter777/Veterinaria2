/* =========================================================================
   dbo.campos de solicitudes_compra: mismo criterio y mismo orden que compras
   2026-09-20

   Semantica (no es obvia):
     estado  = 'SI' -> la columna SE VE en la grilla
     visible = 'SI' -> el campo aparece en "Insertar Campos"
     orden          -> la posicion; en NULL manda codcamp

   Es idempotente. Equivale a fix_campos_solicitudes_v1.php.
   ========================================================================= */
DECLARE @codtab INT = (SELECT codtab FROM dbo.tabla WHERE nomtab = 'solicitudes_compra');

IF @codtab IS NULL
BEGIN
    RAISERROR('solicitudes_compra no esta en dbo.tabla', 16, 1);
    RETURN;
END

;WITH plan_campos(nomcamp1, estado, visible, orden) AS (
    SELECT 'numero_sc',               'SI', 'NO',  1 UNION ALL
    SELECT 'fecha',                   'SI', 'SI',  2 UNION ALL
    SELECT 'fecha_requerida',         'SI', 'SI',  3 UNION ALL
    SELECT 'prioridad',               'SI', 'SI',  4 UNION ALL
    SELECT 'codigo_almacen',          'SI', 'SI',  5 UNION ALL
    SELECT 'motivo',                  'NO', 'SI',  6 UNION ALL
    SELECT 'codesta',                 'NO', 'SI',  7 UNION ALL
    SELECT 'nomesta',                 'SI', 'SI',  8 UNION ALL
    SELECT 'nivel_actual',            'SI', 'SI',  9 UNION ALL
    SELECT 'ultimo_aprobador',        'SI', 'SI', 10 UNION ALL
    SELECT 'fecha_ultima_aprobacion', 'SI', 'SI', 11 UNION ALL
    SELECT 'codusu',                  'SI', 'SI', 12 UNION ALL
    SELECT 'fecha_alta',              'SI', 'SI', 13 UNION ALL
    SELECT 'usuario_modificacion',    'SI', 'SI', 14 UNION ALL
    SELECT 'fecha_modificacion',      'SI', 'SI', 15 UNION ALL
    SELECT 'fecha_baja',              'SI', 'SI', 16 UNION ALL
    /* La clave interna viaja en el FROM (camposjoin) pero no se lista ni se
       puede agregar desde Insertar Campos. Igual que codigo_compras. */
    SELECT 'codigo_solicitud',        'NO', 'NO', NULL
)
UPDATE c
SET    c.estado  = p.estado,
       c.visible = p.visible,
       c.orden   = p.orden
FROM   dbo.campos c
INNER JOIN plan_campos p ON p.nomcamp1 = c.nomcamp1
WHERE  c.codtab = @codtab;

SELECT orden, nomcamp1, nomcampver, estado, visible
FROM   dbo.campos
WHERE  codtab = @codtab
ORDER BY ISNULL(orden, codcamp), codcamp;
