/* =========================================================================
   LA PANTALLA DE MOTIVOS DE AJUSTE

   Se corre en SSMS, sobre la base de la veterinaria. Es idempotente: se
   puede volver a correr cuantas veces se quiera, no duplica nada y no toca
   ningun valor ya cargado.

   QUE RESUELVE: dbo.Motivos_Ajuste no tenia pantalla. Vino sembrada con
   siete motivos (vencimiento, rotura, robo o perdida, uso interno,
   donacion, error de carga, sobrante de conteo) y agregar uno nuevo
   obligaba a entrar a la base a mano.

   El motivo es lo que hace que un ajuste de inventario se pueda explicar
   despues: sin el no se contesta "cuanto perdimos por vencimiento este
   ano", que es la razon por la que se pide.

   Los archivos de la pantalla ya estan en su lugar:
     vistas/motivos_ajuste/index.php
     vistas/motivos_ajuste/funciones_motivos.js
     controladores/motivos_ajuste.php
     modelos/MotivosAjuste.php

   Este script hace las dos cosas que faltan: la entrada en el menu y los
   permisos del Administrador.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   1. LA ENTRADA EN EL MENU

   Va en el modulo Productos, con los demas catalogos (marcas, unidades,
   almacenes, tipos de producto): es lo que se busca cuando se quiere
   agregar un motivo.

   El modulo se busca por nombre y no por numero: el codmod no es el mismo
   en dos instalaciones, y un numero escrito a mano aca cuelga la pantalla
   de otro modulo.
   ------------------------------------------------------------------------- */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Productos'
                       ORDER BY codmod);

IF @codmod IS NULL
BEGIN
    PRINT 'ERROR: no existe el modulo "Productos" en dbo.Modulos.';
    PRINT 'Los modulos que hay son:';
    SELECT codmod, nommod FROM dbo.Modulos ORDER BY codmod;
END
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos
                   WHERE url_menu = '../motivos_ajuste/')
    BEGIN
        INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
        VALUES (@codmod, 'Motivos de Ajuste',
                'Por que se ajusta el stock en un inventario',
                '../motivos_ajuste/');
        PRINT 'Submodulo creado.';
    END
    ELSE
        PRINT 'El submodulo ya estaba.';
END
GO

/* -------------------------------------------------------------------------
   2. LOS PERMISOS DEL ADMINISTRADOR

   Administrador y Empleado: es un catalogo de operacion, lo usa quien hace
   el conteo. No cambia saldos por si mismo.

   Hace falta sembrar al menos el Ver: el menu solo muestra las pantallas
   sobre las que el rol tiene permiso, asi que sin esta fila la entrada no
   aparece aunque el submodulo exista.
   ------------------------------------------------------------------------- */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL
                          ORDER BY codrol);

IF @rol_admin IS NULL
    PRINT 'ERROR: no existe el rol Administrador; no hay a quien darle el permiso.';
ELSE
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
    FROM dbo.Submodulos s
    CROSS JOIN dbo.Permisos p
    WHERE s.url_menu = '../configuracion/'
      AND p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
      AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                      WHERE pr.codrol = @rol_admin
                        AND pr.codsubmod = s.codsubmod
                        AND pr.codper = p.codper);

    PRINT 'Permisos del Administrador agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
END
GO

/* -------------------------------------------------------------------------
   3. COMPROBACION
   ------------------------------------------------------------------------- */
IF EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../motivos_ajuste/')
    PRINT 'OK: la entrada esta en el menu. Entra por Productos > Motivos de Ajuste.';
ELSE
    PRINT 'ERROR: la entrada no se creo. Mira los avisos de arriba.';
GO

PRINT '--- los motivos cargados ---';
SELECT codigo_motivo, nombre_motivo, tipo,
       CASE WHEN fecha_baja IS NULL THEN 'activo' ELSE 'dado de baja' END AS estado,
       (SELECT COUNT(*) FROM dbo.Movimientos_Stock ms
        WHERE ms.codigo_motivo = m.codigo_motivo) AS usos
FROM dbo.Motivos_Ajuste m
ORDER BY CASE WHEN fecha_baja IS NULL THEN 0 ELSE 1 END, nombre_motivo;
GO
