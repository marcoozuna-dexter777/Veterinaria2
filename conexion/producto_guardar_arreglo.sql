/* ===========================================================================
   PRODUCTOS - que el alta avise cuando falla y devuelva el codigo

   DOS ARREGLOS SOBRE dbo.GuardarActualizarProducto. El cuerpo es el que ya
   estaba: lo unico que cambia es lo que se explica abajo.

   1. LOS PERMISOS EN NULL SE TRATAN COMO CERO.

      La consulta de permisos hace WHERE u.codusu = @UsuarioID. Si el usuario
      no existe -o llega vacio-, no devuelve filas y @PuedeGuardar queda en
      NULL, no en cero. Como NULL = 0 y NULL = 1 son los dos UNKNOWN, no
      saltaba el RAISERROR de "no tenes permiso" NI se ejecutaba el INSERT: el
      alta contestaba bien, no guardaba nada, y no quedaba rastro en el log de
      Apache ni en ningun lado. Fue lo que paso el 2026-11-22.

      Con ISNULL, ese caso ahora da un error claro.

   2. EL ALTA DEVUELVE EL CODIGO.

      No devolvia nada. El controlador lo busca y el javascript lo necesita
      para que, despues de crear, el formulario pase a editar ESE producto en
      vez de crear uno nuevo cada vez que se aprieta Guardar.

   Es idempotente: se puede correr las veces que haga falta.
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO

ALTER PROCEDURE [dbo].[GuardarActualizarProducto]
   @UsuarioID            VARCHAR(20),
@CodigoProducto       VARCHAR(20) = NULL,     -- NULL si es nuevo
@Nombre               VARCHAR(150),
@DescripcionCorta     VARCHAR(300) = NULL,
@DescripcionLarga     VARCHAR(MAX) = NULL,
@codesta              VARCHAR(20),
@usuario              VARCHAR(20) = NULL,
@CodigoBarras         VARCHAR(20) = NULL,
@CodigoExterno        VARCHAR(60) = NULL,
@CodigoMarca          VARCHAR(20) = NULL,
@Codtip               VARCHAR(20) = NULL,
@CodigoUnidad         VARCHAR(20) = NULL,
@ContenidoNeto        VARCHAR(30) = NULL,
@UnidadContenido      VARCHAR(20) = NULL,
@Color                VARCHAR(30) = NULL,
@Talla                VARCHAR(20) = NULL,
@Modelo               VARCHAR(60) = NULL,
@Temporada            VARCHAR(20) = NULL,
@CodigoImpuesto       VARCHAR(20) = NULL,
@CostoEstandar        VARCHAR(30) = NULL,
@CostoPromedio        VARCHAR(30) = NULL,
@MargenObjetivo       VARCHAR(20) = NULL,

@GestionaStock        VARCHAR(10) = NULL,
@StockMinimo          VARCHAR(30) = NULL,
@StockMaximo          VARCHAR(30) = NULL,
@PuntoReorden         VARCHAR(30) = NULL,
@MetodoValuacion      VARCHAR(10) = NULL,
@RequiereLote         VARCHAR(10) = NULL,
@RequiereSerie        VARCHAR(10) = NULL,
@RequiereCaducidad    VARCHAR(10) = NULL,
@LeadTimeDias         VARCHAR(10) = NULL,
@PesoNetoKg           VARCHAR(30) = NULL,
@PesoBrutoKg          VARCHAR(30) = NULL,
@LargoCm              VARCHAR(30) = NULL,
@AnchoCm              VARCHAR(30) = NULL,
@AltoCm               VARCHAR(30) = NULL,
@UnidadesPorCaja      VARCHAR(10) = NULL,
@CajasPorPallet       VARCHAR(10) = NULL,
@PaisOrigen           VARCHAR(60) = NULL,
@NIVEL                VARCHAR(20) = NULL,
@CODIGO               VARCHAR(20) = NULL

AS
BEGIN
    SET NOCOUNT ON;
	--DECLARE @NIVEL INT =1
	--DECLARE @CODIGO INT =1
	DECLARE @CODFAM INT
	DECLARE @CODCAT INT
	DECLARE @CODCON INT
	DECLARE @CODGRU INT
	DECLARE @CODSUB INT
IF @NIVEL = 1
BEGIN
    SET @CODFAM = @CODIGO;
END
ELSE IF @NIVEL = 2
BEGIN
    SET @CODCAT = @CODIGO;
    SET @CODFAM = (SELECT CODFAM FROM CATEGORIA WHERE CODCAT = @CODIGO);
END
ELSE IF @NIVEL = 3
BEGIN
    SET @CODCON = @CODIGO;
    SET @CODCAT = (SELECT CODCAT FROM CONJUNTO WHERE CODCON = @CODIGO);
    SET @CODFAM = (SELECT CODFAM FROM CATEGORIA WHERE CODCAT = @CODCAT);
END
ELSE IF @NIVEL = 4
BEGIN
    SET @CODGRU = @CODIGO;
    SET @CODCON = (SELECT CODCON FROM GRUPO WHERE CODGRU = @CODIGO);
    SET @CODCAT = (SELECT CODCAT FROM CONJUNTO WHERE CODCON = @CODCON);
    SET @CODFAM = (SELECT CODFAM FROM CATEGORIA WHERE CODCAT = @CODCAT);
END
ELSE IF @NIVEL = 5
BEGIN
    SET @CODSUB = @CODIGO;
    SET @CODGRU = (SELECT CODGRU FROM SUB WHERE CODSUB = @CODIGO);
    SET @CODCON = (SELECT CODCON FROM GRUPO WHERE CODGRU = @CODGRU);
    SET @CODCAT = (SELECT CODCAT FROM CONJUNTO WHERE CODCON = @CODCON);
    SET @CODFAM = (SELECT CODFAM FROM CATEGORIA WHERE CODCAT = @CODCAT);
END
ELSE
BEGIN
    SET @CODSUB = NULL;
    SET @CODGRU = NULL;
    SET @CODCON = NULL;
    SET @CODCAT = NULL;
    SET @CODFAM = NULL;
END
--SELECT @CODFAM,@CODCAT,@CODCON,@CODGRU,@CODSUB,@NIVEL,@CODIGO


    DECLARE @PuedeGuardar BIT = 0;
    DECLARE @PuedeActualizar BIT = 0;

    -- 🔄 Normalizar checkboxes/texto a BIT
    DECLARE @GestionaStockBit BIT = CASE WHEN @GestionaStock IN ('on','1') THEN 1 ELSE 0 END;
    DECLARE @RequiereLoteBit BIT = CASE WHEN @RequiereLote IN ('on','1') THEN 1 ELSE 0 END;
    DECLARE @RequiereSerieBit BIT = CASE WHEN @RequiereSerie IN ('on','1') THEN 1 ELSE 0 END;
    DECLARE @RequiereCaducidadBit BIT = CASE WHEN @RequiereCaducidad IN ('on','1') THEN 1 ELSE 0 END;

    -- Permisos
    SELECT  
        @PuedeGuardar = MAX(CASE WHEN p.nomper = 'Guardar' THEN 1 ELSE 0 END),
        @PuedeActualizar = MAX(CASE WHEN p.nomper = 'Actualizar' THEN 1 ELSE 0 END)
    FROM Usuarios u
    LEFT JOIN UsuariosRoles ur ON u.codusu = ur.codusu
    LEFT JOIN PermisosRoles pr ON ur.codrol = pr.codrol
    LEFT JOIN Permisos p ON pr.codper = p.codper
    WHERE u.codusu = @UsuarioID;

    /* ISNULL, y es el arreglo del bug silencioso del 2026-11-22.

       Si @UsuarioID no existe -o llega vacio, que es lo que pasaba cuando el
       formulario mandaba el hidden en blanco-, la consulta de permisos no
       devuelve ninguna fila y estas dos variables quedan en NULL, no en cero.
       En SQL Server NULL = 0 y NULL = 1 son los dos UNKNOWN: no saltaba este
       RAISERROR y tampoco se ejecutaba el INSERT de mas abajo. El alta
       terminaba bien, sin guardar nada y sin dejar rastro en ningun log.
       Con ISNULL, un usuario que no existe da un error claro. */
    IF (ISNULL(@PuedeGuardar, 0) = 0 AND ISNULL(@PuedeActualizar, 0) = 0)
    BEGIN
        RAISERROR ('No tienes permiso para guardar o actualizar.', 16, 1);
        RETURN;
    END

    IF (@CodigoProducto IS NOT NULL AND ISNULL(@PuedeActualizar, 0) = 0)
    BEGIN
        RAISERROR ('No tienes permiso para actualizar.', 16, 1);
        RETURN;
    END

    IF @Nombre IS NULL OR LTRIM(RTRIM(@Nombre)) = ''
    BEGIN
        RAISERROR ('El nombre es obligatorio.', 16, 1);
        RETURN;
    END

    ------------------------------------------------------------
    -- ACTUALIZAR
    ------------------------------------------------------------
    IF (@CodigoProducto IS NOT NULL AND ISNULL(@PuedeActualizar, 0) = 1)
    BEGIN
        UPDATE productos
        SET nombre = @Nombre,
            descripcion_corta = @DescripcionCorta,
            descripcion_larga = @DescripcionLarga,
            codesta = @Codesta,
            codigo_barras = @CodigoBarras,
            codigo_externo = @CodigoExterno,
            codfam = @Codfam,
            codcat = @Codcat,
            codcon = @Codcon,
            codgru = @Codgru,
            codsub = @Codsub,
            codigo_marca = @CodigoMarca,
            codtip = @Codtip,
            codigo_unidad = @CodigoUnidad,
            contenido_neto = @ContenidoNeto,
            unidad_contenido = @UnidadContenido,
            color = @Color,
            talla = @Talla,
            modelo = @Modelo,
            temporada = @Temporada,
            codigo_impuesto = @CodigoImpuesto,
            costo_estandar = @CostoEstandar,
            costo_promedio = @CostoPromedio,
            margen_objetivo = @MargenObjetivo,
            gestiona_stock = @GestionaStockBit,
            stock_minimo = @StockMinimo,
            stock_maximo = @StockMaximo,
            punto_reorden = @PuntoReorden,
            metodo_valuacion = @MetodoValuacion,
            requiere_lote = @RequiereLoteBit,
            requiere_serie = @RequiereSerieBit,
            requiere_caducidad = @RequiereCaducidadBit,
            lead_time_dias = @LeadTimeDias,
            peso_neto_kg = @PesoNetoKg,
            peso_bruto_kg = @PesoBrutoKg,
            largo_cm = @LargoCm,
            ancho_cm = @AnchoCm,
            alto_cm = @AltoCm,
            unidades_por_caja = @UnidadesPorCaja,
            cajas_por_pallet = @CajasPorPallet,
            pais_origen = @PaisOrigen,
            usuario_modificacion = @UsuarioID,
            fecha_modificacion = SYSDATETIME()
        WHERE codigo_producto = @CodigoProducto;

        RETURN;
    END

    ------------------------------------------------------------
    -- INSERTAR
    ------------------------------------------------------------
    IF (@CodigoProducto IS NULL AND ISNULL(@PuedeGuardar, 0) = 1)
    BEGIN
        INSERT INTO productos(
            nombre, descripcion_corta, descripcion_larga, codesta, fecha_alta, codusu,
            codigo_barras, codigo_externo,
            codfam, codcat, codcon, codgru, codsub,
            codigo_marca, codtip, codigo_unidad, contenido_neto, unidad_contenido,
            color, talla, modelo, temporada,
            codigo_impuesto,
            costo_estandar, costo_promedio, margen_objetivo,
            gestiona_stock, stock_minimo, stock_maximo, punto_reorden, metodo_valuacion,
            requiere_lote, requiere_serie, requiere_caducidad, lead_time_dias,
            peso_neto_kg, peso_bruto_kg, largo_cm, ancho_cm, alto_cm,
            unidades_por_caja, cajas_por_pallet, pais_origen,
            usuario_modificacion, fecha_modificacion
        )
        VALUES (
            @Nombre, @DescripcionCorta, @DescripcionLarga, @Codesta, SYSDATETIME(), @UsuarioID,
            @CodigoBarras, @CodigoExterno,
            @Codfam, @Codcat, @Codcon, @Codgru, @Codsub,
            @CodigoMarca, @Codtip, @CodigoUnidad, @ContenidoNeto, @UnidadContenido,
            @Color, @Talla, @Modelo, @Temporada,
            @CodigoImpuesto,
            @CostoEstandar, @CostoPromedio, @MargenObjetivo,
            @GestionaStockBit, @StockMinimo, @StockMaximo, @PuntoReorden, @MetodoValuacion,
            @RequiereLoteBit, @RequiereSerieBit, @RequiereCaducidadBit, @LeadTimeDias,
            @PesoNetoKg, @PesoBrutoKg, @LargoCm, @AnchoCm, @AltoCm,
            @UnidadesPorCaja, @CajasPorPallet, @PaisOrigen,
            @UsuarioID, SYSDATETIME()
        );

        /* DEVOLVER EL CODIGO DEL PRODUCTO NUEVO.

           El procedimiento no devolvia nada. controladores/productos.php lo
           busca -mira codigo_producto, Codigo_producto y codigo- y
           funciones_productos.js lo usa para que, despues del alta, el
           formulario pase a estar editando ESE producto en vez de crear otro
           al apretar Guardar de nuevo.

           SCOPE_IDENTITY() y no @@IDENTITY: @@IDENTITY devuelve el ultimo
           identity de la sesion, incluido el que haya generado un disparador
           de otra tabla. */
        SELECT CAST(SCOPE_IDENTITY() AS INT) AS codigo_producto;
    END
END;
GO

PRINT 'GuardarActualizarProducto actualizado.';
GO
