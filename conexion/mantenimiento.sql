/* =========================================================================
   mantenimiento.sql

   USUARIOS, ROLES, TIPOS DE COBRO Y TIPOS DE PAGO.

   Los cuatro son de mantenimiento: pantallas que se usan poco, que nadie
   mira, y que por eso quedaron con errores que no daban la cara. Este
   script los deja al nivel de los modulos nuevos.

   LO QUE ARREGLA, EN ORDEN DE GRAVEDAD

   1. Las contrasenas estan en TEXTO PLANO. Cualquiera que pueda leer la
      tabla Usuarios -o un backup, o la pantalla de edicion- se lleva las
      contrasenas de todos. Pasan a hash bcrypt, con migracion automatica:
      el proximo login de cada uno reemplaza su texto plano por el hash.

   2. buscar_usuario tiene "WHERE codusu = 7" escrito a mano e ignora el
      parametro. Editar cualquier usuario traia los datos del usuario 7, y
      guardar lo sobrescribia.

   3. La grilla de usuarios no lista nada: en dbo.campos, TODOS los
      camposjoin de USUARIOS son la palabra 'null', asi que `listar` arma un
      SELECT sin FROM.

   4. GuardarActualizarUsuario ignoraba el rol elegido y ponia
      'Administrador' a todos; y calculaba MAX(codusu) ANTES del INSERT, asi
      que el rol se lo asignaba al usuario ANTERIOR. De ahi salen los 17
      usuarios de prueba y los roles repetidos (uuuuuu tiene Administrador 8
      veces).

   5. EliminarUsuario y EliminarRol hacen DELETE fisico. Hay 33 claves
      foraneas apuntando a Usuarios y 5 a Roles, todas NO_ACTION: borrar a
      alguien que alguna vez hizo algo falla, y el controlador no mostraba
      el error. Pasan a baja logica.

   6. Los tipos de cobro no tienen procedimientos propios: el controlador
      llamaba a GuardarActualizarCiudad y EliminarCiudad. Guardar un tipo de
      cobro escribia en la tabla de CIUDADES.

   SE PUEDE CORRER VARIAS VECES. Todo es CREATE OR ALTER, o tiene guarda de
   existencia. El bloque final avisa si algo no entro.

   OJO: SSMS sigue ejecutando despues de un error. Si algun lote falla, el
   script "termina bien" igual. Por eso el final hace THROW.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO


/* =========================================================================
   LOTE 1. LAS COLUMNAS QUE FALTAN PARA LA BAJA LOGICA

   El resto del sistema da de baja poniendo fecha_baja, y `listar` esconde
   solo lo que tiene esa columna en NULL (lo decide con COL_LENGTH, asi que
   para las tablas sin la columna la consulta sale igual que siempre).

   Usuarios ya tiene `activo`. Los dos conviven y no significan lo mismo:

       activo = 0        suspendido: existe, no puede entrar, se puede
                         reactivar sin perder nada.
       fecha_baja        dado de baja: no aparece mas en la lista.

   Eliminar pone las dos cosas. Suspender toca solo `activo`.
   ========================================================================= */
IF COL_LENGTH('dbo.Usuarios', 'fecha_baja') IS NULL
    ALTER TABLE dbo.Usuarios ADD fecha_baja DATETIME NULL;
GO

IF COL_LENGTH('dbo.Roles', 'fecha_baja') IS NULL
    ALTER TABLE dbo.Roles ADD fecha_baja DATETIME NULL;
GO

IF COL_LENGTH('dbo.tipo_cobros', 'fecha_baja') IS NULL
    ALTER TABLE dbo.tipo_cobros ADD fecha_baja DATETIME NULL;
GO

/* tipo_pagos ya la tiene. */
GO


/* =========================================================================
   LOTE 2. LOS ROLES REPETIDOS

   UsuariosRoles tiene el mismo par (usuario, rol) varias veces: el usuario
   7 dos veces, el 9 cuatro, el 22 ocho. Es el efecto del bug 4.

   Duplicar un rol no cambia los permisos -el EXISTS da igual- pero si
   multiplica las filas de login_usuario y de cualquier consulta que una
   con esta tabla. Se borran los sobrantes y se pone un unique para que no
   vuelva a pasar.

   Se queda el codusurol mas chico de cada par: es el original.
   ========================================================================= */
;WITH repetidos AS (
    SELECT codusurol,
           ROW_NUMBER() OVER (PARTITION BY codusu, codrol ORDER BY codusurol) AS n
    FROM dbo.UsuariosRoles
)
DELETE FROM repetidos WHERE n > 1;

PRINT 'UsuariosRoles: sobrantes borrados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_UsuariosRoles_par')
    CREATE UNIQUE INDEX UX_UsuariosRoles_par
        ON dbo.UsuariosRoles (codusu, codrol);
GO


/* =========================================================================
   LOTE 3. LOS ROLES QUE NO SE PODIAN ABRIR

   dbo.campos une ROLES con estados por INNER JOIN. Los roles con codesta
   en NULL (2004 y 3004) no salian en la lista NI se podian abrir con
   buscar_rol, que hace el mismo INNER JOIN: existian y eran invisibles.

   Dos arreglos, porque son dos problemas distintos:
     - a los que no tienen estado se les pone Inactivo (7), que es lo que
       son en los hechos;
     - el join pasa a LEFT, para que el dia que alguien inserte un rol sin
       estado no vuelva a desaparecer.
   ========================================================================= */
UPDATE dbo.Roles SET codesta = 7 WHERE codesta IS NULL;
PRINT 'Roles sin estado corregidos = ' + CAST(@@ROWCOUNT AS VARCHAR(10));

UPDATE dbo.tipo_cobros SET codesta = 7 WHERE codesta IS NULL;
UPDATE dbo.tipo_pagos  SET codesta = 7 WHERE codesta IS NULL;
GO


/* =========================================================================
   LOTE 4. LOS ROLES DE UN USUARIO, EN UNA SOLA CELDA

   Un usuario puede tener varios roles (antcuy tiene Administrador y Jefe de
   Area). Unir la grilla con UsuariosRoles multiplicaria la fila una vez por
   rol: antcuy aparecería dos veces.

   Esta funcion los junta en un texto: "Administrador, Jefe de Area".

   Va como funcion y no como subconsulta escrita en dbo.campos porque
   campos.nomcamp es varchar(100) y la subconsulta no entra. Ademas asi se
   puede reusar desde cualquier informe.

   Una funcion escalar se evalua fila por fila, o sea que no sirve para una
   tabla grande. Para la lista de usuarios de una veterinaria -decenas, no
   miles- no se nota.
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.RolesDeUsuario (@codusu INT)
RETURNS NVARCHAR(500)
AS
BEGIN
    RETURN (SELECT STRING_AGG(CAST(r.nomrol AS NVARCHAR(100)), N', ')
                        WITHIN GROUP (ORDER BY r.nomrol)
            FROM dbo.UsuariosRoles ur
            INNER JOIN dbo.Roles r ON r.codrol = ur.codrol
            WHERE ur.codusu = @codusu AND r.fecha_baja IS NULL);
END;
GO


/* =========================================================================
   LOTE 5. LA GRILLA DE USUARIOS

   `listar` arma la consulta asi:

       SET @tablas = (SELECT camposjoin FROM campos
                      WHERE codtab = @codigotabla AND camposjoin <> 'null');

   En USUARIOS los seis camposjoin son la palabra 'null' o NULL de verdad.
   Ninguna fila pasa el filtro, @tablas queda en NULL, y como NULL concatena
   a NULL toda la consulta queda en NULL. sp_executesql con NULL no devuelve
   ningun conjunto de resultados: de ahi el error "The active result for the
   query contains no fields" y la grilla vacia.

   El FROM tiene que nombrar a dbo.Usuarios -no a una vista- porque `listar`
   agrega el filtro de baja como "dbo.[USUARIOS].fecha_baja is null", con el
   nombre que vino en el parametro. Si el FROM fuera otra cosa, ese nombre no
   se podria resolver.

   El estado se muestra con la palabra y no con un color: el color no se lee
   en blanco y negro, no lo lee un lector de pantalla, y no se puede buscar.
   ========================================================================= */
DECLARE @codtab_usuarios INT = (SELECT codtab FROM dbo.tabla WHERE nomtab = 'USUARIOS');

IF @codtab_usuarios IS NULL
    THROW 50001, N'No existe la tabla USUARIOS en dbo.tabla: sin eso la grilla no se puede configurar.', 1;

DELETE FROM dbo.campos WHERE codtab = @codtab_usuarios;

INSERT INTO dbo.campos (codtab, nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, camposjoin)
VALUES
 (@codtab_usuarios, 'dbo.Usuarios.codusu', 'codusu', 'CODIGO', 'SI', 'NO', 'SI', 1,
  'dbo.Usuarios LEFT JOIN dbo.Empleados ON dbo.Empleados.codemp = dbo.Usuarios.codemp'),

 (@codtab_usuarios, 'dbo.Usuarios.nomusu', 'nomusu', 'USUARIO', 'SI', 'SI', 'SI', 2, 'null'),

 (@codtab_usuarios, 'dbo.RolesDeUsuario(dbo.Usuarios.codusu)', 'roles', 'ROLES',
  'SI', 'SI', 'NO', 3, 'null'),

 (@codtab_usuarios, 'dbo.Empleados.nomemp', 'nomemp', 'NOMBRE',   'SI', 'SI', 'SI', 4, 'null'),
 (@codtab_usuarios, 'dbo.Empleados.apeemp', 'apeemp', 'APELLIDO', 'SI', 'SI', 'SI', 5, 'null'),

 (@codtab_usuarios,
  'CASE WHEN dbo.Usuarios.activo = 1 THEN ''Activo'' ELSE ''Suspendido'' END',
  'estado_acceso', 'ESTADO', 'SI', 'SI', 'NO', 6, 'null'),

 (@codtab_usuarios,
  'CASE WHEN dbo.Usuarios.es_veterinario = 1 THEN ''Si'' ELSE ''No'' END',
  'veterinario', 'VETERINARIO', 'SI', 'SI', 'NO', 7, 'null'),

 (@codtab_usuarios, 'dbo.Usuarios.matricula', 'matricula', 'MATRICULA', 'SI', 'SI', 'NO', 8, 'null'),
 (@codtab_usuarios, 'dbo.Usuarios.codemp', 'codemp', 'CODIGO EMPLEADO', 'NO', 'NO', 'NO', 9, 'null');

PRINT 'Grilla de USUARIOS reconfigurada.';
GO


/* =========================================================================
   LOTE 6. LOS JOIN DE ROLES, TIPOS DE COBRO Y TIPOS DE PAGO

   Los tres unian con estados por INNER JOIN. Pasan a LEFT por la misma
   razon del lote 3: una fila sin estado tiene que verse igual, no
   desaparecer.
   ========================================================================= */
UPDATE c
SET camposjoin = 'dbo.Roles LEFT JOIN dbo.estados ON dbo.Roles.codesta = dbo.estados.codesta'
FROM dbo.campos c
JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'ROLES' AND c.camposjoin LIKE '%INNER JOIN%';

UPDATE c
SET camposjoin = 'dbo.tipo_cobros LEFT JOIN dbo.estados ON dbo.tipo_cobros.codesta = dbo.estados.codesta'
FROM dbo.campos c
JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'tipo_cobros' AND c.camposjoin LIKE '%INNER JOIN%';

UPDATE c
SET camposjoin = 'dbo.tipo_pagos LEFT JOIN dbo.estados ON dbo.tipo_pagos.codesta = dbo.estados.codesta'
FROM dbo.campos c
JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'tipo_pagos' AND c.camposjoin LIKE '%INNER JOIN%';

PRINT 'Joins de ROLES / tipo_cobros / tipo_pagos pasados a LEFT.';
GO


/* =========================================================================
   LOTE 6b. LAS CABECERAS DE LAS DOS GRILLAS DE TIPOS

   nomcampver es el titulo que ve el usuario arriba de cada columna. En estas
   dos tablas nunca se lleno: quedo el nombre de la columna de la base, asi
   que la pantalla dice "codigo_tipo_cobro" y "nombre_tipo_cobro".

   Y la tercera columna esta peor que fea: dice "codesta" pero lo que muestra
   es dbo.estados.nomesta, o sea la PALABRA del estado. El titulo nombra una
   cosa y la columna muestra otra.

   Se identifican por nomcamp -la expresion que va al SELECT- y no por orden,
   que es varchar y no es confiable para ordenar.
   ========================================================================= */
UPDATE c SET nomcampver = N'CODIGO'
FROM dbo.campos c JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'tipo_cobros' AND c.nomcamp = 'dbo.tipo_cobros.codigo_tipo_cobro';

UPDATE c SET nomcampver = N'TIPO DE COBRO'
FROM dbo.campos c JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'tipo_cobros' AND c.nomcamp = 'dbo.tipo_cobros.nombre_tipo_cobro';

UPDATE c SET nomcampver = N'ESTADO'
FROM dbo.campos c JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'tipo_cobros' AND c.nomcamp = 'dbo.estados.nomesta';

UPDATE c SET nomcampver = N'CODIGO'
FROM dbo.campos c JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'tipo_pagos' AND c.nomcamp = 'dbo.tipo_pagos.codigo_tipo_pago';

UPDATE c SET nomcampver = N'TIPO DE PAGO'
FROM dbo.campos c JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'tipo_pagos' AND c.nomcamp = 'dbo.tipo_pagos.nombre_tipo_pago';

UPDATE c SET nomcampver = N'ESTADO'
FROM dbo.campos c JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'tipo_pagos' AND c.nomcamp = 'dbo.estados.nomesta';

PRINT 'Cabeceras de tipo_cobros y tipo_pagos puestas en castellano.';
GO


/* =========================================================================
   LOTE 7. EL CONTROL DE PERMISOS, POR PANTALLA

   Los procedimientos viejos preguntaban asi:

       FROM Usuarios u
       LEFT JOIN UsuariosRoles ur ON ...
       LEFT JOIN PermisosRoles pr ON ur.codrol = pr.codrol
       LEFT JOIN Permisos p       ON pr.codper = p.codper
       WHERE u.codusu = @UsuarioID

   Sin codsubmod. O sea: alcanza con tener permiso de Guardar en CUALQUIER
   pantalla para poder guardar usuarios. Un cajero con permiso de guardar
   cobros podia crear usuarios.

   Esta funcion pregunta por la pantalla concreta. Se identifica por
   url_menu y no por codsubmod: el numero cambia si alguien reordena el
   menu, la carpeta no.
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.PuedeEnPantalla
    (@codusu INT, @url_menu VARCHAR(255), @nomper NVARCHAR(100))
RETURNS BIT
AS
BEGIN
    DECLARE @r BIT = 0;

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
        SET @r = 1;

    RETURN @r;
END;
GO


/* =========================================================================
   LOTE 8. EL MENU DE LAS DOS PANTALLAS DE TIPOS

   TIPOS DE COBRO: la pantalla ya existia, mal nombrada.

   La entrada de menu se llama "Cobros" y apunta a ../cobros/, pero esa
   carpeta no muestra cobros: muestra la lista de tipo_cobros, y su JS pide
   controladores/tiposcobros.php?op=listar. O sea que "Cobros" en el menu son
   las formas de cobro, no los cobros hechos.

   Se le cambia el nombre en vez de crear una entrada nueva. Crear otra
   dejaria dos entradas para la misma pantalla, y ademas la nueva empezaria
   sin ninguno de los permisos que ya tengan otros roles sobre la 19.

   Por eso los procedimientos del lote 19 preguntan por '../cobros/': es la
   URL que la pantalla tiene de verdad. Si algun dia hay una pantalla de
   cobros hechos, va con una entrada propia.

   TIPOS DE PAGO: esta si no existia en ningun lado -ni menu ni carpeta- y se
   crea entera. Modulo 5, que en dbo.Modulos es Compras.
   ========================================================================= */
UPDATE dbo.Submodulos
SET nomsubmod   = N'Tipos de Cobro',
    descripcion = N'Las formas en que cobra la veterinaria: efectivo, transferencia, tarjeta.',
    icono_menu  = 'ri-price-tag-3-line'
WHERE url_menu = '../cobros/';

PRINT 'Entrada de menu renombrada a Tipos de Cobro = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../tipospagos/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, icono_menu)
    VALUES (5, N'Tipos de Pago',
            N'Las formas en que la veterinaria le paga a sus proveedores.',
            '../tipospagos/', 'ri-bank-card-line');
GO


/* =========================================================================
   LOTE 9. LOS PERMISOS DEL ADMINISTRADOR SOBRE ESTAS CUATRO PANTALLAS

   Esto NO es cosmetico. El lote 7 acota el control a la pantalla; si el
   Administrador no tuviera las filas de PermisosRoles para las pantallas de
   usuarios, roles y tipos, el efecto de acotar seria dejar a todo el mundo
   afuera de la administracion de usuarios. Se le dan explicitamente.

   Solo al rol Administrador, y solo sobre estas cuatro pantallas: los demas
   roles quedan como estan.
   ========================================================================= */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL
                          ORDER BY codrol);

IF @rol_admin IS NULL
    THROW 50001, N'No existe el rol Administrador: sin el no hay a quien darle permiso sobre estas pantallas.', 1;

INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
FROM dbo.Submodulos s
CROSS JOIN dbo.Permisos p
WHERE s.url_menu IN ('../usuarios/', '../rol/', '../cobros/', '../tipospagos/')
  AND p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = @rol_admin
                    AND pr.codsubmod = s.codsubmod
                    AND pr.codper = p.codper);

PRINT 'Permisos del Administrador agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO


/* =========================================================================
   LOTE 10. ENTRAR AL SISTEMA

   ANTES: login_usuario comparaba la contrasena DENTRO de la consulta

       WHERE usuarios.nomusu = @usuario AND usuarios.contraseña = @pass

   o sea que la contrasena estaba guardada en texto plano y viajaba tal cual.
   Eso tiene tres problemas de distinto tamano:

     - cualquiera que pueda leer la tabla -o un backup, o la pantalla de
       edicion de usuarios, que la devolvia en el JSON- se lleva las
       contrasenas de todos. Y como la gente repite contrasenas, se lleva
       tambien las de su correo y su banco;
     - @usuario era varchar(10): un nombre de usuario mas largo se cortaba
       en silencio y no podia entrar nunca;
     - los INNER JOIN con Empleados y UsuariosRoles hacian que un usuario
       sin rol devolviera cero filas, indistinguible de una contrasena mal
       puesta. Eso fue lo que le paso a 'manu'.

   AHORA el procedimiento no sabe nada de contrasenas: devuelve lo guardado
   y PHP compara con password_verify(). La comparacion tiene que estar en
   PHP porque el hash lleva su propia sal y no se puede comparar con un "=".

   Devuelve TODAS las filas que coincidan con el nombre, no la primera: hay
   nombres de usuario repetidos (hhhh, oeoe, ppppp), y PHP prueba el hash de
   cada uno. Cuando se limpien esos usuarios de prueba va a haber una sola.

   Los JOIN son LEFT y se devuelve tiene_rol aparte: asi PHP puede decirle al
   log "entro bien pero no tiene rol" y al usuario el mensaje de siempre.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.login_usuario
    @nomusu NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT u.codusu,
           u.nomusu,
           u.contraseña AS guardado,
           u.activo,
           u.codemp,
           u.es_veterinario,
           u.matricula,
           e.nomemp,
           e.apeemp,
           dbo.RolesDeUsuario(u.codusu) AS roles,
           CASE WHEN EXISTS (SELECT 1 FROM dbo.UsuariosRoles ur WHERE ur.codusu = u.codusu)
                THEN 1 ELSE 0 END AS tiene_rol
    FROM dbo.Usuarios u
    LEFT JOIN dbo.Empleados e ON e.codemp = u.codemp
    WHERE u.nomusu = @nomusu
      AND u.fecha_baja IS NULL
    ORDER BY u.codusu;
END;
GO


/* =========================================================================
   LOTE 11. GUARDAR LA CONTRASENA YA CIFRADA

   Lo llama PHP con el hash ya calculado, en dos momentos:

     - cuando alguien cambia su contrasena;
     - cuando alguien entra con una contrasena que todavia estaba en texto
       plano. Ahi PHP la cifra y la guarda. Asi la migracion no necesita que
       nadie haga nada ni que se reseteen las contrasenas de todos.

   Cada uno puede cambiar la suya siempre. Cambiar la de OTRO necesita
   permiso de Actualizar en la pantalla de usuarios.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.CambiarContrasenaUsuario
    @UsuarioID INT,
    @codusu    INT,
    @hash      NVARCHAR(255)
AS
BEGIN
    SET NOCOUNT ON;

    IF @hash IS NULL OR LTRIM(RTRIM(@hash)) = N''
        THROW 50001, N'Falta la contrasena.', 1;

    IF @codusu <> @UsuarioID
       AND dbo.PuedeEnPantalla(@UsuarioID, '../usuarios/', 'Actualizar') = 0
        THROW 50001, N'Solo podes cambiar tu propia contrasena.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE codusu = @codusu AND fecha_baja IS NULL)
        THROW 50001, N'Ese usuario no existe o esta dado de baja.', 1;

    UPDATE dbo.Usuarios SET contraseña = @hash WHERE codusu = @codusu;

    SELECT @codusu AS codusu;
END;
GO


/* =========================================================================
   LOTE 12. ABRIR UN USUARIO

   ANTES decia, textual:

       WHERE  (dbo.usuarios.codusu = 7)

   El parametro @codusu estaba declarado y no se usaba. Abrir CUALQUIER
   usuario traia los datos del 7 (marozu), y guardar desde ese formulario
   pisaba a marozu.

   Ademas devolvia la columna contraseña, que el controlador mandaba al
   navegador dentro del JSON. Ya no: la contrasena no sale de la base ni
   siquiera cifrada.

   Devuelve dos conjuntos: el usuario, y sus roles, para que el formulario
   pueda marcar los que tiene.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_usuario
    @codusu INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT u.codusu, u.nomusu, u.activo, u.codemp,
           u.es_veterinario, u.matricula, u.fecha_baja,
           e.nomemp, e.apeemp,
           dbo.RolesDeUsuario(u.codusu) AS roles
    FROM dbo.Usuarios u
    LEFT JOIN dbo.Empleados e ON e.codemp = u.codemp
    WHERE u.codusu = @codusu;

    SELECT ur.codrol, r.nomrol
    FROM dbo.UsuariosRoles ur
    INNER JOIN dbo.Roles r ON r.codrol = ur.codrol
    WHERE ur.codusu = @codusu
    ORDER BY r.nomrol;
END;
GO


/* =========================================================================
   LOTE 13. GUARDAR UN USUARIO

   LO QUE HACIA MAL EL ANTERIOR, que explica la tabla como esta hoy:

   1. El rol elegido en el formulario no se usaba nunca:

          set @codrol = (select codrol from Roles where nomrol='Administrador')

      Estaba escrito a mano. TODOS los usuarios creados desde esa pantalla
      quedaron Administrador, que es por lo que hay 16 administradores.

   2. El codigo del usuario nuevo se calculaba ANTES de insertarlo:

          set @codusu1 = (SELECT MAX(codusu) FROM dbo.usuarios)
          ...
          INSERT INTO Usuarios ...
          insert into UsuariosRoles(codusu,codrol) values(@codusu1,@codrol)

      O sea que el rol se le asignaba al usuario ANTERIOR, no al que se
      acababa de crear. De ahi los roles repetidos (uuuuuu tenia
      Administrador ocho veces) y los usuarios que quedaban sin ninguno. Un
      usuario sin rol no puede entrar, y como login_usuario devolvia cero
      filas, se veia igual que una contrasena equivocada.

      Ahora se usa SCOPE_IDENTITY(), que devuelve el codigo de ESTE insert.

   3. El empleado se buscaba por el nombre concatenado:

          where CONCAT(nomemp,' ',apeemp) = @empleado

      Dos empleados con el mismo nombre y apellido son el mismo para el
      sistema. Ahora viaja el codigo.

   4. La contrasena se guardaba tal cual. Ahora llega ya cifrada desde PHP, y
      si viene vacia en una edicion no se toca: editar el nombre de alguien
      no tiene por que obligar a cambiarle la contrasena.

   El parametro @roles es la lista de codigos separados por coma ("1,5006").
   Se reemplaza el juego entero de roles del usuario, que es lo que espera
   quien edita: lo que quede marcado en la pantalla es lo que queda.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarActualizarUsuario
    @UsuarioID      INT,
    @codusu         INT           = NULL,
    @nomusu         NVARCHAR(100),
    @hash           NVARCHAR(255) = NULL,
    @codemp         INT           = NULL,
    @roles          VARCHAR(500)  = NULL,
    @activo         BIT           = 1,
    @es_veterinario BIT           = 0,
    @matricula      VARCHAR(30)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @alta BIT = CASE WHEN @codusu IS NULL OR @codusu = 0 THEN 1 ELSE 0 END;

    IF @alta = 1 AND dbo.PuedeEnPantalla(@UsuarioID, '../usuarios/', 'Guardar') = 0
        THROW 50001, N'No tenes permiso para crear usuarios.', 1;

    IF @alta = 0 AND dbo.PuedeEnPantalla(@UsuarioID, '../usuarios/', 'Actualizar') = 0
        THROW 50001, N'No tenes permiso para modificar usuarios.', 1;

    SET @nomusu    = LTRIM(RTRIM(@nomusu));
    SET @matricula = NULLIF(LTRIM(RTRIM(ISNULL(@matricula, ''))), '');

    IF @nomusu = N''
        THROW 50001, N'El nombre de usuario no puede quedar vacio.', 1;

    IF LEN(@nomusu) < 3
        THROW 50001, N'El nombre de usuario tiene que tener al menos 3 letras.', 1;

    IF @alta = 1 AND (@hash IS NULL OR LTRIM(RTRIM(@hash)) = N'')
        THROW 50001, N'Un usuario nuevo necesita una contrasena.', 1;

    /* Unico entre los VIVOS. Dar de baja a alguien libera su nombre. */
    IF EXISTS (SELECT 1 FROM dbo.Usuarios
               WHERE nomusu = @nomusu
                 AND fecha_baja IS NULL
                 AND (@alta = 1 OR codusu <> @codusu))
        THROW 50001, N'Ya hay un usuario con ese nombre.', 1;

    IF @codemp IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Empleados WHERE codemp = @codemp)
        THROW 50001, N'El empleado elegido no existe.', 1;

    /* La matricula va impresa en recetas y certificados: un veterinario sin
       matricula firma papeles que no valen. */
    IF @es_veterinario = 1 AND @matricula IS NULL
        THROW 50001, N'Un veterinario necesita su numero de matricula: va impresa en las recetas.', 1;

    /* ---- los roles ---- */
    DECLARE @rolesElegidos TABLE (codrol INT PRIMARY KEY);

    IF @roles IS NOT NULL AND LTRIM(RTRIM(@roles)) <> ''
        INSERT INTO @rolesElegidos (codrol)
        SELECT DISTINCT TRY_CAST(LTRIM(RTRIM(value)) AS INT)
        FROM STRING_SPLIT(@roles, ',')
        WHERE TRY_CAST(LTRIM(RTRIM(value)) AS INT) IS NOT NULL;

    IF NOT EXISTS (SELECT 1 FROM @rolesElegidos)
        THROW 50001, N'Elegi al menos un rol: un usuario sin rol no puede entrar al sistema.', 1;

    IF EXISTS (SELECT 1 FROM @rolesElegidos t
               WHERE NOT EXISTS (SELECT 1 FROM dbo.Roles r
                                 WHERE r.codrol = t.codrol AND r.fecha_baja IS NULL))
        THROW 50001, N'Alguno de los roles elegidos no existe o esta dado de baja.', 1;

    BEGIN TRANSACTION;

    IF @alta = 1
    BEGIN
        INSERT INTO dbo.Usuarios (nomusu, contraseña, codemp, activo, es_veterinario, matricula)
        VALUES (@nomusu, @hash, @codemp, @activo, @es_veterinario, @matricula);

        /* SCOPE_IDENTITY y no MAX(codusu): MAX devuelve el codigo mas alto de
           la tabla, que con dos altas a la vez puede ser el del otro. */
        SET @codusu = CAST(SCOPE_IDENTITY() AS INT);
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE codusu = @codusu AND fecha_baja IS NULL)
            THROW 50001, N'Ese usuario no existe o ya fue dado de baja.', 1;

        UPDATE dbo.Usuarios
        SET nomusu         = @nomusu,
            contraseña     = CASE WHEN @hash IS NULL OR LTRIM(RTRIM(@hash)) = N''
                                  THEN contraseña ELSE @hash END,
            codemp         = @codemp,
            activo         = @activo,
            es_veterinario = @es_veterinario,
            matricula      = @matricula
        WHERE codusu = @codusu;
    END

    /* Se saca lo que ya no esta marcado y se agrega lo que falta, en vez de
       borrar todo y volver a insertar: asi no se toca lo que no cambio. */
    DELETE FROM dbo.UsuariosRoles
    WHERE codusu = @codusu
      AND codrol NOT IN (SELECT codrol FROM @rolesElegidos);

    INSERT INTO dbo.UsuariosRoles (codusu, codrol)
    SELECT @codusu, t.codrol
    FROM @rolesElegidos t
    WHERE NOT EXISTS (SELECT 1 FROM dbo.UsuariosRoles ur
                      WHERE ur.codusu = @codusu AND ur.codrol = t.codrol);

    /* El control que evita quedarse afuera del propio sistema: sacarse el rol
       de administrador siendo el unico administrador deja la instalacion sin
       nadie que pueda crear usuarios. Va DENTRO de la transaccion, despues de
       escribir, porque hay que mirar como quedaria. */
    IF NOT EXISTS (
        SELECT 1
        FROM dbo.Usuarios u
        INNER JOIN dbo.UsuariosRoles ur ON ur.codusu = u.codusu
        INNER JOIN dbo.Roles r          ON r.codrol  = ur.codrol
        WHERE r.nomrol = N'Administrador'
          AND r.fecha_baja IS NULL
          AND u.fecha_baja IS NULL
          AND u.activo = 1)
        THROW 50001, N'Asi el sistema quedaria sin ningun administrador activo. No se guardo nada.', 1;

    COMMIT TRANSACTION;

    SELECT @codusu AS codusu, @nomusu AS nomusu, @alta AS era_alta;
END;
GO


/* =========================================================================
   LOTE 14. DAR DE BAJA UN USUARIO

   ANTES hacia DELETE de verdad, y ademas en el orden equivocado (primero
   Usuarios, despues UsuariosRoles). Hay 33 claves foraneas apuntando a
   Usuarios -Ventas, Compras, Atenciones, Movimientos_Stock, Internaciones-,
   todas NO_ACTION. En la practica:

     - al usuario que alguna vez hizo algo, el DELETE le fallaba por clave
       foranea, y el controlador no miraba el error: la pantalla decia que
       si y no pasaba nada;
     - al usuario que no habia hecho nada todavia, lo borraba de verdad, y
       con el el registro de quien lo habia creado.

   Borrar a alguien que firmo una venta ademas rompe el historial: la venta
   quedaria sin autor.

   Ahora es baja logica. No se tocan sus roles: si despues se lo reactiva,
   vuelve con los mismos permisos que tenia.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.EliminarUsuario
    @UsuarioID INT,
    @codusu    INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF dbo.PuedeEnPantalla(@UsuarioID, '../usuarios/', 'Eliminar') = 0
        THROW 50001, N'No tenes permiso para dar de baja usuarios.', 1;

    IF @codusu = @UsuarioID
        THROW 50001, N'No podes darte de baja a vos mismo.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE codusu = @codusu AND fecha_baja IS NULL)
        THROW 50001, N'Ese usuario no existe o ya estaba dado de baja.', 1;

    BEGIN TRANSACTION;

    UPDATE dbo.Usuarios
    SET fecha_baja = GETDATE(),
        activo     = 0
    WHERE codusu = @codusu;

    IF NOT EXISTS (
        SELECT 1
        FROM dbo.Usuarios u
        INNER JOIN dbo.UsuariosRoles ur ON ur.codusu = u.codusu
        INNER JOIN dbo.Roles r          ON r.codrol  = ur.codrol
        WHERE r.nomrol = N'Administrador'
          AND r.fecha_baja IS NULL
          AND u.fecha_baja IS NULL
          AND u.activo = 1)
        THROW 50001, N'Es el unico administrador activo que queda. Nombra otro antes de darlo de baja.', 1;

    COMMIT TRANSACTION;

    SELECT @codusu AS codusu;
END;
GO


/* =========================================================================
   LOTE 15. REACTIVAR UN USUARIO

   Si la baja es logica tiene que haber vuelta atras; si no, la unica forma
   de recuperar a alguien dado de baja por error es entrar a la base a mano.

   Al reactivar se controla el nombre otra vez: mientras estuvo de baja
   alguien pudo haber creado un usuario con ese mismo nombre.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.ReactivarUsuario
    @UsuarioID INT,
    @codusu    INT
AS
BEGIN
    SET NOCOUNT ON;

    IF dbo.PuedeEnPantalla(@UsuarioID, '../usuarios/', 'Actualizar') = 0
        THROW 50001, N'No tenes permiso para reactivar usuarios.', 1;

    DECLARE @nombre NVARCHAR(100) =
        (SELECT nomusu FROM dbo.Usuarios WHERE codusu = @codusu AND fecha_baja IS NOT NULL);

    IF @nombre IS NULL
        THROW 50001, N'Ese usuario no existe o no estaba dado de baja.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Usuarios
               WHERE nomusu = @nombre AND fecha_baja IS NULL)
        THROW 50001, N'Mientras estuvo de baja se creo otro usuario con ese nombre. Cambiale el nombre a alguno de los dos.', 1;

    UPDATE dbo.Usuarios
    SET fecha_baja = NULL,
        activo     = 1
    WHERE codusu = @codusu;

    SELECT @codusu AS codusu;
END;
GO


/* =========================================================================
   LOTE 16. ABRIR UN ROL

   El INNER JOIN con estados escondia los roles sin estado: existian, no
   salian en la lista y tampoco se podian abrir para arreglarlos. Pasa a
   LEFT. El lote 3 ya les puso estado a los que estaban asi.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_rol
    @codrol INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT r.codrol, r.nomrol, r.descripcion, r.codesta, r.fecha_baja,
           e.nomesta,
           (SELECT COUNT(*) FROM dbo.UsuariosRoles ur
            INNER JOIN dbo.Usuarios u ON u.codusu = ur.codusu
            WHERE ur.codrol = r.codrol AND u.fecha_baja IS NULL) AS usuarios_con_el_rol
    FROM dbo.Roles r
    LEFT JOIN dbo.estados e ON e.codesta = r.codesta
    WHERE r.codrol = @codrol;
END;
GO


/* =========================================================================
   LOTE 17. GUARDAR UN ROL

   Mismos problemas que el de usuarios: el permiso no miraba la pantalla, y
   el nombre no se controlaba (por eso hay tres roles llamados 'fgdgd').
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarActualizarRoles
    @UsuarioID   INT,
    @codrol      INT           = NULL,
    @nomrol      NVARCHAR(100),
    @descripcion NVARCHAR(255) = NULL,
    @codesta     INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @alta BIT = CASE WHEN @codrol IS NULL OR @codrol = 0 THEN 1 ELSE 0 END;

    IF @alta = 1 AND dbo.PuedeEnPantalla(@UsuarioID, '../rol/', 'Guardar') = 0
        THROW 50001, N'No tenes permiso para crear roles.', 1;

    IF @alta = 0 AND dbo.PuedeEnPantalla(@UsuarioID, '../rol/', 'Actualizar') = 0
        THROW 50001, N'No tenes permiso para modificar roles.', 1;

    SET @nomrol = LTRIM(RTRIM(@nomrol));

    IF @nomrol = N''
        THROW 50001, N'El rol necesita un nombre.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Roles
               WHERE nomrol = @nomrol
                 AND fecha_baja IS NULL
                 AND (@alta = 1 OR codrol <> @codrol))
        THROW 50001, N'Ya hay un rol con ese nombre.', 1;

    IF @codesta IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.estados WHERE codesta = @codesta)
        THROW 50001, N'El estado elegido no existe.', 1;

    /* Renombrar el rol Administrador dejaria sin efecto todos los controles
       que preguntan por el: los de usuarios de arriba, y los de aprobaciones. */
    IF @alta = 0
       AND EXISTS (SELECT 1 FROM dbo.Roles WHERE codrol = @codrol AND nomrol = N'Administrador')
       AND @nomrol <> N'Administrador'
        THROW 50001, N'El rol Administrador no se puede renombrar: hay controles del sistema que lo buscan por ese nombre.', 1;

    IF @alta = 1
    BEGIN
        INSERT INTO dbo.Roles (nomrol, descripcion, codesta)
        VALUES (@nomrol, @descripcion, ISNULL(@codesta, 6));

        SET @codrol = CAST(SCOPE_IDENTITY() AS INT);
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Roles WHERE codrol = @codrol AND fecha_baja IS NULL)
            THROW 50001, N'Ese rol no existe o ya fue dado de baja.', 1;

        UPDATE dbo.Roles
        SET nomrol      = @nomrol,
            descripcion = @descripcion,
            codesta     = @codesta
        WHERE codrol = @codrol;
    END

    SELECT @codrol AS codrol, @nomrol AS nomrol, @alta AS era_alta;
END;
GO


/* =========================================================================
   LOTE 18. DAR DE BAJA UN ROL

   ANTES hacia DELETE del rol y NO tocaba UsuariosRoles. Con las cinco claves
   foraneas que dependen de Roles -UsuariosRoles, PermisosRoles,
   Niveles_Aprobacion, Aprobaciones, Notificaciones- eso fallaba siempre que
   el rol estuviera en uso, y el controlador no mostraba el error.

   Ahora es baja logica, y no deja si todavia hay alguien con ese rol: es
   mejor decir "sacaselo a estos tres primero" que dejar usuarios apuntando a
   un rol que ya no esta.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.EliminarRol
    @UsuarioID INT,
    @codrol    INT
AS
BEGIN
    SET NOCOUNT ON;

    IF dbo.PuedeEnPantalla(@UsuarioID, '../rol/', 'Eliminar') = 0
        THROW 50001, N'No tenes permiso para dar de baja roles.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Roles WHERE codrol = @codrol AND fecha_baja IS NULL)
        THROW 50001, N'Ese rol no existe o ya estaba dado de baja.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Roles WHERE codrol = @codrol AND nomrol = N'Administrador')
        THROW 50001, N'El rol Administrador no se puede dar de baja: sin el nadie podria administrar usuarios.', 1;

    DECLARE @cuantos INT =
        (SELECT COUNT(*) FROM dbo.UsuariosRoles ur
         INNER JOIN dbo.Usuarios u ON u.codusu = ur.codusu
         WHERE ur.codrol = @codrol AND u.fecha_baja IS NULL);

    IF @cuantos > 0
    BEGIN
        DECLARE @msg NVARCHAR(300) =
            N'Todavia hay ' + CAST(@cuantos AS NVARCHAR(10))
            + N' usuario(s) con ese rol. Cambiaselo primero y despues dalo de baja.';
        THROW 50001, @msg, 1;
    END

    /* Un rol que se usa para aprobar compras no se puede sacar sin dejar
       colgada la cadena de aprobacion. */
    IF EXISTS (SELECT 1 FROM dbo.Niveles_Aprobacion WHERE codrol = @codrol)
        THROW 50001, N'Ese rol esta usado en los niveles de aprobacion de compras. Sacalo de ahi primero.', 1;

    UPDATE dbo.Roles SET fecha_baja = GETDATE() WHERE codrol = @codrol;

    SELECT @codrol AS codrol;
END;
GO


/* =========================================================================
   LOTE 19. TIPOS DE COBRO

   Estos procedimientos NO EXISTIAN. El controlador
   controladores/tiposcobros.php es una copia del de Ciudad a la que solo le
   cambiaron el listar: guardar llamaba a GuardarActualizarCiudad y eliminar
   a EliminarCiudad. O sea que guardar un tipo de cobro escribia una CIUDAD,
   y el boton de eliminar borraba una ciudad con el codigo del tipo de cobro.

   La baja es logica y no fisica aunque el tipo no este en uso: Ventas_Pagos
   guarda el codigo del tipo de cobro con el que se cobro cada venta. Si se
   borrara el tipo, los cobros viejos quedarian sin nombre.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_tipo_cobro
    @codigo_tipo_cobro INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT t.codigo_tipo_cobro, t.nombre_tipo_cobro, t.codesta, t.fecha_baja,
           e.nomesta,
           (SELECT COUNT(*) FROM dbo.Ventas_Pagos vp
            WHERE vp.codigo_tipo_cobro = t.codigo_tipo_cobro) AS cobros_hechos
    FROM dbo.tipo_cobros t
    LEFT JOIN dbo.estados e ON e.codesta = t.codesta
    WHERE t.codigo_tipo_cobro = @codigo_tipo_cobro;
END;
GO

CREATE OR ALTER PROCEDURE dbo.GuardarActualizarTipoCobro
    @UsuarioID         INT,
    @codigo_tipo_cobro INT          = NULL,
    @nombre            VARCHAR(50),
    @codesta           INT          = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @alta BIT = CASE WHEN @codigo_tipo_cobro IS NULL OR @codigo_tipo_cobro = 0 THEN 1 ELSE 0 END;

    IF @alta = 1 AND dbo.PuedeEnPantalla(@UsuarioID, '../cobros/', 'Guardar') = 0
        THROW 50001, N'No tenes permiso para crear tipos de cobro.', 1;

    IF @alta = 0 AND dbo.PuedeEnPantalla(@UsuarioID, '../cobros/', 'Actualizar') = 0
        THROW 50001, N'No tenes permiso para modificar tipos de cobro.', 1;

    SET @nombre = LTRIM(RTRIM(@nombre));

    IF @nombre = ''
        THROW 50001, N'El tipo de cobro necesita un nombre.', 1;

    IF EXISTS (SELECT 1 FROM dbo.tipo_cobros
               WHERE nombre_tipo_cobro = @nombre
                 AND fecha_baja IS NULL
                 AND (@alta = 1 OR codigo_tipo_cobro <> @codigo_tipo_cobro))
        THROW 50001, N'Ya hay un tipo de cobro con ese nombre.', 1;

    IF @codesta IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.estados WHERE codesta = @codesta)
        THROW 50001, N'El estado elegido no existe.', 1;

    IF @alta = 1
    BEGIN
        INSERT INTO dbo.tipo_cobros (nombre_tipo_cobro, codesta)
        VALUES (@nombre, ISNULL(@codesta, 6));

        SET @codigo_tipo_cobro = CAST(SCOPE_IDENTITY() AS INT);
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.tipo_cobros
                       WHERE codigo_tipo_cobro = @codigo_tipo_cobro AND fecha_baja IS NULL)
            THROW 50001, N'Ese tipo de cobro no existe o ya fue dado de baja.', 1;

        UPDATE dbo.tipo_cobros
        SET nombre_tipo_cobro = @nombre,
            codesta           = @codesta
        WHERE codigo_tipo_cobro = @codigo_tipo_cobro;
    END

    SELECT @codigo_tipo_cobro AS codigo_tipo_cobro, @nombre AS nombre, @alta AS era_alta;
END;
GO

CREATE OR ALTER PROCEDURE dbo.EliminarTipoCobro
    @UsuarioID         INT,
    @codigo_tipo_cobro INT
AS
BEGIN
    SET NOCOUNT ON;

    IF dbo.PuedeEnPantalla(@UsuarioID, '../cobros/', 'Eliminar') = 0
        THROW 50001, N'No tenes permiso para dar de baja tipos de cobro.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.tipo_cobros
                   WHERE codigo_tipo_cobro = @codigo_tipo_cobro AND fecha_baja IS NULL)
        THROW 50001, N'Ese tipo de cobro no existe o ya estaba dado de baja.', 1;

    /* Dejar al menos uno: sin ningun tipo de cobro activo no se puede cobrar
       una venta, y el error aparece recien en la caja con el cliente adelante. */
    IF (SELECT COUNT(*) FROM dbo.tipo_cobros WHERE fecha_baja IS NULL) <= 1
        THROW 50001, N'Es el unico tipo de cobro que queda. Sin ninguno no se puede cobrar una venta.', 1;

    UPDATE dbo.tipo_cobros
    SET fecha_baja = GETDATE()
    WHERE codigo_tipo_cobro = @codigo_tipo_cobro;

    SELECT @codigo_tipo_cobro AS codigo_tipo_cobro;
END;
GO


/* =========================================================================
   LOTE 20. TIPOS DE PAGO

   Estos si existian, pero con los mismos dos problemas: el permiso no
   miraba la pantalla, el nombre no se controlaba (hay dos 'prueba'), y
   EliminarTipoPago hacia DELETE fisico -con un comentario que decia
   "deberias validar aqui" y no validaba nada- sobre una tabla a la que
   apunta Pagos_Proveedor.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_tipo_pago
    @codigo_tipo_pago INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT t.codigo_tipo_pago, t.nombre_tipo_pago, t.codesta, t.fecha_baja,
           e.nomesta,
           (SELECT COUNT(*) FROM dbo.Pagos_Proveedor pp
            WHERE pp.codigo_tipo_pago = t.codigo_tipo_pago) AS pagos_hechos
    FROM dbo.tipo_pagos t
    LEFT JOIN dbo.estados e ON e.codesta = t.codesta
    WHERE t.codigo_tipo_pago = @codigo_tipo_pago;
END;
GO

CREATE OR ALTER PROCEDURE dbo.GuardarActualizarTipoPago
    @UsuarioID        INT,
    @codigo_tipo_pago INT          = NULL,
    @nombre           VARCHAR(50),
    @codesta          INT          = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @alta BIT = CASE WHEN @codigo_tipo_pago IS NULL OR @codigo_tipo_pago = 0 THEN 1 ELSE 0 END;

    IF @alta = 1 AND dbo.PuedeEnPantalla(@UsuarioID, '../tipospagos/', 'Guardar') = 0
        THROW 50001, N'No tenes permiso para crear tipos de pago.', 1;

    IF @alta = 0 AND dbo.PuedeEnPantalla(@UsuarioID, '../tipospagos/', 'Actualizar') = 0
        THROW 50001, N'No tenes permiso para modificar tipos de pago.', 1;

    SET @nombre = LTRIM(RTRIM(@nombre));

    IF @nombre = ''
        THROW 50001, N'El tipo de pago necesita un nombre.', 1;

    IF EXISTS (SELECT 1 FROM dbo.tipo_pagos
               WHERE nombre_tipo_pago = @nombre
                 AND fecha_baja IS NULL
                 AND (@alta = 1 OR codigo_tipo_pago <> @codigo_tipo_pago))
        THROW 50001, N'Ya hay un tipo de pago con ese nombre.', 1;

    IF @codesta IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.estados WHERE codesta = @codesta)
        THROW 50001, N'El estado elegido no existe.', 1;

    IF @alta = 1
    BEGIN
        INSERT INTO dbo.tipo_pagos (nombre_tipo_pago, codesta)
        VALUES (@nombre, ISNULL(@codesta, 6));

        SET @codigo_tipo_pago = CAST(SCOPE_IDENTITY() AS INT);
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.tipo_pagos
                       WHERE codigo_tipo_pago = @codigo_tipo_pago AND fecha_baja IS NULL)
            THROW 50001, N'Ese tipo de pago no existe o ya fue dado de baja.', 1;

        UPDATE dbo.tipo_pagos
        SET nombre_tipo_pago = @nombre,
            codesta          = @codesta
        WHERE codigo_tipo_pago = @codigo_tipo_pago;
    END

    SELECT @codigo_tipo_pago AS codigo_tipo_pago, @nombre AS nombre, @alta AS era_alta;
END;
GO

CREATE OR ALTER PROCEDURE dbo.EliminarTipoPago
    @UsuarioID        INT,
    @codigo_tipo_pago INT
AS
BEGIN
    SET NOCOUNT ON;

    IF dbo.PuedeEnPantalla(@UsuarioID, '../tipospagos/', 'Eliminar') = 0
        THROW 50001, N'No tenes permiso para dar de baja tipos de pago.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.tipo_pagos
                   WHERE codigo_tipo_pago = @codigo_tipo_pago AND fecha_baja IS NULL)
        THROW 50001, N'Ese tipo de pago no existe o ya estaba dado de baja.', 1;

    IF (SELECT COUNT(*) FROM dbo.tipo_pagos WHERE fecha_baja IS NULL) <= 1
        THROW 50001, N'Es el unico tipo de pago que queda. Sin ninguno no se puede registrar un pago a proveedor.', 1;

    UPDATE dbo.tipo_pagos
    SET fecha_baja = GETDATE()
    WHERE codigo_tipo_pago = @codigo_tipo_pago;

    SELECT @codigo_tipo_pago AS codigo_tipo_pago;
END;
GO


/* =========================================================================
   LOTE 21. LOS UNICOS QUE HOY NO SE PUEDEN PONER

   Lo correcto seria un indice unico filtrado sobre los nombres vivos. Hoy no
   entra, porque los datos ya tienen repetidos, todos de usuarios y roles de
   prueba:

       usuarios: hhhh (2), jhjhjhjhhj (2), oeoe (2), ppppp (3)
       roles:    fgdgd (3)
       tipos de pago: prueba (2)

   Los procedimientos de arriba ya impiden crear nuevos repetidos. El indice
   se intenta igual: si los datos estan limpios entra, y si no, avisa y
   sigue. Cuando borres esos registros de prueba desde las pantallas, volve a
   correr este script y el indice queda puesto.

   No se borran desde aca: son datos, y borrar datos de alguien sin pedirselo
   no es tarea de un script de estructura.
   ========================================================================= */
BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Usuarios_nombre')
        CREATE UNIQUE INDEX UX_Usuarios_nombre ON dbo.Usuarios (nomusu)
            WHERE fecha_baja IS NULL;
    PRINT 'Indice unico de nombre de usuario: puesto.';
END TRY
BEGIN CATCH
    PRINT 'Indice unico de nombre de usuario: NO se pudo poner, hay nombres repetidos. Limpialos y volve a correr el script.';
END CATCH
GO

BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Roles_nombre')
        CREATE UNIQUE INDEX UX_Roles_nombre ON dbo.Roles (nomrol)
            WHERE fecha_baja IS NULL;
    PRINT 'Indice unico de nombre de rol: puesto.';
END TRY
BEGIN CATCH
    PRINT 'Indice unico de nombre de rol: NO se pudo poner, hay nombres repetidos (fgdgd).';
END CATCH
GO

BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_TipoCobro_nombre')
        CREATE UNIQUE INDEX UX_TipoCobro_nombre ON dbo.tipo_cobros (nombre_tipo_cobro)
            WHERE fecha_baja IS NULL;
    PRINT 'Indice unico de tipo de cobro: puesto.';
END TRY
BEGIN CATCH
    PRINT 'Indice unico de tipo de cobro: NO se pudo poner, hay nombres repetidos.';
END CATCH
GO

BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_TipoPago_nombre')
        CREATE UNIQUE INDEX UX_TipoPago_nombre ON dbo.tipo_pagos (nombre_tipo_pago)
            WHERE fecha_baja IS NULL;
    PRINT 'Indice unico de tipo de pago: puesto.';
END TRY
BEGIN CATCH
    PRINT 'Indice unico de tipo de pago: NO se pudo poner, hay nombres repetidos (prueba).';
END CATCH
GO


/* =========================================================================
   LOTE 22. COMPROBACION

   SSMS sigue ejecutando despues de un error: sin esto, un script al que le
   falto la mitad "termina bien". Aca se rompe a proposito si falta algo.
   ========================================================================= */
DECLARE @faltan NVARCHAR(MAX) = N'';

IF COL_LENGTH('dbo.Usuarios',    'fecha_baja') IS NULL SET @faltan += N'Usuarios.fecha_baja, ';
IF COL_LENGTH('dbo.Roles',       'fecha_baja') IS NULL SET @faltan += N'Roles.fecha_baja, ';
IF COL_LENGTH('dbo.tipo_cobros', 'fecha_baja') IS NULL SET @faltan += N'tipo_cobros.fecha_baja, ';

IF OBJECT_ID('dbo.PuedeEnPantalla')           IS NULL SET @faltan += N'PuedeEnPantalla, ';
IF OBJECT_ID('dbo.RolesDeUsuario')            IS NULL SET @faltan += N'RolesDeUsuario, ';
IF OBJECT_ID('dbo.login_usuario')             IS NULL SET @faltan += N'login_usuario, ';
IF OBJECT_ID('dbo.buscar_usuario')            IS NULL SET @faltan += N'buscar_usuario, ';
IF OBJECT_ID('dbo.GuardarActualizarUsuario')  IS NULL SET @faltan += N'GuardarActualizarUsuario, ';
IF OBJECT_ID('dbo.EliminarUsuario')           IS NULL SET @faltan += N'EliminarUsuario, ';
IF OBJECT_ID('dbo.ReactivarUsuario')          IS NULL SET @faltan += N'ReactivarUsuario, ';
IF OBJECT_ID('dbo.CambiarContrasenaUsuario')  IS NULL SET @faltan += N'CambiarContrasenaUsuario, ';
IF OBJECT_ID('dbo.buscar_rol')                IS NULL SET @faltan += N'buscar_rol, ';
IF OBJECT_ID('dbo.GuardarActualizarRoles')    IS NULL SET @faltan += N'GuardarActualizarRoles, ';
IF OBJECT_ID('dbo.EliminarRol')               IS NULL SET @faltan += N'EliminarRol, ';
IF OBJECT_ID('dbo.buscar_tipo_cobro')         IS NULL SET @faltan += N'buscar_tipo_cobro, ';
IF OBJECT_ID('dbo.GuardarActualizarTipoCobro')IS NULL SET @faltan += N'GuardarActualizarTipoCobro, ';
IF OBJECT_ID('dbo.EliminarTipoCobro')         IS NULL SET @faltan += N'EliminarTipoCobro, ';
IF OBJECT_ID('dbo.buscar_tipo_pago')          IS NULL SET @faltan += N'buscar_tipo_pago, ';
IF OBJECT_ID('dbo.GuardarActualizarTipoPago') IS NULL SET @faltan += N'GuardarActualizarTipoPago, ';
IF OBJECT_ID('dbo.EliminarTipoPago')          IS NULL SET @faltan += N'EliminarTipoPago, ';

IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos
               WHERE url_menu = '../cobros/' AND nomsubmod = N'Tipos de Cobro')
    SET @faltan += N'menu Tipos de Cobro, ';
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../tipospagos/')
    SET @faltan += N'menu Tipos de Pago, ';

IF @faltan <> N''
BEGIN
    DECLARE @m NVARCHAR(MAX) = N'FALTAN: ' + LEFT(@faltan, LEN(@faltan) - 1)
        + N'. Busca el error mas arriba en la pestana Messages.';
    THROW 50001, @m, 1;
END

PRINT '';
PRINT 'mantenimiento.sql: todo creado.';
GO


/* =========================================================================
   LOTE 23. COMO QUEDO
   ========================================================================= */
PRINT '';
PRINT '--- la grilla de usuarios (antes no devolvia nada) ---';
EXEC dbo.listar 'USUARIOS';
GO

PRINT '--- usuarios con contrasena en texto plano (se migran solas al entrar) ---';
SELECT codusu, nomusu, LEN(contraseña) AS largo
FROM dbo.Usuarios
WHERE fecha_baja IS NULL
  AND contraseña NOT LIKE '$2y$%'
ORDER BY codusu;
GO

PRINT '--- las cuatro pantallas y quien puede que cosa ---';
SELECT s.nomsubmod, s.url_menu, r.nomrol, p.nomper
FROM dbo.Submodulos s
JOIN dbo.PermisosRoles pr ON pr.codsubmod = s.codsubmod
JOIN dbo.Roles r          ON r.codrol     = pr.codrol
JOIN dbo.Permisos p       ON p.codper     = pr.codper
WHERE s.url_menu IN ('../usuarios/', '../rol/', '../cobros/', '../tipospagos/')
ORDER BY s.nomsubmod, r.nomrol, p.codper;
GO


/* =========================================================================
   LOTE 24. LO QUE QUEDA PARA VOS

   1. Los usuarios y roles de prueba (hhhh, oeoe, ppppp, jhjhjhjhhj, n,
      uuuuuu, gggg, ggggsfsff, y los roles fgdgd) se pueden dar de baja ahora
      desde las pantallas: antes el boton de eliminar no funcionaba. Cuando
      esten, volve a correr este script para que entren los indices unicos
      del lote 21.

   2. Las contrasenas se migran solas: la primera vez que cada uno entre, PHP
      guarda la version cifrada. El listado del lote 23 muestra a quienes
      todavia les falta. Cuando esa lista quede vacia, ya no hay ninguna
      contrasena legible en la base.

   3. Las dos entradas de menu con la URL vacia -"Eliminar Usuario" y "Crear
      Producto"- siguen ahi. No son de estos modulos; hay que decidir si son
      pantallas que faltan o entradas que sobran. "Eliminar Usuario" en
      particular ya no tiene sentido: eliminar se hace desde el listado.
   ========================================================================= */
