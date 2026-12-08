/* =========================================================================
   LA PANTALLA DE CONFIGURACION DEL SISTEMA

   Se corre en SSMS, sobre la base de la veterinaria. Es idempotente: se
   puede volver a correr cuantas veces se quiera, no duplica nada y no toca
   ningun valor ya cargado.

   QUE RESUELVE: dbo.Configuracion no tenia pantalla. Los datos de la
   veterinaria -nombre, RUC, direccion, telefono, ciudad, pie- y las claves
   de operacion -dias de aviso de vencimiento, politica de lote, moneda
   base, dias de consumo y de cobertura de la reposicion- solo se podian
   cambiar entrando a la base a mano. Mientras los datos de la veterinaria
   esten vacios, las recetas y los certificados salen con el encabezado
   casi vacio, y eso se descubre recien cuando alguien imprime el primero.

   Los archivos de la pantalla ya estan en su lugar:
     vistas/configuracion/index.php
     vistas/configuracion/funciones_configuracion.js
     controladores/configuracion.php
     modelos/Configuracion.php

   Este script hace las dos cosas que faltan: la entrada en el menu y los
   permisos del Administrador.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   1. LA ENTRADA EN EL MENU

   El modulo se busca por nombre y no por numero: el codmod de
   "Configuracion" no es el mismo en dos instalaciones, y un numero escrito
   a mano aca cuelga la pantalla de otro modulo.
   ------------------------------------------------------------------------- */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Configuracion'
                       ORDER BY codmod);

IF @codmod IS NULL
BEGIN
    PRINT 'ERROR: no existe el modulo "Configuracion" en dbo.Modulos.';
    PRINT 'Los modulos que hay son:';
    SELECT codmod, nommod FROM dbo.Modulos ORDER BY codmod;
END
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos
                   WHERE url_menu = '../configuracion/')
    BEGIN
        INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
        VALUES (@codmod, 'Configuracion del Sistema',
                'Datos de la veterinaria y claves de operacion',
                '../configuracion/');
        PRINT 'Submodulo creado.';
    END
    ELSE
        PRINT 'El submodulo ya estaba.';
END
GO

/* -------------------------------------------------------------------------
   2. LOS PERMISOS DEL ADMINISTRADOR

   Solo Administrador, a proposito: estas claves cambian de que lote sale la
   mercaderia, con que moneda se costea y que sale impreso en un certificado
   firmado.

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
IF EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../configuracion/')
    PRINT 'OK: la entrada esta en el menu. Entra por Configuracion > Configuracion del Sistema.';
ELSE
    PRINT 'ERROR: la entrada no se creo. Mira los avisos de arriba.';
GO

/* Que claves va a mostrar la pantalla, y cuales estan sin cargar. Las que
   dicen PONER_AQUI o estan vacias son las que hay que completar primero:
   son las que salen impresas. */
PRINT '--- lo que va a mostrar la pantalla ---';
SELECT clave,
       CASE WHEN valor IS NULL OR LTRIM(RTRIM(valor)) = '' OR valor = 'PONER_AQUI'
            THEN '*** SIN CARGAR ***' ELSE valor END AS valor
FROM dbo.Configuracion
ORDER BY CASE WHEN clave LIKE 'clinica_%' THEN 0 ELSE 1 END, clave;
GO
