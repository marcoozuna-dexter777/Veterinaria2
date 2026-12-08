/* ===========================================================================
   LOS TIPOS DE PRODUCTO REALES, SUS CUENTAS, Y LAS BANDERAS EN NULL

   Dos cosas que van juntas porque las dos son sobre productos:

   1. Crear los cuatro tipos de producto de la veterinaria y mapear sus doce
      correspondencias. ES LO QUE DESTRABA LA CONTABILIDAD: sin el mapeo, la
      venta no genera asiento de costo y el Estado de Resultados muestra la
      venta entera como ganancia.

   2. Dejar las banderas de productos en 0/1 y nunca en NULL. Hoy
      requiere_lote en NULL SE COMPORTA COMO "SI PIDE LOTE": el buscador del
      ingreso directo devolvia pide_lote = 1 para esos. Un producto que pide
      lote sin que nadie lo haya decidido es un alta que se traba sin que se
      entienda por que.

   Se puede correr mas de una vez: pregunta antes de insertar.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO


/* ===========================================================================
   LOTE 1 - QUE LAS CUENTAS EXISTAN, ANTES DE TOCAR NADA

   Si alguna falta, mejor saberlo aca que descubrirlo cuando la primera
   venta no genere costo.
   =========================================================================== */
DECLARE @faltan TABLE (cuenta VARCHAR(20), para VARCHAR(60));

INSERT INTO @faltan
SELECT c.cod, c.para
FROM (VALUES
    ('4.1.01.001','Ingreso - Medicamentos'), ('5.1.01.001','Costo - Medicamentos'),
    ('4.1.01.002','Ingreso - Alimentos'),    ('5.1.01.002','Costo - Alimentos'),
    ('4.1.01.003','Ingreso - Accesorios'),   ('5.1.01.003','Costo - Accesorios'),
    ('4.1.02.001','Ingreso - Servicios'),    ('5.1.02.001','Costo - Servicios')
) c(cod, para)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas p
                   WHERE p.codigo = c.cod AND p.imputable = 'SI' AND p.fecha_baja IS NULL);

IF EXISTS (SELECT 1 FROM @faltan)
BEGIN
    PRINT '*** FALTAN CUENTAS EN EL PLAN. No se mapeo nada. Mandame esta lista: ***';
    SELECT * FROM @faltan;
END
ELSE PRINT 'Las ocho cuentas de ingreso y costo estan.';
GO

/* La cuenta de mercaderias se busca por codigo y, si no esta, por nombre:
   el plan la pudo haber numerado distinto. Se informa cual se eligio en vez
   de elegir una en silencio. */
PRINT '';
PRINT '--- CUENTAS DE MERCADERIAS (STOCK) QUE SE VAN A USAR ---';
SELECT  busca = v.cod,
        encontrada = ISNULL((SELECT TOP 1 p.codigo + ' ' + p.nombre FROM dbo.Plan_Cuentas p
                              WHERE p.codigo = v.cod AND p.imputable='SI' AND p.fecha_baja IS NULL),
                     ISNULL((SELECT TOP 1 p.codigo + ' ' + p.nombre FROM dbo.Plan_Cuentas p
                              WHERE p.nombre LIKE v.like_nombre AND p.imputable='SI'
                                AND p.fecha_baja IS NULL ORDER BY p.ruta),
                            '*** NO SE ENCONTRO ***'))
FROM (VALUES ('1.1.04.001','%ercader%edicament%'),
             ('1.1.04.002','%ercader%liment%'),
             ('1.1.04.003','%ercader%ccesori%')) v(cod, like_nombre);
GO


/* ===========================================================================
   LOTE 2 - LOS CUATRO TIPOS
   =========================================================================== */
DECLARE @tipos TABLE (nombre VARCHAR(60) PRIMARY KEY);
INSERT INTO @tipos VALUES
    ('Medicamentos'), ('Alimentos Balanceados'), ('Accesorios'), ('Servicios Clinicos');

INSERT INTO dbo.tipodeproducto (nomtip, codesta, fecha_alta)
SELECT t.nombre, 6, SYSDATETIME()
FROM   @tipos t
WHERE  NOT EXISTS (SELECT 1 FROM dbo.tipodeproducto x
                    WHERE x.nomtip = t.nombre AND x.fecha_baja IS NULL);

PRINT 'Tipos de producto creados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO


/* ===========================================================================
   LOTE 3 - LAS DOCE CORRESPONDENCIAS

   Tres roles por tipo: a que cuenta va el ingreso de la venta, a cual el
   costo de lo vendido, y en cual esta la mercaderia mientras no se vende.

   Servicios Clinicos no tiene STOCK a proposito: una consulta no esta en
   ningun deposito.
   =========================================================================== */
DECLARE @map TABLE (nomtip VARCHAR(60), rol VARCHAR(10), cuenta VARCHAR(20), alternativa VARCHAR(60));

INSERT INTO @map VALUES
 ('Medicamentos',          'INGRESO', '4.1.01.001', NULL),
 ('Medicamentos',          'COSTO',   '5.1.01.001', NULL),
 ('Medicamentos',          'STOCK',   '1.1.04.001', '%ercader%edicament%'),
 ('Alimentos Balanceados', 'INGRESO', '4.1.01.002', NULL),
 ('Alimentos Balanceados', 'COSTO',   '5.1.01.002', NULL),
 ('Alimentos Balanceados', 'STOCK',   '1.1.04.002', '%ercader%liment%'),
 ('Accesorios',            'INGRESO', '4.1.01.003', NULL),
 ('Accesorios',            'COSTO',   '5.1.01.003', NULL),
 ('Accesorios',            'STOCK',   '1.1.04.003', '%ercader%ccesori%'),
 ('Servicios Clinicos',    'INGRESO', '4.1.02.001', NULL),
 ('Servicios Clinicos',    'COSTO',   '5.1.02.001', NULL);

/* La cuenta se resuelve por codigo y, si no esta, por nombre. */
DECLARE @res TABLE (codtip INT, rol VARCHAR(10), codigo_cuenta INT, texto VARCHAR(80));

INSERT INTO @res
SELECT  t.codtip, m.rol,
        c.codigo_cuenta,
        m.nomtip + ' / ' + m.rol + ' -> ' + ISNULL(c.codigo + ' ' + c.nombre, 'SIN CUENTA')
FROM    @map m
JOIN    dbo.tipodeproducto t ON t.nomtip = m.nomtip AND t.fecha_baja IS NULL
OUTER   APPLY (
    SELECT TOP 1 p.codigo_cuenta, p.codigo, p.nombre
    FROM   dbo.Plan_Cuentas p
    WHERE  p.imputable = 'SI' AND p.fecha_baja IS NULL
      AND (p.codigo = m.cuenta OR (m.alternativa IS NOT NULL AND p.nombre LIKE m.alternativa))
    ORDER  BY CASE WHEN p.codigo = m.cuenta THEN 0 ELSE 1 END, p.ruta
) c;

/* Se escriben solo las que resolvieron. Una correspondencia con la cuenta
   en NULL es lo mismo que no tenerla, pero disimulado. */
MERGE dbo.Cuentas_Catalogo AS d
USING (SELECT codtip, rol, codigo_cuenta FROM @res WHERE codigo_cuenta IS NOT NULL) AS o
   ON  d.catalogo = 'TIPO_PRODUCTO'
   AND d.codigo_registro = o.codtip
   AND d.rol = o.rol
WHEN MATCHED THEN
    UPDATE SET codigo_cuenta = o.codigo_cuenta, confirmada = 'SI',
               fecha_modificacion = SYSDATETIME()
WHEN NOT MATCHED BY TARGET THEN
    INSERT (catalogo, codigo_registro, rol, codigo_cuenta, confirmada, fecha_modificacion)
    VALUES ('TIPO_PRODUCTO', o.codtip, o.rol, o.codigo_cuenta, 'SI', SYSDATETIME());

PRINT 'Correspondencias escritas = ' + CAST(@@ROWCOUNT AS VARCHAR(10));

PRINT '';
PRINT '--- COMO QUEDO CADA TIPO ---';
SELECT texto, estado = CASE WHEN codigo_cuenta IS NULL THEN '*** SIN CUENTA ***' ELSE 'ok' END
FROM   @res ORDER BY codtip, rol;
GO


/* ===========================================================================
   LOTE 4 - LAS BANDERAS DE PRODUCTOS: 0 O 1, NUNCA NULL

   El problema medido: el buscador del ingreso directo devolvia
   pide_lote = 1 para productos con requiere_lote en NULL, y 0 para los que
   lo tenian en 0. O sea que NULL se comportaba como "si pide lote", y nadie
   lo habia decidido: es lo que pasa cuando el alta no manda la columna.

   Se arregla en los dos extremos, y hacen falta los dos:
   - los NULL que ya hay pasan a 0;
   - un DEFAULT y un NOT NULL para que no vuelvan a entrar.

   Sin el NOT NULL, el primer INSERT que se olvide la columna la deja en
   NULL otra vez y volvemos a empezar.
   =========================================================================== */
DECLARE @cols TABLE (col SYSNAME PRIMARY KEY, def VARCHAR(10));
INSERT INTO @cols VALUES
    ('requiere_lote', '0'), ('requiere_serie', '0'), ('requiere_caducidad', '0'),
    ('gestiona_stock', '1');   -- lo normal es que un producto mueva stock

DECLARE @c SYSNAME, @d VARCHAR(10), @sql NVARCHAR(500), @n INT;
DECLARE cur CURSOR LOCAL FAST_FORWARD FOR SELECT col, def FROM @cols;
OPEN cur; FETCH NEXT FROM cur INTO @c, @d;

WHILE @@FETCH_STATUS = 0
BEGIN
    IF COL_LENGTH('dbo.productos', @c) IS NOT NULL
    BEGIN
        /* 1. los NULL que ya hay */
        SET @sql = N'UPDATE dbo.productos SET ' + QUOTENAME(@c) + N' = ' + @d
                 + N' WHERE ' + QUOTENAME(@c) + N' IS NULL;';
        EXEC sp_executesql @sql;
        SET @n = @@ROWCOUNT;
        PRINT '  ' + @c + ': filas corregidas = ' + CAST(@n AS VARCHAR(10));

        /* 2. el DEFAULT, si no tiene */
        IF NOT EXISTS (SELECT 1 FROM sys.default_constraints dc
                       JOIN sys.columns col ON col.object_id = dc.parent_object_id
                                           AND col.column_id = dc.parent_column_id
                       WHERE dc.parent_object_id = OBJECT_ID('dbo.productos')
                         AND col.name = @c)
        BEGIN
            SET @sql = N'ALTER TABLE dbo.productos ADD CONSTRAINT '
                     + QUOTENAME('DF_productos_' + @c) + N' DEFAULT (' + @d + N') FOR ' + QUOTENAME(@c) + N';';
            EXEC sp_executesql @sql;
            PRINT '  ' + @c + ': DEFAULT ' + @d + ' agregado.';
        END

        /* 3. NOT NULL. Va al final: con filas en NULL fallaria. */
        IF EXISTS (SELECT 1 FROM sys.columns
                    WHERE object_id = OBJECT_ID('dbo.productos')
                      AND name = @c AND is_nullable = 1)
        BEGIN
            DECLARE @tipo SYSNAME = (SELECT TYPE_NAME(user_type_id) FROM sys.columns
                                      WHERE object_id = OBJECT_ID('dbo.productos') AND name = @c);
            BEGIN TRY
                SET @sql = N'ALTER TABLE dbo.productos ALTER COLUMN ' + QUOTENAME(@c)
                         + N' ' + @tipo + N' NOT NULL;';
                EXEC sp_executesql @sql;
                PRINT '  ' + @c + ': ahora es NOT NULL.';
            END TRY
            BEGIN CATCH
                PRINT '  ' + @c + ': NO se pudo poner NOT NULL -> ' + LEFT(ERROR_MESSAGE(), 120);
            END CATCH
        END
    END
    FETCH NEXT FROM cur INTO @c, @d;
END
CLOSE cur; DEALLOCATE cur;
GO


/* ===========================================================================
   LOTE 5 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(70), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'TIPO SIN CREAR', t.n
FROM (VALUES ('Medicamentos'),('Alimentos Balanceados'),('Accesorios'),('Servicios Clinicos')) t(n)
WHERE NOT EXISTS (SELECT 1 FROM dbo.tipodeproducto x WHERE x.nomtip = t.n AND x.fecha_baja IS NULL);

/* Lo que de verdad importa: que cada tipo vivo tenga ingreso Y costo.
   Sin costo, la venta no descarga la mercaderia y la ganancia sale inflada. */
INSERT INTO @e
SELECT 'TIPO SIN INGRESO O SIN COSTO', t.nomtip
FROM   dbo.tipodeproducto t
WHERE  t.fecha_baja IS NULL
  AND (NOT EXISTS (SELECT 1 FROM dbo.Cuentas_Catalogo c
                    WHERE c.catalogo='TIPO_PRODUCTO' AND c.codigo_registro=t.codtip
                      AND c.rol='INGRESO' AND c.codigo_cuenta IS NOT NULL)
    OR NOT EXISTS (SELECT 1 FROM dbo.Cuentas_Catalogo c
                    WHERE c.catalogo='TIPO_PRODUCTO' AND c.codigo_registro=t.codtip
                      AND c.rol='COSTO' AND c.codigo_cuenta IS NOT NULL));

INSERT INTO @e
SELECT 'BANDERA TODAVIA ADMITE NULL', c.name
FROM   sys.columns c
WHERE  c.object_id = OBJECT_ID('dbo.productos') AND c.is_nullable = 1
  AND  c.name IN ('requiere_lote','requiere_serie','requiere_caducidad','gestiona_stock');

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN PRINT ''; PRINT '=== TODO BIEN ==='; END
GO

PRINT '';
PRINT '--- LOS TIPOS Y SUS CUENTAS ---';
SELECT  t.codtip, t.nomtip,
        ingreso = (SELECT p.codigo + ' ' + p.nombre FROM dbo.Cuentas_Catalogo c
                    JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = c.codigo_cuenta
                   WHERE c.catalogo='TIPO_PRODUCTO' AND c.codigo_registro=t.codtip AND c.rol='INGRESO'),
        costo   = (SELECT p.codigo + ' ' + p.nombre FROM dbo.Cuentas_Catalogo c
                    JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = c.codigo_cuenta
                   WHERE c.catalogo='TIPO_PRODUCTO' AND c.codigo_registro=t.codtip AND c.rol='COSTO'),
        stock   = (SELECT p.codigo + ' ' + p.nombre FROM dbo.Cuentas_Catalogo c
                    JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = c.codigo_cuenta
                   WHERE c.catalogo='TIPO_PRODUCTO' AND c.codigo_registro=t.codtip AND c.rol='STOCK')
FROM    dbo.tipodeproducto t
WHERE   t.fecha_baja IS NULL
ORDER   BY t.codtip;
GO
