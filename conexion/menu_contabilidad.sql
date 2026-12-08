/* ===========================================================================
   MOVER AL MODULO CONTABILIDAD: Cotizaciones, Impuestos, Monedas y Timbrados

   HOY ESTAN LOS CUATRO EN "Configuracion", mezclados con cosas que no tienen
   nada que ver entre si:

       Configuracion
         - Configuracion de Grillas     ../campos/
         - Configuracion del Sistema    ../configuracion/
         - Cotizaciones                 ../Cotizaciones/      <-- se mueve
         - Impuestos                    ../impuestos/         <-- se mueve
         - Monedas                      ../monedas/           <-- se mueve
         - Niveles de Aprobacion        ../Niveles_Aprobacion/
         - Timbrados                    ../timbrados/         <-- se mueve

       Contabilidad
         - Libros Fiscales              ../libros_fiscales/

   COMO QUEDA:

       Configuracion                     Contabilidad
         - Configuracion de Grillas        - Cotizaciones
         - Configuracion del Sistema       - Impuestos
         - Niveles de Aprobacion           - Libros Fiscales
                                           - Monedas
                                           - Timbrados

   Configuracion queda con lo que de verdad es configuracion del sistema, y
   Contabilidad junta los cuatro datos fiscales. El timbrado es la
   autorizacion de la DNIT para emitir comprobantes, y la cotizacion es la que
   decide en cuantos guaranies entra al libro una operacion en otra moneda:
   ninguno de los dos es una preferencia del sistema.

   ===========================================================================
   ESTO NO TOCA NINGUN PERMISO. Vale la pena entender por que, porque es lo
   que hace que el cambio sea seguro:

     - dbo.PermisosRoles apunta a codsubmod, no a codmod. Las filas de
       permisos van pegadas al SUBMODULO, y el submodulo no cambia de numero:
       solo cambia de grupo.

     - dbo.PuedeEnPantalla(@codusu, @url_menu, @nomper) identifica la pantalla
       por su url_menu -la carpeta-, que tampoco cambia.

     - modelos/Menu.php usa codmod SOLO para el INNER JOIN que arma el
       acordeon del menu. El modulo es una etiqueta de agrupamiento y nada
       mas.

   O sea: el que entraba a Monedas sigue entrando a Monedas, y el que no,
   sigue sin entrar. Lo unico que cambia es debajo de que titulo aparece.
   ===========================================================================

   SE PUEDE DESHACER. Al final de este archivo, comentado, esta el script que
   los devuelve a Configuracion.
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO

/* Todo en UN SOLO LOTE y en una transaccion: si algo falla no queda la mitad
   movida. Sin GO en el medio, que corta el lote y deja el ROLLBACK huerfano. */
BEGIN TRY
BEGIN TRANSACTION;

DECLARE @urls TABLE (url VARCHAR(200));
INSERT INTO @urls (url) VALUES
    ('../Cotizaciones/'),
    ('../impuestos/'),
    ('../monedas/'),
    ('../timbrados/');

/* -----------------------------------------------------------------------
   ANTES DE TOCAR NADA: que esten las cuatro.

   Se comparan sin distinguir mayusculas ni espacios sobrantes, porque
   url_menu es texto cargado a mano y '../Cotizaciones/' tiene una mayuscula
   en el medio. Si alguna no aparece, se frena: mover tres de cuatro y no
   avisar es peor que no mover ninguna.
   ----------------------------------------------------------------------- */
DECLARE @encontradas INT;

SELECT @encontradas = COUNT(*)
FROM   dbo.Submodulos s
JOIN   @urls u ON LTRIM(RTRIM(s.url_menu)) = u.url COLLATE SQL_Latin1_General_CP1_CI_AS;

IF @encontradas <> 4
BEGIN
    PRINT 'Se esperaban 4 submodulos y se encontraron ' + CAST(@encontradas AS varchar(10)) + '.';
    PRINT 'Estas son las entradas del menu que hay hoy, para ver con que nombre quedaron:';
    SELECT m.nommod, s.codsubmod, s.nomsubmod, s.url_menu
    FROM   dbo.Submodulos s
    JOIN   dbo.Modulos m ON m.codmod = s.codmod
    ORDER  BY m.nommod, s.nomsubmod;
    THROW 50010, 'No estan las cuatro pantallas esperadas. No se movio nada.', 1;
END;

/* -----------------------------------------------------------------------
   EL MODULO DESTINO.

   Tiene que existir: lo creo libros_fiscales.sql. Si no esta, es que ese
   script no se corrio, y entonces tampoco existe la pantalla de Libros
   Fiscales: mejor frenar que crear un modulo vacio.
   ----------------------------------------------------------------------- */
DECLARE @contabilidad INT =
    (SELECT TOP 1 codmod FROM dbo.Modulos WHERE nommod = 'Contabilidad');

IF @contabilidad IS NULL
BEGIN
    PRINT 'No existe el modulo "Contabilidad". Hay que correr antes';
    PRINT 'conexion/libros_fiscales.sql, que es el que lo crea.';
    PRINT 'Los modulos que hay hoy son:';
    SELECT codmod, nommod FROM dbo.Modulos ORDER BY codmod;
    THROW 50011, 'Falta el modulo Contabilidad. No se movio nada.', 1;
END;

/* -----------------------------------------------------------------------
   COMO ESTABAN. Se guarda para poder mostrarlo despues del cambio: sin esto
   el "antes" se pierde apenas corre el UPDATE.
   ----------------------------------------------------------------------- */
DECLARE @antes TABLE (codsubmod INT, nomsubmod VARCHAR(80), url_menu VARCHAR(200), modulo VARCHAR(60));

INSERT INTO @antes (codsubmod, nomsubmod, url_menu, modulo)
SELECT s.codsubmod, s.nomsubmod, s.url_menu, m.nommod
FROM   dbo.Submodulos s
JOIN   dbo.Modulos m ON m.codmod = s.codmod
JOIN   @urls u ON LTRIM(RTRIM(s.url_menu)) = u.url COLLATE SQL_Latin1_General_CP1_CI_AS;

/* -----------------------------------------------------------------------
   EL CAMBIO. Una sola columna: codmod.
   ----------------------------------------------------------------------- */
UPDATE s
   SET s.codmod = @contabilidad
FROM dbo.Submodulos s
JOIN @urls u ON LTRIM(RTRIM(s.url_menu)) = u.url COLLATE SQL_Latin1_General_CP1_CI_AS;

DECLARE @movidos INT = @@ROWCOUNT;

IF @movidos <> 4
    THROW 50012, 'El UPDATE no toco exactamente 4 filas. Se deshace todo.', 1;

COMMIT TRANSACTION;

PRINT '';
PRINT '=== SE MOVIERON ' + CAST(@movidos AS varchar(10)) + ' PANTALLAS A CONTABILIDAD ===';
PRINT '';

SELECT  a.codsubmod,
        a.nomsubmod,
        a.url_menu,
        estaba_en = a.modulo,
        ahora_en  = 'Contabilidad'
FROM    @antes a
ORDER   BY a.nomsubmod;

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT 'ERROR ' + CAST(ERROR_NUMBER() AS varchar(10)) + ': ' + ERROR_MESSAGE();
    PRINT 'No se cambio nada.';
    THROW;
END CATCH;
GO


/* ===========================================================================
   COMPROBAR. Tiene que mostrar el menu nuevo: Contabilidad con cinco
   entradas y Configuracion con tres.
   =========================================================================== */
SELECT  m.nommod   AS modulo,
        s.nomsubmod AS pantalla,
        s.url_menu
FROM    dbo.Submodulos s
JOIN    dbo.Modulos m ON m.codmod = s.codmod
WHERE   m.nommod IN ('Contabilidad', 'Configuracion')
ORDER   BY m.nommod, s.nomsubmod;
GO

/* Y que los permisos siguieron intactos: la misma cantidad de filas de
   PermisosRoles para esas cuatro pantallas que antes de mover. */
SELECT  s.nomsubmod,
        filas_de_permisos = COUNT(pr.codsubmod)
FROM    dbo.Submodulos s
LEFT JOIN dbo.PermisosRoles pr ON pr.codsubmod = s.codsubmod
WHERE   LTRIM(RTRIM(s.url_menu)) IN ('../Cotizaciones/', '../impuestos/',
                                     '../monedas/', '../timbrados/')
GROUP BY s.nomsubmod
ORDER BY s.nomsubmod;
GO


/* ===========================================================================
   PARA DESHACER, si no gusta como queda.

   Sacar el comentario de abajo y correrlo. Los devuelve a Configuracion.
   =========================================================================== */
/*
USE [Veterinaria];
GO
DECLARE @config INT = (SELECT TOP 1 codmod FROM dbo.Modulos WHERE nommod = 'Configuracion');
IF @config IS NULL THROW 50013, 'No existe el modulo Configuracion.', 1;

UPDATE s SET s.codmod = @config
FROM dbo.Submodulos s
WHERE LTRIM(RTRIM(s.url_menu)) IN ('../Cotizaciones/', '../impuestos/',
                                   '../monedas/', '../timbrados/');

SELECT m.nommod, s.nomsubmod, s.url_menu
FROM   dbo.Submodulos s JOIN dbo.Modulos m ON m.codmod = s.codmod
WHERE  m.nommod IN ('Contabilidad','Configuracion')
ORDER  BY m.nommod, s.nomsubmod;
GO
*/
