/* =========================================================================
   permisos_usuario.sql

   PERMISOS POR USUARIO, ADEMAS DE LOS DEL ROL.

   DE DONDE SALE ESTO

   La tabla dbo.PermisosUsuarios ya existia, con la forma correcta
   -codusu, codsubmod, codper, activo- y con sus tres claves foraneas
   puestas. Pero estaba VACIA y NINGUN procedimiento la leia: se creo y
   quedo ahi. El modal vistas/rol/otorgar_permiso_usuarios.php tambien
   existia y nunca se incluyo en ninguna pantalla.

   O sea que los permisos por usuario estaban a medio construir desde antes
   de todo esto. Este script los conecta.

   LA REGLA, DECIDIDA POR MARCO EL 2026-09-28

   El permiso individual GANA sobre el del rol, en los dos sentidos:

       hay fila en PermisosUsuarios y activo = 1  ->  puede, aunque el rol no
       hay fila en PermisosUsuarios y activo = 0  ->  NO puede, aunque el rol si
       no hay fila                                ->  decide el rol, como siempre

   Eso es lo que permite el caso real: el cajero que tiene que poder cobrar
   pero no anular. Sin el "puede quitar" habria que inventarle un rol propio
   a cada excepcion.

   VOLVER ATRAS es borrar la fila, no poner activo = 0: activo = 0 significa
   "prohibido a este", y borrar significa "que decida el rol". Son cosas
   distintas y la pantalla las muestra como tres estados distintos.

   SE PUEDE CORRER VARIAS VECES. Todo es CREATE OR ALTER o tiene guarda de
   existencia.

   OJO: SSMS sigue ejecutando despues de un error. Si algun lote falla, el
   script "termina bien" igual. Por eso el final hace THROW.

   ORDEN: va DESPUES de conexion/mantenimiento.sql, que es el que crea
   dbo.PuedeEnPantalla por primera vez. Este la reemplaza.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO


/* =========================================================================
   LOTE 1. QUE NO HAYA DOS FILAS DECIDIENDO LO MISMO

   Sin esto, nada impide que el mismo usuario tenga dos filas para la misma
   pantalla y el mismo permiso, una con activo = 1 y otra con activo = 0. La
   pantalla mostraria una y el control aplicaria la otra, y encontrar eso
   desde afuera es imposible.

   La tabla esta vacia, asi que el indice entra seguro.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_PermisosUsuarios_uno')
    CREATE UNIQUE INDEX UX_PermisosUsuarios_uno
        ON dbo.PermisosUsuarios (codusu, codsubmod, codper);
GO


/* =========================================================================
   LOTE 2. EL CONTROL, AHORA MIRANDO LOS DOS LADOS

   Reemplaza la version de mantenimiento.sql, que solo miraba los roles.

   POR QUE MIN Y NO MAX sobre el permiso individual: url_menu no es unico en
   dbo.Submodulos -nada lo impide-, asi que una misma carpeta puede tener dos
   entradas de menu y el usuario una fila por cada una. Si una dice que si y
   la otra que no, gana el NO. Ante dos respuestas contradictorias sobre un
   permiso, la respuesta segura es la que no deja hacer: el costo de negar de
   mas es una queja, y el de permitir de mas es que alguien borre algo que no
   tenia que tocar.

   Sigue siendo una funcion escalar, o sea que se evalua fila por fila. Se la
   llama una vez por operacion -no dentro de un SELECT sobre una tabla
   grande-, asi que no importa.
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.PuedeEnPantalla
    (@codusu INT, @url_menu VARCHAR(255), @nomper NVARCHAR(100))
RETURNS BIT
AS
BEGIN
    /* 1. El permiso individual, si lo hay. Gana sobre el rol. */
    DECLARE @individual INT =
        (SELECT MIN(CAST(pu.activo AS INT))
         FROM dbo.PermisosUsuarios pu
         INNER JOIN dbo.Submodulos s ON s.codsubmod = pu.codsubmod
         INNER JOIN dbo.Permisos   p ON p.codper    = pu.codper
         WHERE pu.codusu = @codusu
           AND s.url_menu = @url_menu
           AND p.nomper   = @nomper);

    IF @individual IS NOT NULL
        RETURN CAST(@individual AS BIT);

    /* 2. Sin fila individual, decide el rol, como antes. */
    IF EXISTS (
        SELECT 1
        FROM dbo.UsuariosRoles ur
        INNER JOIN dbo.PermisosRoles pr ON pr.codrol    = ur.codrol
        INNER JOIN dbo.Permisos      p  ON p.codper     = pr.codper
        INNER JOIN dbo.Submodulos    s  ON s.codsubmod  = pr.codsubmod
        INNER JOIN dbo.Roles         r  ON r.codrol     = ur.codrol
        WHERE ur.codusu  = @codusu
          AND s.url_menu = @url_menu
          AND p.nomper   = @nomper
          AND r.fecha_baja IS NULL
          AND (pr.estado IS NULL OR pr.estado <> 'NO'))
        RETURN 1;

    RETURN 0;
END;
GO


/* =========================================================================
   LOTE 3. LO QUE VE LA PANTALLA

   Una fila por submodulo, con las cuatro acciones al lado, igual que la
   pantalla de permisos de roles.

   De cada accion devuelve TRES cosas, y las tres hacen falta:

     <accion>          el estado que vale hoy: 'SI' o 'NO'. Es lo que va a
                       pasar de verdad si ese usuario aprieta el boton.
     <accion>_origen   'individual' o 'rol'. Sin esto la pantalla no puede
                       distinguir "se lo dimos a el" de "se lo da el rol", y
                       son cosas distintas: la primera se saca desde aca, la
                       segunda cambiando el rol o poniendo una excepcion.
     <accion>_propio   1, 0 o NULL. NULL es "no hay fila individual". Es lo
                       que la pantalla necesita para saber en que punto del
                       ciclo esta el boton.

   A DIFERENCIA de modulos_sub -el de roles-, aca se listan TODOS los
   submodulos que tengan url_menu, no solo los que ya tienen una fila de
   permiso. modulos_sub hace INNER JOIN con PermisosRoles, y por eso al rol
   'Jefe de Area', que tiene una sola fila, la pantalla le muestra un solo
   submodulo: no hay forma de darle un permiso que todavia no exista. Aca no
   pasa, porque la fila individual se crea al primer clic.

   Los submodulos sin url_menu quedan afuera a proposito: son las dos
   entradas rotas del menu -"Eliminar Usuario" y "Crear Producto"-, que no
   apuntan a ninguna pantalla. Un permiso sobre ellas no significa nada,
   porque el control pregunta justamente por url_menu.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.PermisosDeUsuario
    @codusu INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE codusu = @codusu)
        THROW 50001, N'Ese usuario no existe.', 1;

    ;WITH acciones AS (
        /* El producto de cada submodulo por cada una de las cuatro acciones:
           la grilla completa, tenga fila de permiso o no. */
        SELECT s.codsubmod, s.nomsubmod, s.codmod, s.url_menu,
               p.codper, p.nomper
        FROM dbo.Submodulos s
        CROSS JOIN dbo.Permisos p
        WHERE s.url_menu IS NOT NULL
          AND LTRIM(RTRIM(s.url_menu)) <> ''
    ),
    resuelto AS (
        SELECT a.codsubmod, a.nomsubmod, a.codmod, a.url_menu, a.nomper,

               /* El valor individual, si hay fila. */
               pu.activo AS propio,

               /* Lo que dice el rol, resuelto aparte para poder mostrar de
                  donde sale el estado. */
               CASE WHEN EXISTS (
                        SELECT 1
                        FROM dbo.UsuariosRoles ur
                        INNER JOIN dbo.PermisosRoles pr ON pr.codrol = ur.codrol
                        INNER JOIN dbo.Roles r          ON r.codrol  = ur.codrol
                        WHERE ur.codusu   = @codusu
                          AND pr.codsubmod = a.codsubmod
                          AND pr.codper    = a.codper
                          AND r.fecha_baja IS NULL
                          AND (pr.estado IS NULL OR pr.estado <> 'NO'))
                    THEN 1 ELSE 0 END AS por_rol

        FROM acciones a
        LEFT JOIN dbo.PermisosUsuarios pu
               ON pu.codusu    = @codusu
              AND pu.codsubmod = a.codsubmod
              AND pu.codper    = a.codper
    ),
    final AS (
        SELECT codsubmod, nomsubmod, codmod, url_menu, nomper,
               propio,
               CASE WHEN propio IS NOT NULL THEN CAST(propio AS INT) ELSE por_rol END AS vale,
               CASE WHEN propio IS NOT NULL THEN 'individual' ELSE 'rol' END AS origen
        FROM resuelto
    )
    SELECT
        f.codsubmod,
        m.nommod    AS Modulo,
        f.nomsubmod AS Submodulo,
        f.url_menu,

        MAX(CASE WHEN f.nomper = 'Ver'        THEN CASE WHEN f.vale = 1 THEN 'SI' ELSE 'NO' END END) AS Ver,
        MAX(CASE WHEN f.nomper = 'Ver'        THEN f.origen END) AS Ver_origen,
        MAX(CASE WHEN f.nomper = 'Ver'        THEN CAST(f.propio AS INT) END) AS Ver_propio,

        MAX(CASE WHEN f.nomper = 'Guardar'    THEN CASE WHEN f.vale = 1 THEN 'SI' ELSE 'NO' END END) AS Guardar,
        MAX(CASE WHEN f.nomper = 'Guardar'    THEN f.origen END) AS Guardar_origen,
        MAX(CASE WHEN f.nomper = 'Guardar'    THEN CAST(f.propio AS INT) END) AS Guardar_propio,

        MAX(CASE WHEN f.nomper = 'Actualizar' THEN CASE WHEN f.vale = 1 THEN 'SI' ELSE 'NO' END END) AS Actualizar,
        MAX(CASE WHEN f.nomper = 'Actualizar' THEN f.origen END) AS Actualizar_origen,
        MAX(CASE WHEN f.nomper = 'Actualizar' THEN CAST(f.propio AS INT) END) AS Actualizar_propio,

        MAX(CASE WHEN f.nomper = 'Eliminar'   THEN CASE WHEN f.vale = 1 THEN 'SI' ELSE 'NO' END END) AS Eliminar,
        MAX(CASE WHEN f.nomper = 'Eliminar'   THEN f.origen END) AS Eliminar_origen,
        MAX(CASE WHEN f.nomper = 'Eliminar'   THEN CAST(f.propio AS INT) END) AS Eliminar_propio

    FROM final f
    INNER JOIN dbo.Modulos m ON m.codmod = f.codmod
    GROUP BY f.codsubmod, m.nommod, f.nomsubmod, f.url_menu, m.codmod
    ORDER BY m.codmod, f.nomsubmod;
END;
GO


/* =========================================================================
   LOTE 4. CAMBIAR UN PERMISO INDIVIDUAL

   @modo tiene TRES valores y no dos, porque hay tres estados posibles:

       'SI'   -> fila con activo = 1. Puede, aunque el rol no lo permita.
       'NO'   -> fila con activo = 0. No puede, aunque el rol lo permita.
       'ROL'  -> se BORRA la fila. Vuelve a decidir el rol.

   'NO' y 'ROL' se parecen y no son lo mismo. Si el rol no da el permiso, los
   dos terminan en "no puede" hoy; pero el dia que al rol se le agregue ese
   permiso, el que quedo en 'NO' lo sigue sin tener y el que quedo en 'ROL'
   lo recibe. Borrar es "que decida el rol", no "prohibido".

   LOS DOS CANDADOS

   1. Nadie se toca sus propios permisos sobre la pantalla de usuarios. Es el
      autobloqueo mas facil de hacer: te sacas Actualizar sin querer y ya no
      podes volver a entrar a devolvertelo. Que te lo cambie otro.

   2. Despues del cambio tiene que seguir habiendo AL MENOS UN usuario
      activo que pueda administrar usuarios. Se controla despues de escribir,
      adentro de la transaccion, porque hay que mirar como queda -no como
      esta-. Si no queda ninguno, se deshace todo.

   El segundo candado es el que importa: sin el, sacarle Actualizar al ultimo
   administrador deja la instalacion sin nadie que pueda crear ni arreglar
   usuarios, y de ahi no se sale sin entrar a la base a mano.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.CambiarPermisoUsuario
    @UsuarioID  INT,
    @codusu     INT,
    @codsubmod  INT,
    @nomper     NVARCHAR(100),
    @modo       VARCHAR(4)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @modo = UPPER(LTRIM(RTRIM(ISNULL(@modo, ''))));

    IF @modo NOT IN ('SI', 'NO', 'ROL')
        THROW 50001, N'Ese modo de permiso no existe.', 1;

    IF dbo.PuedeEnPantalla(@UsuarioID, '../usuarios/', 'Actualizar') = 0
        THROW 50001, N'No tenes permiso para cambiar los permisos de un usuario.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE codusu = @codusu AND fecha_baja IS NULL)
        THROW 50001, N'Ese usuario no existe o esta dado de baja.', 1;

    DECLARE @url VARCHAR(255) =
        (SELECT url_menu FROM dbo.Submodulos WHERE codsubmod = @codsubmod);

    IF @url IS NULL
        THROW 50001, N'Esa pantalla no existe.', 1;

    DECLARE @codper INT = (SELECT codper FROM dbo.Permisos WHERE nomper = @nomper);

    IF @codper IS NULL
        THROW 50001, N'Ese tipo de permiso no existe.', 1;

    /* Candado 1 */
    IF @codusu = @UsuarioID AND @url = '../usuarios/'
        THROW 50001, N'No podes cambiarte a vos mismo los permisos sobre la pantalla de usuarios. Pediselo a otro administrador.', 1;

    BEGIN TRANSACTION;

    IF @modo = 'ROL'
    BEGIN
        DELETE FROM dbo.PermisosUsuarios
        WHERE codusu = @codusu AND codsubmod = @codsubmod AND codper = @codper;
    END
    ELSE
    BEGIN
        DECLARE @activo BIT = CASE WHEN @modo = 'SI' THEN 1 ELSE 0 END;

        UPDATE dbo.PermisosUsuarios
        SET activo = @activo
        WHERE codusu = @codusu AND codsubmod = @codsubmod AND codper = @codper;

        IF @@ROWCOUNT = 0
            INSERT INTO dbo.PermisosUsuarios (codusu, codsubmod, codper, activo)
            VALUES (@codusu, @codsubmod, @codper, @activo);
    END

    /* Candado 2. Va DESPUES de escribir: la pregunta es como queda. */
    IF NOT EXISTS (
        SELECT 1
        FROM dbo.Usuarios u
        WHERE u.fecha_baja IS NULL
          AND u.activo = 1
          AND dbo.PuedeEnPantalla(u.codusu, '../usuarios/', 'Actualizar') = 1)
        THROW 50001, N'Asi no quedaria nadie que pueda administrar usuarios. No se cambio nada.', 1;

    COMMIT TRANSACTION;

    /* Se devuelve como quedo, para que la pantalla no tenga que adivinarlo. */
    SELECT @codusu AS codusu, @codsubmod AS codsubmod, @nomper AS nomper, @modo AS modo,
           dbo.PuedeEnPantalla(@codusu, @url, @nomper) AS vale_ahora;
END;
GO


/* =========================================================================
   LOTE 5. COMPROBACION

   SSMS sigue ejecutando despues de un error: sin esto, un script al que le
   falto la mitad "termina bien".
   ========================================================================= */
DECLARE @faltan NVARCHAR(MAX) = N'';

IF OBJECT_ID('dbo.PuedeEnPantalla')       IS NULL SET @faltan += N'PuedeEnPantalla, ';
IF OBJECT_ID('dbo.PermisosDeUsuario')     IS NULL SET @faltan += N'PermisosDeUsuario, ';
IF OBJECT_ID('dbo.CambiarPermisoUsuario') IS NULL SET @faltan += N'CambiarPermisoUsuario, ';

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_PermisosUsuarios_uno')
    SET @faltan += N'UX_PermisosUsuarios_uno, ';

/* Que la funcion nueva sea de verdad la nueva: la vieja no nombraba
   PermisosUsuarios en ningun lado. */
IF NOT EXISTS (SELECT 1 FROM sys.sql_modules
               WHERE object_id = OBJECT_ID('dbo.PuedeEnPantalla')
                 AND definition LIKE '%PermisosUsuarios%')
    SET @faltan += N'PuedeEnPantalla quedo en la version vieja (no mira los permisos individuales), ';

IF @faltan <> N''
BEGIN
    DECLARE @m NVARCHAR(MAX) = N'FALTAN: ' + LEFT(@faltan, LEN(@faltan) - 1)
        + N'. Busca el error mas arriba en la pestana Messages.';
    THROW 50001, @m, 1;
END

PRINT '';
PRINT 'permisos_usuario.sql: todo creado.';
GO


/* =========================================================================
   LOTE 6. COMO QUEDO
   ========================================================================= */
PRINT '';
PRINT '--- permisos individuales cargados hoy (deberia estar vacio la primera vez) ---';
SELECT u.nomusu, s.nomsubmod, p.nomper,
       CASE WHEN pu.activo = 1 THEN 'SI, siempre' ELSE 'NO, nunca' END AS individual
FROM dbo.PermisosUsuarios pu
INNER JOIN dbo.Usuarios   u ON u.codusu    = pu.codusu
INNER JOIN dbo.Submodulos s ON s.codsubmod = pu.codsubmod
INNER JOIN dbo.Permisos   p ON p.codper    = pu.codper
ORDER BY u.nomusu, s.nomsubmod, p.codper;
GO

PRINT '--- quien puede administrar usuarios (tiene que haber al menos uno) ---';
SELECT u.codusu, u.nomusu, dbo.RolesDeUsuario(u.codusu) AS roles
FROM dbo.Usuarios u
WHERE u.fecha_baja IS NULL
  AND u.activo = 1
  AND dbo.PuedeEnPantalla(u.codusu, '../usuarios/', 'Actualizar') = 1
ORDER BY u.codusu;
GO
