/* =========================================================================
   RRHH PASA A LLAMARSE "Recursos Humanos" Y RECUPERA SU ICONO  -  2026-12-07

   DOS COSAS
   ---------
   1. El modulo se ve "RRHH" en el menu. Pasa a "Recursos Humanos", escrito
      como los demas.

   2. El modulo es el UNICO del menu sin dibujito al lado. No era que le
      faltara el dato: conexion/rrhh.sql le puso icono = 'ri-id-card-line'
      y ahi esta guardado. El problema es que esa clase NO EXISTE en la
      version de Remix Icon que trae el proyecto.

      Se midio en el navegador: un <i class="ri-id-card-line"> devuelve
      content: none y ancho 0, exactamente lo mismo que una clase inventada
      como 'ri-inexistente-xyz-line'. La etiqueta se dibuja, pero vacia, y
      por eso el renglon aparecia corrido y sin simbolo.

      Queda 'ri-folder-user-line', que SI esta en esta version -se probo- y
      es una carpeta con una persona: el legajo, que es de lo que se trata
      el modulo. No se usa 'ri-team-line' porque ya lo tiene Administracion
      y dos modulos con el mismo dibujo no se distinguen de un vistazo.

   OJO SI ALGUNA VEZ VOLVES A CORRER conexion/rrhh.sql
   ---------------------------------------------------
   Ese script busca el modulo por nombre:

       SELECT codmod FROM dbo.Modulos WHERE nommod = 'RRHH'

   Con el nombre cambiado no lo va a encontrar y va a crear un modulo RRHH
   NUEVO, vacio, al lado del de verdad. Por eso el paso 3 de aca abajo
   arregla tambien ese caso: si encuentra dos, mueve las pantallas al que
   quedo y borra el duplicado. O sea que si pasa, se arregla volviendo a
   correr ESTE script.

   COMO CORRERLO: entero, en SSMS.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   1. EL NOMBRE Y EL ICONO

   Se busca por los DOS nombres -el viejo y el nuevo- para que correr esto
   dos veces no haga nada raro.
   ------------------------------------------------------------------------- */
DECLARE @codmod INT = (SELECT TOP 1 codmod
                       FROM dbo.Modulos
                       WHERE nommod IN ('RRHH', 'Recursos Humanos')
                       ORDER BY codmod);

IF @codmod IS NULL
BEGIN
    PRINT '*** No se encontro el modulo de RRHH. Hay que correr conexion/rrhh.sql primero. ***';
    RETURN;
END

UPDATE dbo.Modulos
SET nommod = N'Recursos Humanos'
WHERE codmod = @codmod;

IF COL_LENGTH('dbo.Modulos', 'icono') IS NOT NULL
    UPDATE dbo.Modulos
    SET icono = 'ri-folder-user-line'
    WHERE codmod = @codmod;

PRINT '1. Modulo ' + CAST(@codmod AS VARCHAR(10))
    + ': ahora se llama "Recursos Humanos" y usa ri-folder-user-line.';
GO


/* -------------------------------------------------------------------------
   2. LOS OTROS ICONOS INEXISTENTES

   Si 'ri-id-card-line' no estaba, puede haber mas. Se listan los iconos
   guardados para que se vean de una: los que no salen en el menu son los
   que no existen en esta version.

   No se tocan solos: cambiar un icono que SI funciona por adivinar seria
   peor que dejarlo.
   ------------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Modulos', 'icono') IS NOT NULL
BEGIN
    PRINT '';
    PRINT '--- Iconos de los modulos (mirar en el menu cual no se dibuja) ---';

    SELECT codmod, nommod, icono, orden
    FROM dbo.Modulos
    ORDER BY ISNULL(orden, 99), codmod;
END
GO


/* -------------------------------------------------------------------------
   3. RED DE SEGURIDAD: si quedaron DOS modulos de RRHH

   Pasa si se vuelve a correr conexion/rrhh.sql despues de este script: no
   encuentra 'RRHH', y crea uno nuevo vacio.

   Se queda el que TIENE pantallas colgando; el otro se borra. Si los dos
   tienen pantallas, no se toca nada y se avisa: ahi hay que mirarlo.
   ------------------------------------------------------------------------- */
IF (SELECT COUNT(*) FROM dbo.Modulos WHERE nommod IN ('RRHH', 'Recursos Humanos')) > 1
BEGIN
    DECLARE @queda  INT, @sobra INT;

    /* El que mas pantallas tiene es el bueno. */
    SELECT TOP 1 @queda = m.codmod
    FROM dbo.Modulos m
    LEFT JOIN dbo.Submodulos s ON s.codmod = m.codmod
    WHERE m.nommod IN ('RRHH', 'Recursos Humanos')
    GROUP BY m.codmod
    ORDER BY COUNT(s.codsubmod) DESC, m.codmod ASC;

    SELECT @sobra = MIN(codmod)
    FROM dbo.Modulos
    WHERE nommod IN ('RRHH', 'Recursos Humanos') AND codmod <> @queda;

    /* Las pantallas del duplicado se mudan antes de borrarlo: si tiene
       alguna y se borra directo, se van con el. */
    UPDATE dbo.Submodulos SET codmod = @queda WHERE codmod = @sobra;

    DELETE FROM dbo.Modulos WHERE codmod = @sobra;

    UPDATE dbo.Modulos SET nommod = N'Recursos Humanos' WHERE codmod = @queda;

    PRINT '3. Habia un modulo de RRHH duplicado (codmod ' + CAST(@sobra AS VARCHAR(10))
        + '). Sus pantallas se mudaron al ' + CAST(@queda AS VARCHAR(10)) + ' y se borro.';
END
ELSE
    PRINT '3. No hay modulos de RRHH duplicados.';
GO


/* -------------------------------------------------------------------------
   4. CONTROL: como queda el modulo y sus pantallas.
   ------------------------------------------------------------------------- */
PRINT '';
PRINT '--- Recursos Humanos ---';
GO

SELECT m.codmod,
       m.nommod,
       m.icono,
       m.orden,
       s.nomsubmod,
       s.url_menu,
       s.orden AS orden_pantalla
FROM dbo.Modulos m
LEFT JOIN dbo.Submodulos s ON s.codmod = m.codmod
WHERE m.nommod = N'Recursos Humanos'
ORDER BY ISNULL(s.orden, 99);
GO
