/* ===========================================================================
   ORDENAR EL MENU ENTERO

   Medido el 2026-11-07 sobre el menu real: 9 modulos, 48 entradas (46 vivas y
   2 muertas). Este script hace cuatro cosas:

     1. Le agrega una columna "orden" a Modulos y a Submodulos, porque hoy NO
        EXISTE y el menu sale en el orden que se le ocurre a SQL Server.
     2. Reacomoda las pantallas entre modulos.
     3. Disuelve dos modulos que no se sostienen y renombra otros dos.
     4. Resuelve la entrada duplicada de Vencimientos SIN perder permisos.

   NO TOCA NINGUN PERMISO salvo donde se dice expresamente (la union de los
   dos Vencimientos). PermisosRoles apunta a codsubmod, y ningun codsubmod
   cambia de numero: solo cambian de grupo y de orden.

   ===========================================================================
   LOS PROBLEMAS QUE SE ARREGLAN
   ===========================================================================

   A) NO HAY ORDEN. Ni Modulos ni Submodulos tienen columna de orden, y
      modelos/Menu.php no tiene ORDER BY. El menu sale alfabetico por
      casualidad, asi que "Tipos de Cobro" aparece antes que "Ventas
      Registradas" y "Registrar Venta" -lo que se usa cien veces por dia-
      queda en el medio de la lista. Un menu bien armado va de lo que se usa
      todos los dias a lo que se toca una vez por ano.

   B) "Logistica" tenia DOS entradas y una era repetida, asi que en los
      hechos era un modulo de una sola pantalla.

   C) "Jurisdicciones" era un modulo entero -de los nueve- para Ciudades,
      Departamentos y Distritos: tres catalogos de direcciones que se tocan
      dos veces por ano.

   D) "Inventarios" (el conteo fisico) estaba en COMPRAS. Contar lo que hay
      en el deposito no es comprar.

   E) "Niveles de Aprobacion" estaba en Configuracion. Es la escalera de
      aprobacion de las ordenes de compra: es de Compras.

   F) "Listas de Precio" estaba en Productos. Un precio de venta es una
      decision comercial, no un dato de la ficha del producto.

   G) "Mascotas" estaba en Ventas. En una veterinaria la mascota es el
      PACIENTE, no un dato de facturacion. El cliente si se queda en Ventas:
      es el que tiene RUC, razon social y condicion frente al IVA.

   H) Dos entradas distintas para la MISMA pantalla ../vencimientos/:
      codsubmod 37 "Por Vencer" (Clinica, 8 permisos) y 38 "Vencimientos"
      (Logistica, 2 permisos). Se queda la 37, que es la que tiene mas
      permisos repartidos, renombrada "Vencimientos"; los permisos de la 38
      que no esten en la 37 se copian antes de borrarla, asi nadie pierde
      acceso.

   ===========================================================================
   COMO QUEDA
   ===========================================================================

     1 Clinica         Agenda de Turnos, Historia Clinica, Vacunas,
                       Internacion, Recetas y Certificados, Mascotas
     2 Ventas          Registrar Venta, Ventas Registradas, Notas de Credito
                       y Debito, Notas de Remision, Clientes, Listas de
                       Precio, Tipos de Cobro
     3 Compras         Solicitud de Compra, Compras, Recepcion de
                       Mercaderias, Ingreso sin OC, Facturas de Proveedor,
                       Notas de Proveedor, Pagos a Proveedores, Reposicion,
                       Proveedores, Tipos de Pago, Niveles de Aprobacion
     4 Inventario      Stock, Inventarios, Vencimientos, Lotes, Almacenes,
                       Motivos de Ajuste
     5 Productos       Productos, Marcas, Tipos de Producto, Unidades de
                       Medida
     6 Contabilidad    Libros Fiscales, Impuestos, Timbrados, Monedas,
                       Cotizaciones
     7 Administracion  Listado de Usuarios, Roles de Usuarios, Empleados
     8 Configuracion   Configuracion del Sistema, Configuracion de Grillas,
                       Listado de Ciudades, Listado de Departamentos,
                       Listado de Distritos

   Dentro de cada modulo el orden es por uso: primero lo de todos los dias,
   al final los catalogos.

   ===========================================================================
   HACE FALTA TAMBIEN EL CAMBIO EN modelos/Menu.php (ya hecho): sin el
   ORDER BY, la columna orden no sirve de nada.
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO

/* ===========================================================================
   LOTE 1 - LA COLUMNA QUE FALTA

   Va en su propio lote: una columna agregada con ALTER TABLE no se puede
   usar en el MISMO lote que la agrega, SQL Server no la ve todavia.
   =========================================================================== */
IF COL_LENGTH('dbo.Modulos', 'orden') IS NULL
BEGIN
    ALTER TABLE dbo.Modulos ADD orden INT NULL;
    PRINT 'Modulos.orden creada.';
END
ELSE PRINT 'Modulos.orden ya existia.';

IF COL_LENGTH('dbo.Submodulos', 'orden') IS NULL
BEGIN
    ALTER TABLE dbo.Submodulos ADD orden INT NULL;
    PRINT 'Submodulos.orden creada.';
END
ELSE PRINT 'Submodulos.orden ya existia.';
GO


/* ===========================================================================
   LOTE 2 - TODO EL REACOMODO, EN UNA TRANSACCION

   Un solo lote y una sola transaccion: si algo falla, no queda el menu a
   medio mover. Sin GO en el medio, que corta el lote y deja el ROLLBACK sin
   su transaccion.
   =========================================================================== */
BEGIN TRY
BEGIN TRANSACTION;

/* ---------------------------------------------------------------------------
   PASO 1 - Los modulos: renombrar, crear el que falte, ordenar.

   "Logistica" se RENOMBRA a "Inventario" en vez de crear un modulo nuevo y
   borrar el viejo: renombrar no toca ni un codsubmod ni una fila de
   permisos. Lo mismo "Usuarios" -> "Administracion", que ademas deja de
   chocar con la pantalla "Listado de Usuarios" que vive adentro.
   --------------------------------------------------------------------------- */
UPDATE dbo.Modulos SET nommod = 'Inventario'     WHERE nommod = 'Logistica';
UPDATE dbo.Modulos SET nommod = 'Administracion' WHERE nommod = 'Usuarios';

DECLARE @orden TABLE (nommod VARCHAR(60), orden INT);
INSERT INTO @orden (nommod, orden) VALUES
    ('Clinica', 1), ('Ventas', 2), ('Compras', 3), ('Inventario', 4),
    ('Productos', 5), ('Contabilidad', 6), ('Administracion', 7),
    ('Configuracion', 8);

UPDATE m SET m.orden = o.orden
FROM dbo.Modulos m JOIN @orden o ON o.nommod = m.nommod;

/* Si quedo algun modulo sin orden -uno que yo no conozca-, va al final en
   vez de quedar en NULL y colarse en cualquier lado. */
UPDATE dbo.Modulos SET orden = 99 WHERE orden IS NULL;


/* ---------------------------------------------------------------------------
   PASO 2 - Las pantallas: a que modulo y en que orden.

   Se identifican por url_menu -la carpeta- y no por codsubmod, por la misma
   razon que lo hace dbo.PuedeEnPantalla: el numero puede cambiar si alguien
   reordena, la carpeta no.
   --------------------------------------------------------------------------- */
DECLARE @mapa TABLE (url VARCHAR(200), modulo VARCHAR(60), orden INT, nombre VARCHAR(80));

INSERT INTO @mapa (url, modulo, orden, nombre) VALUES
    /* --- Clinica: el dia del veterinario, de la agenda al papel --- */
    ('../turnos/',                'Clinica',        1, NULL),
    ('../atenciones/',            'Clinica',        2, NULL),
    ('../vacunas/',               'Clinica',        3, NULL),
    ('../internacion/',           'Clinica',        4, NULL),
    ('../documentos/',            'Clinica',        5, NULL),
    ('../mascotas/',              'Clinica',        6, NULL),

    /* --- Ventas: del mostrador hacia atras, catalogos al final --- */
    ('../ventas/',                'Ventas',         1, NULL),
    ('../ventas/listado.php',     'Ventas',         2, NULL),
    ('../notas_venta/',           'Ventas',         3, NULL),
    ('../remisiones/',            'Ventas',         4, NULL),
    ('../clientes/',              'Ventas',         5, NULL),
    ('../listas_precio/',         'Ventas',         6, NULL),
    ('../cobros/',                'Ventas',         7, NULL),

    /* --- Compras: el circuito en el orden en que ocurre --- */
    ('../Solicitud_de_Compras/',  'Compras',        1, NULL),
    ('../Compras/',               'Compras',        2, NULL),
    ('../Recepcion_Mercaderias/', 'Compras',        3, NULL),
    ('../ingreso_directo/',       'Compras',        4, NULL),
    ('../facturas_proveedor/',    'Compras',        5, NULL),
    ('../notas_proveedor/',       'Compras',        6, NULL),
    ('../pagos_proveedor/',       'Compras',        7, NULL),
    ('../reposicion/',            'Compras',        8, NULL),
    ('../proveedor/',             'Compras',        9, NULL),
    ('../tipospagos/',            'Compras',       10, NULL),
    ('../Niveles_Aprobacion/',    'Compras',       11, NULL),

    /* --- Inventario: lo que hay, lo que se cuenta y donde se guarda --- */
    ('../Stock/',                 'Inventario',     1, NULL),
    ('../Inventarios/',           'Inventario',     2, NULL),
    ('../vencimientos/',          'Inventario',     3, 'Vencimientos'),
    ('../lotes/',                 'Inventario',     4, NULL),
    ('../almacenes/',             'Inventario',     5, NULL),
    ('../motivos_ajuste/',        'Inventario',     6, NULL),

    /* --- Productos: la ficha y sus catalogos, nada mas --- */
    ('../productos/',             'Productos',      1, NULL),
    ('../marcas/',                'Productos',      2, NULL),
    ('../tipoproducto/',          'Productos',      3, NULL),
    ('../unidades/',              'Productos',      4, NULL),

    /* --- Contabilidad --- */
    ('../libros_fiscales/',       'Contabilidad',   1, NULL),
    ('../impuestos/',             'Contabilidad',   2, NULL),
    ('../timbrados/',             'Contabilidad',   3, NULL),
    ('../monedas/',               'Contabilidad',   4, NULL),
    ('../Cotizaciones/',          'Contabilidad',   5, NULL),

    /* --- Administracion --- */
    ('../usuarios/',              'Administracion', 1, NULL),
    ('../rol/',                   'Administracion', 2, NULL),
    ('../empleados/',             'Administracion', 3, NULL),

    /* --- Configuracion: lo que se toca una vez --- */
    ('../configuracion/',         'Configuracion',  1, NULL),
    ('../campos/',                'Configuracion',  2, NULL),
    ('../ciudad/',                'Configuracion',  3, NULL),
    ('../departamentos/',         'Configuracion',  4, NULL),
    ('../distritos/',             'Configuracion',  5, NULL);


/* ---------------------------------------------------------------------------
   PASO 3 - LOS DOS VENCIMIENTOS, antes de mover nada.

   Se queda la 37 ("Por Vencer", Clinica, 8 permisos) y se borra la 38
   ("Vencimientos", Logistica, 2 permisos). Primero se copian a la 37 los
   permisos que solo tiene la 38: si un rol tenia acceso por la 38 y no por
   la 37, borrar la 38 a secas lo dejaria afuera.
   --------------------------------------------------------------------------- */
DECLARE @queda INT, @sobra INT;

SELECT @queda = MIN(codsubmod), @sobra = MAX(codsubmod)
FROM   dbo.Submodulos
WHERE  LTRIM(RTRIM(url_menu)) = '../vencimientos/';

IF @queda IS NOT NULL AND @sobra IS NOT NULL AND @queda <> @sobra
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT pr.codrol, @queda, pr.codper, pr.estado
    FROM   dbo.PermisosRoles pr
    WHERE  pr.codsubmod = @sobra
      AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles x
                        WHERE x.codsubmod = @queda
                          AND x.codrol    = pr.codrol
                          AND x.codper    = pr.codper);

    PRINT 'Vencimientos: se copiaron ' + CAST(@@ROWCOUNT AS varchar(10))
          + ' permisos de la entrada ' + CAST(@sobra AS varchar(10))
          + ' a la ' + CAST(@queda AS varchar(10)) + '.';

    DELETE FROM dbo.PermisosRoles WHERE codsubmod = @sobra;
    DELETE FROM dbo.Submodulos    WHERE codsubmod = @sobra;
    PRINT 'Vencimientos: borrada la entrada duplicada ' + CAST(@sobra AS varchar(10)) + '.';
END
ELSE PRINT 'Vencimientos: no hay duplicado que resolver.';


/* ---------------------------------------------------------------------------
   PASO 4 - Mover y ordenar.
   --------------------------------------------------------------------------- */
UPDATE s
   SET s.codmod    = m.codmod,
       s.orden     = mp.orden,
       s.nomsubmod = ISNULL(mp.nombre, s.nomsubmod)
FROM dbo.Submodulos s
JOIN @mapa mp  ON LTRIM(RTRIM(s.url_menu)) = mp.url COLLATE SQL_Latin1_General_CP1_CI_AS
JOIN dbo.Modulos m ON m.nommod = mp.modulo;

DECLARE @movidas INT = @@ROWCOUNT;

/* Cualquier pantalla que yo no haya listado se va al final de su modulo en
   vez de quedar con orden NULL. */
UPDATE dbo.Submodulos SET orden = 99 WHERE orden IS NULL;


/* ---------------------------------------------------------------------------
   PASO 5 - El modulo que quedo vacio.

   "Jurisdicciones" pierde sus tres pantallas. Un modulo sin pantallas no se
   dibuja (vistas/html/menu.php lo saltea), pero dejarlo en la tabla es
   basura. Se borra SOLO si quedo sin nada: si alguien le agrego algo que yo
   no conozco, se queda.
   --------------------------------------------------------------------------- */
DELETE FROM dbo.Modulos
WHERE  nommod = 'Jurisdicciones'
  AND  NOT EXISTS (SELECT 1 FROM dbo.Submodulos s WHERE s.codmod = dbo.Modulos.codmod);

IF @@ROWCOUNT > 0 PRINT 'Modulo "Jurisdicciones" borrado: quedo sin pantallas.';


/* ---------------------------------------------------------------------------
   PASO 6 - Control antes de confirmar.
   --------------------------------------------------------------------------- */
IF @movidas < 40
    THROW 50020, 'Se movieron menos pantallas de las esperadas. Se deshace todo.', 1;

IF EXISTS (SELECT 1 FROM dbo.Submodulos s
            WHERE NOT EXISTS (SELECT 1 FROM dbo.Modulos m WHERE m.codmod = s.codmod))
    THROW 50021, 'Quedo alguna pantalla apuntando a un modulo que no existe. Se deshace todo.', 1;

COMMIT TRANSACTION;
PRINT '';
PRINT '=== LISTO. Pantallas reacomodadas: ' + CAST(@movidas AS varchar(10)) + ' ===';

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT 'ERROR ' + CAST(ERROR_NUMBER() AS varchar(10)) + ': ' + ERROR_MESSAGE();
    PRINT 'No se cambio nada.';
    THROW;
END CATCH;
GO


/* ===========================================================================
   COMPROBAR. Esto es exactamente lo que va a mostrar el menu.
   =========================================================================== */
SELECT  m.orden    AS orden_modulo,
        m.nommod   AS modulo,
        s.orden    AS orden_pantalla,
        s.nomsubmod AS pantalla,
        s.url_menu,
        permisos = (SELECT COUNT(*) FROM dbo.PermisosRoles pr WHERE pr.codsubmod = s.codsubmod)
FROM    dbo.Submodulos s
JOIN    dbo.Modulos m ON m.codmod = s.codmod
WHERE   s.url_menu IS NOT NULL AND LTRIM(RTRIM(s.url_menu)) NOT IN ('', '#')
ORDER   BY m.orden, s.orden, s.nomsubmod;
GO

/* Que no haya quedado ninguna pantalla con dos entradas. Tiene que venir vacio. */
SELECT url_menu, cuantas = COUNT(*)
FROM   dbo.Submodulos
WHERE  url_menu IS NOT NULL AND LTRIM(RTRIM(url_menu)) NOT IN ('', '#')
GROUP  BY url_menu HAVING COUNT(*) > 1;
GO


/* ===========================================================================
   APARTE: "Motivos de Ajuste" NO TIENE NI UN PERMISO

   codsubmod 1047, carpeta ../motivos_ajuste/. La pantalla existe y el
   submodulo existe, pero PermisosRoles no tiene ni una fila para el, asi que
   NO LE APARECE A NADIE, ni al Administrador. Por eso no se veia en el menu.

   Esto no lo decide un script: darle permiso a un rol es una decision tuya.
   Si querés que el Administrador la vea, sacale el comentario a esto y
   corrélo. Le da los cuatro permisos que tienen las demas pantallas de
   mantenimiento, copiados de los que ese mismo rol ya tiene sobre Almacenes.
   =========================================================================== */
/*
USE [Veterinaria];
GO
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT pr.codrol, s_destino.codsubmod, pr.codper, pr.estado
FROM   dbo.PermisosRoles pr
JOIN   dbo.Submodulos s_origen  ON s_origen.codsubmod = pr.codsubmod
CROSS  JOIN (SELECT codsubmod FROM dbo.Submodulos
              WHERE LTRIM(RTRIM(url_menu)) = '../motivos_ajuste/') s_destino
WHERE  LTRIM(RTRIM(s_origen.url_menu)) = '../almacenes/'
  AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles x
                    WHERE x.codsubmod = s_destino.codsubmod
                      AND x.codrol    = pr.codrol
                      AND x.codper    = pr.codper);
SELECT codrol, codsubmod, codper, estado FROM dbo.PermisosRoles
 WHERE codsubmod = (SELECT codsubmod FROM dbo.Submodulos WHERE LTRIM(RTRIM(url_menu)) = '../motivos_ajuste/');
GO
*/


/* ===========================================================================
   APARTE 2: las dos entradas muertas

   codsubmod 3 "Eliminar Usuario" y 4 "Crear Producto" no tienen url_menu.
   vistas/html/menu.php ya las saltea, asi que no se ven. Para sacarlas de la
   base esta conexion/menu_entradas_muertas.sql, que todavia no se corrio.
   =========================================================================== */
