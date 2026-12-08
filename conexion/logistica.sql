/* =========================================================================
   logistica.sql   -   2026-09-22

   Un modulo nuevo en el menu, al mismo nivel que Compras o Jurisdicciones:
   LOGISTICA. Ahi va Stock, que hasta ahora colgaba de Productos.

   Mover un submodulo es cambiarle el codmod: los permisos siguen siendo los
   mismos (viven en PermisosRoles, contra el submodulo, no contra el modulo),
   asi que nadie gana ni pierde acceso por esto.

   El menu lo arma modelos/Menu.php agrupando por nommod, y solo muestra lo
   que el rol tiene con permiso 'Ver' (codper = 1). Si Logistica no aparece
   despues de correr esto, es que al rol le falta ese permiso.

   Es idempotente.
   Va por SSMS.
   ========================================================================= */

SET NOCOUNT ON;
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Modulos WHERE nommod = 'Logistica')
BEGIN
    INSERT INTO dbo.Modulos (nommod, descripcion)
    VALUES ('Logistica', 'Movimiento y control de mercaderia: stock, depositos y lotes');
    PRINT 'Modulo Logistica creado.';
END
GO

DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos WHERE nommod = 'Logistica' ORDER BY codmod);

/* Stock pasa de Productos a Logistica. */
UPDATE dbo.Submodulos SET codmod = @codmod WHERE nomsubmod = 'Stock' AND codmod <> @codmod;

/* Si el dia de manana queres llevar tambien estos a Logistica, sacales el
   comentario. Recepcion de Mercaderias esta hoy dentro de Compras a
   proposito: se genera desde la orden de compra.

   UPDATE dbo.Submodulos SET codmod = @codmod WHERE nomsubmod IN ('Recepcion de Mercaderias', 'Almacenes', 'Lotes');
*/

PRINT 'Menu al dia.';
GO

/* --- como quedo --- */
SELECT m.codmod, m.nommod, s.codsubmod, s.nomsubmod, s.url_menu
FROM dbo.Submodulos s
JOIN dbo.Modulos m ON m.codmod = s.codmod
ORDER BY m.codmod, s.codsubmod;
GO

/* Quien ve Logistica hoy (rol con permiso Ver sobre Stock). */
SELECT r.codrol, r.nomrol, s.nomsubmod
FROM dbo.PermisosRoles pr
JOIN dbo.Roles r      ON r.codrol = pr.codrol
JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
JOIN dbo.Permisos p   ON p.codper = pr.codper
WHERE s.nomsubmod = 'Stock' AND pr.estado = 'SI' AND p.nomper = 'Ver';
GO
