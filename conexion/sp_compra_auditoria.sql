/* =========================================================================
   GuardarActualizarCompra: SELLADO DE AUDITORIA Y SIN DEPOSITO
   -------------------------------------------------------------------------
   Ejecutar entero en SSMS. Correr ESTE primero y el de borrar la columna
   despues; el orden importa y esta explicado abajo.

   =========================================================================
   1. UN ERROR QUE YA ESTABA Y HAY QUE ARREGLAR IGUAL
   =========================================================================
   La rama de UPDATE hacia esto:

       UPDATE Compras
       SET ..., codusu = @UsuarioID, ...

   O sea que CADA VEZ QUE ALGUIEN EDITA UNA COMPRA, se sobrescribe quien la
   creo con quien la esta editando. Hoy no se nota porque nada lee ese dato,
   pero apenas la pantalla de auditoria lo muestre, va a decir que la compra
   la creo la ultima persona que la toco. Es exactamente lo contrario de lo
   que sirve auditar.

   Ahora el UPDATE NO toca codusu ni fecha_alta. Quien la creo y cuando son
   datos del alta y no cambian nunca mas. Lo que se sella en el UPDATE es
   quien modifico y cuando, que son columnas aparte.

   =========================================================================
   2. EL SELLADO
   =========================================================================
   INSERT -> codusu y fecha_alta
   UPDATE -> usuario_modificacion y fecha_modificacion

   fecha_alta ya tiene DEFAULT GETDATE(), pero se pone explicita: el
   procedimiento queda diciendo lo que hace en vez de depender de algo
   declarado en otro lado.

   fecha_baja no se toca: se va a llenar el dia que exista la baja logica.
   Hoy el sistema borra de verdad.

   =========================================================================
   3. SE VA @coddep
   =========================================================================
   El procedimiento pasa de 9 parametros a 8. modelos/Compras.php ya manda 8.

   ORDEN OBLIGATORIO: este script primero, el DROP COLUMN despues. Si se
   borra la columna antes, este procedimiento -que todavia la nombra- queda
   apuntando a algo que no existe y CUALQUIER alta o edicion de compra falla.
   Al reves no pasa nada: la columna se queda sin que nadie la escriba.

   La columna coddep es NULL, asi que las compras nuevas la dejan vacia
   mientras tanto. Las 16 que ya estan conservan su valor hasta el DROP.
   ========================================================================= */

USE [Veterinaria];
GO

ALTER PROCEDURE [dbo].[GuardarActualizarCompra]
    @UsuarioID              INT,
    @CodigoCompra           INT = NULL,      -- NULL si es nueva compra
    @fecha                  DATE,
    @codprov                INT,
    @codigo_almacen         INT,
    @codesta                INT,
    @codigo_tipo_de_monedas INT,
    @codigo_centro_costo    INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @PuedeGuardar    BIT = 0;
    DECLARE @PuedeActualizar BIT = 0;

    -- Validar permisos
    SELECT
        @PuedeGuardar    = MAX(CASE WHEN p.nomper = 'Guardar'    THEN 1 ELSE 0 END),
        @PuedeActualizar = MAX(CASE WHEN p.nomper = 'Actualizar' THEN 1 ELSE 0 END)
    FROM Usuarios u
    LEFT JOIN UsuariosRoles ur ON u.codusu = ur.codusu
    LEFT JOIN PermisosRoles pr ON ur.codrol = pr.codrol
    LEFT JOIN Permisos p       ON pr.codper = p.codper
    WHERE u.codusu = @UsuarioID;

    IF (@CodigoCompra IS NOT NULL AND @PuedeActualizar = 0)
    BEGIN
        RAISERROR ('No tienes permiso para actualizar.', 16, 1);
        RETURN;
    END

    IF (@CodigoCompra IS NULL AND @PuedeGuardar = 0)
    BEGIN
        RAISERROR ('No tienes permiso para guardar.', 16, 1);
        RETURN;
    END

    -- Actualizacion
    IF (@CodigoCompra IS NOT NULL AND @PuedeActualizar = 1)
    BEGIN
        UPDATE Compras
        SET fecha                  = @fecha,
            codprov                = @codprov,
            codigo_almacen         = @codigo_almacen,
            codesta                = @codesta,
            codigo_tipo_de_monedas = @codigo_tipo_de_monedas,
            codigo_centro_costo    = @codigo_centro_costo,

            /* Los sellos de modificacion. codusu y fecha_alta NO estan en
               este SET, a proposito: ver el punto 1 del encabezado. */
            usuario_modificacion   = @UsuarioID,
            fecha_modificacion     = GETDATE()
        WHERE codigo_compras = @CodigoCompra;

        /* Si el codigo no existe, el UPDATE no actualiza nada y el
           procedimiento devolvia el id igual, como si hubiera funcionado. Es
           el mismo control que se le puso a GuardarActualizarCompraDetalle. */
        IF @@ROWCOUNT = 0
        BEGIN
            RAISERROR ('La compra %d no existe.', 16, 1, @CodigoCompra);
            RETURN;
        END

        SELECT @CodigoCompra AS CodigoCompra;
        RETURN;
    END

    -- Insercion nueva
    IF (@CodigoCompra IS NULL AND @PuedeGuardar = 1)
    BEGIN
        INSERT INTO Compras
            (fecha, codprov, codigo_almacen, codusu, codesta, total_compras,
             codigo_tipo_de_monedas, codigo_centro_costo,
             fecha_alta)
        VALUES
            (@fecha, @codprov, @codigo_almacen, @UsuarioID, @codesta, 0,
             @codigo_tipo_de_monedas, @codigo_centro_costo,
             GETDATE());

        SELECT SCOPE_IDENTITY() AS CodigoCompra;
    END
END;
GO


/* =========================================================================
   VERIFICACION
   ========================================================================= */

SELECT 'ya no recibe coddep' AS control,
       CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.GuardarActualizarCompra')) LIKE '%@coddep%'
            THEN 'TODAVIA LO TIENE' ELSE 'OK' END AS resultado;

SELECT 'el UPDATE ya no pisa codusu' AS control,
       CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.GuardarActualizarCompra')) LIKE '%codusu   = @UsuarioID%'
             OR OBJECT_DEFINITION(OBJECT_ID('dbo.GuardarActualizarCompra')) LIKE '%codusu = @UsuarioID,%'
            THEN 'TODAVIA LO PISA' ELSE 'OK' END AS resultado;

SELECT 'parametros' AS control, p.name, t.name AS tipo
FROM   sys.parameters p
JOIN   sys.types t ON t.user_type_id = p.user_type_id
WHERE  p.object_id = OBJECT_ID('dbo.GuardarActualizarCompra')
ORDER  BY p.parameter_id;

/* Prueba: guarda una compra nueva desde la pantalla y despues editala.
   fecha_alta y codusu tienen que quedar FIJOS entre las dos; los de
   modificacion solo se llenan en la segunda.

SELECT TOP 3 codigo_compras, codusu, fecha_alta, usuario_modificacion, fecha_modificacion
FROM   dbo.Compras ORDER BY codigo_compras DESC;
*/
