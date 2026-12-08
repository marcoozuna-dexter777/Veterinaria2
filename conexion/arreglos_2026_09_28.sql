/* =========================================================================
   arreglos_2026_09_28.sql

   DOS COSAS QUE LA REVISION ENCONTRO. Es un script chico a proposito: no hace
   falta volver a correr internacion.sql entero.

   Se puede correr cuando sea, y cuantas veces haga falta.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. dbo.resumen_internacion NO SE CREO

   internacion.sql entro completo menos este lote. La version original tenia
   un EXISTS ADENTRO de un SUM:

       SUM(CASE WHEN ... AND NOT EXISTS (SELECT ...) THEN 1 ELSE 0 END)

   y SQL Server no lo acepta: "No se puede realizar una funcion de agregado en
   una expresion que contiene un agregado o una subconsulta" (error 130).

   POR QUE NO SE VIO ANTES: no es un error de SINTAXIS, asi que SET PARSEONLY
   -que es con lo que se revisan estos scripts- lo deja pasar. Aparece recien
   al CREAR el procedimiento. Y como SSMS sigue despues de un error, el script
   termino y el bloque de comprobacion del final fue el que aviso.

   La forma correcta es resolver el EXISTS ANTES de agregar, en una derivada:
   cada internacion sale de la CTE con un 1 o un 0, y el SUM suma numeros.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.resumen_internacion
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH base AS (
        SELECT i.estado,
               i.fecha_egreso,
               CASE WHEN EXISTS (SELECT 1 FROM dbo.Internaciones_Evolucion ev
                                 WHERE ev.codigo_internacion = i.codigo_internacion
                                   AND ev.fecha_baja IS NULL
                                   AND ev.fecha_hora >= DATEADD(HOUR, -12, GETDATE()))
                    THEN 1 ELSE 0 END AS tiene_control
        FROM dbo.Internaciones i
        WHERE i.fecha_baja IS NULL
    )
    SELECT SUM(CASE WHEN estado = 'INTERNADO' THEN 1 ELSE 0 END) AS internados_ahora,
           SUM(CASE WHEN estado = 'INTERNADO' AND tiene_control = 0
                    THEN 1 ELSE 0 END) AS sin_control_en_12_horas,
           SUM(CASE WHEN estado <> 'INTERNADO'
                     AND CAST(fecha_egreso AS DATE) = CAST(GETDATE() AS DATE)
                    THEN 1 ELSE 0 END) AS egresos_de_hoy
    FROM base;
END;
GO


/* =========================================================================
   2. DOS ENTRADAS DEL MENU APUNTAN A CARPETAS QUE NO EXISTEN

   El modulo Clinica quedo con:

       Historia Clinica   ->  ../historia_clinica/   (no existe)
       Agenda de Turnos   ->  ../agenda/             (no existe)

   Las pantallas estan, pero con otro nombre de carpeta: vistas/atenciones/ y
   vistas/turnos/. Asi como esta, las dos entradas del menu dan 404.

   Se corrige la URL, no se renombran las carpetas: el nombre de la carpeta
   coincide con el del controlador y el del modelo, y cambiarlo obligaria a
   tocar tres archivos mas para no ganar nada.
   ========================================================================= */
UPDATE dbo.Submodulos
SET url_menu = '../atenciones/'
WHERE codmod = 8 AND url_menu = '../historia_clinica/';

IF @@ROWCOUNT > 0 PRINT 'Menu: Historia Clinica ahora apunta a ../atenciones/';
GO

UPDATE dbo.Submodulos
SET url_menu = '../turnos/'
WHERE codmod = 8 AND url_menu = '../agenda/';

IF @@ROWCOUNT > 0 PRINT 'Menu: Agenda de Turnos ahora apunta a ../turnos/';
GO


/* =========================================================================
   3. COMPROBACION
   ========================================================================= */
IF OBJECT_ID('dbo.resumen_internacion') IS NULL
    THROW 50001, N'dbo.resumen_internacion sigue sin crearse: mira el error del lote 1.', 1;

IF EXISTS (SELECT 1 FROM dbo.Submodulos
           WHERE url_menu IN ('../historia_clinica/', '../agenda/'))
    THROW 50001, N'El menu sigue apuntando a una carpeta que no existe.', 1;

PRINT 'Arreglos al dia: resumen_internacion creado y el menu de Clinica corregido.';
GO

PRINT '--- como quedo el modulo Clinica ---';
SELECT nomsubmod, url_menu FROM dbo.Submodulos WHERE codmod = 8 ORDER BY codsubmod;
GO


/* =========================================================================
   4. LO QUE LA REVISION ENCONTRO Y NO SE TOCA

   - dbo.Aprobaciones_Solicitud (de aprobaciones.sql) no existe, pero
     aprobaciones2.sql esta completo: ese primer script quedo reemplazado por
     el segundo. No hay que correrlo.

   - restaurar_coddep.sql figura como no ejecutado porque devuelve la columna
     Compras.coddep, que quitar_deposito.sql saco a proposito. Correrlo seria
     deshacer esa decision.

   - "Eliminar Usuario" y "Crear Producto" tienen la URL vacia en el menu.
     Vienen de antes y no son de ningun modulo de los que se armaron; hay que
     decidir si son pantallas que faltan o entradas que sobran.
   ========================================================================= */
