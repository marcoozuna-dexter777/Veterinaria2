/* =========================================================================
   ARREGLO: NO SE PODIA EDITAR UN USUARIO CON EL NOMBRE REPETIDO

   Se corre en SSMS, sobre la base de la veterinaria. Es un solo lote y se
   puede volver a correr cuantas veces se quiera: reemplaza el
   procedimiento, no toca ni un dato.

   VA DESPUES de conexion/mantenimiento.sql, que es el que crea
   dbo.GuardarActualizarUsuario por primera vez. Si alguna vez se vuelve a
   correr mantenimiento.sql, hay que volver a correr este despues, o el
   control estricto vuelve.

   QUE PASABA: al abrir un usuario para cambiarle el rol, guardar contestaba
   'Ya hay un usuario con ese nombre' aunque el nombre no se hubiera tocado.
   El control de nombre unico corria en toda edicion, y en la tabla hay
   nombres repetidos de los usuarios de prueba, asi que esos usuarios
   quedaban imposibles de editar.

   QUE CAMBIA: el control corre en el alta y cuando la edicion CAMBIA el
   nombre. Una edicion que deja el nombre como estaba ya no lo mira. Crear
   un nombre repetido sigue estando prohibido, y el aviso ahora dice el
   codigo del otro usuario.

   Lo demas del procedimiento queda exactamente igual.
   ========================================================================= */

SET NOCOUNT ON;
GO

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

    /* ---------------------------------------------------------------------
       EL NOMBRE UNICO SE CONTROLA SOLO SI EL NOMBRE CAMBIO

       Antes se controlaba en TODA edicion. Con eso, un usuario que ya tiene
       el nombre repetido de antes -los 17 usuarios de prueba traen 'ppppp'
       tres veces, 'hhhh', 'oeoe' y 'jhjhjhjhhj' dos- no se podia editar
       NUNCA: cambiarle el rol, marcarlo veterinario o darlo de baja
       terminaba en 'Ya hay un usuario con ese nombre', que ademas suena a
       que el error esta en lo que se acaba de escribir, y el nombre no se
       habia tocado.

       Un duplicado que ya esta en la tabla es un dato viejo, no una
       operacion nueva: la regla tiene que impedir CREARLO, no impedir que
       se arregle lo demas. Asi que el control corre en el alta y en una
       edicion que cambia el nombre, y no en una edicion que lo deja igual.

       El mensaje dice el codigo del otro usuario: sin eso, en una tabla con
       nombres repetidos no hay forma de saber contra quien choca.
       --------------------------------------------------------------------- */
    DECLARE @nombreGuardado NVARCHAR(100) = NULL;

    IF @alta = 0
        SELECT @nombreGuardado = nomusu
        FROM dbo.Usuarios
        WHERE codusu = @codusu;

    IF @alta = 1 OR @nombreGuardado IS NULL OR @nombreGuardado <> @nomusu
    BEGIN
        DECLARE @otro INT = (SELECT TOP 1 codusu
                             FROM dbo.Usuarios
                             WHERE nomusu = @nomusu
                               AND fecha_baja IS NULL
                               AND (@alta = 1 OR codusu <> @codusu)
                             ORDER BY codusu);

        IF @otro IS NOT NULL
        BEGIN
            DECLARE @avisoNombre NVARCHAR(300) =
                N'Ya hay un usuario con ese nombre: el codigo ' +
                CAST(@otro AS NVARCHAR(20)) +
                N'. Elegi otro nombre, o da de baja ese usuario para liberarlo.';
            THROW 50001, @avisoNombre, 1;
        END
    END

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

/* Comprobacion: avisa si quedo la version vieja. */
IF OBJECT_ID('dbo.GuardarActualizarUsuario') IS NULL
    PRINT 'ERROR: dbo.GuardarActualizarUsuario no existe. Corre primero conexion/mantenimiento.sql.';
ELSE IF EXISTS (SELECT 1 FROM sys.sql_modules
                WHERE object_id = OBJECT_ID('dbo.GuardarActualizarUsuario')
                  AND definition LIKE '%nombreGuardado%')
    PRINT 'OK: ya se puede editar un usuario sin que el nombre repetido lo bloquee.';
ELSE
    PRINT 'ERROR: el procedimiento quedo en la version vieja. Mira si el lote de arriba dio error.';
GO

/* -------------------------------------------------------------------------
   LOS DUPLICADOS QUE YA ESTAN

   Esto NO los toca: son datos y la decision es de quien los puso. Para ver
   cuales son:

     SELECT nomusu, COUNT(*) AS cuantos,
            STRING_AGG(CAST(codusu AS VARCHAR(10)), ', ') AS codigos
     FROM dbo.Usuarios
     WHERE fecha_baja IS NULL
     GROUP BY nomusu
     HAVING COUNT(*) > 1
     ORDER BY cuantos DESC;

   Darlos de baja se hace desde la pantalla de Usuarios, que ademas controla
   que no quede el sistema sin administradores.
   ------------------------------------------------------------------------- */
