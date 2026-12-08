/* =========================================================================
   AGREGAR AL MENU LOS MODULOS QUE FALTAN
   -------------------------------------------------------------------------
   Ejecutar entero en SSMS sobre la base Veterinaria.

   =========================================================================
   COMO ESTA HOY
   =========================================================================
   El menu no esta en el codigo: vistas/html/menu.php lo dibuja con lo que
   devuelve Menu::get_menu_x_codusu(), que sale de estas tablas:

       Modulos        el grupo:    Jurisdicciones, Productos, Usuarios...
       Submodulos     el item y su url_menu
       PermisosRoles  quien lo ve  (codper = 1, estado = 'SI')

   Lo que se ve ahora mismo, leido de tu pantalla:

       Jurisdicciones  Ciudades, Departamentos, Distritos     ../ciudad/ etc.
       Productos       "Crear Producto"                       -> #
       Usuarios        Usuarios, Roles                        ../usuarios/ etc.
       Ventas          "Registrar Venta"                      -> #

   O sea: hay 13 pantallas en disco y solo 5 llegan al menu. Compras, que es
   en la que venimos trabajando, no esta. Y dos items apuntan a "#", que no
   lleva a ningun lado.

   =========================================================================
   QUE HACE ESTE SCRIPT
   =========================================================================
   1. Comprueba que las tablas tengan las columnas que espera, y SI HAY
      ALGUNA OBLIGATORIA QUE NO CONOZCO, NO TOCA NADA y te la muestra. Es lo
      que evita el "insert incompleto" que despues deja el menu a medias.
   2. Crea los modulos que falten (Compras, Configuracion).
   3. Agrega los submodulos que falten, identificandolos por url_menu, asi
      que se puede correr dos veces sin duplicar.
   4. Arregla los dos "#": los apunta a su pantalla real.
   5. Da permiso a LOS MISMOS ROLES que ya ven el menu hoy. No inventa
      permisos nuevos ni se los da a todo el mundo: el criterio es que las
      pantallas nuevas las vea la misma gente que ya ve las viejas.

   Todo va en UNA transaccion y en UN SOLO LOTE, sin GO en el medio. Eso es a
   proposito: en el script del deposito puse RETURN entre GO y el freno no
   freno nada, porque RETURN corta el lote y no el script. Con un solo lote y
   THROW, si algo falla se deshace entero.

   =========================================================================
   EL AGRUPAMIENTO QUE PROPONGO
   =========================================================================
   Esta en la tabla @items de abajo, y es lo unico que quizas quieras
   cambiar. Editala y volve a correr: es una linea por item.

       Compras         Compras, Proveedores
       Productos       Productos, Marcas, Tipos de Producto,
                       Unidades de Medida, Lotes, Almacenes
       Configuracion   Monedas, Impuestos
       Ventas          Cobros                 (ademas del que ya estaba)

   No incluyo "produ": es una copia de Productos y ponerlo en el menu
   invitaria a cargar el mismo producto en dos pantallas distintas.
   Tampoco "home", que no es una pantalla de mantenimiento.
   ========================================================================= */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO

BEGIN TRY
BEGIN TRANSACTION;

/* =========================================================================
   PASO 0 - QUE NO HAYA COLUMNAS OBLIGATORIAS QUE YO NO ESTE LLENANDO
   ========================================================================= */
DECLARE @faltantes NVARCHAR(MAX);

SELECT @faltantes = STRING_AGG(TABLE_NAME + '.' + COLUMN_NAME, ', ')
FROM   INFORMATION_SCHEMA.COLUMNS
WHERE  TABLE_NAME IN ('Modulos','Submodulos','PermisosRoles')
  AND  IS_NULLABLE = 'NO'
  AND  COLUMN_DEFAULT IS NULL
  AND  COLUMNPROPERTY(OBJECT_ID('dbo.' + TABLE_NAME), COLUMN_NAME, 'IsIdentity') = 0
  AND  COLUMN_NAME NOT IN ('codmod','nommod','codsubmod','nomsubmod','url_menu',
                           'icono_menu','codrol','codper','estado');

IF @faltantes IS NOT NULL
    THROW 50001, 'Hay columnas obligatorias que este script no llena. No se toco nada. Pasame la lista que sale abajo y lo corrijo.', 1;


/* =========================================================================
   PASO 1 - LOS ITEMS. Editar aca si queres otro agrupamiento.
   ========================================================================= */
DECLARE @items TABLE (modulo VARCHAR(60), nombre VARCHAR(80), url VARCHAR(200), orden INT IDENTITY(1,1));

INSERT INTO @items (modulo, nombre, url) VALUES
    ('Compras',       'Compras',              '../Compras/'),
    ('Compras',       'Proveedores',          '../proveedor/'),

    ('Productos',     'Productos',            '../productos/'),
    ('Productos',     'Marcas',               '../marcas/'),
    ('Productos',     'Tipos de Producto',    '../tipoproducto/'),
    ('Productos',     'Unidades de Medida',   '../unidades/'),
    ('Productos',     'Lotes',                '../lotes/'),
    ('Productos',     'Almacenes',            '../almacenes/'),

    ('Configuracion', 'Monedas',              '../monedas/'),
    ('Configuracion', 'Impuestos',            '../impuestos/'),

    ('Ventas',        'Cobros',               '../cobros/');


/* =========================================================================
   PASO 2 - LOS MODULOS QUE FALTEN

   Se resuelve el codigo por NOMBRE. Si el modulo ya existe -Productos,
   Ventas- se usa el que hay; no se crea uno repetido con el mismo nombre,
   que dejaria el menu con dos grupos "Productos".
   ========================================================================= */
DECLARE @esIdentityMod BIT =
    ISNULL(COLUMNPROPERTY(OBJECT_ID('dbo.Modulos'), 'codmod', 'IsIdentity'), 0);

DECLARE @m VARCHAR(60);
DECLARE cur_mod CURSOR LOCAL FAST_FORWARD FOR
    SELECT DISTINCT modulo FROM @items i
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Modulos m WHERE m.nommod = i.modulo);

OPEN cur_mod;
FETCH NEXT FROM cur_mod INTO @m;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF @esIdentityMod = 1
        INSERT INTO dbo.Modulos (nommod) VALUES (@m);
    ELSE
        INSERT INTO dbo.Modulos (codmod, nommod)
        VALUES ((SELECT ISNULL(MAX(codmod), 0) + 1 FROM dbo.Modulos), @m);

    PRINT 'Modulo creado: ' + @m;
    FETCH NEXT FROM cur_mod INTO @m;
END
CLOSE cur_mod; DEALLOCATE cur_mod;


/* =========================================================================
   PASO 3 - LOS SUBMODULOS QUE FALTEN

   Se identifican por url_menu y no por nombre: el nombre se puede querer
   cambiar despues ("Compras" -> "Ordenes de Compra") y no por eso hay que
   crear un item nuevo. La url es lo que de verdad identifica la pantalla.
   ========================================================================= */
DECLARE @esIdentitySub BIT =
    ISNULL(COLUMNPROPERTY(OBJECT_ID('dbo.Submodulos'), 'codsubmod', 'IsIdentity'), 0);

DECLARE @nombre VARCHAR(80), @url VARCHAR(200), @codmod INT;

DECLARE cur_sub CURSOR LOCAL FAST_FORWARD FOR
    SELECT i.nombre, i.url, m.codmod
    FROM   @items i
    JOIN   dbo.Modulos m ON m.nommod = i.modulo
    WHERE  NOT EXISTS (SELECT 1 FROM dbo.Submodulos s WHERE s.url_menu = i.url)
    ORDER  BY i.orden;

OPEN cur_sub;
FETCH NEXT FROM cur_sub INTO @nombre, @url, @codmod;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF @esIdentitySub = 1
        INSERT INTO dbo.Submodulos (codmod, nomsubmod, url_menu)
        VALUES (@codmod, @nombre, @url);
    ELSE
        INSERT INTO dbo.Submodulos (codsubmod, codmod, nomsubmod, url_menu)
        VALUES ((SELECT ISNULL(MAX(codsubmod), 0) + 1 FROM dbo.Submodulos), @codmod, @nombre, @url);

    PRINT 'Item agregado: ' + @nombre + '  ->  ' + @url;
    FETCH NEXT FROM cur_sub INTO @nombre, @url, @codmod;
END
CLOSE cur_sub; DEALLOCATE cur_sub;


/* =========================================================================
   PASO 4 - LOS DOS "#"

   "Crear Producto" y "Registrar Venta" apuntan a "#", que no lleva a ningun
   lado. El primero tiene pantalla: se apunta a ../productos/. El segundo NO
   tiene modulo de ventas en disco, asi que se deja como esta - apuntarlo a
   una carpeta que no existe seria peor que dejarlo inerte.
   ========================================================================= */
UPDATE dbo.Submodulos
SET    url_menu = '../productos/'
WHERE  url_menu = '#' AND nomsubmod LIKE '%Producto%';

IF @@ROWCOUNT > 0 PRINT 'Arreglado: "Crear Producto" ahora apunta a ../productos/';


/* =========================================================================
   PASO 5 - PERMISOS

   Se le da permiso a los MISMOS ROLES que hoy ven el menu, o sea los que ya
   tienen alguna fila con codper = 1 y estado = 'SI'. Asi las pantallas
   nuevas las ve la misma gente que ya ve las viejas.

   NO se le da a todos los roles que existan: un rol creado y todavia sin
   permisos esta asi a proposito, y llenarselo de accesos sin que nadie lo
   pida es justo lo contrario de lo que uno espera de un sistema de permisos.
   ========================================================================= */
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, 1, 'SI'
FROM   dbo.Submodulos s
CROSS JOIN (SELECT DISTINCT codrol FROM dbo.PermisosRoles WHERE codper = 1 AND estado = 'SI') r
WHERE  s.url_menu IN (SELECT url FROM @items)
  AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                   WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = 1);

PRINT 'Permisos otorgados: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

COMMIT TRANSACTION;
PRINT '';
PRINT 'Listo. Recarga cualquier pantalla del sistema para ver el menu nuevo.';

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT 'NO SE TOCO NADA: ' + ERROR_MESSAGE();

    /* Si el freno fue el paso 0, aca sale la lista de columnas que me faltan. */
    SELECT 'columna obligatoria que no lleno' AS control, TABLE_NAME, COLUMN_NAME, DATA_TYPE
    FROM   INFORMATION_SCHEMA.COLUMNS
    WHERE  TABLE_NAME IN ('Modulos','Submodulos','PermisosRoles')
      AND  IS_NULLABLE = 'NO'
      AND  COLUMN_DEFAULT IS NULL
      AND  COLUMNPROPERTY(OBJECT_ID('dbo.' + TABLE_NAME), COLUMN_NAME, 'IsIdentity') = 0
      AND  COLUMN_NAME NOT IN ('codmod','nommod','codsubmod','nomsubmod','url_menu',
                               'icono_menu','codrol','codper','estado');
END CATCH;
GO


/* =========================================================================
   VERIFICACION - el menu como lo va a ver tu usuario

   Cambia el 4 por tu codusu si hace falta.
   ========================================================================= */
SELECT DISTINCT m.nommod AS modulo, s.nomsubmod AS item, s.url_menu AS url
FROM   dbo.Modulos m
JOIN   dbo.Submodulos s     ON s.codmod    = m.codmod
JOIN   dbo.PermisosRoles pr ON pr.codsubmod = s.codsubmod
JOIN   dbo.UsuariosRoles ur ON ur.codrol   = pr.codrol
WHERE  ur.codusu = 4 AND pr.estado = 'SI' AND pr.codper = 1
ORDER  BY m.nommod, s.nomsubmod;


/* =========================================================================
   VUELTA ATRAS
   =========================================================================
   Saca solo lo que agrego este script, por url.

DECLARE @urls TABLE (url VARCHAR(200));
INSERT INTO @urls VALUES
 ('../Compras/'),('../proveedor/'),('../productos/'),('../marcas/'),
 ('../tipoproducto/'),('../unidades/'),('../lotes/'),('../almacenes/'),
 ('../monedas/'),('../impuestos/'),('../cobros/');

DELETE pr FROM dbo.PermisosRoles pr
JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
WHERE s.url_menu IN (SELECT url FROM @urls);

DELETE FROM dbo.Submodulos WHERE url_menu IN (SELECT url FROM @urls);
DELETE FROM dbo.Modulos WHERE nommod IN ('Compras','Configuracion')
  AND codmod NOT IN (SELECT codmod FROM dbo.Submodulos);

-- y volver "Crear Producto" a '#' si lo queres como estaba.
   ========================================================================= */
