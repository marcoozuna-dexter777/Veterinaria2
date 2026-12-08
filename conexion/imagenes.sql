/* =========================================================================
   FOTO DE PERFIL Y LOGO DE LA EMPRESA  -  2026-12-08

   QUE AGREGA
   ----------
   1. dbo.Usuarios.foto        -> el nombre del archivo de la foto de cada
                                  usuario. NULL = no cargo ninguna, y la
                                  pantalla dibuja sus iniciales.

   2. La clave 'clinica_logo'  -> el nombre del archivo del logo de la
      en dbo.Configuracion        veterinaria. Vacio = se usa el logo de la
                                  plantilla, como hasta ahora.

   POR QUE EL NOMBRE DEL ARCHIVO Y NO LA IMAGEN
   --------------------------------------------
   Las imagenes van al disco, en Veterinaria2\archivos\, y en la base solo
   queda como se llaman. Guardar los bytes en la base la hace crecer rapido
   -una foto son cientos de kilobytes-, y cada vez que se dibuja la barra
   superior habria que traerlos. En disco, el navegador la pide una sola vez
   y despues la tiene en su cache.

   El precio es que la base y la carpeta pueden desincronizarse: si se borra
   un archivo a mano, la fila sigue apuntando a el. El codigo PHP comprueba
   que el archivo EXISTA antes de dibujarlo, y si no esta cae en las
   iniciales. O sea que el peor caso es que se vea la inicial, no un cuadro
   roto.

   LO QUE NO SE GUARDA
   -------------------
   El nombre que tenia el archivo en la computadora del que lo subio. El PHP
   le pone un nombre nuevo, inventado. Un nombre de archivo que viene de
   afuera es una de las maneras clasicas de escribir donde no se debe
   -'../../algo.php'- y ademas suele traer el nombre y apellido de la
   persona pegado.

   COMO CORRERLO: entero, en SSMS.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   1. LA COLUMNA DE LA FOTO

   VARCHAR(120): el PHP arma nombres de la forma 'u<codusu>_<32 hex>.jpg',
   que son unos 45 caracteres. Sobra lugar sin desperdiciar.
   ------------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Usuarios', 'foto') IS NULL
BEGIN
    ALTER TABLE dbo.Usuarios ADD foto VARCHAR(120) NULL;
    PRINT '1. dbo.Usuarios.foto: agregada.';
END
ELSE
    PRINT '1. dbo.Usuarios.foto: ya estaba.';
GO


/* -------------------------------------------------------------------------
   2. LA CLAVE DEL LOGO

   La pantalla de Configuracion NO inventa claves -solo cambia el valor de
   las que existen-, asi que la clave se crea aca, que es el codigo que la
   va a leer. Es la regla que ya esta escrita en modelos/Configuracion.php.

   Arranca en '' y no en NULL: get_valor() devuelve null tambien cuando la
   clave no existe, y las dos cosas se trataban igual. Con '' la diferencia
   entre "no hay clave" y "hay clave sin logo" se mantiene.
   ------------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM dbo.Configuracion WHERE clave = 'clinica_logo')
BEGIN
    /* La tabla puede tener descripcion o no, segun como se creo. Se arma el
       INSERT segun las columnas que existan de verdad, en vez de suponer. */
    IF COL_LENGTH('dbo.Configuracion', 'descripcion') IS NOT NULL
        EXEC sp_executesql N'
            INSERT INTO dbo.Configuracion (clave, valor, descripcion)
            VALUES (''clinica_logo'', '''',
                    N''Archivo del logo de la veterinaria. Se carga desde la pantalla de Configuracion; vacio usa el logo de la plantilla.'')';
    ELSE
        INSERT INTO dbo.Configuracion (clave, valor) VALUES ('clinica_logo', '');

    PRINT '2. Clave clinica_logo: creada, vacia.';
END
ELSE
    PRINT '2. Clave clinica_logo: ya estaba.';
GO


/* -------------------------------------------------------------------------
   3. GUARDAR LA FOTO DE UN USUARIO

   Un procedimiento y no un UPDATE suelto desde el modelo, por lo mismo que
   el resto del sistema: la regla vive en un solo lugar y queda auditada.

   La regla de QUIEN puede -cada uno la suya y nadie mas- la pone el
   controlador con el codigo de usuario de la SESION, no con uno que venga
   del formulario. Aca se vuelve a comprobar que el usuario exista y este
   vivo, que es lo unico que la base puede saber por su cuenta.

   @archivo en NULL borra la foto: el usuario vuelve a sus iniciales.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.GuardarFotoUsuario
    @codusu  INT,
    @archivo VARCHAR(120) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @archivo = NULLIF(LTRIM(RTRIM(ISNULL(@archivo, ''))), '');

    IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE codusu = @codusu AND fecha_baja IS NULL)
        THROW 50001, N'Ese usuario no existe o esta dado de baja.', 1;

    /* El nombre lo arma el PHP; esto es una red por si algun dia lo llama
       otra cosa. Solo letras, numeros, guion bajo y un punto antes de la
       extension: nada de barras ni de puntos seguidos, que es con lo que se
       escribe fuera de la carpeta. */
    IF @archivo IS NOT NULL
       AND (@archivo LIKE '%[^a-zA-Z0-9_.]%' OR @archivo LIKE '%..%' OR @archivo LIKE '.%')
        THROW 50001, N'El nombre del archivo no es valido.', 1;

    /* La foto anterior se devuelve para que el PHP pueda borrarla del disco.
       Sin esto, cada cambio de foto deja la vieja tirada en la carpeta para
       siempre. */
    DECLARE @anterior VARCHAR(120) = (SELECT foto FROM dbo.Usuarios WHERE codusu = @codusu);

    UPDATE dbo.Usuarios SET foto = @archivo WHERE codusu = @codusu;

    SELECT @archivo  AS foto,
           @anterior AS foto_anterior;
END;
GO

PRINT '3. dbo.GuardarFotoUsuario: lista.';
GO


/* -------------------------------------------------------------------------
   4. CONTROL
   ------------------------------------------------------------------------- */
PRINT '';
PRINT '--- Usuarios y su foto ---';
GO

SELECT TOP 20 codusu, nomusu, ISNULL(foto, '(sin foto: va a mostrar sus iniciales)') AS foto
FROM dbo.Usuarios
WHERE fecha_baja IS NULL
ORDER BY codusu;
GO

SELECT clave, CASE WHEN valor = '' THEN '(vacio: usa el logo de la plantilla)' ELSE valor END AS valor
FROM dbo.Configuracion
WHERE clave = 'clinica_logo';
GO
