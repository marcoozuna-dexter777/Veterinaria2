/* =========================================================================
   LIMPIAR LOS DOS ITEMS DE MENU SIN PANTALLA
   -------------------------------------------------------------------------
   Ejecutar entero en SSMS. Es corto.

   =========================================================================
   QUE PASO
   =========================================================================
   En el script anterior puse:

       UPDATE dbo.Submodulos SET url_menu = '../productos/'
       WHERE  url_menu = '#' AND nomsubmod LIKE '%Producto%';

   Y no actualizo nada. El motivo: en la base esos items tienen url_menu en
   NULL, no en '#'. El '#' lo pone el PHP al dibujar el menu:

       "url" => $row["url_menu"] ?? "#"        (vistas/html/menu.php)

   O sea que me guie por lo que se ve en pantalla en vez de por lo que hay en
   la tabla. En SQL, NULL no es igual a nada -ni siquiera a NULL-, asi que el
   WHERE nunca dio verdadero.

   Resultado: el grupo Productos quedo con DOS items para lo mismo,
   "Crear Producto" (muerto) y "Productos" (el nuevo, que anda).

   =========================================================================
   QUE HACE ESTE SCRIPT
   =========================================================================
   1. Saca "Crear Producto". No lo apunta a ../productos/ porque entonces
      habria dos entradas distintas que llevan al mismo lugar, y el usuario
      no tiene forma de saber en que se diferencian. Una pantalla, un item.

   2. Deja "Registrar Venta" como esta, pero explicito.
      NO hay modulo de ventas en disco -no existe vistas/ventas/-, asi que no
      hay a donde apuntarlo. Borrarlo tambien seria una opcion; lo dejo
      porque es lo unico que documenta que esa pantalla esta pendiente. Si
      preferis que desaparezca del menu hasta que exista, descomenta el paso
      3 del final.
   ========================================================================= */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO

BEGIN TRY
BEGIN TRANSACTION;

/* Antes de borrar, mostrar que se va a borrar. */
PRINT 'Items de menu sin pantalla (url_menu en NULL o vacio):';

SELECT m.nommod AS modulo, s.codsubmod, s.nomsubmod, s.url_menu
FROM   dbo.Submodulos s
JOIN   dbo.Modulos m ON m.codmod = s.codmod
WHERE  s.url_menu IS NULL OR LTRIM(RTRIM(s.url_menu)) IN ('', '#');


/* -------------------------------------------------------------------------
   PASO 1 - Los permisos primero

   PermisosRoles apunta a Submodulos. Si se borra el submodulo antes, la
   clave foranea lo impide -o peor, si no hubiera clave foranea, quedarian
   filas de permiso apuntando a un item que ya no existe.
   ------------------------------------------------------------------------- */
DELETE pr
FROM   dbo.PermisosRoles pr
JOIN   dbo.Submodulos s ON s.codsubmod = pr.codsubmod
WHERE  (s.url_menu IS NULL OR LTRIM(RTRIM(s.url_menu)) IN ('', '#'))
  AND  s.nomsubmod LIKE '%Producto%';

PRINT 'Permisos borrados: ' + CAST(@@ROWCOUNT AS VARCHAR(10));


/* -------------------------------------------------------------------------
   PASO 2 - El item duplicado

   Solo el de Productos. Se identifica por tener url vacia Y nombrar
   Producto, para no llevarse por delante "Registrar Venta".
   ------------------------------------------------------------------------- */
DELETE FROM dbo.Submodulos
WHERE  (url_menu IS NULL OR LTRIM(RTRIM(url_menu)) IN ('', '#'))
  AND  nomsubmod LIKE '%Producto%';

PRINT 'Items borrados: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

COMMIT TRANSACTION;
PRINT '';
PRINT 'Listo. Recarga cualquier pantalla.';

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT 'NO SE TOCO NADA: ' + ERROR_MESSAGE();
END CATCH;
GO


/* =========================================================================
   VERIFICACION - el menu completo, como lo ve tu usuario
   Cambia el 4 por tu codusu si hace falta.
   ========================================================================= */
SELECT DISTINCT
       m.nommod   AS modulo,
       s.nomsubmod AS item,
       ISNULL(s.url_menu, '(sin pantalla)') AS url
FROM   dbo.Modulos m
JOIN   dbo.Submodulos s     ON s.codmod     = m.codmod
JOIN   dbo.PermisosRoles pr ON pr.codsubmod = s.codsubmod
JOIN   dbo.UsuariosRoles ur ON ur.codrol    = pr.codrol
WHERE  ur.codusu = 4 AND pr.estado = 'SI' AND pr.codper = 1
ORDER  BY m.nommod, s.nomsubmod;


/* =========================================================================
   PASO 3 (OPCIONAL) - Sacar tambien "Registrar Venta"

   Solo si preferis que el menu muestre unicamente lo que existe.

DELETE pr FROM dbo.PermisosRoles pr
JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
WHERE (s.url_menu IS NULL OR LTRIM(RTRIM(s.url_menu)) IN ('', '#'));

DELETE FROM dbo.Submodulos
WHERE (url_menu IS NULL OR LTRIM(RTRIM(url_menu)) IN ('', '#'));
   ========================================================================= */
