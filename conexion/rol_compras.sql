/* =========================================================================
   rol_compras.sql   -   2026-09-20

   El rol "Compras": quien puede convertir una solicitud aprobada en orden.

   POR QUE UN ROL Y NO UN USUARIO

   Igual que los niveles de aprobacion, esto se ata a un ROL y no a una
   persona: el dia que el comprador se va de vacaciones o cambia de puesto,
   se le da el rol a otro y listo, sin tocar codigo ni datos.

   QUE NO HACE ESTE SCRIPT

   No crea ningun usuario. Las contraseñas de dbo.Usuarios se guardan en
   TEXTO PLANO (ver el aviso del final), asi que no corresponde que una
   contraseña quede escrita en un archivo del proyecto. El usuario se da de
   alta desde la pantalla Usuarios y se le asigna este rol desde Roles de
   Usuarios; al final hay una consulta para verificar que quedo bien.

   Es idempotente.
   Va por SSMS: el usuario de la aplicacion no tiene permiso de ALTER.
   ========================================================================= */

SET NOCOUNT ON;

/* ---------------------------------------------------------------------
   1. El rol.
   --------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM dbo.Roles WHERE nomrol = 'Compras')
BEGIN
    INSERT INTO dbo.Roles (nomrol, descripcion, codesta)
    VALUES ('Compras',
            'Departamento de compras: convierte las solicitudes aprobadas en ordenes de compra, elige proveedor y precios',
            (SELECT TOP 1 codesta FROM dbo.Roles WHERE nomrol = 'Jefe de Area'));
    PRINT 'Rol Compras creado.';
END
ELSE
    PRINT 'El rol Compras ya existia.';

DECLARE @codrol_compras INT = (SELECT TOP 1 codrol FROM dbo.Roles WHERE nomrol = 'Compras' ORDER BY codrol);

/* ---------------------------------------------------------------------
   2. Sus permisos.

   codsubmod  9 = Compras
   codsubmod 20 = Solicitud de Compra

   Sobre Compras: Ver, Guardar y Actualizar. NO Eliminar: una orden emitida
   se anula, no se borra, y el borrado sigue siendo del Administrador.

   Sobre Solicitud de Compra: solo Ver. El comprador necesita abrir la
   solicitud para generar la orden, pero no tiene por que editarla -y
   ademas, una vez APROBADA el procedimiento ya no deja-.
   --------------------------------------------------------------------- */
;WITH permisos_compras(codsubmod, codper) AS (
    SELECT  9, 1 UNION ALL   -- Compras / Ver
    SELECT  9, 2 UNION ALL   -- Compras / Guardar
    SELECT  9, 3 UNION ALL   -- Compras / Actualizar
    SELECT 20, 1             -- Solicitud de Compra / Ver
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT @codrol_compras, p.codsubmod, p.codper, 'SI'
FROM   permisos_compras p
WHERE  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                   WHERE pr.codrol = @codrol_compras
                     AND pr.codsubmod = p.codsubmod
                     AND pr.codper = p.codper);

PRINT 'Permisos del rol Compras al dia.';

/* ---------------------------------------------------------------------
   3. Que la regla la haga cumplir el MOTOR.

   Hasta ahora GuardarActualizarCompra solo miraba el permiso 'Guardar', y
   ese permiso se evalua SIN mirar la pantalla: el MAX(CASE WHEN nomper...)
   recorre TODOS los PermisosRoles del usuario, asi que alcanza con tener
   Guardar en cualquier submodulo. O sea que hoy cualquiera con Guardar en
   algo puede crear una orden de compra.

   Eso no se cambia aca -tocarlo afecta a todos los modulos y merece su
   propia vuelta-. Lo que SI se agrega es la regla nueva: si la orden viene
   de una solicitud (@codigo_solicitud no es NULL), quien la crea tiene que
   tener el rol Compras. Se comprueba aca y no solo escondiendo el boton,
   porque el endpoint se puede llamar a mano.
   --------------------------------------------------------------------- */
GO

ALTER PROCEDURE [dbo].[GuardarActualizarCompra]
    @UsuarioID              INT,
    @CodigoCompra           INT = NULL,
    @fecha                  DATE,
    @codprov                INT,
    @codigo_almacen         INT,
    @codesta                INT = NULL,     -- se ignora: lo maneja el circuito
    @codigo_tipo_de_monedas INT,
    @codigo_centro_costo    INT,
    @codigo_solicitud       INT = NULL      -- de que SC salio; NULL = compra suelta
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @PuedeGuardar BIT = 0, @PuedeActualizar BIT = 0;

    SELECT
        @PuedeGuardar    = MAX(CASE WHEN p.nomper = 'Guardar'    THEN 1 ELSE 0 END),
        @PuedeActualizar = MAX(CASE WHEN p.nomper = 'Actualizar' THEN 1 ELSE 0 END)
    FROM Usuarios u
    LEFT JOIN UsuariosRoles ur ON u.codusu = ur.codusu
    LEFT JOIN PermisosRoles pr ON ur.codrol = pr.codrol
    LEFT JOIN Permisos p       ON pr.codper = p.codper
    WHERE u.codusu = @UsuarioID;

    IF (@CodigoCompra IS NOT NULL AND @PuedeActualizar = 0)
    BEGIN RAISERROR ('No tienes permiso para actualizar.', 16, 1); RETURN; END

    IF (@CodigoCompra IS NULL AND @PuedeGuardar = 0)
    BEGIN RAISERROR ('No tienes permiso para guardar.', 16, 1); RETURN; END

    IF (@CodigoCompra IS NOT NULL)
    BEGIN
        IF EXISTS (SELECT 1 FROM Compras
                   WHERE codigo_compras = @CodigoCompra
                     AND estado_aprobacion IN ('EN_APROBACION','APROBADA'))
        BEGIN
            RAISERROR ('Esa compra esta en el circuito de aprobacion y no se puede editar.', 16, 1);
            RETURN;
        END

        UPDATE Compras
        SET fecha = @fecha, codprov = @codprov, codigo_almacen = @codigo_almacen,
            codigo_tipo_de_monedas = @codigo_tipo_de_monedas,
            codigo_centro_costo = @codigo_centro_costo,
            usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
        WHERE codigo_compras = @CodigoCompra;

        IF @@ROWCOUNT = 0
        BEGIN RAISERROR ('La compra %d no existe.', 16, 1, @CodigoCompra); RETURN; END

        SELECT @CodigoCompra AS CodigoCompra;
        RETURN;
    END

    /* ------------------------------------------------------------------
       ALTA desde una solicitud: existe, esta APROBADA, no genero otra
       orden, y quien la genera es del departamento de compras.
       ------------------------------------------------------------------ */
    IF @codigo_solicitud IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1
                       FROM UsuariosRoles ur
                       JOIN Roles r ON r.codrol = ur.codrol
                       WHERE ur.codusu = @UsuarioID AND r.nomrol = 'Compras')
        BEGIN
            RAISERROR ('Solo el departamento de compras puede generar una orden desde una solicitud.', 16, 1);
            RETURN;
        END

        DECLARE @estado_sc VARCHAR(15);

        SELECT @estado_sc = estado_aprobacion
        FROM   Solicitudes_Compra
        WHERE  codigo_solicitud = @codigo_solicitud AND fecha_baja IS NULL;

        IF @estado_sc IS NULL
        BEGIN RAISERROR ('La solicitud %d no existe.', 16, 1, @codigo_solicitud); RETURN; END

        IF @estado_sc <> 'APROBADA'
        BEGIN RAISERROR ('Esa solicitud todavia no esta aprobada.', 16, 1); RETURN; END

        IF EXISTS (SELECT 1 FROM Compras
                   WHERE codigo_solicitud = @codigo_solicitud AND fecha_baja IS NULL)
        BEGIN RAISERROR ('Esa solicitud ya genero una orden de compra.', 16, 1); RETURN; END
    END

    INSERT INTO Compras
        (fecha, codprov, codigo_almacen, codusu, codesta, total_compras,
         codigo_tipo_de_monedas, codigo_centro_costo,
         estado_aprobacion, intento_aprobacion, fecha_alta, codigo_solicitud)
    VALUES
        (@fecha, @codprov, @codigo_almacen, @UsuarioID, dbo.EstadoPorNombre('Borrador'), 0,
         @codigo_tipo_de_monedas, @codigo_centro_costo,
         'BORRADOR', 0, GETDATE(), @codigo_solicitud);

    SET @CodigoCompra = SCOPE_IDENTITY();

    UPDATE Compras
    SET numero_oc = 'OC-' + RIGHT('000000' + CAST(@CodigoCompra AS VARCHAR(20)), 6)
    WHERE codigo_compras = @CodigoCompra AND numero_oc IS NULL;

    SELECT @CodigoCompra AS CodigoCompra;
END;
GO

/* ---------------------------------------------------------------------
   4. Como quedo, y que falta hacer a mano.
   --------------------------------------------------------------------- */
SELECT r.codrol, r.nomrol, s.nomsubmod, p.nomper
FROM   dbo.Roles r
JOIN   dbo.PermisosRoles pr ON pr.codrol = r.codrol
LEFT JOIN dbo.Submodulos s  ON s.codsubmod = pr.codsubmod
LEFT JOIN dbo.Permisos p    ON p.codper = pr.codper
WHERE  r.nomrol = 'Compras'
ORDER BY s.nomsubmod, p.codper;

SELECT u.codusu, u.nomusu
FROM   dbo.Usuarios u
JOIN   dbo.UsuariosRoles ur ON ur.codusu = u.codusu
JOIN   dbo.Roles r          ON r.codrol = ur.codrol
WHERE  r.nomrol = 'Compras';

PRINT '';
PRINT 'Si la segunda consulta salio vacia, todavia no hay nadie en Compras:';
PRINT 'da de alta el usuario en la pantalla Usuarios y asignale el rol Compras';
PRINT 'en Roles de Usuarios.';
PRINT '';
PRINT 'AVISO: dbo.Usuarios guarda la contraseña en TEXTO PLANO.';
PRINT 'Cualquiera con acceso de lectura a la base ve todas las contraseñas.';
