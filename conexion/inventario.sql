/* =========================================================================
   inventario.sql   -   2026-09-23

   TOMA DE INVENTARIO (conteo fisico) + MOTIVO DE AJUSTE.

   Es la etapa 2 que quedo pendiente en stock.sql: los ajustes. El inventario
   es el caso de uso que los justifica, asi que en vez de una pantalla suelta
   de "ajustar stock" se hace el documento completo.

   EL CIRCUITO
     1. ABRIR    - se elige el deposito y se CONGELA lo que el sistema cree
                   que hay (una linea por producto + lote). Estado ABIERTO.
     2. PLANILLA - se baja un Excel con esas lineas y la columna CANTIDAD
                   vacia. Por defecto es CIEGO: no muestra lo que hay.
     3. IMPORTAR - se sube el Excel contado. Escribe SOLO el detalle del
                   inventario. Estado CONTADO. El stock no se toca.
     4. REVISAR  - en pantalla: sistema / contado / diferencia / valor.
                   Se puede corregir a mano (re-conteo) sin volver al Excel.
     5. CERRAR   - recien aca se mueve el stock: un AJUSTE_ENTRADA o
                   AJUSTE_SALIDA por cada linea con diferencia, todo en una
                   transaccion. Estado CERRADO, de solo lectura.

   LO QUE SE DECIDIO
     - VACIO NO ES CERO. cantidad_contada NULL = "no lo conte todavia";
       cantidad_contada 0 = "conte y no hay nada". Si el vacio se tomara como
       cero, un inventario a medio contar borraria medio deposito. Al cerrar
       se elige que hacer con las no contadas (@no_contadas).
     - SE CONGELA EL TEORICO AL ABRIR (cantidad_sistema). Si se baja la
       planilla el lunes, se cuenta el martes y se sube el miercoles, el
       saldo de hoy ya no es el de entonces: comparar contra el de hoy daria
       un faltante que no existe.
     - EL AJUSTE ES LA DIFERENCIA, NO EL SALDO. El movimiento que se genera
       es (contado - congelado), aplicado sobre el saldo que haya al cerrar.
       Poner el stock en "lo contado" borraria las ventas y recepciones que
       pasaron mientras se contaba. Por eso tambien se guarda
       cantidad_sistema_cierre: deja ver, despues, que se movio en el medio.
     - SE CUENTA POR PRODUCTO + LOTE, no solo por producto: el saldo vive por
       producto + deposito + lote, y un faltante sin lote no se sabe de donde
       descontar.
     - EL AJUSTE ENTRA SIN COSTO. RegistrarMovimiento, llamado sin
       @costo_unitario_origen, mueve la cantidad al promedio vigente y NO
       toca el promedio. Un sobrante no tiene por que cambiar el costo.
     - MOTIVO DE AJUSTE (dbo.Motivos_Ajuste + Movimientos_Stock.codigo_motivo).
       Sin esto todos los AJUSTE_SALIDA se ven iguales y no se puede
       contestar "cuanto perdimos por vencimiento este ano", que es la
       pregunta que justifica el modulo.
     - Un solo inventario ABIERTO o CONTADO por deposito a la vez.
     - Un inventario CERRADO no se reabre: se corrige con otro inventario.
       El kardex es append-only (trigger en Movimientos_Stock).
     - Errores de negocio con THROW 50001, como en recepcion.sql.

   >>> OJO, ORDEN DE EJECUCION <<<
   Este script REEMPLAZA dbo.RegistrarMovimiento para agregarle el parametro
   @codigo_motivo (va AL FINAL, despues del OUTPUT, para no romper a los que
   lo llaman por posicion: RegistrarSalidaStock y GuardarRecepcion pasan 14
   argumentos y siguen andando igual).
   Por lo tanto: primero recepcion.sql, despues stock.sql, y POR ULTIMO este.
   Si algun dia se vuelve a correr stock.sql, hay que volver a correr este
   despues, o el motivo del ajuste deja de guardarse en silencio.

   Es idempotente. Va por SSMS: el usuario de la aplicacion no tiene DDL.

   Regla del proyecto: un lote se COMPILA ENTERO antes de ejecutarse. Cada
   tabla, cada columna nueva y cada procedimiento van separados por GO.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* =========================================================================
   1. CATALOGO DE MOTIVOS DE AJUSTE

   tipo: SALIDA  - solo sirve para ajustes negativos (se perdio algo)
         ENTRADA - solo para positivos (apareció algo)
         AMBOS   - sirve para los dos (un error de carga va para cualquier lado)
   ========================================================================= */
IF OBJECT_ID('dbo.Motivos_Ajuste', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Motivos_Ajuste (
        codigo_motivo  INT IDENTITY(1,1) NOT NULL,
        nombre_motivo  VARCHAR(50)  NOT NULL,
        tipo           VARCHAR(10)  NOT NULL,
        descripcion    VARCHAR(255) NULL,
        fecha_baja     DATETIME     NULL,

        CONSTRAINT PK_Motivos_Ajuste PRIMARY KEY (codigo_motivo),
        CONSTRAINT UQ_Motivos_Ajuste_nombre UNIQUE (nombre_motivo),
        CONSTRAINT CK_Motivos_Ajuste_tipo CHECK (tipo IN ('SALIDA','ENTRADA','AMBOS'))
    );
    PRINT 'dbo.Motivos_Ajuste creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Motivos_Ajuste)
BEGIN
    INSERT INTO dbo.Motivos_Ajuste (nombre_motivo, tipo, descripcion) VALUES
    ('VENCIMIENTO',       'SALIDA',  'Se descarto por vencido.'),
    ('ROTURA',            'SALIDA',  'Se rompio, se derramo o quedo inutilizable.'),
    ('ROBO O PERDIDA',    'SALIDA',  'Falta y no hay explicacion de uso.'),
    ('USO INTERNO',       'SALIDA',  'Se uso en la veterinaria sin cargarlo a una consulta.'),
    ('DONACION',          'SALIDA',  'Se entrego sin cobrar.'),
    ('ERROR DE CARGA',    'AMBOS',   'Se habia cargado mal una cantidad.'),
    ('SOBRANTE DE CONTEO','ENTRADA', 'Habia mas de lo que decia el sistema y no se sabe por que.');
    PRINT 'Motivos de ajuste cargados.';
END
GO

/* =========================================================================
   2. EL MOTIVO EN EL KARDEX
   ========================================================================= */
IF COL_LENGTH('dbo.Movimientos_Stock', 'codigo_motivo') IS NULL
BEGIN
    ALTER TABLE dbo.Movimientos_Stock ADD codigo_motivo INT NULL;
    PRINT 'dbo.Movimientos_Stock.codigo_motivo creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_MovStock_Motivo')
    ALTER TABLE dbo.Movimientos_Stock ADD CONSTRAINT FK_MovStock_Motivo
        FOREIGN KEY (codigo_motivo) REFERENCES dbo.Motivos_Ajuste (codigo_motivo);
GO

/* =========================================================================
   3. CABECERA DEL INVENTARIO

   estado: ABIERTO  - se congelo el teorico, todavia no se conto nada
           CONTADO  - hay al menos una cantidad cargada; se puede seguir
                      corrigiendo
           CERRADO  - ya genero los ajustes; de solo lectura
           ANULADO  - se descarto sin generar nada
   ========================================================================= */
IF OBJECT_ID('dbo.Inventarios', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Inventarios (
        codigo_inventario    INT IDENTITY(1,1) NOT NULL,
        numero_inventario    VARCHAR(20)  NULL,          -- 'INV-000001'
        codigo_almacen       INT          NOT NULL,
        fecha                DATE         NOT NULL,      -- el dia del conteo
        estado               VARCHAR(15)  NOT NULL CONSTRAINT DF_Inventarios_estado DEFAULT ('ABIERTO'),
        alcance              VARCHAR(20)  NOT NULL CONSTRAINT DF_Inventarios_alcance DEFAULT ('TOTAL'),
        ciego                BIT          NOT NULL CONSTRAINT DF_Inventarios_ciego DEFAULT (1),
        observacion          VARCHAR(255) NULL,

        codusu               INT          NOT NULL,      -- quien lo abrio
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_Inventarios_alta DEFAULT (GETDATE()),
        fecha_cierre         DATETIME     NULL,
        usuario_cierre       INT          NULL,
        fecha_baja           DATETIME     NULL,          -- anulado
        usuario_baja         INT          NULL,

        CONSTRAINT PK_Inventarios PRIMARY KEY (codigo_inventario),
        CONSTRAINT FK_Inventarios_Almacen  FOREIGN KEY (codigo_almacen) REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_Inventarios_Usuario  FOREIGN KEY (codusu)         REFERENCES dbo.Usuarios  (codusu),
        CONSTRAINT FK_Inventarios_Cierre   FOREIGN KEY (usuario_cierre) REFERENCES dbo.Usuarios  (codusu),
        CONSTRAINT FK_Inventarios_Baja     FOREIGN KEY (usuario_baja)   REFERENCES dbo.Usuarios  (codusu),
        CONSTRAINT CK_Inventarios_estado CHECK (estado IN ('ABIERTO','CONTADO','CERRADO','ANULADO')),
        CONSTRAINT CK_Inventarios_alcance CHECK (alcance IN ('TOTAL','PARCIAL'))
    );
    PRINT 'dbo.Inventarios creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Inventarios_numero' AND object_id = OBJECT_ID('dbo.Inventarios'))
    CREATE UNIQUE INDEX UX_Inventarios_numero ON dbo.Inventarios (numero_inventario) WHERE numero_inventario IS NOT NULL;
GO

/* Un solo inventario SIN CERRAR por deposito. El indice filtrado es el que
   hace cumplir la regla aunque dos personas abran al mismo tiempo: la
   comprobacion del procedimiento sola pierde la carrera. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Inventarios_abierto_deposito' AND object_id = OBJECT_ID('dbo.Inventarios'))
    CREATE UNIQUE INDEX UX_Inventarios_abierto_deposito ON dbo.Inventarios (codigo_almacen)
        WHERE estado IN ('ABIERTO','CONTADO');
GO

/* =========================================================================
   4. DETALLE DEL INVENTARIO

   cantidad_sistema        - lo congelado AL ABRIR. Es contra esto que se
                             calcula la diferencia.
   cantidad_contada        - NULL = no contado. 0 = contado y no hay.
   cantidad_sistema_cierre - lo que decia el sistema AL CERRAR. Si difiere de
                             cantidad_sistema, algo se movio mientras se
                             contaba; queda registrado para poder mirarlo.
   costo_unitario          - el promedio al abrir, para valorizar la
                             diferencia en la pantalla y en el informe.
   ========================================================================= */
IF OBJECT_ID('dbo.Inventarios_Detalle', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Inventarios_Detalle (
        codigo_detalle_inventario INT IDENTITY(1,1) NOT NULL,
        codigo_inventario         INT           NOT NULL,
        codigo_producto           INT           NOT NULL,
        Codigo_lote               INT           NULL,

        cantidad_sistema          DECIMAL(18,4) NOT NULL CONSTRAINT DF_InvDet_sistema DEFAULT (0),
        cantidad_contada          DECIMAL(18,4) NULL,
        cantidad_sistema_cierre   DECIMAL(18,4) NULL,
        costo_unitario            DECIMAL(18,4) NULL,

        codigo_motivo             INT           NULL,
        observacion               VARCHAR(255)  NULL,
        origen_linea              VARCHAR(10)   NOT NULL CONSTRAINT DF_InvDet_origen DEFAULT ('PLANILLA'),
        codigo_movimiento         INT           NULL,     -- el ajuste que genero al cerrar

        CONSTRAINT PK_Inventarios_Detalle PRIMARY KEY (codigo_detalle_inventario),
        CONSTRAINT FK_InvDet_Inventario FOREIGN KEY (codigo_inventario) REFERENCES dbo.Inventarios     (codigo_inventario),
        CONSTRAINT FK_InvDet_Producto   FOREIGN KEY (codigo_producto)   REFERENCES dbo.productos       (codigo_producto),
        CONSTRAINT FK_InvDet_Lote       FOREIGN KEY (Codigo_lote)       REFERENCES dbo.lote_productos  (Codigo_lote),
        CONSTRAINT FK_InvDet_Motivo     FOREIGN KEY (codigo_motivo)     REFERENCES dbo.Motivos_Ajuste  (codigo_motivo),
        CONSTRAINT CK_InvDet_contada    CHECK (cantidad_contada IS NULL OR cantidad_contada >= 0),
        CONSTRAINT CK_InvDet_origen     CHECK (origen_linea IN ('PLANILLA','AGREGADO'))
    );
    PRINT 'dbo.Inventarios_Detalle creada.';
END
GO

/* Un producto+lote aparece UNA sola vez por inventario. El indice unico
   trata dos NULL como iguales, asi que un producto sin lote tiene una sola
   linea: es justo lo que se quiere. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_InvDet_linea' AND object_id = OBJECT_ID('dbo.Inventarios_Detalle'))
    CREATE UNIQUE INDEX UX_InvDet_linea ON dbo.Inventarios_Detalle (codigo_inventario, codigo_producto, Codigo_lote);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_InvDet_inventario' AND object_id = OBJECT_ID('dbo.Inventarios_Detalle'))
    CREATE INDEX IX_InvDet_inventario ON dbo.Inventarios_Detalle (codigo_inventario)
        INCLUDE (codigo_producto, Codigo_lote, cantidad_sistema, cantidad_contada);
GO

/* =========================================================================
   5. RegistrarMovimiento CON MOTIVO

   Es el MISMO procedimiento de stock.sql con UN solo agregado:
   @codigo_motivo, que va al final -despues del OUTPUT- para no correr las
   posiciones de los que ya lo llaman.

   Se repite entero porque un procedimiento no se "parchea": o se reemplaza
   completo o no se toca. Ver la nota de orden de ejecucion arriba.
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
    @codigo_movimiento     INT           = NULL OUTPUT,
    @codigo_motivo         INT           = NULL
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

    /* El motivo solo tiene sentido en un ajuste, y tiene que servir para el
       lado hacia el que va. Un motivo que no corresponde se rechaza en vez
       de guardarse mal: el informe de perdidas depende de esto. */
    IF @codigo_motivo IS NOT NULL
    BEGIN
        DECLARE @tipo_motivo VARCHAR(10), @nombre_motivo VARCHAR(50);
        SELECT @tipo_motivo = tipo, @nombre_motivo = nombre_motivo
        FROM dbo.Motivos_Ajuste WHERE codigo_motivo = @codigo_motivo AND fecha_baja IS NULL;

        IF @tipo_motivo IS NULL
            THROW 50001, N'El motivo del ajuste no existe o esta dado de baja.', 1;

        IF @tipo NOT IN ('AJUSTE_ENTRADA','AJUSTE_SALIDA')
            THROW 50001, N'Solo un ajuste lleva motivo.', 1;

        IF (@tipo = 'AJUSTE_SALIDA'  AND @tipo_motivo = 'ENTRADA')
        OR (@tipo = 'AJUSTE_ENTRADA' AND @tipo_motivo = 'SALIDA')
        BEGIN
            SET @msg = N'El motivo "' + @nombre_motivo + N'" no corresponde a este tipo de ajuste.';
            THROW 50001, @msg, 1;
        END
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
             origen, codigo_origen, numero_documento, observacion, codusu, codigo_motivo)
        VALUES
            (@fecha, @tipo, @codigo_producto, @codigo_almacen, @Codigo_lote, @cantidad,
             @costo_mov, @moneda, @costo_unitario_origen, @tc,
             @saldo_antes + @cantidad, @stock_antes + @cantidad, @prom_nuevo,
             @origen, @codigo_origen, @numero_documento, NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, @codigo_motivo);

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
   6. AbrirInventario

   Congela el teorico del deposito. Una linea por producto + lote CON saldo.

   @incluir_sin_saldo = 1 agrega tambien los productos que llevan stock pero
   no tienen saldo en ese deposito. Sirve para un conteo total de verdad -si
   aparece algo que el sistema creia en cero, hay linea donde anotarlo-, pero
   agranda mucho la planilla. Por defecto va en 0; lo que aparezca de mas se
   puede agregar igual al importar.

   Los filtros del parcial son opcionales y se combinan con AND.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.AbrirInventario
    @UsuarioID          INT,
    @codigo_almacen     INT,
    @fecha              DATE,
    @ciego              BIT          = 1,
    @incluir_sin_saldo  BIT          = 0,
    @codtip             INT          = NULL,   -- filtro: tipo de producto
    @codigo_marca       INT          = NULL,   -- filtro: marca
    @vence_en_dias      INT          = NULL,   -- filtro: lotes que vencen dentro de N dias
    @observacion        VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);
    SET @fecha = ISNULL(@fecha, CAST(GETDATE() AS DATE));

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'El deposito elegido no existe o esta dado de baja.', 1;

    IF @fecha > CAST(GETDATE() AS DATE)
        THROW 50001, N'La fecha del inventario no puede ser futura.', 1;

    /* Un solo inventario sin cerrar por deposito: si no, dos conteos
       simultaneos generan ajustes duplicados sobre el mismo saldo. */
    IF EXISTS (SELECT 1 FROM dbo.Inventarios
               WHERE codigo_almacen = @codigo_almacen AND estado IN ('ABIERTO','CONTADO'))
    BEGIN
        SET @msg = N'Ya hay un inventario sin cerrar en '
                 + ISNULL((SELECT nombre_almacen FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen), N'ese deposito')
                 + N' ('
                 + ISNULL((SELECT TOP 1 numero_inventario FROM dbo.Inventarios
                           WHERE codigo_almacen = @codigo_almacen AND estado IN ('ABIERTO','CONTADO')
                           ORDER BY codigo_inventario DESC), N'sin numero')
                 + N'). Cerralo o anulalo antes de abrir otro.';
        THROW 50001, @msg, 1;
    END

    DECLARE @alcance VARCHAR(20) =
        CASE WHEN @codtip IS NULL AND @codigo_marca IS NULL AND @vence_en_dias IS NULL
             THEN 'TOTAL' ELSE 'PARCIAL' END;

    DECLARE @codigo_inventario INT, @lineas INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Inventarios
            (codigo_almacen, fecha, estado, alcance, ciego, observacion, codusu, fecha_alta)
        VALUES
            (@codigo_almacen, @fecha, 'ABIERTO', @alcance, ISNULL(@ciego, 1),
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_inventario = SCOPE_IDENTITY();

        UPDATE dbo.Inventarios
        SET numero_inventario = 'INV-' + RIGHT('000000' + CAST(@codigo_inventario AS VARCHAR(20)), 6)
        WHERE codigo_inventario = @codigo_inventario;

        /* --- lo que el sistema dice que hay AHORA: esto es lo que se congela --- */
        INSERT INTO dbo.Inventarios_Detalle
            (codigo_inventario, codigo_producto, Codigo_lote, cantidad_sistema, costo_unitario, origen_linea)
        SELECT @codigo_inventario, s.codigo_producto, s.Codigo_lote, s.cantidad, p.costo_promedio, 'PLANILLA'
        FROM dbo.Stock s
        JOIN dbo.productos p           ON p.codigo_producto = s.codigo_producto
        LEFT JOIN dbo.lote_productos l ON l.Codigo_lote     = s.Codigo_lote
        WHERE s.codigo_almacen = @codigo_almacen
          AND s.cantidad <> 0
          AND ISNULL(p.gestiona_stock, 0) = 1
          AND (@codtip        IS NULL OR p.codtip        = @codtip)
          AND (@codigo_marca  IS NULL OR p.codigo_marca  = @codigo_marca)
          AND (@vence_en_dias IS NULL OR (l.Fecha_vencimiento IS NOT NULL
               AND l.Fecha_vencimiento <= DATEADD(DAY, @vence_en_dias, CAST(GETDATE() AS DATE))));

        /* --- los que llevan stock pero hoy estan en cero en este deposito --- */
        IF ISNULL(@incluir_sin_saldo, 0) = 1
            INSERT INTO dbo.Inventarios_Detalle
                (codigo_inventario, codigo_producto, Codigo_lote, cantidad_sistema, costo_unitario, origen_linea)
            SELECT @codigo_inventario, p.codigo_producto, NULL, 0, p.costo_promedio, 'PLANILLA'
            FROM dbo.productos p
            WHERE ISNULL(p.gestiona_stock, 0) = 1
              AND p.fecha_baja IS NULL
              AND (@codtip       IS NULL OR p.codtip       = @codtip)
              AND (@codigo_marca IS NULL OR p.codigo_marca = @codigo_marca)
              AND @vence_en_dias IS NULL          -- un filtro por vencimiento no tiene sentido sin lote
              AND NOT EXISTS (SELECT 1 FROM dbo.Inventarios_Detalle d
                              WHERE d.codigo_inventario = @codigo_inventario
                                AND d.codigo_producto   = p.codigo_producto);

        SET @lineas = (SELECT COUNT(*) FROM dbo.Inventarios_Detalle WHERE codigo_inventario = @codigo_inventario);

        IF @lineas = 0
            THROW 50001, N'Con esos filtros no hay nada que contar en ese deposito.', 1;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT i.codigo_inventario, i.numero_inventario, i.estado, i.alcance, i.ciego,
           @lineas AS lineas
    FROM dbo.Inventarios i
    WHERE i.codigo_inventario = @codigo_inventario;
END;
GO

/* =========================================================================
   7. buscar_inventario / buscar_inventario_detalle

   El detalle trae YA CALCULADA la diferencia y su valor: son las columnas
   que mira el que revisa, y hacerlas en el servidor evita que la pantalla y
   el informe saquen numeros distintos.

   situacion: NO CONTADO | OK | FALTANTE | SOBRANTE
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_inventario @numero_inventario VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT i.codigo_inventario, i.numero_inventario, i.fecha, i.estado, i.alcance, i.ciego,
           i.observacion, i.codigo_almacen, a.nombre_almacen,
           i.codusu, u1.nomusu AS abrio,
           i.fecha_alta, i.fecha_cierre, u2.nomusu AS cerro,
           i.fecha_baja, u3.nomusu AS anulo,
           (SELECT nombre_tipo_de_monedas FROM dbo.tipo_de_monedas
            WHERE codigo_tipo_de_monedas = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT)) AS moneda_base
    FROM dbo.Inventarios i
    LEFT JOIN dbo.almacenes a  ON a.codigo_almacen = i.codigo_almacen
    LEFT JOIN dbo.Usuarios  u1 ON u1.codusu = i.codusu
    LEFT JOIN dbo.Usuarios  u2 ON u2.codusu = i.usuario_cierre
    LEFT JOIN dbo.Usuarios  u3 ON u3.codusu = i.usuario_baja
    WHERE i.numero_inventario = @numero_inventario;
END;
GO

CREATE OR ALTER PROCEDURE dbo.buscar_inventario_detalle @codigo_inventario INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ciego BIT = (SELECT ciego FROM dbo.Inventarios WHERE codigo_inventario = @codigo_inventario);
    DECLARE @estado VARCHAR(15) = (SELECT estado FROM dbo.Inventarios WHERE codigo_inventario = @codigo_inventario);

    SELECT d.codigo_detalle_inventario,
           d.codigo_producto,
           p.nombre                                   AS nombre_producto,
           p.codigo_barras,
           um.nombre_unidad                           AS unidad,
           d.Codigo_lote,
           l.numero_lote                              AS lote,
           l.Fecha_vencimiento                        AS vencimiento,

           d.cantidad_sistema,
           d.cantidad_contada,
           d.cantidad_sistema_cierre,
           d.cantidad_contada - d.cantidad_sistema    AS diferencia,
           CAST((d.cantidad_contada - d.cantidad_sistema) * ISNULL(d.costo_unitario, 0) AS DECIMAL(18,2)) AS valor_diferencia,
           d.costo_unitario,

           CASE
               WHEN d.cantidad_contada IS NULL                       THEN 'NO CONTADO'
               WHEN d.cantidad_contada =  d.cantidad_sistema         THEN 'OK'
               WHEN d.cantidad_contada <  d.cantidad_sistema         THEN 'FALTANTE'
               ELSE 'SOBRANTE'
           END                                        AS situacion,

           /* Aviso de la linea que se movio mientras se contaba. Solo tiene
              sentido despues del cierre, que es cuando se guarda. */
           CASE WHEN d.cantidad_sistema_cierre IS NOT NULL
                     AND d.cantidad_sistema_cierre <> d.cantidad_sistema
                THEN 1 ELSE 0 END                     AS se_movio,

           d.codigo_motivo, m.nombre_motivo, d.observacion, d.origen_linea,
           d.codigo_movimiento,
           /* En un inventario ciego y todavia sin cerrar, el que revisa NO
              deberia ver el teorico hasta cargar lo contado. La pantalla lo
              usa para tapar la columna. */
           CASE WHEN @ciego = 1 AND @estado IN ('ABIERTO','CONTADO') THEN 1 ELSE 0 END AS ocultar_sistema
    FROM dbo.Inventarios_Detalle d
    JOIN dbo.productos p            ON p.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.unidad_medida um  ON um.codigo_unidad  = p.codigo_unidad
    LEFT JOIN dbo.lote_productos l  ON l.Codigo_lote     = d.Codigo_lote
    LEFT JOIN dbo.Motivos_Ajuste m  ON m.codigo_motivo   = d.codigo_motivo
    WHERE d.codigo_inventario = @codigo_inventario
    ORDER BY p.nombre, l.numero_lote;

    /* Totales: lo que mira el dueno. */
    SELECT COUNT(*)                                                              AS lineas,
           SUM(CASE WHEN d.cantidad_contada IS NOT NULL THEN 1 ELSE 0 END)       AS contadas,
           SUM(CASE WHEN d.cantidad_contada IS NULL THEN 1 ELSE 0 END)           AS sin_contar,
           SUM(CASE WHEN d.cantidad_contada IS NOT NULL
                     AND d.cantidad_contada <> d.cantidad_sistema THEN 1 ELSE 0 END) AS con_diferencia,
           CAST(ISNULL(SUM(CASE WHEN d.cantidad_contada < d.cantidad_sistema
                    THEN (d.cantidad_sistema - d.cantidad_contada) * ISNULL(d.costo_unitario, 0) END), 0) AS DECIMAL(18,2)) AS valor_faltante,
           CAST(ISNULL(SUM(CASE WHEN d.cantidad_contada > d.cantidad_sistema
                    THEN (d.cantidad_contada - d.cantidad_sistema) * ISNULL(d.costo_unitario, 0) END), 0) AS DECIMAL(18,2)) AS valor_sobrante
    FROM dbo.Inventarios_Detalle d
    WHERE d.codigo_inventario = @codigo_inventario;
END;
GO

/* =========================================================================
   8. buscar_planilla_inventario
      Las filas que van al Excel.

      EL ORDEN. Lo ideal seria ordenar por ubicacion fisica -pasillo y
      estante-, porque el que cuenta camina el deposito y no lee codigos
      ordenados. Como productos todavia no tiene ubicacion, se ordena por
      nombre, que al menos agrupa las presentaciones de un mismo articulo.
      Cuando exista la ubicacion, se cambia el ORDER BY de aca y nada mas.

      La cantidad del sistema viaja solo si el inventario NO es ciego.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_planilla_inventario @codigo_inventario INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ciego BIT = (SELECT ciego FROM dbo.Inventarios WHERE codigo_inventario = @codigo_inventario);

    SELECT d.codigo_detalle_inventario,
           d.codigo_producto,
           p.codigo_barras,
           p.nombre                        AS nombre_producto,
           um.nombre_unidad                AS unidad,
           ISNULL(l.numero_lote, '')       AS lote,
           l.Fecha_vencimiento             AS vencimiento,
           CASE WHEN @ciego = 1 THEN NULL ELSE d.cantidad_sistema END AS cantidad_sistema
    FROM dbo.Inventarios_Detalle d
    JOIN dbo.productos p             ON p.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.unidad_medida um   ON um.codigo_unidad  = p.codigo_unidad
    LEFT JOIN dbo.lote_productos l   ON l.Codigo_lote     = d.Codigo_lote
    WHERE d.codigo_inventario = @codigo_inventario
    ORDER BY p.nombre,
             CASE WHEN l.Fecha_vencimiento IS NULL THEN 1 ELSE 0 END, l.Fecha_vencimiento, l.numero_lote;
END;
GO

/* =========================================================================
   9. GuardarDetalleInventario

   Escribe SOLO el detalle: lo contado, el motivo y la observacion. No toca
   el stock. Lo usan tanto la importacion del Excel como la edicion a mano de
   la grilla, porque es la misma operacion.

   Las lineas llegan como JSON:
     - con codigo_detalle_inventario -> actualiza esa linea
     - con codigo_producto (+ numero_lote / fecha_vencimiento) y SIN codigo
       de detalle -> es una linea AGREGADA: apareció algo que no estaba en la
       planilla. Se crea con cantidad_sistema 0.

   cantidad NULL en el JSON = "no contado": deja la linea como estaba en vez
   de ponerla en cero.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarDetalleInventario
    @UsuarioID         INT,
    @codigo_inventario INT,
    @lineas            NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);
    DECLARE @estado VARCHAR(15), @almacen INT;

    SELECT @estado = estado, @almacen = codigo_almacen
    FROM dbo.Inventarios WHERE codigo_inventario = @codigo_inventario;

    IF @estado IS NULL
        THROW 50001, N'El inventario no existe.', 1;

    IF @estado = 'CERRADO'
        THROW 50001, N'El inventario ya esta cerrado: no se puede modificar. Para corregir, hace uno nuevo.', 1;

    IF @estado = 'ANULADO'
        THROW 50001, N'El inventario esta anulado.', 1;

    IF ISJSON(@lineas) <> 1
        THROW 50001, N'El detalle del inventario llego mal armado.', 1;

    DECLARE @l TABLE (
        codigo_detalle_inventario INT,
        codigo_producto           INT,
        numero_lote               VARCHAR(50),
        fecha_vencimiento         DATE,
        cantidad                  DECIMAL(18,4),
        codigo_motivo             INT,
        observacion               VARCHAR(255)
    );

    INSERT INTO @l (codigo_detalle_inventario, codigo_producto, numero_lote, fecha_vencimiento,
                    cantidad, codigo_motivo, observacion)
    SELECT codigo_detalle_inventario, codigo_producto,
           NULLIF(LTRIM(RTRIM(numero_lote)), ''), fecha_vencimiento,
           cantidad, codigo_motivo, NULLIF(LTRIM(RTRIM(observacion)), '')
    FROM OPENJSON(@lineas)
    WITH (codigo_detalle_inventario INT           '$.codigo_detalle_inventario',
          codigo_producto           INT           '$.codigo_producto',
          numero_lote               VARCHAR(50)   '$.numero_lote',
          fecha_vencimiento         DATE          '$.fecha_vencimiento',
          cantidad                  DECIMAL(18,4) '$.cantidad',
          codigo_motivo             INT           '$.codigo_motivo',
          observacion               VARCHAR(255)  '$.observacion');

    IF EXISTS (SELECT 1 FROM @l WHERE cantidad < 0)
        THROW 50001, N'Una cantidad contada no puede ser negativa.', 1;

    /* Las lineas que dicen pertenecer a este inventario, que pertenezcan. */
    IF EXISTS (SELECT 1 FROM @l l
               WHERE l.codigo_detalle_inventario IS NOT NULL
                 AND NOT EXISTS (SELECT 1 FROM dbo.Inventarios_Detalle d
                                 WHERE d.codigo_detalle_inventario = l.codigo_detalle_inventario
                                   AND d.codigo_inventario = @codigo_inventario))
        THROW 50001, N'Hay lineas que no pertenecen a este inventario.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* --- lineas de la planilla --- */
        UPDATE d
        SET cantidad_contada = COALESCE(l.cantidad, d.cantidad_contada),
            codigo_motivo    = COALESCE(l.codigo_motivo, d.codigo_motivo),
            observacion      = COALESCE(l.observacion, d.observacion)
        FROM dbo.Inventarios_Detalle d
        JOIN @l l ON l.codigo_detalle_inventario = d.codigo_detalle_inventario
        WHERE d.codigo_inventario = @codigo_inventario;

        /* --- lineas agregadas: aparecio algo que no estaba en la planilla --- */
        DECLARE @prod INT, @nlote VARCHAR(50), @venc DATE, @cant DECIMAL(18,4),
                @mot INT, @obs VARCHAR(255), @lote INT;

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT codigo_producto, numero_lote, fecha_vencimiento, cantidad, codigo_motivo, observacion
            FROM @l
            WHERE codigo_detalle_inventario IS NULL AND codigo_producto IS NOT NULL;

        OPEN cur;
        FETCH NEXT FROM cur INTO @prod, @nlote, @venc, @cant, @mot, @obs;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.productos
                           WHERE codigo_producto = @prod AND ISNULL(gestiona_stock, 0) = 1)
            BEGIN
                SET @msg = N'El producto ' + CAST(@prod AS NVARCHAR(20))
                         + N' no existe o no lleva stock: no se puede inventariar.';
                THROW 50001, @msg, 1;
            END

            SET @lote = NULL;
            EXEC dbo.ObtenerOCrearLote @UsuarioID, @prod, @nlote, @venc, @lote OUTPUT;

            /* Puede que la linea ya exista -se agrego dos veces, o ya venia
               en la planilla-: entonces se actualiza en vez de duplicar. */
            IF EXISTS (SELECT 1 FROM dbo.Inventarios_Detalle
                       WHERE codigo_inventario = @codigo_inventario
                         AND codigo_producto   = @prod
                         AND (Codigo_lote = @lote OR (Codigo_lote IS NULL AND @lote IS NULL)))
                UPDATE dbo.Inventarios_Detalle
                SET cantidad_contada = COALESCE(@cant, cantidad_contada),
                    codigo_motivo    = COALESCE(@mot,  codigo_motivo),
                    observacion      = COALESCE(@obs,  observacion)
                WHERE codigo_inventario = @codigo_inventario
                  AND codigo_producto   = @prod
                  AND (Codigo_lote = @lote OR (Codigo_lote IS NULL AND @lote IS NULL));
            ELSE
                INSERT INTO dbo.Inventarios_Detalle
                    (codigo_inventario, codigo_producto, Codigo_lote, cantidad_sistema,
                     cantidad_contada, costo_unitario, codigo_motivo, observacion, origen_linea)
                SELECT @codigo_inventario, @prod, @lote, 0,
                       @cant, p.costo_promedio, @mot, @obs, 'AGREGADO'
                FROM dbo.productos p WHERE p.codigo_producto = @prod;

            FETCH NEXT FROM cur INTO @prod, @nlote, @venc, @cant, @mot, @obs;
        END
        CLOSE cur; DEALLOCATE cur;

        /* Con al menos una cantidad cargada, el inventario pasa a CONTADO. */
        IF EXISTS (SELECT 1 FROM dbo.Inventarios_Detalle
                   WHERE codigo_inventario = @codigo_inventario AND cantidad_contada IS NOT NULL)
            UPDATE dbo.Inventarios SET estado = 'CONTADO'
            WHERE codigo_inventario = @codigo_inventario AND estado = 'ABIERTO';

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur') >= 0 BEGIN CLOSE cur; DEALLOCATE cur; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT COUNT(*)                                                        AS lineas,
           SUM(CASE WHEN cantidad_contada IS NOT NULL THEN 1 ELSE 0 END)   AS contadas,
           SUM(CASE WHEN cantidad_contada IS NOT NULL
                     AND cantidad_contada <> cantidad_sistema THEN 1 ELSE 0 END) AS con_diferencia
    FROM dbo.Inventarios_Detalle WHERE codigo_inventario = @codigo_inventario;
END;
GO

/* =========================================================================
   10. CerrarInventario - EL UNICO PASO QUE MUEVE STOCK

   Por cada linea con diferencia genera UN movimiento:
       diferencia > 0  ->  AJUSTE_ENTRADA
       diferencia < 0  ->  AJUSTE_SALIDA
   Todo dentro de UNA transaccion: si una sola linea falla -por ejemplo una
   salida que dejaria el stock negativo- no se aplica ninguna.

   LA DIFERENCIA SE APLICA, NO SE IMPONE EL SALDO.
   El movimiento es (contado - congelado). Si entre que se conto y que se
   cierra hubo una venta, esa venta NO se pisa: se le aplica encima la
   diferencia que se descubrio contando. Por eso el ajuste puede dejar el
   saldo final distinto de lo contado, y esta bien.

   @no_contadas: que hacer con las lineas sin contar.
       'DEJAR' (por defecto) - se ignoran, no generan nada.
       'CERO'                - se toman como contadas en cero. Solo para un
                               conteo total de verdad; en un parcial vacia
                               todo lo que nadie miro.

   @codigo_motivo_defecto: el motivo para las lineas que no traen uno propio.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.CerrarInventario
    @UsuarioID             INT,
    @codigo_inventario     INT,
    @no_contadas           VARCHAR(10) = 'DEJAR',
    @codigo_motivo_defecto INT         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);
    DECLARE @estado VARCHAR(15), @almacen INT, @fecha DATE, @numero VARCHAR(20);

    SELECT @estado = estado, @almacen = codigo_almacen, @fecha = fecha, @numero = numero_inventario
    FROM dbo.Inventarios WHERE codigo_inventario = @codigo_inventario;

    IF @estado IS NULL
        THROW 50001, N'El inventario no existe.', 1;

    IF @estado = 'CERRADO'
        THROW 50001, N'El inventario ya esta cerrado.', 1;

    IF @estado = 'ANULADO'
        THROW 50001, N'El inventario esta anulado: no se puede cerrar.', 1;

    IF @estado = 'ABIERTO'
        THROW 50001, N'Todavia no se cargo ningun conteo: no hay nada que cerrar.', 1;

    IF ISNULL(@no_contadas, '') NOT IN ('DEJAR','CERO')
        THROW 50001, N'Opcion desconocida para las lineas sin contar.', 1;

    /* Quien cierra no deberia ser quien conto: el cierre mueve plata. Es un
       aviso, no un bloqueo: en una veterinaria chica muchas veces es la
       misma persona. Para volverlo obligatorio, cambiar este IF por un THROW.
    IF EXISTS (SELECT 1 FROM dbo.Inventarios
               WHERE codigo_inventario = @codigo_inventario AND codusu = @UsuarioID)
        THROW 50001, N'El inventario tiene que cerrarlo alguien distinto de quien lo abrio.', 1;
    */

    DECLARE @movidos INT = 0, @entradas INT = 0, @salidas INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* Candado del deposito mientras se aplica: dos cierres simultaneos
           del mismo deposito leerian el mismo saldo. Se libera al terminar
           la transaccion. */
        DECLARE @recurso NVARCHAR(100) = N'inventario_deposito_' + CAST(@almacen AS NVARCHAR(20));
        EXEC sp_getapplock @Resource = @recurso, @LockMode = 'Exclusive',
                           @LockOwner = 'Transaction', @LockTimeout = 15000;

        /* Lo que el sistema dice AHORA, para dejar constancia de lo que se
           movio mientras se contaba. No cambia el calculo del ajuste. */
        UPDATE d
        SET cantidad_sistema_cierre = ISNULL(s.cantidad, 0)
        FROM dbo.Inventarios_Detalle d
        LEFT JOIN dbo.Stock s
               ON s.codigo_producto = d.codigo_producto
              AND s.codigo_almacen  = @almacen
              AND (s.Codigo_lote = d.Codigo_lote OR (s.Codigo_lote IS NULL AND d.Codigo_lote IS NULL))
        WHERE d.codigo_inventario = @codigo_inventario;

        /* Las no contadas, si se pidio tomarlas como cero. */
        IF @no_contadas = 'CERO'
            UPDATE dbo.Inventarios_Detalle
            SET cantidad_contada = 0
            WHERE codigo_inventario = @codigo_inventario AND cantidad_contada IS NULL;

        /* --- un movimiento por linea con diferencia --- */
        DECLARE @det INT, @prod INT, @lote INT, @dif DECIMAL(18,4), @mot INT, @obs VARCHAR(255);
        DECLARE @mov INT, @tipo VARCHAR(25), @cant DECIMAL(18,4);

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT d.codigo_detalle_inventario, d.codigo_producto, d.Codigo_lote,
                   d.cantidad_contada - d.cantidad_sistema,
                   COALESCE(d.codigo_motivo, @codigo_motivo_defecto),
                   d.observacion
            FROM dbo.Inventarios_Detalle d
            WHERE d.codigo_inventario = @codigo_inventario
              AND d.cantidad_contada IS NOT NULL
              AND d.cantidad_contada <> d.cantidad_sistema;

        OPEN cur;
        FETCH NEXT FROM cur INTO @det, @prod, @lote, @dif, @mot, @obs;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @tipo = CASE WHEN @dif > 0 THEN 'AJUSTE_ENTRADA' ELSE 'AJUSTE_SALIDA' END;
            SET @cant = @dif;   -- ya viene con signo: + sobrante, - faltante
            SET @mov  = NULL;

            /* Un motivo que no existe, que esta dado de baja, o que no sirve
               para el lado del ajuste, haria fallar TODO el cierre en
               RegistrarMovimiento. Se prefiere dejar la linea sin motivo
               antes que perder el inventario entero por una etiqueta mal
               elegida: el informe lo va a mostrar como "otras salidas", que
               es honesto. La validacion dura sigue existiendo para quien
               llame a RegistrarMovimiento directamente. */
            IF @mot IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM dbo.Motivos_Ajuste
                               WHERE codigo_motivo = @mot AND fecha_baja IS NULL
                                 AND (tipo = 'AMBOS'
                                   OR (tipo = 'ENTRADA' AND @tipo = 'AJUSTE_ENTRADA')
                                   OR (tipo = 'SALIDA'  AND @tipo = 'AJUSTE_SALIDA')))
                SET @mot = NULL;

            EXEC dbo.RegistrarMovimiento
                 @UsuarioID        = @UsuarioID,
                 @tipo             = @tipo,
                 @fecha            = @fecha,
                 @codigo_producto  = @prod,
                 @codigo_almacen   = @almacen,
                 @Codigo_lote      = @lote,
                 @cantidad         = @cant,
                 @origen           = 'INVENTARIO',
                 @codigo_origen    = @codigo_inventario,
                 @numero_documento = @numero,
                 @observacion      = @obs,
                 @codigo_movimiento = @mov OUTPUT,
                 @codigo_motivo    = @mot;

            UPDATE dbo.Inventarios_Detalle
            SET codigo_movimiento = @mov, codigo_motivo = @mot
            WHERE codigo_detalle_inventario = @det;

            SET @movidos = @movidos + 1;
            IF @dif > 0 SET @entradas = @entradas + 1; ELSE SET @salidas = @salidas + 1;

            FETCH NEXT FROM cur INTO @det, @prod, @lote, @dif, @mot, @obs;
        END
        CLOSE cur; DEALLOCATE cur;

        UPDATE dbo.Inventarios
        SET estado = 'CERRADO', fecha_cierre = GETDATE(), usuario_cierre = @UsuarioID
        WHERE codigo_inventario = @codigo_inventario;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur') >= 0 BEGIN CLOSE cur; DEALLOCATE cur; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_inventario AS codigo_inventario, @numero AS numero_inventario,
           'CERRADO' AS estado, @movidos AS ajustes, @entradas AS entradas, @salidas AS salidas;
END;
GO

/* =========================================================================
   11. AnularInventario - baja logica. Solo antes de cerrar: despues del
       cierre ya hay movimientos en el kardex, y el kardex no se borra.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.AnularInventario
    @UsuarioID         INT,
    @codigo_inventario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @estado VARCHAR(15) = (SELECT estado FROM dbo.Inventarios WHERE codigo_inventario = @codigo_inventario);

    IF @estado IS NULL
        THROW 50001, N'El inventario no existe.', 1;

    IF @estado = 'CERRADO'
        THROW 50001, N'El inventario ya esta cerrado y genero ajustes: no se anula. Para corregir, hace un inventario nuevo.', 1;

    IF @estado = 'ANULADO'
        THROW 50001, N'El inventario ya estaba anulado.', 1;

    UPDATE dbo.Inventarios
    SET estado = 'ANULADO', fecha_baja = GETDATE(), usuario_baja = @UsuarioID
    WHERE codigo_inventario = @codigo_inventario;

    SELECT @codigo_inventario AS codigo_inventario, 'ANULADO' AS estado;
END;
GO

/* =========================================================================
   12. buscar_resumen_stock - EL INFORME DE MOVIMIENTOS POR PERIODO

   Esto NO es el inventario: es el kardex resumido que contesta "que habia,
   que entro, que se vendio, que se tiro y que queda". Sale entero de
   Movimientos_Stock, que ya guarda el tipo de cada movimiento.

   @codigo_almacen NULL = todos los depositos.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_resumen_stock
    @codigo_almacen INT  = NULL,
    @desde          DATE = NULL,
    @hasta          DATE = NULL,
    @codtip         INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @desde = ISNULL(@desde, DATEADD(MONTH, -1, CAST(GETDATE() AS DATE)));
    SET @hasta = ISNULL(@hasta, CAST(GETDATE() AS DATE));

    /* El saldo inicial es todo lo que se movio ANTES de @desde. */
    ;WITH mov AS (
        SELECT m.codigo_producto, m.tipo, m.cantidad, m.codigo_motivo,
               CAST(m.fecha AS DATE) AS dia
        FROM dbo.Movimientos_Stock m
        WHERE (@codigo_almacen IS NULL OR m.codigo_almacen = @codigo_almacen)
    )
    SELECT p.codigo_producto,
           p.nombre                        AS producto,
           um.nombre_unidad                AS unidad,

           CAST(ISNULL(SUM(CASE WHEN mov.dia <  @desde THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS saldo_inicial,

           CAST(ISNULL(SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta
                                 AND mov.tipo IN ('RECEPCION','STOCK_INICIAL') THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS compras,
           CAST(ISNULL(SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta
                                 AND mov.tipo = 'TRANSF_ENTRADA' THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS transferencias_entrada,
           CAST(ISNULL(SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta
                                 AND mov.tipo = 'AJUSTE_ENTRADA' THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS ajustes_entrada,

           CAST(ISNULL(-SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta
                                 AND mov.tipo IN ('VENTA','ANULA_VENTA') THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS ventas,
           CAST(ISNULL(-SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta
                                 AND mov.tipo IN ('CONSUMO','ANULA_CONSUMO') THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS consumos,
           CAST(ISNULL(-SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta
                                 AND mov.tipo = 'TRANSF_SALIDA' THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS transferencias_salida,

           /* Las perdidas, separadas por motivo: esta es la razon de ser del
              catalogo de motivos. */
           CAST(ISNULL(-SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta AND mov.tipo = 'AJUSTE_SALIDA'
                                  AND mv.nombre_motivo = 'VENCIMIENTO' THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS vencidos,
           CAST(ISNULL(-SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta AND mov.tipo = 'AJUSTE_SALIDA'
                                  AND mv.nombre_motivo = 'ROTURA' THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS rotos,
           CAST(ISNULL(-SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta AND mov.tipo = 'AJUSTE_SALIDA'
                                  AND (mv.nombre_motivo IS NULL OR mv.nombre_motivo NOT IN ('VENCIMIENTO','ROTURA'))
                                 THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS otras_salidas,

           CAST(ISNULL(SUM(CASE WHEN mov.dia <= @hasta THEN mov.cantidad END), 0) AS DECIMAL(18,2)) AS saldo_final,

           CAST(p.costo_promedio AS DECIMAL(18,2)) AS costo_promedio,
           CAST(ISNULL(SUM(CASE WHEN mov.dia <= @hasta THEN mov.cantidad END), 0)
                * ISNULL(p.costo_promedio, 0) AS DECIMAL(18,2)) AS valor_final
    FROM mov
    JOIN dbo.productos p            ON p.codigo_producto = mov.codigo_producto
    LEFT JOIN dbo.unidad_medida um  ON um.codigo_unidad  = p.codigo_unidad
    LEFT JOIN dbo.Motivos_Ajuste mv ON mv.codigo_motivo  = mov.codigo_motivo
    WHERE (@codtip IS NULL OR p.codtip = @codtip)
    GROUP BY p.codigo_producto, p.nombre, um.nombre_unidad, p.costo_promedio
    HAVING SUM(CASE WHEN mov.dia <= @hasta THEN mov.cantidad END) <> 0
        OR SUM(CASE WHEN mov.dia BETWEEN @desde AND @hasta THEN 1 ELSE 0 END) > 0
    ORDER BY p.nombre;
END;
GO

/* =========================================================================
   13. LA GRILLA DEL MODULO (dbo.tabla + dbo.campos)

   Ninguna columna repite nombre: `listar` arma el SELECT pegando nomcamp y
   dos columnas con el mismo nombre dejan la fila con una celda de menos
   (ver grilla_columnas_duplicadas).

   La columna del CODIGO va primera y con estado='SI': el enlace de la grilla
   se pone sobre la primera columna de datos, que es la convencion del resto
   de los modulos.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.tabla WHERE nomtab = 'inventarios')
    INSERT INTO dbo.tabla (nomtab) VALUES ('inventarios');
GO

DECLARE @codtab INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'inventarios' ORDER BY codtab);

IF NOT EXISTS (SELECT 1 FROM dbo.campos WHERE codtab = @codtab)
BEGIN
    INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
    VALUES
    ('dbo.Inventarios.numero_inventario', 'numero_inventario', 'NÚMERO', 'SI', 'NO', 'SI', 1, @codtab,
     'dbo.Inventarios
    LEFT JOIN dbo.almacenes      ON dbo.almacenes.codigo_almacen = dbo.Inventarios.codigo_almacen
    LEFT JOIN dbo.Usuarios AS u1 ON u1.codusu                    = dbo.Inventarios.codusu
    LEFT JOIN dbo.Usuarios AS u2 ON u2.codusu                    = dbo.Inventarios.usuario_cierre'),

    ('dbo.Inventarios.fecha',             'fecha',             'FECHA',    'SI', 'SI', 'NO', 2, @codtab, NULL),
    ('dbo.almacenes.nombre_almacen',      'codigo_almacen',    'DEPÓSITO', 'SI', 'SI', 'NO', 3, @codtab, NULL),
    ('dbo.Inventarios.estado',            'estado',            'ESTADO',   'SI', 'SI', 'SI', 4, @codtab, NULL),
    ('dbo.Inventarios.alcance',           'alcance',           'ALCANCE',  'SI', 'SI', 'NO', 5, @codtab, NULL),
    ('u1.nomusu',                         'codusu',            'ABRIÓ',    'SI', 'SI', 'NO', 6, @codtab, NULL),
    ('u2.nomusu',                         'usuario_cierre',    'CERRÓ',    'SI', 'SI', 'NO', 7, @codtab, NULL),
    ('dbo.Inventarios.fecha_cierre',      'fecha_cierre',      'FECHA CIERRE', 'SI', 'SI', 'NO', 8, @codtab, NULL),
    ('dbo.Inventarios.codigo_inventario', 'codigo_inventario', 'CÓDIGO INVENTARIO', 'NO', 'NO', 'SI', 9, @codtab, NULL);

    PRINT 'Grilla de inventarios cargada en dbo.campos.';
END
GO

/* =========================================================================
   14. EL MENU: submodulo dentro de Compras (codmod 5) + permisos

   Ver / Guardar / Eliminar. "Eliminar" es anular: un inventario cerrado no
   se borra nunca.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 5 AND nomsubmod = 'Inventarios')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (5, 'Inventarios', 'Conteo fisico del deposito y ajustes de stock', '../Inventarios/');
GO

DECLARE @codsubmod INT = (SELECT TOP 1 codsubmod FROM dbo.Submodulos
                          WHERE codmod = 5 AND nomsubmod = 'Inventarios' ORDER BY codsubmod);

;WITH roles_con_acceso(codrol) AS (
    SELECT 1                                          -- Administrador
    UNION
    SELECT codrol FROM dbo.Roles WHERE nomrol = 'Compras'
),
permisos(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, @codsubmod, p.codper, 'SI'
FROM roles_con_acceso r CROSS JOIN permisos p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = @codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos al dia.';
GO

/* =========================================================================
   15. COMPROBACION
   ========================================================================= */
PRINT '--- motivos de ajuste ---';
SELECT codigo_motivo, nombre_motivo, tipo FROM dbo.Motivos_Ajuste WHERE fecha_baja IS NULL ORDER BY codigo_motivo;
GO

PRINT '--- el motivo quedo en RegistrarMovimiento? (tiene que decir 1) ---';
SELECT COUNT(*) AS tiene_parametro_motivo
FROM sys.parameters
WHERE object_id = OBJECT_ID('dbo.RegistrarMovimiento') AND name = '@codigo_motivo';
GO

PRINT '--- la grilla ---';
EXEC dbo.listar 'inventarios';
GO

PRINT '--- depositos con saldo, que son los que se pueden inventariar ---';
SELECT deposito, COUNT(*) AS lineas, CAST(SUM(valor) AS DECIMAL(18,2)) AS valor
FROM dbo.vw_stock_actual GROUP BY deposito ORDER BY deposito;
GO
