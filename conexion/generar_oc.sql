/* =========================================================================
   generar_oc.sql   -   2026-09-20

   De una SOLICITUD DE COMPRA aprobada sale una ORDEN DE COMPRA.

   COMO FUNCIONA, Y POR QUE ASI

   No se genera sola al aprobarse. dbo.Compras exige proveedor, moneda y
   centro de costo (las tres NOT NULL) y el detalle exige precio, y NADA de
   eso lo sabe una solicitud: la solicitud dice QUE se necesita y PARA QUE
   sector, no a quien se le compra ni a cuanto. Una OC automatica tendria que
   nacer con esas columnas en NULL -o con un proveedor inventado- y el
   listado se llenaria de ordenes a medio hacer que nadie sabe si estan
   vivas.

   Entonces: en una solicitud APROBADA aparece el boton "Generar orden de
   compra". Abre el formulario de Compras ya cargado con los productos y las
   cantidades de la solicitud, la fecha de hoy y el sector como almacen. El
   comprador elige proveedor, moneda, centro de costo y precios, y guarda.
   La OC nace en Borrador y arranca SU PROPIO circuito de aprobacion.

   Lo unico que hace falta del lado de la base es poder decir "esta OC salio
   de aquella SC", y que no se pueda generar dos veces.

   Es idempotente. Va por SSMS: el usuario de la aplicacion no tiene DDL.
   ========================================================================= */

SET NOCOUNT ON;

/* ---------------------------------------------------------------------
   1. De que solicitud salio esta compra.

   NULL = la compra se cargo directo, sin solicitud previa. Es el caso
   normal y tiene que seguir siendo valido: no toda compra nace de una SC.
   --------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Compras', 'codigo_solicitud') IS NULL
BEGIN
    ALTER TABLE dbo.Compras ADD codigo_solicitud INT NULL;
    PRINT 'dbo.Compras.codigo_solicitud creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Compras_Solicitud')
    ALTER TABLE dbo.Compras ADD CONSTRAINT FK_Compras_Solicitud
        FOREIGN KEY (codigo_solicitud) REFERENCES dbo.Solicitudes_Compra (codigo_solicitud);
GO

/* Una solicitud, una orden. El indice es FILTRADO por dos motivos: deja
   pasar todas las compras sueltas (codigo_solicitud NULL), y no cuenta las
   ordenes dadas de baja, asi que si una OC se anula se puede volver a
   generar. La garantia la da el motor, no el PHP. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Compras_solicitud' AND object_id = OBJECT_ID('dbo.Compras'))
    CREATE UNIQUE INDEX UX_Compras_solicitud ON dbo.Compras (codigo_solicitud)
        WHERE codigo_solicitud IS NOT NULL AND fecha_baja IS NULL;
GO

/* ---------------------------------------------------------------------
   2. GuardarActualizarCompra acepta de que solicitud viene.

   @codigo_solicitud es el unico parametro nuevo y va AL FINAL con default
   NULL: las llamadas que ya existen siguen valiendo tal cual estan.

   Se guarda SOLO en el alta. Cambiarle la solicitud de origen a una orden
   ya emitida no es editar, es reescribir de donde salio.
   --------------------------------------------------------------------- */
IF OBJECT_ID('dbo.GuardarActualizarCompra', 'P') IS NULL
BEGIN
    RAISERROR('dbo.GuardarActualizarCompra no existe.', 16, 1);
    RETURN;
END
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
       ALTA. Si viene de una solicitud, esa solicitud tiene que existir,
       estar APROBADA y no haber generado otra orden todavia.

       Se comprueba aca y no solo en el PHP: el endpoint se puede llamar a
       mano con cualquier codigo_solicitud.
       ------------------------------------------------------------------ */
    IF @codigo_solicitud IS NOT NULL
    BEGIN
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

    /* numero_oc se venia cargando a mano. Ahora lo arma el procedimiento,
       con el mismo formato que ya tenian las compras viejas. */
    UPDATE Compras
    SET numero_oc = 'OC-' + RIGHT('000000' + CAST(@CodigoCompra AS VARCHAR(20)), 6)
    WHERE codigo_compras = @CodigoCompra AND numero_oc IS NULL;

    SELECT @CodigoCompra AS CodigoCompra;
END;
GO

/* ---------------------------------------------------------------------
   3. buscar_compra NO se toca.

   El aviso "Generada desde SC-000001" que muestra el formulario sale de un
   SELECT chico aparte (Compras::get_solicitud_origen), no de agregarle una
   columna al procedimiento. Un JOIN mas en buscar_compra le cambia la forma
   de la respuesta a todo lo que ya lo usa, para un dato que solo hace falta
   en un cartelito.
   --------------------------------------------------------------------- */
PRINT '';
PRINT 'Listo.';

SELECT c.name, TYPE_NAME(c.user_type_id) tipo, c.is_nullable
FROM   sys.columns c
WHERE  c.object_id = OBJECT_ID('dbo.Compras') AND c.name = 'codigo_solicitud';
GO
