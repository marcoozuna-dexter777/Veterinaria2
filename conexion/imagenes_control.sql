/* =========================================================================
   CONTROL DE conexion/imagenes.sql  -  2026-12-08

   Los tres pasos de imagenes.sql corrieron bien. Lo unico que fallo fue la
   consulta de control del final, porque le puse 'usuario' y la columna de
   dbo.Usuarios se llama 'nomusu'. Error mio al escribirla: el resto del
   sistema ya usa nomusu en todos lados.

   No hay nada que reparar: la columna foto, la clave del logo y el
   procedimiento quedaron creados igual. Esto es solo para mirar como
   quedo.
   ========================================================================= */

SET NOCOUNT ON;
GO

PRINT '--- 1. La columna de la foto existe? ---';
SELECT CASE WHEN COL_LENGTH('dbo.Usuarios','foto') IS NOT NULL
            THEN 'SI, dbo.Usuarios.foto esta'
            ELSE 'NO esta' END AS columna_foto;
GO

PRINT '--- 2. Usuarios y su foto ---';
SELECT TOP 20
       codusu,
       nomusu,
       ISNULL(foto, '(sin foto: muestra sus iniciales)') AS foto
FROM dbo.Usuarios
WHERE fecha_baja IS NULL
ORDER BY codusu;
GO

PRINT '--- 3. La clave del logo ---';
SELECT clave,
       CASE WHEN valor = '' OR valor IS NULL
            THEN '(vacio: usa el logo de la plantilla)'
            ELSE valor END AS valor
FROM dbo.Configuracion
WHERE clave = 'clinica_logo';
GO

PRINT '--- 4. El procedimiento existe? ---';
SELECT CASE WHEN OBJECT_ID('dbo.GuardarFotoUsuario','P') IS NOT NULL
            THEN 'SI, dbo.GuardarFotoUsuario esta'
            ELSE 'NO esta' END AS procedimiento;
GO
