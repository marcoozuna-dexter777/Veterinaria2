/* =========================================================================
   CLINICA: GuardarAtencion COMPLETO

   Se corre en SSMS DESPUES de clinica.sql y de
   clinica_nombres_faltantes.sql. Es CREATE OR ALTER: se puede volver a
   correr.

   POR QUE SE REEMPLAZA

   El dbo.GuardarAtencion que esta en la base recibe 16 parametros y guarda
   SOLO la atencion. El PHP le manda 18 -con el deposito, el turno, la
   observacion y dos arreglos JSON con el consumo y las aplicaciones-
   porque fue escrito para la version que hace todo en una sola
   transaccion. Esa es la decision del 2026-09-27 y es la que vale:

     "Si una ampolla no puede salir -no hay, o el lote vencio- NO SE GUARDA
      LA ATENCION TAMPOCO. La alternativa deja una historia clinica que dice
      que se aplico algo que nunca salio del deposito."

   Todo lo que ya hacia el procedimiento viejo se conserva igual: el numero
   ATN-000001, las validaciones de fecha, peso y temperatura, el dueno
   congelado en la atencion, y el peso que actualiza la ficha solo si esta
   es la atencion mas nueva.

   LO QUE SE AGREGA

   1. El consumo interno, linea por linea, con dbo.RegistrarConsumoAtencion
      -que ya existe y ya anda-: inserta la linea y descuenta el stock con
      RegistrarSalidaStock, reparto FEFO por lote incluido. No se reescribe
      esa logica: se la llama.
   2. Las aplicaciones -vacunas y desparasitaciones- con
      dbo.GuardarAplicacion, que ya existe.
   3. El turno pasa a ATENDIDO con dbo.CambiarEstadoTurno, enganchado a
      esta atencion.
   4. La observacion, que el formulario tiene y la tabla no: se agrega la
      columna.

   POR QUE LLAMAR A LOS PROCEDIMIENTOS EN VEZ DE COPIAR SU CODIGO

   Porque ya estan probados y porque el dia que cambie como sale el stock,
   cambia en un solo lugar. Las transacciones anidadas de SQL Server
   alcanzan para lo que se necesita: si uno de ellos hace ROLLBACK, se
   deshace TODO -incluida la atencion- y el error sube. Que es exactamente
   lo que la decision pide.

   UNA ATENCION GUARDADA NO RECIBE MAS CONSUMO

   Agregar o sacar consumo despues obligaria a deshacer movimientos de
   stock ya hechos. Si esta mal, se anula. El procedimiento lo rechaza con
   un mensaje claro en vez de dejarlo pasar.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   LA COLUMNA QUE FALTABA

   El formulario pide una observacion y dbo.Atenciones no tiene donde
   guardarla. Se agrega antes de reemplazar el procedimiento, porque el
   procedimiento la usa.
   ------------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Atenciones', 'observacion') IS NULL
BEGIN
    ALTER TABLE dbo.Atenciones ADD observacion VARCHAR(500) NULL;
    PRINT 'dbo.Atenciones.observacion agregada.';
END
ELSE
    PRINT 'dbo.Atenciones.observacion ya estaba.';
GO


CREATE OR ALTER PROCEDURE dbo.GuardarAtencion
    /* El orden es el que manda el modelo, posicional. No se cambia sin
       cambiar modelos/Atenciones.php. */
    @UsuarioID          INT,
    @codigo_atencion    INT           = NULL,
    @codmasc            INT,
    @codigo_veterinario INT           = NULL,
    @codigo_almacen     INT           = NULL,
    @fecha              DATETIME      = NULL,
    @codigo_turno       INT           = NULL,
    @motivo             VARCHAR(255)  = NULL,
    @anamnesis          VARCHAR(2000) = NULL,
    @peso               DECIMAL(9,3)  = NULL,
    @temperatura        DECIMAL(5,2)  = NULL,
    @diagnostico        VARCHAR(2000) = NULL,
    @tratamiento        VARCHAR(2000) = NULL,
    @indicaciones       VARCHAR(2000) = NULL,
    @proximo_control    DATE          = NULL,
    @observacion        VARCHAR(500)  = NULL,
    @consumo            NVARCHAR(MAX) = NULL,
    @aplicaciones       NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @es_alta BIT = CASE WHEN ISNULL(@codigo_atencion, 0) = 0 THEN 1 ELSE 0 END;

    SET @fecha = ISNULL(@fecha, GETDATE());

    /* ---------------------------------------------------------------------
       VALIDACIONES DE LA CABECERA (las mismas que antes)
       --------------------------------------------------------------------- */
    IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND fecha_baja IS NULL)
        THROW 50001, N'La mascota no existe o esta dada de baja.', 1;

    IF @fecha > DATEADD(MINUTE, 5, GETDATE())
        THROW 50001, N'La fecha de la atencion esta en el futuro.', 1;

    IF @peso IS NOT NULL AND @peso <= 0
        THROW 50001, N'El peso tiene que ser mayor que cero.', 1;

    /* Rango amplio a proposito: un reptil no tiene la temperatura de un
       perro. Lo que se ataja es el dedazo -37 escrito como 370-. */
    IF @temperatura IS NOT NULL AND (@temperatura <= 20 OR @temperatura >= 50)
        THROW 50001, N'Esa temperatura no parece posible. Revisala.', 1;

    IF @consumo IS NOT NULL AND ISJSON(@consumo) <> 1
        THROW 50001, N'El consumo llego mal armado.', 1;

    IF @aplicaciones IS NOT NULL AND ISJSON(@aplicaciones) <> 1
        THROW 50001, N'Las aplicaciones llegaron mal armadas.', 1;

    /* ---------------------------------------------------------------------
       LAS LINEAS, ANTES DE ABRIR LA TRANSACCION

       Se leen y se validan aca para que un dedazo no llegue a abrir una
       transaccion ni a mover nada.
       --------------------------------------------------------------------- */
    DECLARE @c TABLE (
        orden           INT IDENTITY(1,1),
        codigo_producto INT,
        cantidad        DECIMAL(18,4),
        observacion     VARCHAR(255)
    );

    IF @consumo IS NOT NULL
        INSERT INTO @c (codigo_producto, cantidad, observacion)
        SELECT codigo_producto, cantidad, NULLIF(LTRIM(RTRIM(observacion)), '')
        FROM OPENJSON(@consumo)
        WITH (codigo_producto INT           '$.codigo_producto',
              cantidad        DECIMAL(18,4) '$.cantidad',
              observacion     VARCHAR(255)  '$.observacion');

    DELETE FROM @c WHERE codigo_producto IS NULL;

    IF EXISTS (SELECT 1 FROM @c WHERE cantidad IS NULL OR cantidad <= 0)
        THROW 50001, N'Hay una cantidad de consumo que no es mayor que cero.', 1;

    DECLARE @a TABLE (
        orden                  INT IDENTITY(1,1),
        codigo_tipo_aplicacion INT,
        proxima_fecha          DATE,
        codigo_producto        INT,
        numero_lote            VARCHAR(50),
        observacion            VARCHAR(255)
    );

    IF @aplicaciones IS NOT NULL
        INSERT INTO @a (codigo_tipo_aplicacion, proxima_fecha, codigo_producto,
                        numero_lote, observacion)
        SELECT codigo_tipo_aplicacion, proxima_fecha, codigo_producto,
               NULLIF(LTRIM(RTRIM(numero_lote)), ''),
               NULLIF(LTRIM(RTRIM(observacion)), '')
        FROM OPENJSON(@aplicaciones)
        WITH (codigo_tipo_aplicacion INT          '$.codigo_tipo_aplicacion',
              proxima_fecha          DATE         '$.proxima_fecha',
              codigo_producto        INT          '$.codigo_producto',
              numero_lote            VARCHAR(50)  '$.numero_lote',
              observacion            VARCHAR(255) '$.observacion');

    DELETE FROM @a WHERE codigo_tipo_aplicacion IS NULL;

    DECLARE @hay_consumo BIT = CASE WHEN EXISTS (SELECT 1 FROM @c) THEN 1 ELSE 0 END;
    DECLARE @hay_aplic   BIT = CASE WHEN EXISTS (SELECT 1 FROM @a) THEN 1 ELSE 0 END;

    /* Sin deposito no se sabe de donde sale la mercaderia. */
    IF @hay_consumo = 1 AND @codigo_almacen IS NULL
        THROW 50001, N'Para cargar lo que se uso hay que elegir el deposito del que sale.', 1;

    /* ---------------------------------------------------------------------
       UNA ATENCION GUARDADA SE CORRIGE EN EL TEXTO, NO EN EL CONSUMO
       --------------------------------------------------------------------- */
    IF @es_alta = 0 AND (@hay_consumo = 1 OR @hay_aplic = 1)
        THROW 50001, N'A una atencion ya guardada no se le puede agregar consumo ni aplicaciones: eso obligaria a deshacer movimientos de stock ya hechos. Si esta mal, anulala y hace otra.', 1;

    /* El dueno del dia de hoy queda congelado en la atencion. */
    DECLARE @codclie INT = (SELECT codclie FROM dbo.Mascotas WHERE codmasc = @codmasc);

    DECLARE @n_consumo INT = 0, @n_aplic INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @es_alta = 1
        BEGIN
            INSERT INTO dbo.Atenciones
                (fecha, codmasc, codclie, codigo_veterinario,
                 motivo, anamnesis, peso, temperatura,
                 diagnostico, tratamiento, indicaciones, proximo_control,
                 observacion, estado, codusu, fecha_alta)
            VALUES
                (@fecha, @codmasc, @codclie, @codigo_veterinario,
                 NULLIF(LTRIM(RTRIM(@motivo)), ''), NULLIF(LTRIM(RTRIM(@anamnesis)), ''),
                 @peso, @temperatura,
                 NULLIF(LTRIM(RTRIM(@diagnostico)), ''), NULLIF(LTRIM(RTRIM(@tratamiento)), ''),
                 NULLIF(LTRIM(RTRIM(@indicaciones)), ''), @proximo_control,
                 NULLIF(LTRIM(RTRIM(@observacion)), ''),
                 'ABIERTA', @UsuarioID, GETDATE());

            SET @codigo_atencion = SCOPE_IDENTITY();

            UPDATE dbo.Atenciones
            SET numero_atencion = 'ATN-' + RIGHT('000000' + CAST(@codigo_atencion AS VARCHAR(10)), 6)
            WHERE codigo_atencion = @codigo_atencion;
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                           WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL)
                THROW 50001, N'La atencion no existe o esta anulada.', 1;

            IF EXISTS (SELECT 1 FROM dbo.Atenciones
                       WHERE codigo_atencion = @codigo_atencion AND estado = 'CERRADA')
                THROW 50001, N'Esta atencion esta cerrada y no se puede modificar. Si esta mal, anulala y hace otra.', 1;

            UPDATE dbo.Atenciones
            SET fecha                = @fecha,
                codigo_veterinario   = @codigo_veterinario,
                motivo               = NULLIF(LTRIM(RTRIM(@motivo)), ''),
                anamnesis            = NULLIF(LTRIM(RTRIM(@anamnesis)), ''),
                peso                 = @peso,
                temperatura          = @temperatura,
                diagnostico          = NULLIF(LTRIM(RTRIM(@diagnostico)), ''),
                tratamiento          = NULLIF(LTRIM(RTRIM(@tratamiento)), ''),
                indicaciones         = NULLIF(LTRIM(RTRIM(@indicaciones)), ''),
                proximo_control      = @proximo_control,
                observacion          = NULLIF(LTRIM(RTRIM(@observacion)), ''),
                fecha_modificacion   = GETDATE(),
                usuario_modificacion = @UsuarioID
            WHERE codigo_atencion = @codigo_atencion;
        END

        /* -----------------------------------------------------------------
           EL PESO DE LA FICHA

           Es el ultimo peso conocido, que es lo que la ficha quiere decir.
           Solo si esta atencion es la mas nueva: cargar una consulta vieja
           no deberia pisar el peso de hoy.
           ----------------------------------------------------------------- */
        IF @peso IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM dbo.Atenciones a
                           WHERE a.codmasc = @codmasc AND a.fecha_baja IS NULL
                             AND a.peso IS NOT NULL
                             AND a.codigo_atencion <> @codigo_atencion
                             AND a.fecha > @fecha)
            UPDATE dbo.Mascotas SET peso_actual = @peso WHERE codmasc = @codmasc;

        /* -----------------------------------------------------------------
           EL CONSUMO INTERNO

           Un WHILE y no un cursor: son dos o tres lineas, y asi no queda un
           cursor abierto si algo falla. Si una linea no puede salir del
           deposito, RegistrarConsumoAtencion hace THROW y el CATCH de abajo
           deshace la atencion entera.
           ----------------------------------------------------------------- */
        DECLARE @i INT = 1, @tope INT;
        DECLARE @prod INT, @cant DECIMAL(18,4), @obs VARCHAR(255);

        SELECT @tope = ISNULL(MAX(orden), 0) FROM @c;

        WHILE @i <= @tope
        BEGIN
            SELECT @prod = codigo_producto, @cant = cantidad, @obs = observacion
            FROM @c WHERE orden = @i;

            IF @prod IS NOT NULL
            BEGIN
                EXEC dbo.RegistrarConsumoAtencion
                     @UsuarioID       = @UsuarioID,
                     @codigo_atencion = @codigo_atencion,
                     @codigo_producto = @prod,
                     @codigo_almacen  = @codigo_almacen,
                     @cantidad        = @cant,
                     @facturable      = 1,
                     @precio          = NULL,
                     @observacion     = @obs;

                SET @n_consumo = @n_consumo + 1;
            END

            SET @i = @i + 1;
        END

        /* -----------------------------------------------------------------
           LAS APLICACIONES

           @dosis_numero va en NULL a proposito: GuardarAplicacion sabe en
           que dosis va esa mascota mirando las que ya tiene puestas. La
           proxima_fecha es la que viene de la pantalla, y esa es la que
           queda CONGELADA: si manana alguien cambia el intervalo del
           catalogo, esta aplicacion conserva la fecha con la que se le dijo
           al dueno que volviera.
           ----------------------------------------------------------------- */
        DECLARE @j INT = 1, @tope_a INT;
        DECLARE @tipo INT, @prox DATE, @prod_a INT, @lote VARCHAR(50), @obs_a VARCHAR(255);

        SELECT @tope_a = ISNULL(MAX(orden), 0) FROM @a;

        WHILE @j <= @tope_a
        BEGIN
            SELECT @tipo = codigo_tipo_aplicacion, @prox = proxima_fecha,
                   @prod_a = codigo_producto, @lote = numero_lote, @obs_a = observacion
            FROM @a WHERE orden = @j;

            IF @tipo IS NOT NULL
            BEGIN
                EXEC dbo.GuardarAplicacion
                     @UsuarioID          = @UsuarioID,
                     @codigo_aplicacion  = NULL,
                     @codmasc            = @codmasc,
                     @codigo_tipo_vacuna = @tipo,
                     @codigo_atencion    = @codigo_atencion,
                     @fecha              = @fecha,
                     @dosis_numero       = NULL,
                     @proxima_fecha      = @prox,
                     @codigo_producto    = @prod_a,
                     @numero_lote        = @lote,
                     @codigo_veterinario = @codigo_veterinario,
                     @observacion        = @obs_a;

                SET @n_aplic = @n_aplic + 1;
            END

            SET @j = @j + 1;
        END

        /* -----------------------------------------------------------------
           EL TURNO

           'ATENDIDO' no se pone a mano desde la agenda: lo pone esto, al
           guardarse la consulta. Asi la agenda no puede mentir sobre si
           hubo consulta o no.
           ----------------------------------------------------------------- */
        IF @codigo_turno IS NOT NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.Turnos
                           WHERE codigo_turno = @codigo_turno AND fecha_baja IS NULL)
                THROW 50001, N'El turno de esta consulta no existe o fue borrado.', 1;

            EXEC dbo.CambiarEstadoTurno
                 @UsuarioID       = @UsuarioID,
                 @codigo_turno    = @codigo_turno,
                 @estado          = 'ATENDIDO',
                 @codigo_atencion = @codigo_atencion;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        /* Un procedimiento llamado adentro puede haber hecho ROLLBACK ya:
           en SQL Server un ROLLBACK deshace TODO, no solo su parte. Por eso
           se mira el @@TRANCOUNT antes de intentar deshacer de nuevo. */
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT a.codigo_atencion, a.numero_atencion, a.estado,
           @n_consumo AS consumo,
           @n_aplic   AS aplicaciones
    FROM dbo.Atenciones a WHERE a.codigo_atencion = @codigo_atencion;
END;
GO


/* -------------------------------------------------------------------------
   COMPROBACION
   ------------------------------------------------------------------------- */
PRINT '';
PRINT '--- la firma nueva (tienen que ser 18) ---';

SELECT COUNT(*) AS parametros
FROM sys.parameters WHERE object_id = OBJECT_ID('dbo.GuardarAtencion');

SELECT p.parameter_id, p.name, t.name AS tipo
FROM sys.parameters p
JOIN sys.types t ON t.user_type_id = p.user_type_id
WHERE p.object_id = OBJECT_ID('dbo.GuardarAtencion')
ORDER BY p.parameter_id;

PRINT '--- la columna observacion ---';
SELECT COL_LENGTH('dbo.Atenciones', 'observacion') AS largo_observacion;
GO
