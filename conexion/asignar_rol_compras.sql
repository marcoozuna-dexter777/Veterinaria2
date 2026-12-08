/* =========================================================================
   asignar_rol_compras.sql   -   2026-09-20

   Le da el rol 'Compras' a un usuario y comprueba que pueda entrar.

   Para usarlo con otro usuario, cambia @usuario aca arriba y nada mas.

   Es idempotente: si el usuario ya tiene el rol, no duplica la fila.
   ========================================================================= */

SET NOCOUNT ON;

DECLARE @usuario VARCHAR(100) = 'manu';   -- <<<<<< el usuario

DECLARE @codusu INT = (SELECT TOP 1 codusu FROM dbo.Usuarios WHERE nomusu = @usuario ORDER BY codusu);
DECLARE @codrol INT = (SELECT TOP 1 codrol FROM dbo.Roles    WHERE nomrol = 'Compras' ORDER BY codrol);

IF @codusu IS NULL
BEGIN
    RAISERROR('No existe ningun usuario llamado %s.', 16, 1, @usuario);
    RETURN;
END

IF @codrol IS NULL
BEGIN
    RAISERROR('No existe el rol Compras: corre primero conexion/rol_compras.sql', 16, 1);
    RETURN;
END

/* ---------------------------------------------------------------------
   El rol.
   --------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM dbo.UsuariosRoles WHERE codusu = @codusu AND codrol = @codrol)
BEGIN
    INSERT INTO dbo.UsuariosRoles (codusu, codrol) VALUES (@codusu, @codrol);
    PRINT 'Rol Compras asignado a ' + @usuario + ' (codusu ' + CAST(@codusu AS VARCHAR(20)) + ').';
END
ELSE
    PRINT @usuario + ' ya tenia el rol Compras.';

/* ---------------------------------------------------------------------
   Las tres condiciones que exige login_usuario, una por una.

   El procedimiento arma la consulta con INNER JOIN contra UsuariosRoles y
   contra empleados, asi que si falta cualquiera de las tres devuelve cero
   filas y el login falla sin decir por que.
   --------------------------------------------------------------------- */
SELECT
    u.codusu,
    u.nomusu,
    activo          = CASE WHEN u.activo = 1 THEN 'SI' ELSE 'NO  <<< no puede entrar' END,
    tiene_empleado  = CASE WHEN e.codemp IS NOT NULL THEN 'SI' ELSE 'NO  <<< no puede entrar' END,
    empleado        = ISNULL(e.nomemp + ' ' + e.apeemp, '-'),
    roles           = ISNULL(STUFF((SELECT ', ' + r2.nomrol
                                    FROM dbo.UsuariosRoles ur2
                                    JOIN dbo.Roles r2 ON r2.codrol = ur2.codrol
                                    WHERE ur2.codusu = u.codusu
                                    GROUP BY r2.nomrol
                                    FOR XML PATH('')), 1, 2, ''), 'NINGUNO  <<< no puede entrar')
FROM   dbo.Usuarios u
LEFT JOIN dbo.empleados e ON e.codemp = u.codemp
WHERE  u.codusu = @codusu;

/* Lo que devolveria login_usuario, sin mirar la contraseña. Una fila o mas
   = puede entrar. Cero filas = pantalla de "usuario o contraseña
   incorrectos". */
SELECT u.codusu, u.nomusu, r.nomrol, e.nomemp, e.apeemp
FROM   dbo.UsuariosRoles ur
INNER JOIN dbo.Roles r     ON r.codrol = ur.codrol
INNER JOIN dbo.Usuarios u  ON u.codusu = ur.codusu
INNER JOIN dbo.empleados e ON e.codemp = u.codemp
WHERE  u.codusu = @codusu;

/* Y los permisos que le quedan, que es lo que va a ver en el menu. */
SELECT s.nomsubmod, p.nomper, pr.estado
FROM   dbo.UsuariosRoles ur
JOIN   dbo.PermisosRoles pr ON pr.codrol = ur.codrol
LEFT JOIN dbo.Submodulos s  ON s.codsubmod = pr.codsubmod
LEFT JOIN dbo.Permisos p    ON p.codper = pr.codper
WHERE  ur.codusu = @codusu
ORDER BY s.nomsubmod, p.codper;
