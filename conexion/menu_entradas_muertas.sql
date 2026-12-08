/* ===========================================================================
   ENTRADAS DE MENU QUE NO LLEVAN A NINGUNA PARTE
   Medido el 2026-11-01 en C:\xampp\htdocs\Veterinaria2

   El menu sale de dbo.Submodulos, y vistas/html/menu.php hacia
   url_menu ?? "#": un submodulo sin url_menu salia igual en el menu
   apuntando a "#". Se podia hacer clic y no pasaba nada.

   Hay DOS asi:

     codsubmod 4  - modulo 2 (Productos) - "Crear Producto"    - url_menu NULL
     codsubmod 3  - modulo 1 (Usuarios)  - "Eliminar Usuario"  - url_menu NULL

   Las dos son restos: crear un producto es el boton "Nuevo" de adentro de la
   pantalla de Productos, y eliminar un usuario es el "Dar de baja" del modal
   de Usuarios. No son pantallas y nunca lo fueron.

   ---------------------------------------------------------------------------
   ESTE SCRIPT NO HACE FALTA PARA QUE DESAPAREZCAN DEL MENU.

   Ya se arreglo del lado del codigo: vistas/html/menu.php ahora saltea
   cualquier submodulo sin url_menu, asi que las dos entradas ya no se
   dibujan, y si manana alguien agrega otro submodulo y se olvida la url,
   tampoco va a aparecer una entrada muerta.

   Esto es para sacar las filas de la base, que es optativo. Correlo si
   querés que no queden dando vueltas en la pantalla de permisos, donde
   alguien podria encontrarlas y preguntarse que son.
   ---------------------------------------------------------------------------

   COMO CORRERLO: lote por lote, mirando el resultado de cada uno. El lote 1
   es solo para mirar y no cambia nada.
   =========================================================================== */


/* ===========================================================================
   LOTE 1  -  MIRAR, SIN CAMBIAR NADA
   Corré esto primero. Tiene que devolver exactamente las dos filas de arriba.
   Si devuelve alguna mas, PARÁ y mirala antes de seguir: el lote 2 borra lo
   que este lote lista.
   =========================================================================== */
SELECT  s.codsubmod,
        s.codmod,
        m.nommod,
        s.nomsubmod,
        s.url_menu,
        permisos_rol     = (SELECT COUNT(*) FROM dbo.PermisosRoles    pr WHERE pr.codsubmod = s.codsubmod),
        permisos_usuario = (SELECT COUNT(*) FROM dbo.PermisosUsuarios pu WHERE pu.codsubmod = s.codsubmod)
  FROM  dbo.Submodulos s
  JOIN  dbo.Modulos    m ON m.codmod = s.codmod
 WHERE  s.url_menu IS NULL
    OR  LTRIM(RTRIM(s.url_menu)) = ''
    OR  LTRIM(RTRIM(s.url_menu)) = '#'
 ORDER BY m.nommod, s.nomsubmod;
GO


/* ===========================================================================
   LOTE 2  -  SACAR "Crear Producto"  (codsubmod 4)
   Esto es lo que pediste.

   Hay que borrar primero los permisos: dbo.PermisosRoles y
   dbo.PermisosUsuarios apuntan a Submodulos con NO_ACTION, asi que un DELETE
   directo sobre Submodulos falla mientras existan.

   EL WHERE PIDE QUE url_menu ESTE VACIA. No es decoracion: es lo que hace
   imposible que este script borre por error una pantalla de verdad. Si
   alguien alguna vez le pone una url al submodulo 4, este lote no hace nada.
   =========================================================================== */
BEGIN TRANSACTION;

    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos
                    WHERE codsubmod = 4
                      AND (url_menu IS NULL OR LTRIM(RTRIM(url_menu)) IN ('', '#')))
    BEGIN
        PRINT 'LOTE 2: no se toco nada. El submodulo 4 no existe o ya tiene una url_menu.';
    END
    ELSE
    BEGIN
        DELETE FROM dbo.PermisosUsuarios WHERE codsubmod = 4;
        PRINT 'LOTE 2: permisos de usuario borrados: ' + CAST(@@ROWCOUNT AS varchar(10));

        DELETE FROM dbo.PermisosRoles    WHERE codsubmod = 4;
        PRINT 'LOTE 2: permisos de rol borrados: '     + CAST(@@ROWCOUNT AS varchar(10));

        DELETE FROM dbo.Submodulos       WHERE codsubmod = 4;
        PRINT 'LOTE 2: submodulos borrados: '          + CAST(@@ROWCOUNT AS varchar(10));
    END

COMMIT;
GO


/* ===========================================================================
   LOTE 3  -  SACAR "Eliminar Usuario"  (codsubmod 3)   -   OPTATIVO

   No lo pediste; apareció midiendo lo otro. Es el mismo caso exacto: entrada
   sin url en el modulo Usuarios. Del menu ya no se ve.

   Si no lo querés tocar, no corras este lote y no pasa nada.
   =========================================================================== */
BEGIN TRANSACTION;

    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos
                    WHERE codsubmod = 3
                      AND (url_menu IS NULL OR LTRIM(RTRIM(url_menu)) IN ('', '#')))
    BEGIN
        PRINT 'LOTE 3: no se toco nada. El submodulo 3 no existe o ya tiene una url_menu.';
    END
    ELSE
    BEGIN
        DELETE FROM dbo.PermisosUsuarios WHERE codsubmod = 3;
        PRINT 'LOTE 3: permisos de usuario borrados: ' + CAST(@@ROWCOUNT AS varchar(10));

        DELETE FROM dbo.PermisosRoles    WHERE codsubmod = 3;
        PRINT 'LOTE 3: permisos de rol borrados: '     + CAST(@@ROWCOUNT AS varchar(10));

        DELETE FROM dbo.Submodulos       WHERE codsubmod = 3;
        PRINT 'LOTE 3: submodulos borrados: '          + CAST(@@ROWCOUNT AS varchar(10));
    END

COMMIT;
GO


/* ===========================================================================
   LOTE 4  -  EL PROBLEMA AL REVES: UNA PANTALLA QUE EL MENU NO ALCANZA
   OPTATIVO, y es una decision tuya.

   "Motivos de Ajuste" (codsubmod 1047, modulo 2, url ../motivos_ajuste/) SI
   es una pantalla de verdad y SI tiene su url, pero NO APARECE EN EL MENU,
   porque no tiene ni una fila en dbo.PermisosRoles. La consulta del menu
   exige un permiso con estado 'SI' y codper = 1, asi que sin eso la pantalla
   existe y no hay forma de llegar.

   Este lote le da los cuatro permisos al rol Administrador (codrol 1), que es
   el mismo criterio que usan los otros submodulos del modulo Productos.

   DECIDILO VOS: si esa pantalla tiene que estar escondida a proposito, no
   corras este lote.
   =========================================================================== */
IF COLUMNPROPERTY(OBJECT_ID('dbo.PermisosRoles'), 'codperrol', 'IsIdentity') = 1
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT 1, 1047, p.codper, 'SI'
      FROM (VALUES (1), (2), (3), (4)) AS p(codper)
     WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles x
                        WHERE x.codrol = 1 AND x.codsubmod = 1047 AND x.codper = p.codper);

    PRINT 'LOTE 4: permisos agregados: ' + CAST(@@ROWCOUNT AS varchar(10));
END
ELSE
BEGIN
    /* Si codperrol no es IDENTITY hay que darle un valor a mano, y eso
       depende de como esté numerada la tabla. Mejor no adivinarlo. */
    PRINT 'LOTE 4: NO se corrio. dbo.PermisosRoles.codperrol no es IDENTITY: avisame y lo adapto.';
END
GO


/* ===========================================================================
   LOTE 5  -  COMPROBAR
   Despues de correr lo que hayas elegido, esto tiene que dar cero filas con
   url vacia. Y la ultima consulta lista las pantallas que SI tienen url pero
   NO tienen permiso de Ver para ningun rol: son las que existen y no se
   pueden alcanzar desde el menu.
   =========================================================================== */
SELECT  'entradas sin destino que quedan' AS que, COUNT(*) AS cuantas
  FROM  dbo.Submodulos
 WHERE  url_menu IS NULL OR LTRIM(RTRIM(url_menu)) IN ('', '#');

SELECT  s.codsubmod, m.nommod, s.nomsubmod, s.url_menu
  FROM  dbo.Submodulos s
  JOIN  dbo.Modulos    m ON m.codmod = s.codmod
 WHERE  (s.url_menu IS NOT NULL AND LTRIM(RTRIM(s.url_menu)) NOT IN ('', '#'))
   AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                     WHERE pr.codsubmod = s.codsubmod
                       AND pr.codper = 1
                       AND pr.estado = 'SI')
 ORDER BY m.nommod, s.nomsubmod;
GO
