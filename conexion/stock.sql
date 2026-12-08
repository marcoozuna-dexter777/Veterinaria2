/* =========================================================================
   stock.sql   -   2026-09-22

   STOCK - ETAPA 1: el kardex, los saldos, el costo promedio, la cotizacion
   del dolar y la conexion con la Recepcion de Mercaderias.

   LO QUE DECIDIO MARCO
     1. Los lotes son dbo.lote_productos: no se crea otra tabla, se le
        agrega lo que le faltaba (producto y numero de lote).
     2. Stock negativo: BLOQUEADO. No se saca lo que no hay.
     3. Costo PROMEDIO PONDERADO. Como se trata la moneda lo decide la
        empresa en dbo.configuracion ('stock_costeo_moneda'):
          MONEDA_BASE  todo se convierte a la moneda base con la cotizacion
                       del dia (default). Sin cotizacion no se recibe.
          POR_MONEDA   ademas se lleva un promedio por cada moneda en que se
                       compra (dbo.Costos_Promedio), y la falta de
                       cotizacion no frena la recepcion.
        La cotizacion del dolar se carga en dbo.Cotizaciones (pantalla
        Configuracion > Cotizaciones).
     4. Que lote sale primero lo decide la empresa ('stock_politica_lote'):
          FEFO    sale solo el que vence primero (default)
          MANUAL  el usuario tiene que elegir el lote
     5. Stock inicial: inventado para poder probar (seccion 13). Marco lo
        pidio asi. Se reconoce en el kardex por el tipo STOCK_INICIAL y el
        documento 'INICIAL'.

   COMO ESTA HECHO
     - dbo.Movimientos_Stock es el KARDEX: una fila por cada entrada o
       salida, con signo (+ entra, - sale). No se edita ni se borra nunca
       (hay un trigger que lo impide): un error se corrige con otro
       movimiento, igual que un asiento contable.
     - dbo.Stock es el SALDO por producto + deposito + lote. Es lo que se
       consulta; el kardex es lo que lo explica.
     - UN SOLO procedimiento escribe en esas dos tablas: RegistrarMovimiento.
       Recepcion, ajustes, consumos y ventas lo llaman a el. Asi la regla
       del negativo, el promedio y el lote viven en un solo lugar.
     - Los productos con gestiona_stock = 0 no generan movimientos.
     - Un producto con requiere_lote o requiere_caducidad SIEMPRE mueve
       stock con lote: el vencimiento vive en el lote. Si solo pide
       vencimiento, el lote se arma solo: 'VTO-20271231'.

   Es idempotente: se puede correr mas de una vez.
   Va por SSMS: el usuario de la aplicacion no tiene DDL.
   Requiere haber corrido antes conexion/recepcion.sql.

   OJO, regla del proyecto: un lote se COMPILA ENTERO. Cada columna nueva y
   cada procedimiento que la usa van en lotes separados por GO.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* Sin la recepcion no hay nada que conectar. SET NOEXEC ON hace que SSMS
   siga leyendo el archivo pero no ejecute nada mas, hasta el NOEXEC OFF
   del final. */
IF OBJECT_ID('dbo.GuardarRecepcion', 'P') IS NULL OR OBJECT_ID('dbo.Detalles_Recepcion', 'U') IS NULL
BEGIN
    RAISERROR('Primero hay que correr conexion/recepcion.sql. No se ejecuto nada.', 16, 1);
    SET NOEXEC ON;
END
GO

/* =========================================================================
   1. LOTES: lo que le faltaba a dbo.lote_productos
      Las 3 filas que ya existen quedan sin producto: no se pueden adivinar.
      Los lotes nuevos (recepcion, stock inicial) nacen con producto.
   ========================================================================= */
IF COL_LENGTH('dbo.lote_productos', 'codigo_producto') IS NULL
BEGIN
    ALTER TABLE dbo.lote_productos ADD codigo_producto INT NULL;
    PRINT 'lote_productos.codigo_producto creada.';
END
GO

IF COL_LENGTH('dbo.lote_productos', 'numero_lote') IS NULL
BEGIN
    ALTER TABLE dbo.lote_productos ADD numero_lote VARCHAR(50) NULL;
    PRINT 'lote_productos.numero_lote creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Lote_Producto')
    ALTER TABLE dbo.lote_productos ADD CONSTRAINT FK_Lote_Producto
        FOREIGN KEY (codigo_producto) REFERENCES dbo.productos (codigo_producto);
GO

/* El mismo numero de lote no se repite dentro de un producto. Entre
   productos distintos si puede: cada laboratorio numera a su manera. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Lote_producto_numero' AND object_id = OBJECT_ID('dbo.lote_productos'))
    CREATE UNIQUE INDEX UX_Lote_producto_numero ON dbo.lote_productos (codigo_producto, numero_lote)
        WHERE codigo_producto IS NOT NULL AND numero_lote IS NOT NULL;
GO

/* La linea de la recepcion recuerda en que lote entro. */
IF COL_LENGTH('dbo.Detalles_Recepcion', 'Codigo_lote') IS NULL
BEGIN
    ALTER TABLE dbo.Detalles_Recepcion ADD Codigo_lote INT NULL;
    PRINT 'Detalles_Recepcion.Codigo_lote creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_DetRecepcion_Lote')
    ALTER TABLE dbo.Detalles_Recepcion ADD CONSTRAINT FK_DetRecepcion_Lote
        FOREIGN KEY (Codigo_lote) REFERENCES dbo.lote_productos (Codigo_lote);
GO

/* =========================================================================
   2. MONEDAS Y COTIZACIONES
   ========================================================================= */

/* El dolar no estaba cargado. */
IF NOT EXISTS (SELECT 1 FROM dbo.tipo_de_monedas WHERE nombre_tipo_de_monedas = 'USD' AND fecha_baja IS NULL)
BEGIN
    INSERT INTO dbo.tipo_de_monedas (nombre_tipo_de_monedas, codesta, decimales, fecha_alta)
    VALUES ('USD', 6, 2, GETDATE());
    PRINT 'Moneda USD creada.';
END
GO

IF OBJECT_ID('dbo.Cotizaciones', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Cotizaciones (
        codigo_cotizacion      INT IDENTITY(1,1) NOT NULL,
        codigo_tipo_de_monedas INT            NOT NULL,   -- la moneda que se cotiza (USD)
        fecha                  DATE           NOT NULL,   -- desde cuando vale
        valor                  DECIMAL(18,6)  NOT NULL,   -- 1 unidad de esa moneda = valor en moneda base
        observacion            VARCHAR(255)   NULL,
        codusu                 INT            NULL,
        fecha_alta             DATETIME       NOT NULL CONSTRAINT DF_Cotizaciones_alta DEFAULT (GETDATE()),
        fecha_modificacion     DATETIME       NULL,
        usuario_modificacion   INT            NULL,
        fecha_baja             DATETIME       NULL,

        CONSTRAINT PK_Cotizaciones PRIMARY KEY (codigo_cotizacion),
        CONSTRAINT FK_Cotizaciones_Moneda FOREIGN KEY (codigo_tipo_de_monedas)
            REFERENCES dbo.tipo_de_monedas (codigo_tipo_de_monedas),
        CONSTRAINT CK_Cotizaciones_valor CHECK (valor > 0)
    );
    PRINT 'dbo.Cotizaciones creada.';
END
GO

/* Una cotizacion vigente por moneda y por dia. Cargar otra el mismo dia
   la reemplaza (lo hace GuardarCotizacion). */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Cotizaciones_moneda_fecha' AND object_id = OBJECT_ID('dbo.Cotizaciones'))
    CREATE UNIQUE INDEX UX_Cotizaciones_moneda_fecha ON dbo.Cotizaciones (codigo_tipo_de_monedas, fecha)
        WHERE fecha_baja IS NULL;
GO

/* =========================================================================
   3. OPCIONES DE LA EMPRESA (dbo.configuracion)
      Solo se insertan si faltan: correr el script de nuevo no pisa lo que
      la empresa ya haya elegido.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.configuracion WHERE clave = 'moneda_base')
BEGIN
    DECLARE @base INT = (SELECT MIN(codigo_tipo_de_monedas) FROM dbo.tipo_de_monedas
                         WHERE nombre_tipo_de_monedas = 'PYG' AND fecha_baja IS NULL);
    IF @base IS NULL SET @base = (SELECT MIN(codigo_tipo_de_monedas) FROM dbo.tipo_de_monedas WHERE fecha_baja IS NULL);

    INSERT INTO dbo.configuracion (clave, valor, descripcion, valores_validos)
    VALUES ('moneda_base', CAST(@base AS VARCHAR(20)),
            'Codigo (dbo.tipo_de_monedas) de la moneda en la que se valoriza el stock y se lleva el costo promedio. Cambiarla con stock cargado mezcla valores: hacerlo solo al arrancar.',
            NULL);
END

IF NOT EXISTS (SELECT 1 FROM dbo.configuracion WHERE clave = 'stock_costeo_moneda')
    INSERT INTO dbo.configuracion (clave, valor, descripcion, valores_validos)
    VALUES ('stock_costeo_moneda', 'MONEDA_BASE',
            'MONEDA_BASE: toda compra se convierte a la moneda base con la cotizacion vigente a la fecha de la recepcion; sin cotizacion no se puede recibir. POR_MONEDA: ademas se lleva un costo promedio por cada moneda de compra, y si falta la cotizacion la recepcion entra igual sin mover el promedio en moneda base.',
            'MONEDA_BASE,POR_MONEDA');

IF NOT EXISTS (SELECT 1 FROM dbo.configuracion WHERE clave = 'stock_politica_lote')
    INSERT INTO dbo.configuracion (clave, valor, descripcion, valores_validos)
    VALUES ('stock_politica_lote', 'FEFO',
            'Que lote sale en un consumo o una venta. FEFO: el sistema toma primero el que vence antes y nunca uno vencido. MANUAL: el usuario tiene que elegir el lote.',
            'FEFO,MANUAL');

IF NOT EXISTS (SELECT 1 FROM dbo.configuracion WHERE clave = 'stock_dias_aviso_vencimiento')
    INSERT INTO dbo.configuracion (clave, valor, descripcion, valores_validos)
    VALUES ('stock_dias_aviso_vencimiento', '60',
            'Con cuantos dias de anticipacion la consulta de stock marca un lote como POR VENCER.',
            NULL);

PRINT 'Opciones de stock en dbo.configuracion al dia.';
GO

/* Cotizacion de PRUEBA para el dolar, para que se pueda recibir una OC en
   USD. El valor NO es el real: hay que cargar el del dia desde la pantalla. */
IF NOT EXISTS (SELECT 1 FROM dbo.Cotizaciones c
               JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = c.codigo_tipo_de_monedas
               WHERE m.nombre_tipo_de_monedas = 'USD')
BEGIN
    INSERT INTO dbo.Cotizaciones (codigo_tipo_de_monedas, fecha, valor, observacion)
    SELECT MIN(codigo_tipo_de_monedas), DATEADD(DAY, -30, CAST(GETDATE() AS DATE)), 7300,
           'VALOR DE PRUEBA cargado por stock.sql: reemplazar por la cotizacion real'
    FROM dbo.tipo_de_monedas WHERE nombre_tipo_de_monedas = 'USD' AND fecha_baja IS NULL;
    PRINT 'Cotizacion de prueba del USD cargada (7300). Reemplazarla por la real.';
END
GO

/* =========================================================================
   4. ObtenerCotizacion: cuanto vale 1 unidad de @moneda en moneda base a
      una fecha. La vigente es la ultima cargada con fecha <= @fecha.
      Devuelve 1 para la moneda base y NULL si no hay ninguna.
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.ObtenerCotizacion (@moneda INT, @fecha DATE)
RETURNS DECIMAL(18,6)
AS
BEGIN
    DECLARE @base INT = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT);
    IF @moneda IS NULL OR @moneda = @base RETURN 1;

    RETURN (SELECT TOP 1 valor
            FROM dbo.Cotizaciones
            WHERE codigo_tipo_de_monedas = @moneda
              AND fecha <= @fecha
              AND fecha_baja IS NULL
            ORDER BY fecha DESC);
END;
GO

/* =========================================================================
   5. SALDOS: dbo.Stock (producto + deposito + lote)
      CHECK cantidad >= 0: aunque alguien escribiera por fuera de
      RegistrarMovimiento, la base no acepta un saldo negativo.
      El indice unico trata dos NULL como iguales: un producto sin lote
      tiene UNA sola fila por deposito.
   ========================================================================= */
IF OBJECT_ID('dbo.Stock', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Stock (
        codigo_stock            INT IDENTITY(1,1) NOT NULL,
        codigo_producto         INT           NOT NULL,
        codigo_almacen          INT           NOT NULL,
        Codigo_lote             INT           NULL,
        cantidad                DECIMAL(18,4) NOT NULL CONSTRAINT DF_Stock_cantidad DEFAULT (0),
        fecha_ultimo_movimiento DATETIME      NULL,

        CONSTRAINT PK_Stock PRIMARY KEY (codigo_stock),
        CONSTRAINT FK_Stock_Producto FOREIGN KEY (codigo_producto) REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT FK_Stock_Almacen  FOREIGN KEY (codigo_almacen)  REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_Stock_Lote     FOREIGN KEY (Codigo_lote)     REFERENCES dbo.lote_productos (Codigo_lote),
        CONSTRAINT CK_Stock_no_negativo CHECK (cantidad >= 0)
    );
    PRINT 'dbo.Stock creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Stock_ubicacion' AND object_id = OBJECT_ID('dbo.Stock'))
    CREATE UNIQUE INDEX UX_Stock_ubicacion ON dbo.Stock (codigo_producto, codigo_almacen, Codigo_lote);
GO

/* =========================================================================
   6. COSTO PROMEDIO POR MONEDA (solo se usa con POR_MONEDA; la fila de la
      moneda base se mantiene siempre y coincide con productos.costo_promedio)
   ========================================================================= */
IF OBJECT_ID('dbo.Costos_Promedio', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Costos_Promedio (
        codigo_producto        INT           NOT NULL,
        codigo_tipo_de_monedas INT           NOT NULL,
        costo_promedio         DECIMAL(18,4) NOT NULL,
        fecha_actualizacion    DATETIME      NOT NULL CONSTRAINT DF_CostosProm_fecha DEFAULT (GETDATE()),

        CONSTRAINT PK_Costos_Promedio PRIMARY KEY (codigo_producto, codigo_tipo_de_monedas),
        CONSTRAINT FK_CostosProm_Producto FOREIGN KEY (codigo_producto) REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT FK_CostosProm_Moneda   FOREIGN KEY (codigo_tipo_de_monedas) REFERENCES dbo.tipo_de_monedas (codigo_tipo_de_monedas)
    );
    PRINT 'dbo.Costos_Promedio creada.';
END
GO

/* =========================================================================
   7. EL KARDEX: dbo.Movimientos_Stock
      cantidad con signo: + entra, - sale.
      costo_unitario: SIEMPRE en moneda base (lo que vale para el stock).
      codigo_tipo_de_monedas / costo_unitario_origen / tipo_cambio: como
      vino la compra, para poder rehacer la cuenta.
   ========================================================================= */
IF OBJECT_ID('dbo.Movimientos_Stock', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Movimientos_Stock (
        codigo_movimiento         INT IDENTITY(1,1) NOT NULL,
        fecha                     DATETIME      NOT NULL,   -- cuando paso
        tipo                      VARCHAR(25)   NOT NULL,
        codigo_producto           INT           NOT NULL,
        codigo_almacen            INT           NOT NULL,
        Codigo_lote               INT           NULL,
        cantidad                  DECIMAL(18,4) NOT NULL,
        costo_unitario            DECIMAL(18,4) NULL,
        codigo_tipo_de_monedas    INT           NULL,
        costo_unitario_origen     DECIMAL(18,4) NULL,
        tipo_cambio               DECIMAL(18,6) NULL,
        saldo_ubicacion           DECIMAL(18,4) NOT NULL,   -- producto+deposito+lote, despues del movimiento
        saldo_producto            DECIMAL(18,4) NOT NULL,   -- todo el producto, despues del movimiento
        costo_promedio_resultante DECIMAL(18,4) NULL,
        origen                    VARCHAR(30)   NULL,       -- 'RECEPCION', 'CONSULTA', ...
        codigo_origen             INT           NULL,       -- la linea del documento que lo genero
        numero_documento          VARCHAR(30)   NULL,       -- 'RM-000004', 'INICIAL', ...
        observacion               VARCHAR(255)  NULL,
        codusu                    INT           NOT NULL,
        fecha_alta                DATETIME      NOT NULL CONSTRAINT DF_MovStock_alta DEFAULT (GETDATE()),

        CONSTRAINT PK_Movimientos_Stock PRIMARY KEY (codigo_movimiento),
        CONSTRAINT FK_MovStock_Producto FOREIGN KEY (codigo_producto) REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT FK_MovStock_Almacen  FOREIGN KEY (codigo_almacen)  REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_MovStock_Lote     FOREIGN KEY (Codigo_lote)     REFERENCES dbo.lote_productos (Codigo_lote),
        CONSTRAINT FK_MovStock_Moneda   FOREIGN KEY (codigo_tipo_de_monedas) REFERENCES dbo.tipo_de_monedas (codigo_tipo_de_monedas),
        CONSTRAINT FK_MovStock_Usuario  FOREIGN KEY (codusu)          REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_MovStock_cantidad CHECK (cantidad <> 0),
        CONSTRAINT CK_MovStock_tipo CHECK (tipo IN (
            'STOCK_INICIAL', 'RECEPCION', 'ANULA_RECEPCION',
            'AJUSTE_ENTRADA', 'AJUSTE_SALIDA',
            'TRANSF_ENTRADA', 'TRANSF_SALIDA',
            'CONSUMO', 'ANULA_CONSUMO', 'VENTA', 'ANULA_VENTA'))
    );
    PRINT 'dbo.Movimientos_Stock creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_MovStock_producto' AND object_id = OBJECT_ID('dbo.Movimientos_Stock'))
    CREATE INDEX IX_MovStock_producto ON dbo.Movimientos_Stock (codigo_producto, codigo_movimiento)
        INCLUDE (codigo_almacen, Codigo_lote, cantidad, fecha);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_MovStock_origen' AND object_id = OBJECT_ID('dbo.Movimientos_Stock'))
    CREATE INDEX IX_MovStock_origen ON dbo.Movimientos_Stock (origen, codigo_origen);
GO

/* El kardex no se toca: ni UPDATE ni DELETE, venga de donde venga. */
CREATE OR ALTER TRIGGER dbo.TR_Movimientos_Stock_solo_agregar
ON dbo.Movimientos_Stock
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50001, N'El kardex no se modifica ni se borra: un error se corrige con otro movimiento.', 1;
END;
GO

/* =========================================================================
   8. ObtenerOCrearLote
      Busca el lote (producto + numero) y si no existe lo crea.
      - Sin numero pero con vencimiento: el numero se arma 'VTO-yyyymmdd'.
      - Sin numero ni vencimiento: devuelve NULL (producto sin lote).
      - Si el lote ya existe con OTRO vencimiento es un error de carga: el
        mismo lote no puede vencer en dos fechas.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.ObtenerOCrearLote
    @UsuarioID         INT,
    @codigo_producto   INT,
    @numero_lote       VARCHAR(50),
    @fecha_vencimiento DATE,
    @Codigo_lote       INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(400), @venc_actual DATE;

    SET @Codigo_lote  = NULL;
    SET @numero_lote  = NULLIF(LTRIM(RTRIM(@numero_lote)), '');

    IF @numero_lote IS NULL AND @fecha_vencimiento IS NULL RETURN;

    IF @numero_lote IS NULL
        SET @numero_lote = 'VTO-' + CONVERT(VARCHAR(8), @fecha_vencimiento, 112);

    SELECT @Codigo_lote = Codigo_lote, @venc_actual = Fecha_vencimiento
    FROM dbo.lote_productos WITH (UPDLOCK, HOLDLOCK)
    WHERE codigo_producto = @codigo_producto AND numero_lote = @numero_lote;

    IF @Codigo_lote IS NULL
    BEGIN
        INSERT INTO dbo.lote_productos (codigo_producto, numero_lote, Fecha_vencimiento, codesta, codusu, fecha_alta)
        VALUES (@codigo_producto, @numero_lote, @fecha_vencimiento, 6, @UsuarioID, GETDATE());
        SET @Codigo_lote = SCOPE_IDENTITY();
        RETURN;
    END

    IF @fecha_vencimiento IS NOT NULL AND @venc_actual IS NOT NULL AND @venc_actual <> @fecha_vencimiento
    BEGIN
        SET @msg = N'El lote ' + @numero_lote + N' de '
                 + ISNULL((SELECT nombre FROM dbo.productos WHERE codigo_producto = @codigo_producto), N'este producto')
                 + N' ya existe con vencimiento ' + CONVERT(NVARCHAR(10), @venc_actual, 103)
                 + N' y se cargo ' + CONVERT(NVARCHAR(10), @fecha_vencimiento, 103) + N'. Revisa el vencimiento.';
        THROW 50001, @msg, 1;
    END

    IF @venc_actual IS NULL AND @fecha_vencimiento IS NOT NULL
        UPDATE dbo.lote_productos
        SET Fecha_vencimiento = @fecha_vencimiento, fecha_modificacion = GETDATE(), usuario_modificacion = @UsuarioID
        WHERE Codigo_lote = @Codigo_lote;
END;
GO

/* =========================================================================
   9. RegistrarMovimiento - EL UNICO QUE ESCRIBE STOCK Y KARDEX

   @cantidad con signo: + entra, - sale.

   Costo:
     - Entrada CON costo (@costo_unitario_origen): se pasa a moneda base con
       la cotizacion vigente a @fecha y mueve el promedio ponderado:
           nuevo = (stock_antes * promedio + cantidad * costo) / (stock_antes + cantidad)
       stock_antes es el de TODO el producto (todos los depositos): el costo
       promedio es uno por producto.
     - Entrada SIN costo (un ajuste, la anulacion de un consumo): entra al
       promedio vigente y no lo mueve.
     - Salida: sale al promedio vigente y no lo mueve.
     - Salida con @revierte_costo = 1 (anular una recepcion): saca la entrada
       al costo al que entro y el promedio vuelve a donde estaba:
           nuevo = (stock_antes * promedio - cantidad * costo) / (stock_antes - cantidad)

   Si lo llaman sin transaccion abierta, abre la suya. Si ya hay una (la de
   GuardarRecepcion, por ejemplo) trabaja dentro de ella: un error deshace
   TODO, la recepcion incluida.

   El candado es la fila del producto en dbo.productos: dos movimientos del
   mismo producto se ponen en fila, asi el stock_antes y el promedio que
   lee cada uno son los de verdad.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.RegistrarMovimiento
    @UsuarioID             INT,
    @tipo                  VARCHAR(25),
    @fecha                 DATETIME,
    @codigo_producto       INT,
    @codigo_almacen        INT,
    @Codigo_lote           INT           = NULL,
    @cantidad              DECIMAL(18,4),
    @costo_unitario_origen DECIMAL(18,4) = NULL,
    @codigo_moneda         INT           = NULL,
    @origen                VARCHAR(30)   = NULL,
    @codigo_origen         INT           = NULL,
    @numero_documento      VARCHAR(30)   = NULL,
    @observacion           VARCHAR(255)  = NULL,
    @revierte_costo        BIT           = 0,
    @codigo_movimiento     INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);
    SET @codigo_movimiento = NULL;
    SET @fecha = ISNULL(@fecha, GETDATE());

    /* ---- el producto ---- */
    DECLARE @nombre NVARCHAR(300), @gestiona BIT, @pide_lote BIT;

    SELECT @nombre    = nombre,
           @gestiona  = ISNULL(gestiona_stock, 0),
           @pide_lote = CASE WHEN ISNULL(requiere_lote, 0) = 1 OR ISNULL(requiere_caducidad, 0) = 1 THEN 1 ELSE 0 END
    FROM dbo.productos WHERE codigo_producto = @codigo_producto;

    IF @nombre IS NULL
        THROW 50001, N'El producto no existe.', 1;

    /* Un servicio o un producto que no lleva stock no genera movimientos. */
    IF @gestiona = 0 RETURN;

    /* ---- validaciones ---- */
    DECLARE @entradas TABLE (t VARCHAR(25));
    INSERT INTO @entradas VALUES ('STOCK_INICIAL'),('RECEPCION'),('AJUSTE_ENTRADA'),('TRANSF_ENTRADA'),('ANULA_CONSUMO'),('ANULA_VENTA');
    DECLARE @salidas TABLE (t VARCHAR(25));
    INSERT INTO @salidas VALUES ('ANULA_RECEPCION'),('AJUSTE_SALIDA'),('TRANSF_SALIDA'),('CONSUMO'),('VENTA');

    IF @cantidad IS NULL OR @cantidad = 0
        THROW 50001, N'La cantidad del movimiento no puede ser cero.', 1;

    IF EXISTS (SELECT 1 FROM @entradas WHERE t = @tipo) AND @cantidad < 0
        THROW 50001, N'Un movimiento de entrada no puede tener cantidad negativa.', 1;

    IF EXISTS (SELECT 1 FROM @salidas WHERE t = @tipo) AND @cantidad > 0
        THROW 50001, N'Un movimiento de salida tiene que llevar cantidad negativa.', 1;

    IF NOT EXISTS (SELECT 1 FROM @entradas WHERE t = @tipo) AND NOT EXISTS (SELECT 1 FROM @salidas WHERE t = @tipo)
        THROW 50001, N'Tipo de movimiento de stock desconocido.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen)
        THROW 50001, N'El deposito no existe.', 1;

    IF @pide_lote = 1 AND @Codigo_lote IS NULL
    BEGIN
        SET @msg = @nombre + N' se maneja por lote: el movimiento tiene que decir de que lote es.';
        THROW 50001, @msg, 1;
    END

    IF @Codigo_lote IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.lote_productos WHERE Codigo_lote = @Codigo_lote AND codigo_producto = @codigo_producto)
    BEGIN
        SET @msg = N'El lote elegido no es de ' + @nombre + N'.';
        THROW 50001, @msg, 1;
    END

    /* ---- opciones de la empresa ---- */
    DECLARE @base INT         = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT);
    DECLARE @modo VARCHAR(20) = dbo.ObtenerConfiguracion('stock_costeo_moneda', 'MONEDA_BASE');

    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;

    BEGIN TRY
        IF @propia = 1 BEGIN TRANSACTION;

        /* Candado del producto. */
        DECLARE @prom_antes DECIMAL(18,4);
        UPDATE dbo.productos SET @prom_antes = costo_promedio = costo_promedio
        WHERE codigo_producto = @codigo_producto;

        DECLARE @stock_antes DECIMAL(18,4) =
            ISNULL((SELECT SUM(cantidad) FROM dbo.Stock WHERE codigo_producto = @codigo_producto), 0);

        DECLARE @codigo_stock INT, @saldo_antes DECIMAL(18,4);
        SELECT @codigo_stock = codigo_stock, @saldo_antes = cantidad
        FROM dbo.Stock WITH (UPDLOCK, HOLDLOCK)
        WHERE codigo_producto = @codigo_producto
          AND codigo_almacen  = @codigo_almacen
          AND (Codigo_lote = @Codigo_lote OR (Codigo_lote IS NULL AND @Codigo_lote IS NULL));
        SET @saldo_antes = ISNULL(@saldo_antes, 0);

        /* ---- NO HAY STOCK NEGATIVO ---- */
        IF @saldo_antes + @cantidad < 0
        BEGIN
            SET @msg = N'No hay stock suficiente de ' + @nombre
                     + N' en ' + ISNULL((SELECT nombre_almacen FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen), N'el deposito')
                     + ISNULL(N' (lote ' + (SELECT numero_lote FROM dbo.lote_productos WHERE Codigo_lote = @Codigo_lote) + N')', N'')
                     + N': hay ' + FORMAT(@saldo_antes, 'G29') + N' y se quieren sacar ' + FORMAT(-@cantidad, 'G29') + N'.';
            THROW 50001, @msg, 1;
        END

        /* ---- costo ---- */
        DECLARE @moneda INT = NULL, @tc DECIMAL(18,6) = NULL, @costo_base DECIMAL(18,4) = NULL;
        DECLARE @prom_nuevo DECIMAL(18,4) = @prom_antes;
        DECLARE @costo_mov DECIMAL(18,4);

        IF @costo_unitario_origen IS NOT NULL
        BEGIN
            IF @costo_unitario_origen < 0
                THROW 50001, N'El costo no puede ser negativo.', 1;

            SET @moneda = ISNULL(@codigo_moneda, @base);
            SET @tc     = dbo.ObtenerCotizacion(@moneda, CAST(@fecha AS DATE));

            IF @tc IS NULL AND @modo <> 'POR_MONEDA'
            BEGIN
                SET @msg = N'No hay cotizacion de '
                         + ISNULL((SELECT nombre_tipo_de_monedas FROM dbo.tipo_de_monedas WHERE codigo_tipo_de_monedas = @moneda), N'la moneda de la compra')
                         + N' al ' + CONVERT(NVARCHAR(10), @fecha, 103)
                         + N'. Cargala en Configuracion > Cotizaciones y volve a intentar.';
                THROW 50001, @msg, 1;
            END

            SET @costo_base = @costo_unitario_origen * @tc;   -- NULL si no hay cotizacion
        END

        IF @cantidad > 0 AND @costo_base IS NOT NULL
        BEGIN
            /* Entrada con costo: mueve el promedio. */
            SET @prom_nuevo = CASE
                WHEN @stock_antes <= 0 OR @prom_antes IS NULL THEN @costo_base
                ELSE (@stock_antes * @prom_antes + @cantidad * @costo_base) / (@stock_antes + @cantidad)
            END;
            SET @costo_mov = @costo_base;
        END
        ELSE IF @cantidad < 0 AND @revierte_costo = 1 AND @costo_base IS NOT NULL
        BEGIN
            /* Se deshace una entrada: el promedio vuelve atras. Si no queda
               stock, o la cuenta da un disparate, se deja como estaba. */
            IF @stock_antes + @cantidad > 0
                SET @prom_nuevo = (@stock_antes * @prom_antes + @cantidad * @costo_base) / (@stock_antes + @cantidad);
            IF @prom_nuevo IS NULL OR @prom_nuevo < 0 SET @prom_nuevo = @prom_antes;
            SET @costo_mov = @costo_base;
        END
        ELSE
            SET @costo_mov = @prom_antes;

        IF ISNULL(@prom_nuevo, -1) <> ISNULL(@prom_antes, -1)
            UPDATE dbo.productos SET costo_promedio = @prom_nuevo WHERE codigo_producto = @codigo_producto;

        /* La fila de la moneda base en Costos_Promedio acompana siempre a
           productos.costo_promedio. */
        IF @prom_nuevo IS NOT NULL AND @base IS NOT NULL AND @base > 0
        BEGIN
            UPDATE dbo.Costos_Promedio SET costo_promedio = @prom_nuevo, fecha_actualizacion = GETDATE()
            WHERE codigo_producto = @codigo_producto AND codigo_tipo_de_monedas = @base;
            IF @@ROWCOUNT = 0
                INSERT INTO dbo.Costos_Promedio (codigo_producto, codigo_tipo_de_monedas, costo_promedio)
                VALUES (@codigo_producto, @base, @prom_nuevo);
        END

        /* POR_MONEDA: el promedio en la moneda de la compra, sin convertir. */
        IF @modo = 'POR_MONEDA' AND @cantidad > 0 AND @costo_unitario_origen IS NOT NULL AND @moneda <> @base
        BEGIN
            DECLARE @pm DECIMAL(18,4) = (SELECT costo_promedio FROM dbo.Costos_Promedio WITH (UPDLOCK)
                                         WHERE codigo_producto = @codigo_producto AND codigo_tipo_de_monedas = @moneda);
            DECLARE @pm_nuevo DECIMAL(18,4) = CASE
                WHEN @pm IS NULL OR @stock_antes <= 0 THEN @costo_unitario_origen
                ELSE (@stock_antes * @pm + @cantidad * @costo_unitario_origen) / (@stock_antes + @cantidad)
            END;

            IF @pm IS NULL
                INSERT INTO dbo.Costos_Promedio (codigo_producto, codigo_tipo_de_monedas, costo_promedio)
                VALUES (@codigo_producto, @moneda, @pm_nuevo);
            ELSE
                UPDATE dbo.Costos_Promedio SET costo_promedio = @pm_nuevo, fecha_actualizacion = GETDATE()
                WHERE codigo_producto = @codigo_producto AND codigo_tipo_de_monedas = @moneda;
        END

        /* ---- saldo ---- */
        IF @codigo_stock IS NULL
            INSERT INTO dbo.Stock (codigo_producto, codigo_almacen, Codigo_lote, cantidad, fecha_ultimo_movimiento)
            VALUES (@codigo_producto, @codigo_almacen, @Codigo_lote, @cantidad, GETDATE());
        ELSE
            UPDATE dbo.Stock SET cantidad = cantidad + @cantidad, fecha_ultimo_movimiento = GETDATE()
            WHERE codigo_stock = @codigo_stock;

        /* ---- kardex ---- */
        INSERT INTO dbo.Movimientos_Stock
            (fecha, tipo, codigo_producto, codigo_almacen, Codigo_lote, cantidad,
             costo_unitario, codigo_tipo_de_monedas, costo_unitario_origen, tipo_cambio,
             saldo_ubicacion, saldo_producto, costo_promedio_resultante,
             origen, codigo_origen, numero_documento, observacion, codusu)
        VALUES
            (@fecha, @tipo, @codigo_producto, @codigo_almacen, @Codigo_lote, @cantidad,
             @costo_mov, @moneda, @costo_unitario_origen, @tc,
             @saldo_antes + @cantidad, @stock_antes + @cantidad, @prom_nuevo,
             @origen, @codigo_origen, @numero_documento, NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID);

        SET @codigo_movimiento = SCOPE_IDENTITY();

        IF @propia = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @propia = 1 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* =========================================================================
   10. RegistrarSalidaStock - una salida que puede repartirse en lotes
       Es la que van a usar los consumos de las consultas y las ventas
       (etapa 3). @cantidad va POSITIVA: es lo que se quiere sacar.

       - Producto sin lote, o con @Codigo_lote elegido: una sola salida.
       - Producto con lote y sin lote elegido:
           FEFO   -> sale del que vence primero, saltando los vencidos, y
                     si uno no alcanza sigue con el siguiente.
           MANUAL -> error: hay que elegir el lote.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.RegistrarSalidaStock
    @UsuarioID        INT,
    @tipo             VARCHAR(25),
    @fecha            DATETIME,
    @codigo_producto  INT,
    @codigo_almacen   INT,
    @cantidad         DECIMAL(18,4),
    @Codigo_lote      INT          = NULL,
    @origen           VARCHAR(30)  = NULL,
    @codigo_origen    INT          = NULL,
    @numero_documento VARCHAR(30)  = NULL,
    @observacion      VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500), @nombre NVARCHAR(300), @gestiona BIT, @pide_lote BIT;
    SET @fecha = ISNULL(@fecha, GETDATE());

    SELECT @nombre    = nombre,
           @gestiona  = ISNULL(gestiona_stock, 0),
           @pide_lote = CASE WHEN ISNULL(requiere_lote, 0) = 1 OR ISNULL(requiere_caducidad, 0) = 1 THEN 1 ELSE 0 END
    FROM dbo.productos WHERE codigo_producto = @codigo_producto;

    IF @nombre IS NULL THROW 50001, N'El producto no existe.', 1;
    IF @gestiona = 0 RETURN;
    IF @cantidad IS NULL OR @cantidad <= 0 THROW 50001, N'La cantidad a sacar tiene que ser mayor que cero.', 1;

    IF @pide_lote = 0 OR @Codigo_lote IS NOT NULL
    BEGIN
        DECLARE @neg DECIMAL(18,4) = -@cantidad;
        EXEC dbo.RegistrarMovimiento @UsuarioID, @tipo, @fecha, @codigo_producto, @codigo_almacen, @Codigo_lote,
             @neg, NULL, NULL, @origen, @codigo_origen, @numero_documento, @observacion, 0;
        RETURN;
    END

    IF dbo.ObtenerConfiguracion('stock_politica_lote', 'FEFO') = 'MANUAL'
    BEGIN
        SET @msg = @nombre + N' se maneja por lote y la empresa eligio que el lote lo decida el usuario: elegi de que lote sale.';
        THROW 50001, @msg, 1;
    END

    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;

    BEGIN TRY
        IF @propia = 1 BEGIN TRANSACTION;

        /* Mismo candado que RegistrarMovimiento, tomado ANTES de mirar que
           lotes hay: si no, otro consumo podria llevarse el lote entre la
           lectura y la salida. */
        UPDATE dbo.productos SET costo_promedio = costo_promedio WHERE codigo_producto = @codigo_producto;

        DECLARE @hoy DATE = CAST(@fecha AS DATE);
        DECLARE @disponible DECIMAL(18,4) =
            ISNULL((SELECT SUM(s.cantidad)
                    FROM dbo.Stock s
                    JOIN dbo.lote_productos l ON l.Codigo_lote = s.Codigo_lote
                    WHERE s.codigo_producto = @codigo_producto AND s.codigo_almacen = @codigo_almacen
                      AND s.cantidad > 0
                      AND (l.Fecha_vencimiento IS NULL OR l.Fecha_vencimiento >= @hoy)), 0);

        IF @disponible < @cantidad
        BEGIN
            SET @msg = N'No hay stock sin vencer suficiente de ' + @nombre + N' en '
                     + ISNULL((SELECT nombre_almacen FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen), N'el deposito')
                     + N': hay ' + FORMAT(@disponible, 'G29') + N' y se necesitan ' + FORMAT(@cantidad, 'G29') + N'.';
            THROW 50001, @msg, 1;
        END

        DECLARE @falta DECIMAL(18,4) = @cantidad, @lote INT, @hay DECIMAL(18,4), @saca DECIMAL(18,4);

        DECLARE c CURSOR LOCAL FAST_FORWARD FOR
            SELECT s.Codigo_lote, s.cantidad
            FROM dbo.Stock s
            JOIN dbo.lote_productos l ON l.Codigo_lote = s.Codigo_lote
            WHERE s.codigo_producto = @codigo_producto AND s.codigo_almacen = @codigo_almacen
              AND s.cantidad > 0
              AND (l.Fecha_vencimiento IS NULL OR l.Fecha_vencimiento >= @hoy)
            ORDER BY CASE WHEN l.Fecha_vencimiento IS NULL THEN 1 ELSE 0 END, l.Fecha_vencimiento, l.Codigo_lote;

        OPEN c;
        FETCH NEXT FROM c INTO @lote, @hay;
        WHILE @@FETCH_STATUS = 0 AND @falta > 0
        BEGIN
            SET @saca = CASE WHEN @hay < @falta THEN @hay ELSE @falta END;
            SET @neg  = -@saca;
            EXEC dbo.RegistrarMovimiento @UsuarioID, @tipo, @fecha, @codigo_producto, @codigo_almacen, @lote,
                 @neg, NULL, NULL, @origen, @codigo_origen, @numero_documento, @observacion, 0;
            SET @falta = @falta - @saca;
            FETCH NEXT FROM c INTO @lote, @hay;
        END
        CLOSE c; DEALLOCATE c;

        IF @propia = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @propia = 1 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* =========================================================================
   11. GuardarRecepcion - la misma de recepcion.sql MAS la entrada de stock
       Lo nuevo es el bloque "STOCK", justo antes de recalcular la OC.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarRecepcion
    @UsuarioID       INT,
    @codigo_compras  INT,
    @fecha           DATE,
    @codigo_almacen  INT,
    @numero_remito   VARCHAR(30)  = NULL,
    @observacion     VARCHAR(255) = NULL,
    @lineas          NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(400);

    /* ---- permiso (mismo criterio que el resto de los procedimientos) ---- */
    IF NOT EXISTS (SELECT 1
                   FROM dbo.UsuariosRoles ur
                   JOIN dbo.PermisosRoles pr ON pr.codrol = ur.codrol AND pr.estado = 'SI'
                   JOIN dbo.Permisos p       ON p.codper  = pr.codper
                   WHERE ur.codusu = @UsuarioID AND p.nomper = 'Guardar')
        THROW 50001, N'No tienes permiso para registrar recepciones.', 1;

    /* ---- la OC ---- */
    DECLARE @estado_oc VARCHAR(15), @numero_oc VARCHAR(20);

    SELECT @estado_oc = estado_aprobacion, @numero_oc = numero_oc
    FROM dbo.Compras
    WHERE codigo_compras = @codigo_compras AND fecha_baja IS NULL;

    IF @numero_oc IS NULL
        THROW 50001, N'La orden de compra no existe o esta anulada.', 1;

    IF ISNULL(@estado_oc, '') <> 'APROBADA'
    BEGIN
        SET @msg = N'La orden ' + @numero_oc + N' todavia no esta aprobada: no se puede recibir.';
        THROW 50001, @msg, 1;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'El deposito elegido no existe o esta dado de baja.', 1;

    IF @fecha IS NULL OR @fecha > CAST(GETDATE() AS DATE)
        THROW 50001, N'La fecha de recepcion no puede ser futura.', 1;

    IF ISJSON(@lineas) <> 1
        THROW 50001, N'El detalle de la recepcion llego mal armado.', 1;

    /* ---- las lineas ---- */
    DECLARE @l TABLE (
        codigo_detalle_compra INT,
        cantidad              INT,
        numero_lote           VARCHAR(50),
        fecha_vencimiento     DATE
    );

    INSERT INTO @l (codigo_detalle_compra, cantidad, numero_lote, fecha_vencimiento)
    SELECT codigo_detalle_compra,
           cantidad,
           NULLIF(LTRIM(RTRIM(numero_lote)), ''),
           fecha_vencimiento
    FROM OPENJSON(@lineas)
    WITH (codigo_detalle_compra INT         '$.codigo_detalle_compra',
          cantidad              INT         '$.cantidad',
          numero_lote           VARCHAR(50) '$.numero_lote',
          fecha_vencimiento     DATE        '$.fecha_vencimiento');

    /* Los renglones que no llegaron en esta entrega. */
    DELETE FROM @l WHERE cantidad IS NULL OR cantidad = 0;

    IF NOT EXISTS (SELECT 1 FROM @l)
        THROW 50001, N'No se cargo ninguna cantidad recibida.', 1;

    IF EXISTS (SELECT 1 FROM @l WHERE cantidad < 0)
        THROW 50001, N'Una cantidad recibida no puede ser negativa.', 1;

    IF EXISTS (SELECT codigo_detalle_compra FROM @l GROUP BY codigo_detalle_compra HAVING COUNT(*) > 1)
        THROW 50001, N'Un renglon de la orden aparece dos veces en la recepcion.', 1;

    IF EXISTS (SELECT 1 FROM @l l
               WHERE NOT EXISTS (SELECT 1 FROM dbo.Detalles_Compras d
                                 WHERE d.codigo_detalle_compra = l.codigo_detalle_compra
                                   AND d.codigo_compras = @codigo_compras))
        THROW 50001, N'Hay renglones que no pertenecen a esta orden de compra.', 1;

    /* Lote y vencimiento, solo donde el producto los pide. */
    SELECT TOP 1 @msg = N'Falta el numero de lote de ' + ISNULL(pr.nombre, N'un producto') + N'.'
    FROM @l l
    JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra
    JOIN dbo.productos pr       ON pr.codigo_producto = d.codigo_producto
    WHERE pr.requiere_lote = 1 AND l.numero_lote IS NULL;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    SELECT TOP 1 @msg = N'Falta la fecha de vencimiento de ' + ISNULL(pr.nombre, N'un producto') + N'.'
    FROM @l l
    JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra
    JOIN dbo.productos pr       ON pr.codigo_producto = d.codigo_producto
    WHERE pr.requiere_caducidad = 1 AND l.fecha_vencimiento IS NULL;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* Un producto que llega vencido no se recibe: se devuelve. */
    SELECT TOP 1 @msg = N'El vencimiento de ' + ISNULL(pr.nombre, N'un producto')
                      + N' es anterior a la fecha de recepcion: llego vencido.'
    FROM @l l
    JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra
    JOIN dbo.productos pr       ON pr.codigo_producto = d.codigo_producto
    WHERE l.fecha_vencimiento IS NOT NULL AND l.fecha_vencimiento < @fecha;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* ---- escritura ---- */
    DECLARE @codigo_recepcion INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* Una recepcion por OC a la vez. Sin este candado, dos personas
           recibiendo la misma orden al mismo tiempo leen el mismo pendiente
           y entre las dos reciben el doble. Se libera solo al terminar la
           transaccion. */
        DECLARE @recurso NVARCHAR(100) = N'recepcion_OC_' + CAST(@codigo_compras AS NVARCHAR(20));
        EXEC sp_getapplock @Resource = @recurso, @LockMode = 'Exclusive',
                           @LockOwner = 'Transaction', @LockTimeout = 10000;

        /* El pendiente se calcula RECIEN ACA, con el candado tomado. */
        SELECT TOP 1 @msg = N'De ' + ISNULL(pr.nombre, N'un producto') + N' faltan recibir '
                          + CAST(d.cantidad - ISNULL(r.recibido, 0) AS NVARCHAR(20))
                          + N' y se cargaron ' + CAST(l.cantidad AS NVARCHAR(20))
                          + N'. No se puede recibir mas de lo que pidio la orden.'
        FROM @l l
        JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra
        LEFT JOIN dbo.productos pr  ON pr.codigo_producto = d.codigo_producto
        OUTER APPLY (SELECT SUM(dr.cantidad) AS recibido
                     FROM dbo.Detalles_Recepcion dr
                     JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = dr.codigo_recepcion
                     WHERE dr.codigo_detalle_compra = d.codigo_detalle_compra
                       AND rm.fecha_baja IS NULL) r
        WHERE l.cantidad > d.cantidad - ISNULL(r.recibido, 0);
        IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

        INSERT INTO dbo.Recepciones_Mercaderia
            (codigo_compras, fecha, codigo_almacen, numero_remito, observacion, codusu, fecha_alta)
        VALUES
            (@codigo_compras, @fecha, @codigo_almacen,
             NULLIF(LTRIM(RTRIM(@numero_remito)), ''), NULLIF(LTRIM(RTRIM(@observacion)), ''),
             @UsuarioID, GETDATE());

        SET @codigo_recepcion = SCOPE_IDENTITY();

        UPDATE dbo.Recepciones_Mercaderia
        SET numero_rm = 'RM-' + RIGHT('000000' + CAST(@codigo_recepcion AS VARCHAR(20)), 6)
        WHERE codigo_recepcion = @codigo_recepcion;

        INSERT INTO dbo.Detalles_Recepcion
            (codigo_recepcion, codigo_detalle_compra, codigo_producto, cantidad, numero_lote, fecha_vencimiento)
        SELECT @codigo_recepcion, l.codigo_detalle_compra, d.codigo_producto,
               l.cantidad, l.numero_lote, l.fecha_vencimiento
        FROM @l l
        JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = l.codigo_detalle_compra;

        /* ---- STOCK (stock.sql) ----
           Cada linea entra al deposito de la recepcion, en su lote, al
           precio de la linea de la OC y en la moneda de la OC. Todo dentro
           de ESTA transaccion: si una linea no puede entrar (falta la
           cotizacion, un lote con otro vencimiento) no entra ninguna y la
           recepcion tampoco se graba. */
        DECLARE @numero_rm_mov VARCHAR(20) = (SELECT numero_rm FROM dbo.Recepciones_Mercaderia WHERE codigo_recepcion = @codigo_recepcion);
        DECLARE @moneda_oc INT = (SELECT codigo_tipo_de_monedas FROM dbo.Compras WHERE codigo_compras = @codigo_compras);
        /* El dia de la recepcion con la hora actual: el kardex ordena por hora. */
        DECLARE @fecha_mov DATETIME = CAST(@fecha AS DATETIME) + CAST(CAST(GETDATE() AS TIME) AS DATETIME);

        DECLARE @d_id INT, @d_prod INT, @d_cant DECIMAL(18,4), @d_lote_num VARCHAR(50),
                @d_venc DATE, @d_precio DECIMAL(18,4), @d_lote INT;

        DECLARE cur_rec CURSOR LOCAL FAST_FORWARD FOR
            SELECT dr.codigo_detalle_recepcion, dr.codigo_producto, dr.cantidad,
                   dr.numero_lote, dr.fecha_vencimiento, d.precio
            FROM dbo.Detalles_Recepcion dr
            JOIN dbo.Detalles_Compras d ON d.codigo_detalle_compra = dr.codigo_detalle_compra
            WHERE dr.codigo_recepcion = @codigo_recepcion
            ORDER BY dr.codigo_detalle_recepcion;

        OPEN cur_rec;
        FETCH NEXT FROM cur_rec INTO @d_id, @d_prod, @d_cant, @d_lote_num, @d_venc, @d_precio;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.ObtenerOCrearLote @UsuarioID, @d_prod, @d_lote_num, @d_venc, @d_lote OUTPUT;

            IF @d_lote IS NOT NULL
                UPDATE dr
                SET dr.Codigo_lote = @d_lote, dr.numero_lote = l.numero_lote
                FROM dbo.Detalles_Recepcion dr
                JOIN dbo.lote_productos l ON l.Codigo_lote = @d_lote
                WHERE dr.codigo_detalle_recepcion = @d_id;

            EXEC dbo.RegistrarMovimiento @UsuarioID, 'RECEPCION', @fecha_mov, @d_prod, @codigo_almacen, @d_lote,
                 @d_cant, @d_precio, @moneda_oc, 'RECEPCION', @d_id, @numero_rm_mov, NULL, 0;

            FETCH NEXT FROM cur_rec INTO @d_id, @d_prod, @d_cant, @d_lote_num, @d_venc, @d_precio;
        END
        CLOSE cur_rec;
        DEALLOCATE cur_rec;

        EXEC dbo.RecalcularRecepcionCompra @codigo_compras;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT r.codigo_recepcion AS CodigoRecepcion, r.numero_rm,
           c.estado_recepcion
    FROM dbo.Recepciones_Mercaderia r
    JOIN dbo.Compras c ON c.codigo_compras = r.codigo_compras
    WHERE r.codigo_recepcion = @codigo_recepcion;
END;
GO

/* =========================================================================
   12. EliminarRecepcion - anula Y saca del stock lo que habia entrado
       Si parte de esa mercaderia ya se uso (se consumio, se vendio, se
       paso a otro deposito) la recepcion NO se puede anular: sacar lo que
       ya no esta dejaria el stock negativo. Primero hay que revertir lo que
       la uso, o hacer un ajuste.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.EliminarRecepcion
    @UsuarioID        INT,
    @codigo_recepcion INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);

    IF NOT EXISTS (SELECT 1
                   FROM dbo.UsuariosRoles ur
                   JOIN dbo.PermisosRoles pr ON pr.codrol = ur.codrol AND pr.estado = 'SI'
                   JOIN dbo.Permisos p       ON p.codper  = pr.codper
                   WHERE ur.codusu = @UsuarioID AND p.nomper = 'Eliminar')
        THROW 50001, N'No tienes permiso para anular recepciones.', 1;

    DECLARE @codigo_compras INT, @numero_rm VARCHAR(20);

    SELECT @codigo_compras = codigo_compras, @numero_rm = numero_rm
    FROM dbo.Recepciones_Mercaderia
    WHERE codigo_recepcion = @codigo_recepcion AND fecha_baja IS NULL;

    IF @codigo_compras IS NULL
        THROW 50001, N'La recepcion no existe o ya esta anulada.', 1;

    DECLARE @base INT = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT);

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Recepciones_Mercaderia
        SET fecha_baja = GETDATE(), usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
        WHERE codigo_recepcion = @codigo_recepcion;

        /* Cada entrada de stock de esta recepcion, que todavia no se haya
           revertido, sale por el mismo deposito y lote y al costo al que
           entro: el promedio vuelve a donde estaba. */
        DECLARE @m_prod INT, @m_alm INT, @m_lote INT, @m_cant DECIMAL(18,4),
                @m_costo DECIMAL(18,4), @m_det INT, @neg DECIMAL(18,4), @hay DECIMAL(18,4);

        DECLARE cur_anula CURSOR LOCAL FAST_FORWARD FOR
            SELECT m.codigo_producto, m.codigo_almacen, m.Codigo_lote, m.cantidad, m.costo_unitario, m.codigo_origen
            FROM dbo.Movimientos_Stock m
            JOIN dbo.Detalles_Recepcion dr ON dr.codigo_detalle_recepcion = m.codigo_origen
            WHERE m.origen = 'RECEPCION' AND m.tipo = 'RECEPCION'
              AND dr.codigo_recepcion = @codigo_recepcion
              AND NOT EXISTS (SELECT 1 FROM dbo.Movimientos_Stock x
                              WHERE x.origen = 'RECEPCION' AND x.tipo = 'ANULA_RECEPCION'
                                AND x.codigo_origen = m.codigo_origen)
            ORDER BY m.codigo_movimiento;

        OPEN cur_anula;
        FETCH NEXT FROM cur_anula INTO @m_prod, @m_alm, @m_lote, @m_cant, @m_costo, @m_det;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @hay = ISNULL((SELECT cantidad FROM dbo.Stock
                               WHERE codigo_producto = @m_prod AND codigo_almacen = @m_alm
                                 AND (Codigo_lote = @m_lote OR (Codigo_lote IS NULL AND @m_lote IS NULL))), 0);

            IF @hay < @m_cant
            BEGIN
                SET @msg = N'No se puede anular ' + @numero_rm + N': de '
                         + ISNULL((SELECT nombre FROM dbo.productos WHERE codigo_producto = @m_prod), N'un producto')
                         + N' entraron ' + FORMAT(@m_cant, 'G29') + N' y en el deposito quedan ' + FORMAT(@hay, 'G29')
                         + N'. Lo que falta ya se uso; primero hay que revertir ese movimiento o hacer un ajuste.';
                THROW 50001, @msg, 1;
            END

            SET @neg = -@m_cant;
            EXEC dbo.RegistrarMovimiento @UsuarioID, 'ANULA_RECEPCION', NULL, @m_prod, @m_alm, @m_lote,
                 @neg, @m_costo, @base, 'RECEPCION', @m_det, @numero_rm, 'Anulacion de la recepcion', 1;

            FETCH NEXT FROM cur_anula INTO @m_prod, @m_alm, @m_lote, @m_cant, @m_costo, @m_det;
        END
        CLOSE cur_anula;
        DEALLOCATE cur_anula;

        EXEC dbo.RecalcularRecepcionCompra @codigo_compras;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_recepcion AS CodigoRecepcion;
END;
GO

/* =========================================================================
   13. EliminarLote - la de siempre, pero un lote con stock o con historia
       ya no se borra (antes era un DELETE sin mirar nada). Mismo estilo de
       errores (RAISERROR) que usa la pantalla de Lotes.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.EliminarLote
    @UsuarioID INT,
    @Codigo_lote INT
AS
BEGIN
    DECLARE @PuedeEliminar BIT = 0;

    SELECT @PuedeEliminar = MAX(CASE WHEN p.nomper = 'Eliminar' THEN 1 ELSE 0 END)
    FROM Usuarios u
    LEFT JOIN UsuariosRoles ur ON u.codusu = ur.codusu
    LEFT JOIN PermisosRoles pr ON ur.codrol = pr.codrol
    LEFT JOIN Permisos p ON pr.codper = p.codper
    WHERE u.codusu = @UsuarioID;

    IF (@PuedeEliminar = 0)
    BEGIN
        RAISERROR ('No tienes permiso para eliminar.', 16, 1);
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM dbo.Movimientos_Stock  WHERE Codigo_lote = @Codigo_lote)
       OR EXISTS (SELECT 1 FROM dbo.Stock              WHERE Codigo_lote = @Codigo_lote)
       OR EXISTS (SELECT 1 FROM dbo.Detalles_Recepcion WHERE Codigo_lote = @Codigo_lote)
    BEGIN
        RAISERROR ('El lote tiene movimientos de stock: no se puede eliminar.', 16, 1);
        RETURN;
    END

    DELETE FROM lote_productos WHERE Codigo_lote = @Codigo_lote;
END;
GO

/* =========================================================================
   14. STOCK INICIAL INVENTADO (lo pidio Marco para poder probar)

   Solo corre si todavia no hay ningun STOCK_INICIAL: correr el script de
   nuevo no duplica.

   Que se inventa:
     - Dos depositos: San lorenzo (1) y Nemby (5); si alguno no existe, los
       dos primeros activos.
     - Cantidad por producto: entre 10 y 40 en el primero, la mitad en el
       segundo.
     - Costo: el costo_estandar del producto (en moneda base). En el
       segundo deposito un 5% mas caro, para que se vea moverse el promedio.
     - Productos con lote o vencimiento: DOS lotes,
         INI-<codigo>-A  vence en 6 a 10 meses  (60%)
         INI-<codigo>-B  vence en 25 dias       (40%) -> sale POR VENCER y
                                                         es el que FEFO saca primero.
   ========================================================================= */
SET XACT_ABORT ON;   -- un error en cualquier producto deshace TODA la carga

IF NOT EXISTS (SELECT 1 FROM dbo.Movimientos_Stock WHERE tipo = 'STOCK_INICIAL')
BEGIN
    DECLARE @usu INT = (SELECT TOP 1 codusu FROM dbo.Usuarios WHERE nomusu = 'marozu');
    IF @usu IS NULL SET @usu = (SELECT MIN(codusu) FROM dbo.Usuarios);

    DECLARE @a1 INT = (SELECT codigo_almacen FROM dbo.almacenes WHERE codigo_almacen = 1 AND fecha_baja IS NULL);
    DECLARE @a2 INT = (SELECT codigo_almacen FROM dbo.almacenes WHERE codigo_almacen = 5 AND fecha_baja IS NULL);
    IF @a1 IS NULL SET @a1 = (SELECT MIN(codigo_almacen) FROM dbo.almacenes WHERE fecha_baja IS NULL);
    IF @a2 IS NULL OR @a2 = @a1
        SET @a2 = (SELECT MIN(codigo_almacen) FROM dbo.almacenes WHERE fecha_baja IS NULL AND codigo_almacen <> @a1);

    DECLARE @base INT = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT);
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    DECLARE @p INT, @costo DECIMAL(18,4), @con_lote BIT, @q DECIMAL(18,4), @qa DECIMAL(18,4),
            @alm INT, @vuelta INT, @c DECIMAL(18,4), @la INT, @lb INT, @num VARCHAR(50), @venc DATE;

    DECLARE cur_ini CURSOR LOCAL FAST_FORWARD FOR
        SELECT codigo_producto,
               ISNULL(NULLIF(costo_estandar, 0), 1000),
               CASE WHEN ISNULL(requiere_lote, 0) = 1 OR ISNULL(requiere_caducidad, 0) = 1 THEN 1 ELSE 0 END
        FROM dbo.productos
        WHERE ISNULL(gestiona_stock, 0) = 1 AND fecha_baja IS NULL
        ORDER BY codigo_producto;

    BEGIN TRANSACTION;

    OPEN cur_ini;
    FETCH NEXT FROM cur_ini INTO @p, @costo, @con_lote;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @la = NULL; SET @lb = NULL;

        IF @con_lote = 1
        BEGIN
            SET @num  = 'INI-' + CAST(@p AS VARCHAR(10)) + '-A';
            SET @venc = DATEADD(MONTH, 6 + (@p % 5), @hoy);
            EXEC dbo.ObtenerOCrearLote @usu, @p, @num, @venc, @la OUTPUT;

            SET @num  = 'INI-' + CAST(@p AS VARCHAR(10)) + '-B';
            SET @venc = DATEADD(DAY, 25, @hoy);
            EXEC dbo.ObtenerOCrearLote @usu, @p, @num, @venc, @lb OUTPUT;
        END

        SET @vuelta = 1;
        WHILE @vuelta <= 2
        BEGIN
            SET @alm = CASE WHEN @vuelta = 1 THEN @a1 ELSE @a2 END;
            SET @q   = CASE WHEN @vuelta = 1 THEN ((@p % 7) + 2) * 5 ELSE CEILING((((@p % 7) + 2) * 5) / 2.0) END;
            SET @c   = CASE WHEN @vuelta = 1 THEN @costo ELSE ROUND(@costo * 1.05, 2) END;

            IF @alm IS NOT NULL
            BEGIN
                IF @con_lote = 0
                    EXEC dbo.RegistrarMovimiento @usu, 'STOCK_INICIAL', NULL, @p, @alm, NULL,
                         @q, @c, @base, 'STOCK_INICIAL', NULL, 'INICIAL', 'Stock inicial de prueba (inventado)', 0;
                ELSE
                BEGIN
                    SET @qa = CEILING(@q * 0.6);
                    EXEC dbo.RegistrarMovimiento @usu, 'STOCK_INICIAL', NULL, @p, @alm, @la,
                         @qa, @c, @base, 'STOCK_INICIAL', NULL, 'INICIAL', 'Stock inicial de prueba (inventado)', 0;
                    SET @qa = @q - @qa;
                    IF @qa > 0
                        EXEC dbo.RegistrarMovimiento @usu, 'STOCK_INICIAL', NULL, @p, @alm, @lb,
                             @qa, @c, @base, 'STOCK_INICIAL', NULL, 'INICIAL', 'Stock inicial de prueba (inventado)', 0;
                END
            END
            SET @vuelta = @vuelta + 1;
        END

        FETCH NEXT FROM cur_ini INTO @p, @costo, @con_lote;
    END
    CLOSE cur_ini;
    DEALLOCATE cur_ini;

    COMMIT TRANSACTION;

    DECLARE @n INT = (SELECT COUNT(*) FROM dbo.Movimientos_Stock WHERE tipo = 'STOCK_INICIAL');
    PRINT 'Stock inicial de prueba cargado: ' + CAST(@n AS VARCHAR(10)) + ' movimientos.';
END
GO

/* =========================================================================
   15. LA CONSULTA DE STOCK
       vw_stock_actual: una fila por producto + deposito + lote CON saldo.
       La grilla (dbo.campos, tabla 'stock_actual') sale de esta vista: el
       procedimiento listar pega los campos y no admite un WHERE propio, asi
       que el "solo lo que tiene saldo" y las cuentas van aca.
   ========================================================================= */
CREATE OR ALTER VIEW dbo.vw_stock_actual
AS
SELECT s.codigo_stock,
       s.codigo_producto,
       p.nombre                                   AS producto,
       s.codigo_almacen,
       a.nombre_almacen                           AS deposito,
       s.Codigo_lote,
       l.numero_lote                              AS lote,
       l.Fecha_vencimiento                        AS vencimiento,
       CAST(s.cantidad AS DECIMAL(18,2))          AS cantidad,
       CAST(p.costo_promedio AS DECIMAL(18,2))    AS costo_promedio,
       CAST(s.cantidad * ISNULL(p.costo_promedio, 0) AS DECIMAL(18,2)) AS valor,
       CASE
           WHEN l.Fecha_vencimiento IS NOT NULL AND l.Fecha_vencimiento < CAST(GETDATE() AS DATE) THEN 'VENCIDO'
           WHEN l.Fecha_vencimiento IS NOT NULL
                AND l.Fecha_vencimiento <= DATEADD(DAY, TRY_CAST(dbo.ObtenerConfiguracion('stock_dias_aviso_vencimiento', '60') AS INT), CAST(GETDATE() AS DATE))
                THEN 'POR VENCER'
           WHEN ISNULL(p.stock_minimo, 0) > 0
                AND (SELECT SUM(x.cantidad) FROM dbo.Stock x WHERE x.codigo_producto = s.codigo_producto) < p.stock_minimo
                THEN 'BAJO MINIMO'
           ELSE 'OK'
       END                                        AS situacion,
       s.fecha_ultimo_movimiento                  AS ultimo_movimiento
FROM dbo.Stock s
JOIN dbo.productos p           ON p.codigo_producto = s.codigo_producto
JOIN dbo.almacenes a           ON a.codigo_almacen  = s.codigo_almacen
LEFT JOIN dbo.lote_productos l ON l.Codigo_lote     = s.Codigo_lote
WHERE s.cantidad <> 0;
GO

/* Cabecera del kardex: el producto, sus totales y su saldo por deposito y lote. */
CREATE OR ALTER PROCEDURE dbo.buscar_stock_producto @codigo_producto INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT p.codigo_producto, p.nombre, p.costo_promedio, p.stock_minimo, p.stock_maximo, p.punto_reorden,
           CAST(ISNULL(p.gestiona_stock, 0) AS INT) AS gestiona_stock,
           CAST(ISNULL(p.requiere_lote, 0) AS INT)  AS requiere_lote,
           ISNULL((SELECT SUM(cantidad) FROM dbo.Stock WHERE codigo_producto = p.codigo_producto), 0) AS stock_total,
           (SELECT nombre_tipo_de_monedas FROM dbo.tipo_de_monedas
            WHERE codigo_tipo_de_monedas = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT)) AS moneda_base
    FROM dbo.productos p
    WHERE p.codigo_producto = @codigo_producto;

    SELECT codigo_almacen, deposito, Codigo_lote, lote, vencimiento, cantidad, valor, situacion
    FROM dbo.vw_stock_actual
    WHERE codigo_producto = @codigo_producto
    ORDER BY deposito, CASE WHEN vencimiento IS NULL THEN 1 ELSE 0 END, vencimiento, lote;

    /* Promedios por moneda (con POR_MONEDA hay mas de una fila). */
    SELECT m.nombre_tipo_de_monedas AS moneda, cp.costo_promedio, cp.fecha_actualizacion
    FROM dbo.Costos_Promedio cp
    JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = cp.codigo_tipo_de_monedas
    WHERE cp.codigo_producto = @codigo_producto
    ORDER BY m.nombre_tipo_de_monedas;
END;
GO

/* El kardex de un producto. @codigo_almacen NULL = todos los depositos.
   El saldo corrido es el de lo que se esta mirando (un deposito o todos) y
   arranca en el saldo que habia antes de @desde. */
CREATE OR ALTER PROCEDURE dbo.buscar_kardex
    @codigo_producto INT,
    @codigo_almacen  INT  = NULL,
    @desde           DATE = NULL,
    @hasta           DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @saldo_inicial DECIMAL(18,4) =
        ISNULL((SELECT SUM(cantidad) FROM dbo.Movimientos_Stock
                WHERE codigo_producto = @codigo_producto
                  AND (@codigo_almacen IS NULL OR codigo_almacen = @codigo_almacen)
                  AND @desde IS NOT NULL AND fecha < @desde), 0);

    SELECT m.codigo_movimiento, m.fecha, m.tipo, m.numero_documento,
           a.nombre_almacen AS deposito, l.numero_lote AS lote, l.Fecha_vencimiento AS vencimiento,
           CASE WHEN m.cantidad > 0 THEN m.cantidad END  AS entrada,
           CASE WHEN m.cantidad < 0 THEN -m.cantidad END AS salida,
           @saldo_inicial + SUM(m.cantidad) OVER (ORDER BY m.fecha, m.codigo_movimiento ROWS UNBOUNDED PRECEDING) AS saldo,
           m.costo_unitario,
           mo.nombre_tipo_de_monedas AS moneda_origen, m.costo_unitario_origen, m.tipo_cambio,
           m.costo_promedio_resultante,
           m.observacion, u.nomusu AS usuario
    FROM dbo.Movimientos_Stock m
    LEFT JOIN dbo.almacenes a       ON a.codigo_almacen = m.codigo_almacen
    LEFT JOIN dbo.lote_productos l  ON l.Codigo_lote = m.Codigo_lote
    LEFT JOIN dbo.tipo_de_monedas mo ON mo.codigo_tipo_de_monedas = m.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios u        ON u.codusu = m.codusu
    WHERE m.codigo_producto = @codigo_producto
      AND (@codigo_almacen IS NULL OR m.codigo_almacen = @codigo_almacen)
      AND (@desde IS NULL OR m.fecha >= @desde)
      AND (@hasta IS NULL OR m.fecha < DATEADD(DAY, 1, @hasta))
    ORDER BY m.fecha, m.codigo_movimiento;

    SELECT @saldo_inicial AS saldo_inicial;
END;
GO

/* =========================================================================
   16. COTIZACIONES: guardar, listar, dar de baja
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarCotizacion
    @UsuarioID              INT,
    @codigo_tipo_de_monedas INT,
    @fecha                  DATE,
    @valor                  DECIMAL(18,6),
    @observacion            VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1
                   FROM dbo.UsuariosRoles ur
                   JOIN dbo.PermisosRoles pr ON pr.codrol = ur.codrol AND pr.estado = 'SI'
                   JOIN dbo.Permisos p       ON p.codper  = pr.codper
                   WHERE ur.codusu = @UsuarioID AND p.nomper = 'Guardar')
        THROW 50001, N'No tienes permiso para cargar cotizaciones.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.tipo_de_monedas WHERE codigo_tipo_de_monedas = @codigo_tipo_de_monedas AND fecha_baja IS NULL)
        THROW 50001, N'La moneda no existe o esta dada de baja.', 1;

    IF @codigo_tipo_de_monedas = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT)
        THROW 50001, N'Esa es la moneda base: su cotizacion es siempre 1.', 1;

    IF @fecha IS NULL OR @fecha > CAST(GETDATE() AS DATE)
        THROW 50001, N'La fecha de la cotizacion no puede ser futura.', 1;

    IF @valor IS NULL OR @valor <= 0
        THROW 50001, N'La cotizacion tiene que ser mayor que cero.', 1;

    BEGIN TRANSACTION;

    /* Una por moneda y dia: si ya hay, se corrige esa. */
    UPDATE dbo.Cotizaciones WITH (UPDLOCK, HOLDLOCK)
    SET valor = @valor, observacion = NULLIF(LTRIM(RTRIM(@observacion)), ''),
        fecha_modificacion = GETDATE(), usuario_modificacion = @UsuarioID
    WHERE codigo_tipo_de_monedas = @codigo_tipo_de_monedas AND fecha = @fecha AND fecha_baja IS NULL;

    IF @@ROWCOUNT = 0
        INSERT INTO dbo.Cotizaciones (codigo_tipo_de_monedas, fecha, valor, observacion, codusu)
        VALUES (@codigo_tipo_de_monedas, @fecha, @valor, NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID);

    COMMIT TRANSACTION;

    SELECT TOP 1 codigo_cotizacion FROM dbo.Cotizaciones
    WHERE codigo_tipo_de_monedas = @codigo_tipo_de_monedas AND fecha = @fecha AND fecha_baja IS NULL;
END;
GO

CREATE OR ALTER PROCEDURE dbo.EliminarCotizacion
    @UsuarioID         INT,
    @codigo_cotizacion INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1
                   FROM dbo.UsuariosRoles ur
                   JOIN dbo.PermisosRoles pr ON pr.codrol = ur.codrol AND pr.estado = 'SI'
                   JOIN dbo.Permisos p       ON p.codper  = pr.codper
                   WHERE ur.codusu = @UsuarioID AND p.nomper = 'Eliminar')
        THROW 50001, N'No tienes permiso para eliminar cotizaciones.', 1;

    /* Baja logica. Los movimientos que ya la usaron guardaron su propio
       tipo_cambio, asi que borrarla no cambia nada hacia atras. */
    UPDATE dbo.Cotizaciones
    SET fecha_baja = GETDATE(), fecha_modificacion = GETDATE(), usuario_modificacion = @UsuarioID
    WHERE codigo_cotizacion = @codigo_cotizacion AND fecha_baja IS NULL;

    IF @@ROWCOUNT = 0
        THROW 50001, N'La cotizacion no existe o ya estaba eliminada.', 1;

    SELECT @codigo_cotizacion AS codigo_cotizacion;
END;
GO

CREATE OR ALTER PROCEDURE dbo.buscar_cotizaciones
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP 200 c.codigo_cotizacion, c.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas AS moneda,
           c.fecha, c.valor, c.observacion, u.nomusu AS cargada_por, c.fecha_alta,
           /* La vigente HOY de cada moneda. */
           CASE WHEN c.codigo_cotizacion = (SELECT TOP 1 x.codigo_cotizacion FROM dbo.Cotizaciones x
                                            WHERE x.codigo_tipo_de_monedas = c.codigo_tipo_de_monedas
                                              AND x.fecha <= CAST(GETDATE() AS DATE) AND x.fecha_baja IS NULL
                                            ORDER BY x.fecha DESC)
                THEN 1 ELSE 0 END AS vigente
    FROM dbo.Cotizaciones c
    JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = c.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios u   ON u.codusu = c.codusu
    WHERE c.fecha_baja IS NULL
    ORDER BY c.fecha DESC, m.nombre_tipo_de_monedas;

    /* La moneda base y las que se pueden cotizar, para el formulario. */
    SELECT m.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas,
           CASE WHEN m.codigo_tipo_de_monedas = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT)
                THEN 1 ELSE 0 END AS es_base
    FROM dbo.tipo_de_monedas m
    WHERE m.fecha_baja IS NULL
    ORDER BY m.nombre_tipo_de_monedas, m.codigo_tipo_de_monedas;
END;
GO

/* =========================================================================
   17. LA GRILLA DE STOCK EN dbo.tabla / dbo.campos
       Sale de la vista. codigo_producto va primero y escondido
       (visible='NO'): es de donde el enlace saca que kardex abrir.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.tabla WHERE nomtab = 'stock_actual')
    INSERT INTO dbo.tabla (nomtab) VALUES ('stock_actual');
GO

DECLARE @codtab INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'stock_actual' ORDER BY codtab);

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @codtab)
BEGIN
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES
    ('dbo.vw_stock_actual.codigo_producto', 'codigo_producto', 'CÓDIGO PRODUCTO', 'SI', 'NO', 'SI', 1,  @codtab, 'dbo.vw_stock_actual'),
    ('dbo.vw_stock_actual.producto',        'producto',        'PRODUCTO',        'SI', 'SI', 'NO', 2,  @codtab, NULL),
    ('dbo.vw_stock_actual.deposito',        'deposito',        'DEPÓSITO',        'SI', 'SI', 'NO', 3,  @codtab, NULL),
    ('dbo.vw_stock_actual.lote',            'lote',            'LOTE',            'SI', 'SI', 'NO', 4,  @codtab, NULL),
    ('dbo.vw_stock_actual.vencimiento',     'vencimiento',     'VENCIMIENTO',     'SI', 'SI', 'NO', 5,  @codtab, NULL),
    ('dbo.vw_stock_actual.cantidad',        'cantidad',        'CANTIDAD',        'SI', 'SI', 'NO', 6,  @codtab, NULL),
    ('dbo.vw_stock_actual.costo_promedio',  'costo_promedio',  'COSTO PROMEDIO',  'SI', 'SI', 'NO', 7,  @codtab, NULL),
    ('dbo.vw_stock_actual.valor',           'valor',           'VALOR',           'SI', 'SI', 'NO', 8,  @codtab, NULL),
    ('dbo.vw_stock_actual.situacion',       'situacion',       'SITUACIÓN',       'SI', 'SI', 'NO', 9,  @codtab, NULL),
    ('dbo.vw_stock_actual.ultimo_movimiento','ultimo_movimiento','ÚLTIMO MOVIMIENTO','SI','SI', 'NO', 10, @codtab, NULL);

    PRINT 'Grilla de stock cargada en dbo.campos.';
END
GO

/* =========================================================================
   18. EL MENU
       Stock        -> modulo Productos (2)       Ver
       Cotizaciones -> modulo Configuracion (6)   Ver / Guardar / Eliminar
       Para el Administrador (1) y el rol Compras.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 2 AND nomsubmod = 'Stock')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (2, 'Stock', 'Saldo por deposito y lote, y kardex de cada producto', '../Stock/');

IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 6 AND nomsubmod = 'Cotizaciones')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (6, 'Cotizaciones', 'Cotizacion de las monedas extranjeras contra la moneda base', '../Cotizaciones/');
GO

;WITH roles_con_acceso(codrol) AS (
    SELECT 1 UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Compras'
),
pedidos(nomsubmod, codmod, nomper) AS (
    SELECT 'Stock', 2, 'Ver'
    UNION ALL SELECT 'Cotizaciones', 6, 'Ver'
    UNION ALL SELECT 'Cotizaciones', 6, 'Guardar'
    UNION ALL SELECT 'Cotizaciones', 6, 'Eliminar'
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_con_acceso r
CROSS JOIN pedidos x
JOIN dbo.Submodulos s ON s.codmod = x.codmod AND s.nomsubmod = x.nomsubmod
JOIN dbo.Permisos p   ON p.nomper = x.nomper
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulos Stock y Cotizaciones y sus permisos al dia.';
GO

/* =========================================================================
   19. COMPROBACION
   ========================================================================= */
PRINT '--- opciones ---';
SELECT clave, valor FROM dbo.configuracion WHERE clave IN ('moneda_base','stock_costeo_moneda','stock_politica_lote','stock_dias_aviso_vencimiento');

PRINT '--- stock por deposito ---';
SELECT deposito, COUNT(*) AS filas, SUM(cantidad) AS unidades, SUM(valor) AS valor
FROM dbo.vw_stock_actual GROUP BY deposito;

PRINT '--- la grilla ---';
EXEC dbo.listar 'stock_actual';
GO

SET NOEXEC OFF;
GO
