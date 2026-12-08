select * from usuarios
update usuarios set contraseña='123'
/* ===========================================================================
   LA PANTALLA DE CENTROS DE COSTO

   Se corre en SSMS, sobre la base de la veterinaria. Es idempotente: se puede
   volver a correr cuantas veces se quiera, no duplica nada y no pisa ningun
   valor ya cargado.

   QUE RESUELVE
   El formulario de Compras tiene Centro de Costo como OBLIGATORIO y el combo
   sale vacio -"(no hay opciones cargadas)"-, asi que hoy no se puede guardar
   ninguna compra. La tabla dbo.centro_costo ya estaba nombrada en
   estados_por_tabla.sql, pero quedo sin filas y sin pantalla: vaciar_datos
   la vacia junto con el resto de los catalogos y despues no hay por donde
   volver a cargarla. Cada reseteo de datos mataba el modulo Compras.

   Los archivos de la pantalla ya estan en su lugar:
     vistas/centro_costo/index.php
     vistas/centro_costo/formulario_centro_costo.php
     vistas/centro_costo/funciones_centro_costo.js
     controladores/centro_costo.php
     modelos/CentroCosto.php

   Este script hace lo que falta del lado de la base: la tabla, los
   procedimientos, la configuracion de la grilla, la entrada en el menu, los
   permisos y cuatro centros para arrancar.

   SOBRE LOS PERMISOS DENTRO DE LOS PROCEDIMIENTOS
   Los SP de aca NO comprueban permisos por usuario, a diferencia de
   GuardarActualizarUnidadMedida y companhia. Es deliberado: ese patron fue el
   que dejo a Productos guardando en silencio sin guardar nada -@PuedeGuardar
   quedaba NULL, NULL = 1 da UNKNOWN, y ni el error ni el insert se disparaban-.
   Quien puede entrar a la pantalla ya lo decide dbo.PermisosRoles, que es
   donde se configura de verdad. @UsuarioID se recibe igual, para el sello de
   auditoria.

   Va con GO entre lotes: sin GO todo es un solo lote y un nombre inexistente
   impide que corra hasta lo que estaba bien.
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO


/* ---------------------------------------------------------------- 1
   LA TABLA.

   Si no existe se crea entera. Si existe, se le agregan SOLO las columnas que
   le falten, una por una: no se la recrea ni se toca lo que ya tenga.

   Los nombres NO son una eleccion: modelos/Catalogos.php lee
       'centros_costo' => tabla 'centro_costo',
                          id 'codigo_centro_costo',
                          texto 'nombre_centro_costo'
   Si se llamaran de otra forma, el combo de Compras seguiria vacio.
   ---------------------------------------------------------------------- */
IF OBJECT_ID('dbo.centro_costo') IS NULL
BEGIN
    CREATE TABLE dbo.centro_costo (
        codigo_centro_costo  INT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_centro_costo PRIMARY KEY,
        nombre_centro_costo  NVARCHAR(100) NOT NULL,
        descripcion          NVARCHAR(255) NULL,
        codesta              INT           NULL,
        fecha_alta           DATETIME2(7)  NULL,
        codusu               INT           NULL,
        fecha_modificacion   DATETIME2(7)  NULL,
        codusu_modificacion  INT           NULL,
        fecha_baja           DATETIME2(7)  NULL
    );
    PRINT '1. Tabla dbo.centro_costo creada.';
END
ELSE
BEGIN
    PRINT '1. dbo.centro_costo ya existia. Se completan las columnas que falten.';

    IF COL_LENGTH('dbo.centro_costo','descripcion')         IS NULL
        ALTER TABLE dbo.centro_costo ADD descripcion         NVARCHAR(255) NULL;
    IF COL_LENGTH('dbo.centro_costo','codesta')             IS NULL
        ALTER TABLE dbo.centro_costo ADD codesta             INT           NULL;
    IF COL_LENGTH('dbo.centro_costo','fecha_alta')          IS NULL
        ALTER TABLE dbo.centro_costo ADD fecha_alta          DATETIME2(7)  NULL;
    IF COL_LENGTH('dbo.centro_costo','codusu')              IS NULL
        ALTER TABLE dbo.centro_costo ADD codusu              INT           NULL;
    IF COL_LENGTH('dbo.centro_costo','fecha_modificacion')  IS NULL
        ALTER TABLE dbo.centro_costo ADD fecha_modificacion  DATETIME2(7)  NULL;
    IF COL_LENGTH('dbo.centro_costo','codusu_modificacion') IS NULL
        ALTER TABLE dbo.centro_costo ADD codusu_modificacion INT           NULL;
    IF COL_LENGTH('dbo.centro_costo','fecha_baja')          IS NULL
        ALTER TABLE dbo.centro_costo ADD fecha_baja          DATETIME2(7)  NULL;
END
GO

/* Las columnas nuevas recien existen para el compilador en un lote posterior:
   SQL Server resuelve los nombres de columna en tiempo de COMPILACION, asi que
   todo lo que las nombre tiene que ir despues de este GO. Por eso el script
   esta cortado como esta y no de otra forma. */


/* ---------------------------------------------------------------- 2
   NOMBRE UNICO, pero solo entre los vivos.

   Indice FILTRADO por fecha_baja IS NULL: dos centros dados de baja pueden
   haberse llamado igual sin que eso impida crear uno nuevo con ese nombre.
   Sin el filtro, un nombre quedaria quemado para siempre despues de la
   primera baja.
   ---------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'UQ_centro_costo_nombre_vivo'
                 AND object_id = OBJECT_ID('dbo.centro_costo'))
BEGIN
    /* Si ya hubiera repetidos cargados a mano, el indice no se puede crear.
       Se avisa en castellano en vez de dejar salir el error del motor. */
    IF EXISTS (SELECT 1 FROM dbo.centro_costo
               WHERE fecha_baja IS NULL
               GROUP BY nombre_centro_costo HAVING COUNT(*) > 1)
    BEGIN
        PRINT '2. OJO: hay centros activos con el nombre repetido. No se creo';
        PRINT '   el indice unico. Los repetidos son:';
        SELECT nombre_centro_costo, COUNT(*) AS cuantos
        FROM dbo.centro_costo WHERE fecha_baja IS NULL
        GROUP BY nombre_centro_costo HAVING COUNT(*) > 1;
    END
    ELSE
    BEGIN
        CREATE UNIQUE INDEX UQ_centro_costo_nombre_vivo
            ON dbo.centro_costo (nombre_centro_costo)
            WHERE fecha_baja IS NULL;
        PRINT '2. Indice unico de nombre creado.';
    END
END
ELSE
    PRINT '2. El indice unico ya estaba.';
GO


/* ---------------------------------------------------------------- 3
   LOS CUATRO CENTROS PARA ARRANCAR.

   Salen de como funciona la veterinaria, no de una plantilla: lo que se compra
   o se gasta cae en uno de estos cuatro lugares. Si alguno no sirve, se da de
   baja DESDE LA PANTALLA, que es justamente lo que este script viene a
   habilitar.

   6 = Activo, el mismo codigo de estado que usan los demas catalogos segun
   estados_por_tabla.sql.
   ---------------------------------------------------------------------- */
INSERT INTO dbo.centro_costo (nombre_centro_costo, descripcion, codesta, fecha_alta)
SELECT n.nombre, n.detalle, 6, SYSDATETIME()
FROM (VALUES
        (N'Clinica',        N'Consultorio, quirofano e internacion'),
        (N'Salon',          N'La tienda: alimento balanceado y accesorios'),
        (N'Peluqueria',     N'Bano, corte y estetica'),
        (N'Administracion', N'Lo que no es de ninguna de las tres')
     ) AS n(nombre, detalle)
WHERE NOT EXISTS (SELECT 1 FROM dbo.centro_costo c
                  WHERE c.nombre_centro_costo = n.nombre);

PRINT '3. Centros agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO


/* ---------------------------------------------------------------- 4
   LOS PROCEDIMIENTOS.

   Tres, los mismos que usa cualquier catalogo del sistema:
   buscar_centro_costo (abrir uno), GuardarActualizarCentroCosto (alta y
   edicion en uno solo) y EliminarCentroCosto (baja logica).
   ---------------------------------------------------------------------- */

CREATE OR ALTER PROCEDURE dbo.buscar_centro_costo
    @codigo_centro_costo INT
AS
BEGIN
    SET NOCOUNT ON;

    /* Los nombres de usuario salen por LEFT JOIN: un registro viejo puede
       tener codusu en NULL -o apuntar a un usuario borrado- y con INNER JOIN
       la fila entera desapareceria y el formulario se abriria vacio. */
    SELECT c.codigo_centro_costo,
           c.nombre_centro_costo,
           c.descripcion,
           c.codesta,
           e.nomesta,
           c.fecha_alta,
           ua.nomusu AS creado_por,
           c.fecha_modificacion,
           um.nomusu AS modificado_por,
           c.fecha_baja
    FROM dbo.centro_costo c
    LEFT JOIN dbo.estados  e  ON e.codesta = c.codesta
    LEFT JOIN dbo.Usuarios ua ON ua.codusu = c.codusu
    LEFT JOIN dbo.Usuarios um ON um.codusu = c.codusu_modificacion
    WHERE c.codigo_centro_costo = @codigo_centro_costo;
END
GO


CREATE OR ALTER PROCEDURE dbo.GuardarActualizarCentroCosto
    @UsuarioID           INT,
    @codigo_centro_costo INT           = NULL,
    @nombre_centro_costo NVARCHAR(100),
    @descripcion         NVARCHAR(255) = NULL,
    @codesta             INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombre_centro_costo = LTRIM(RTRIM(@nombre_centro_costo));

    IF @nombre_centro_costo = N''
    BEGIN
        RAISERROR('El centro de costo necesita un nombre.', 16, 1);
        RETURN;
    END

    /* El repetido se avisa ANTES de que salte el indice unico: el mensaje del
       motor habla de un indice, y el que lo lee quiere saber que ya existe. */
    IF EXISTS (SELECT 1 FROM dbo.centro_costo
               WHERE nombre_centro_costo = @nombre_centro_costo
                 AND fecha_baja IS NULL
                 AND (@codigo_centro_costo IS NULL
                      OR codigo_centro_costo <> @codigo_centro_costo))
    BEGIN
        RAISERROR('Ya hay un centro de costo activo con ese nombre.', 16, 1);
        RETURN;
    END

    IF @codigo_centro_costo IS NULL OR @codigo_centro_costo = 0
    BEGIN
        INSERT INTO dbo.centro_costo
            (nombre_centro_costo, descripcion, codesta, fecha_alta, codusu)
        VALUES
            (@nombre_centro_costo, NULLIF(@descripcion, N''),
             ISNULL(@codesta, 6), SYSDATETIME(), @UsuarioID);

        SELECT CAST(SCOPE_IDENTITY() AS INT) AS codigo_centro_costo;
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.centro_costo
                   WHERE codigo_centro_costo = @codigo_centro_costo)
    BEGIN
        RAISERROR('Ese centro de costo no existe.', 16, 1);
        RETURN;
    END

    UPDATE dbo.centro_costo
    SET nombre_centro_costo = @nombre_centro_costo,
        descripcion         = NULLIF(@descripcion, N''),
        codesta             = ISNULL(@codesta, codesta),
        fecha_modificacion  = SYSDATETIME(),
        codusu_modificacion = @UsuarioID
    WHERE codigo_centro_costo = @codigo_centro_costo;

    SELECT @codigo_centro_costo AS codigo_centro_costo;
END
GO


CREATE OR ALTER PROCEDURE dbo.EliminarCentroCosto
    @UsuarioID           INT,
    @codigo_centro_costo INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.centro_costo
                   WHERE codigo_centro_costo = @codigo_centro_costo)
    BEGIN
        RAISERROR('Ese centro de costo no existe.', 16, 1);
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM dbo.centro_costo
               WHERE codigo_centro_costo = @codigo_centro_costo
                 AND fecha_baja IS NOT NULL)
    BEGIN
        RAISERROR('Ese centro de costo ya estaba dado de baja.', 16, 1);
        RETURN;
    END

    /* LA BAJA ES LOGICA, y no es una preferencia de estilo: las compras ya
       cargadas guardan codigo_centro_costo. Borrar la fila dejaria esas
       compras apuntando a un centro que no existe, y el dia que alguien pida
       el gasto por centro esas compras no aparecerian en ningun lado.
       Con la baja, deja de ofrecerse en los documentos nuevos y los viejos
       siguen explicados. */
    UPDATE dbo.centro_costo
    SET fecha_baja          = SYSDATETIME(),
        codesta             = 7,              /* Inactivo */
        codusu_modificacion = @UsuarioID,
        fecha_modificacion  = SYSDATETIME()
    WHERE codigo_centro_costo = @codigo_centro_costo;
END
GO


/* ---------------------------------------------------------------- 5
   LA CONFIGURACION DE LA GRILLA.

   dbo.listar arma el SELECT leyendo dbo.tabla y dbo.campos. Sin filas ahi, la
   grilla sale vacia con el mensaje "The active result for the query contains
   no fields" -es lo que tenia muertas 18 de las 27 grillas el 2026-09-26-.

   Lo hace RegistrarTablaYCampos, que ya escribe `orden` como corresponde. El
   nombre del parametro se descubre en sys.parameters en vez de escribirlo a
   mano: si no coincide, la llamada falla y uno cree que la pantalla esta mal.
   ---------------------------------------------------------------------- */
IF OBJECT_ID('dbo.RegistrarTablaYCampos') IS NULL
BEGIN
    PRINT '5. No existe dbo.RegistrarTablaYCampos.';
    PRINT '   Configura la grilla desde Configuracion > Configuracion de Grillas.';
END
ELSE
BEGIN
    DECLARE @par SYSNAME, @llamada NVARCHAR(500);

    SELECT TOP 1 @par = name
    FROM sys.parameters
    WHERE object_id = OBJECT_ID('dbo.RegistrarTablaYCampos')
      AND is_output = 0
    ORDER BY parameter_id;

    IF @par IS NULL
        PRINT '5. RegistrarTablaYCampos no recibe parametros. Revisalo a mano.';
    ELSE
    BEGIN
        SET @llamada = N'EXEC dbo.RegistrarTablaYCampos ' + @par + N' = N''centro_costo'';';
        PRINT '5. Ejecutando: ' + @llamada;

        BEGIN TRY
            EXEC sp_executesql @llamada;
            PRINT '   Grilla configurada.';
        END TRY
        BEGIN CATCH
            PRINT '   No se pudo: ' + ERROR_MESSAGE();
            PRINT '   Configurala desde Configuracion > Configuracion de Grillas.';
        END CATCH
    END
END
GO


/* ---------------------------------------------------------------- 6
   LA ENTRADA EN EL MENU.

   Va en Contabilidad, al lado del Plan de Cuentas: el centro de costo es una
   dimension contable, aunque se elija al cargar una compra. Si manana se
   prefiere en Configuracion, se cambia el nombre del modulo de abajo.

   El modulo se busca POR NOMBRE y no por numero: el codmod no es el mismo en
   dos instalaciones, y un numero escrito a mano aca cuelga la pantalla de
   otro modulo.
   ---------------------------------------------------------------------- */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Contabilidad' ORDER BY codmod);

IF @codmod IS NULL
BEGIN
    PRINT '6. ERROR: no existe el modulo "Contabilidad". Los que hay son:';
    SELECT codmod, nommod FROM dbo.Modulos ORDER BY codmod;
END
ELSE IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../centro_costo/')
BEGIN
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (@codmod, 'Centros de Costo',
            'A que area se le carga cada compra y cada gasto',
            '../centro_costo/');
    PRINT '6. Submodulo creado.';
END
ELSE
    PRINT '6. El submodulo ya estaba.';
GO


/* ---------------------------------------------------------------- 7
   LOS PERMISOS DEL ADMINISTRADOR.

   Hace falta sembrar al menos el Ver: el menu solo muestra las pantallas sobre
   las que el rol tiene permiso, asi que sin esta fila la entrada no aparece
   aunque el submodulo exista.

   OJO con el filtro de url_menu. pantalla_motivos_ajuste.sql tiene este mismo
   bloque pero filtrando por '../configuracion/' -quedo de copiar y pegar-, asi
   que volvio a dar permisos sobre Configuracion y Motivos de Ajuste nunca
   aparecio en el menu. Aca el filtro es el de esta pantalla.
   ---------------------------------------------------------------------- */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL
                          ORDER BY codrol);

IF @rol_admin IS NULL
    PRINT '7. ERROR: no existe el rol Administrador; no hay a quien darle permiso.';
ELSE
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
    FROM dbo.Submodulos s
    CROSS JOIN dbo.Permisos p
    WHERE s.url_menu = '../centro_costo/'
      AND p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
      AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                      WHERE pr.codrol = @rol_admin
                        AND pr.codsubmod = s.codsubmod
                        AND pr.codper = p.codper);

    PRINT '7. Permisos del Administrador agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
END
GO


/* ---------------------------------------------------------------- 8
   COMPROBACION. Esto es lo que hay que mirar al terminar.
   ---------------------------------------------------------------------- */
PRINT '';
PRINT '--- los centros cargados ---';
SELECT codigo_centro_costo AS codigo,
       nombre_centro_costo AS nombre,
       descripcion,
       CASE WHEN fecha_baja IS NULL THEN 'activo' ELSE 'dado de baja' END AS estado
FROM dbo.centro_costo
ORDER BY CASE WHEN fecha_baja IS NULL THEN 0 ELSE 1 END, nombre_centro_costo;

PRINT '--- la grilla ---';
SELECT COUNT(*) AS filas_en_campos,
       SUM(CASE WHEN c.orden = 1 THEN 1 ELSE 0 END) AS con_orden_1,
       SUM(CASE WHEN ISNULL(c.camposjoin,'null') <> 'null' THEN 1 ELSE 0 END) AS con_camposjoin
FROM dbo.campos c
JOIN dbo.tabla t ON t.codtab = c.codtab
WHERE t.nomtab = 'centro_costo';
GO

PRINT '';
PRINT 'Listo. Recarga el sistema.';
PRINT '  - Contabilidad > Centros de Costo tiene que estar en el menu.';
PRINT '  - El combo Centro de Costo de Compras tiene que ofrecer los cuatro.';
PRINT 'Si la grilla sale vacia, mira el conteo "la grilla" de arriba: tiene que';
PRINT 'haber exactamente una fila con orden=1 y una con camposjoin.';
GO
