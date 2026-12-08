/* =========================================================================
   ventas.sql   -   2026-09-26

   VENTAS de mostrador para la veterinaria, con listas de precio por
   deposito, IVA discriminado por linea y cobro en varias formas de pago.

   >>> ORDEN DE EJECUCION <<<
   recepcion.sql -> stock.sql -> inventario.sql -> clientes_mascotas.sql
   -> campos_admin.sql -> ESTE.
   Necesita de los anteriores: dbo.Clientes, dbo.Mascotas, dbo.almacenes,
   dbo.productos, dbo.tipo_impuesto, dbo.tipo_cobros y -sobre todo-
   dbo.RegistrarSalidaStock, que es el unico que descarga stock.

   LO QUE DECIDIO MARCO (2026-09-26)
     - EL PRECIO SALE DE UN LISTADO DE PRECIOS, y los precios pueden ser
       DISTINTOS POR DEPOSITO. Por eso no es una columna en productos: es
       una tabla de listas, con una lista activa por deposito y una lista
       general para lo que no tenga precio propio.
     - LA VENTA SE COBRA ENTERA EN EL ACTO, pero el total puede repartirse
       en varias formas de pago: 1000 en efectivo y 500 por transferencia
       para una venta de 1500. No hay cuenta corriente ni saldo pendiente.
     - IVA DISCRIMINADO POR LINEA.
     - CLIENTE OBLIGATORIO, MASCOTA OPCIONAL: la mascota sirve para que la
       venta aparezca en la historia del animal cuando corresponde, y no
       molesta cuando alguien compra alimento en el mostrador.

   DECISIONES DE DISENO

     - EL PRECIO ES CON IVA INCLUIDO. Es como se muestra un precio en el
       mostrador en Paraguay. El IVA se saca hacia atras:
           iva     = total_linea * pct / (100 + pct)
           gravado = total_linea - iva
       Si el precio fuera sin IVA, el cartel de la gondola y el total de la
       venta no coincidirian y el mostrador no lo perdona.

     - EL PORCENTAJE DE IVA SE COPIA A LA LINEA, no se lee por FK al
       mostrar. Si manana el IVA pasa de 10 a 12, las ventas viejas tienen
       que seguir cuadrando con lo que se cobro. Una venta es un hecho
       pasado, no una consulta.

     - LOS TOTALES SE CALCULAN EN EL PROCEDIMIENTO, nunca se confia en los
       que manda el navegador. Lo que viaja de la pantalla son cantidades,
       precios y descuentos; las sumas las hace la base. Si los totales
       llegaran de afuera, cualquiera cambia el precio en el inspector.

     - LA VENTA NO SE EDITA. Es el registro de un hecho: se vendio esto, tal
       dia, y se cobro. Si se cargo mal se ANULA y se hace otra. Igual que
       la Recepcion, y por el mismo motivo: con el stock ya movido, una
       venta editable es un infierno.

     - ANULAR REVIERTE EL STOCK LEYENDO LOS MOVIMIENTOS ORIGINALES. Una
       venta con FEFO puede haber salido de varios lotes; no se puede
       "devolver" adivinando. Se recorren los movimientos con
       origen='VENTA' y codigo_origen de esa venta y se hace el inverso de
       cada uno, al mismo costo y al mismo lote.

     - LOS SERVICIOS SE VENDEN IGUAL PERO NO MUEVEN STOCK. Un producto con
       gestiona_stock = 0 -una consulta, una aplicacion- entra en el detalle
       y se cobra, y el procedimiento no lo manda a stock.

   Es idempotente. Va por SSMS: el usuario de la aplicacion no tiene DDL.

   Regla del proyecto: un lote se COMPILA ENTERO antes de ejecutarse. Cada
   tabla, cada columna nueva y cada procedimiento van separados por GO.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LIMPIEZA DE CATALOGOS

   dbo.tipo_impuesto tenia 22 filas, de las cuales 20 se llamaban 'kkkkk'
   con 5%: quedaron de alguna prueba. Elegir el impuesto de un producto
   entre 22 opciones iguales es garantia de cargarlo mal.

   NO se borran: se dan de baja. Borrarlas romperia cualquier producto que
   apuntara ahi. Las dos reales -iva 10 y IVA2 5- no se tocan.
   ========================================================================= */
DECLARE @inactivo INT = (SELECT MIN(codesta) FROM dbo.estados WHERE nomesta = 'Inactivo');
DECLARE @activo   INT = (SELECT MIN(codesta) FROM dbo.estados WHERE nomesta = 'Activo');

UPDATE dbo.tipo_impuesto
SET fecha_baja = GETDATE()
WHERE fecha_baja IS NULL
  AND nombre_impuesto = 'kkkkk'
  /* Por seguridad, solo las que NINGUN producto usa. */
  AND NOT EXISTS (SELECT 1 FROM dbo.productos p WHERE p.codigo_impuesto = dbo.tipo_impuesto.codigo_impuesto);

PRINT 'Impuestos de prueba dados de baja: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

/* Falta la exenta. Una veterinaria vende cosas al 10, al 5 (algunos
   alimentos) y exentas, asi que la tasa 0 tiene que existir. */
IF NOT EXISTS (SELECT 1 FROM dbo.tipo_impuesto WHERE porcentaje_impuesto = 0 AND fecha_baja IS NULL)
    INSERT INTO dbo.tipo_impuesto (nombre_impuesto, porcentaje_impuesto, codesta, fecha_alta)
    VALUES ('EXENTA', 0, @activo, GETDATE());
GO

/* Las formas de cobro. dbo.tipo_cobros tenia una sola fila, 'prueba'.

   Se usa tipo_cobros y NO tipo_pagos: desde la veterinaria, una venta se
   COBRA. tipo_pagos es para el otro lado, lo que la veterinaria paga. */
DECLARE @inactivo INT = (SELECT MIN(codesta) FROM dbo.estados WHERE nomesta = 'Inactivo');
DECLARE @activo   INT = (SELECT MIN(codesta) FROM dbo.estados WHERE nomesta = 'Activo');

UPDATE dbo.tipo_cobros SET codesta = @inactivo WHERE nombre_tipo_cobro IN ('prueba','prueba2');

INSERT INTO dbo.tipo_cobros (nombre_tipo_cobro, codesta)
SELECT v.n, @activo
FROM (VALUES ('EFECTIVO'),('TRANSFERENCIA'),('TARJETA DE DEBITO'),
             ('TARJETA DE CREDITO'),('CHEQUE'),('QR / BILLETERA')) v(n)
WHERE NOT EXISTS (SELECT 1 FROM dbo.tipo_cobros t WHERE t.nombre_tipo_cobro = v.n);

PRINT 'Formas de cobro al dia.';
GO

/* =========================================================================
   2. LISTAS DE PRECIO

   Una lista ACTIVA por deposito, mas una lista general (codigo_almacen
   NULL) para lo que no tenga precio propio en ese deposito.

   El indice unico filtrado es lo que hace cumplir "una activa por
   deposito" aunque dos personas activen listas al mismo tiempo: la
   comprobacion del procedimiento sola pierde la carrera. Trata dos NULL
   como iguales, asi que tambien garantiza UNA sola lista general activa.
   ========================================================================= */
IF OBJECT_ID('dbo.Listas_Precio', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Listas_Precio (
        codigo_lista         INT IDENTITY(1,1) NOT NULL,
        nombre_lista         VARCHAR(60)  NOT NULL,
        codigo_almacen       INT          NULL,      -- NULL = general, sirve para todos
        vigencia_desde       DATE         NOT NULL CONSTRAINT DF_ListasPrecio_vig DEFAULT (CAST(GETDATE() AS DATE)),
        activa               BIT          NOT NULL CONSTRAINT DF_ListasPrecio_activa DEFAULT (1),
        observacion          VARCHAR(255) NULL,

        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_ListasPrecio_alta DEFAULT (GETDATE()),
        codusu               INT          NULL,
        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,
        fecha_baja           DATETIME     NULL,

        CONSTRAINT PK_Listas_Precio PRIMARY KEY (codigo_lista),
        CONSTRAINT FK_ListasPrecio_Almacen FOREIGN KEY (codigo_almacen) REFERENCES dbo.almacenes (codigo_almacen),
        CONSTRAINT FK_ListasPrecio_Usuario FOREIGN KEY (codusu)         REFERENCES dbo.Usuarios  (codusu)
    );
    PRINT 'dbo.Listas_Precio creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_ListasPrecio_activa_deposito' AND object_id = OBJECT_ID('dbo.Listas_Precio'))
    CREATE UNIQUE INDEX UX_ListasPrecio_activa_deposito ON dbo.Listas_Precio (codigo_almacen)
        WHERE activa = 1 AND fecha_baja IS NULL;
GO

IF OBJECT_ID('dbo.Listas_Precio_Detalle', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Listas_Precio_Detalle (
        codigo_detalle_lista INT IDENTITY(1,1) NOT NULL,
        codigo_lista         INT           NOT NULL,
        codigo_producto      INT           NOT NULL,
        precio               DECIMAL(18,4) NOT NULL,   -- CON IVA incluido

        CONSTRAINT PK_Listas_Precio_Detalle PRIMARY KEY (codigo_detalle_lista),
        CONSTRAINT FK_ListaDet_Lista    FOREIGN KEY (codigo_lista)    REFERENCES dbo.Listas_Precio (codigo_lista),
        CONSTRAINT FK_ListaDet_Producto FOREIGN KEY (codigo_producto) REFERENCES dbo.productos     (codigo_producto),
        CONSTRAINT CK_ListaDet_precio   CHECK (precio >= 0),
        /* Un producto tiene UN precio por lista. */
        CONSTRAINT UQ_ListaDet_producto UNIQUE (codigo_lista, codigo_producto)
    );
    PRINT 'dbo.Listas_Precio_Detalle creada.';
END
GO

/* Una lista general para arrancar, asi el modulo sirve desde el minuto
   cero: sin ninguna lista, cada producto caeria al costo mas margen. */
IF NOT EXISTS (SELECT 1 FROM dbo.Listas_Precio)
BEGIN
    INSERT INTO dbo.Listas_Precio (nombre_lista, codigo_almacen, observacion)
    VALUES ('LISTA GENERAL', NULL, 'Precios que valen para cualquier deposito que no tenga lista propia.');
    PRINT 'Lista general creada.';
END
GO

/* =========================================================================
   3. dbo.ObtenerPrecioVenta - de donde sale el precio de una linea

   En orden:
     1. la lista activa DEL DEPOSITO donde se vende;
     2. la lista activa GENERAL;
     3. costo_promedio * (1 + margen_objetivo/100), como ultimo recurso;
     4. NULL si el producto no tiene ni costo: ahi la pantalla obliga a
        escribir el precio a mano y no inventa nada.
   ========================================================================= */
CREATE OR ALTER FUNCTION dbo.ObtenerPrecioVenta (@codigo_producto INT, @codigo_almacen INT)
RETURNS DECIMAL(18,4)
AS
BEGIN
    DECLARE @precio DECIMAL(18,4);

    /* 1. la lista del deposito */
    SELECT TOP 1 @precio = d.precio
    FROM dbo.Listas_Precio_Detalle d
    JOIN dbo.Listas_Precio l ON l.codigo_lista = d.codigo_lista
    WHERE d.codigo_producto = @codigo_producto
      AND l.codigo_almacen  = @codigo_almacen
      AND l.activa = 1 AND l.fecha_baja IS NULL
      AND l.vigencia_desde <= CAST(GETDATE() AS DATE)
    ORDER BY l.vigencia_desde DESC, l.codigo_lista DESC;

    IF @precio IS NOT NULL RETURN @precio;

    /* 2. la lista general */
    SELECT TOP 1 @precio = d.precio
    FROM dbo.Listas_Precio_Detalle d
    JOIN dbo.Listas_Precio l ON l.codigo_lista = d.codigo_lista
    WHERE d.codigo_producto = @codigo_producto
      AND l.codigo_almacen IS NULL
      AND l.activa = 1 AND l.fecha_baja IS NULL
      AND l.vigencia_desde <= CAST(GETDATE() AS DATE)
    ORDER BY l.vigencia_desde DESC, l.codigo_lista DESC;

    IF @precio IS NOT NULL RETURN @precio;

    /* 3. costo mas margen */
    SELECT @precio = CASE
                       WHEN p.costo_promedio IS NULL OR p.costo_promedio = 0 THEN NULL
                       ELSE p.costo_promedio * (1 + ISNULL(p.margen_objetivo, 0) / 100.0)
                     END
    FROM dbo.productos p WHERE p.codigo_producto = @codigo_producto;

    RETURN @precio;
END;
GO

/* Que lista se estaria usando en un deposito: la pantalla lo muestra para
   que el vendedor sepa con que precios esta trabajando. */
CREATE OR ALTER FUNCTION dbo.ObtenerListaVigente (@codigo_almacen INT)
RETURNS INT
AS
BEGIN
    DECLARE @l INT;

    SELECT TOP 1 @l = codigo_lista FROM dbo.Listas_Precio
    WHERE codigo_almacen = @codigo_almacen AND activa = 1 AND fecha_baja IS NULL
      AND vigencia_desde <= CAST(GETDATE() AS DATE)
    ORDER BY vigencia_desde DESC, codigo_lista DESC;

    IF @l IS NOT NULL RETURN @l;

    SELECT TOP 1 @l = codigo_lista FROM dbo.Listas_Precio
    WHERE codigo_almacen IS NULL AND activa = 1 AND fecha_baja IS NULL
      AND vigencia_desde <= CAST(GETDATE() AS DATE)
    ORDER BY vigencia_desde DESC, codigo_lista DESC;

    RETURN @l;
END;
GO

/* =========================================================================
   4. VENTAS: cabecera, detalle y pagos
   ========================================================================= */
IF OBJECT_ID('dbo.Ventas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Ventas (
        codigo_venta         INT IDENTITY(1,1) NOT NULL,
        numero_venta         VARCHAR(20)  NULL,       -- 'VTA-000001', lo arma el procedimiento
        fecha                DATETIME     NOT NULL,
        codclie              INT          NOT NULL,   -- obligatorio
        codmasc              INT          NULL,       -- opcional
        codigo_almacen       INT          NOT NULL,   -- de donde sale la mercaderia
        codigo_lista         INT          NULL,       -- con que lista se vendio, para auditar

        /* Los totales los calcula el procedimiento. El precio es CON IVA
           incluido, asi que `total` es lo que el cliente paga y `total_iva`
           es la parte de ese total que es impuesto. */
        total_descuento      DECIMAL(18,2) NOT NULL CONSTRAINT DF_Ventas_desc DEFAULT (0),
        total_exento         DECIMAL(18,2) NOT NULL CONSTRAINT DF_Ventas_exe  DEFAULT (0),
        total_iva            DECIMAL(18,2) NOT NULL CONSTRAINT DF_Ventas_iva  DEFAULT (0),
        total                DECIMAL(18,2) NOT NULL CONSTRAINT DF_Ventas_tot  DEFAULT (0),

        observacion          VARCHAR(255) NULL,
        codusu               INT          NOT NULL,   -- quien vendio
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_Ventas_alta DEFAULT (GETDATE()),
        fecha_baja           DATETIME     NULL,       -- anulada
        usuario_baja         INT          NULL,
        motivo_anulacion     VARCHAR(255) NULL,

        CONSTRAINT PK_Ventas PRIMARY KEY (codigo_venta),
        CONSTRAINT FK_Ventas_Cliente FOREIGN KEY (codclie)        REFERENCES dbo.Clientes      (codclie),
        CONSTRAINT FK_Ventas_Mascota FOREIGN KEY (codmasc)        REFERENCES dbo.Mascotas      (codmasc),
        CONSTRAINT FK_Ventas_Almacen FOREIGN KEY (codigo_almacen) REFERENCES dbo.almacenes     (codigo_almacen),
        CONSTRAINT FK_Ventas_Lista   FOREIGN KEY (codigo_lista)   REFERENCES dbo.Listas_Precio (codigo_lista),
        CONSTRAINT FK_Ventas_Usuario FOREIGN KEY (codusu)         REFERENCES dbo.Usuarios      (codusu),
        CONSTRAINT FK_Ventas_Baja    FOREIGN KEY (usuario_baja)   REFERENCES dbo.Usuarios      (codusu),
        CONSTRAINT CK_Ventas_total   CHECK (total >= 0)
    );
    PRINT 'dbo.Ventas creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Ventas_numero' AND object_id = OBJECT_ID('dbo.Ventas'))
    CREATE UNIQUE INDEX UX_Ventas_numero ON dbo.Ventas (numero_venta) WHERE numero_venta IS NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Ventas_cliente' AND object_id = OBJECT_ID('dbo.Ventas'))
    CREATE INDEX IX_Ventas_cliente ON dbo.Ventas (codclie) INCLUDE (fecha, total, fecha_baja);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Ventas_fecha' AND object_id = OBJECT_ID('dbo.Ventas'))
    CREATE INDEX IX_Ventas_fecha ON dbo.Ventas (fecha) INCLUDE (total, fecha_baja);
GO

IF OBJECT_ID('dbo.Ventas_Detalle', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Ventas_Detalle (
        codigo_detalle_venta INT IDENTITY(1,1) NOT NULL,
        codigo_venta         INT           NOT NULL,
        codigo_producto      INT           NOT NULL,
        cantidad             DECIMAL(18,4) NOT NULL,
        precio_unitario      DECIMAL(18,4) NOT NULL,   -- CON IVA incluido
        descuento            DECIMAL(18,2) NOT NULL CONSTRAINT DF_VentaDet_desc DEFAULT (0),

        /* El porcentaje se COPIA al vender. Si el IVA cambia, la venta
           vieja tiene que seguir cuadrando con lo que se cobro. */
        porcentaje_impuesto  DECIMAL(5,2)  NOT NULL CONSTRAINT DF_VentaDet_pct DEFAULT (0),

        total_linea          DECIMAL(18,2) NOT NULL,   -- cantidad*precio - descuento
        iva_linea            DECIMAL(18,2) NOT NULL,   -- la parte de total_linea que es IVA

        CONSTRAINT PK_Ventas_Detalle PRIMARY KEY (codigo_detalle_venta),
        CONSTRAINT FK_VentaDet_Venta    FOREIGN KEY (codigo_venta)    REFERENCES dbo.Ventas    (codigo_venta),
        CONSTRAINT FK_VentaDet_Producto FOREIGN KEY (codigo_producto) REFERENCES dbo.productos (codigo_producto),
        CONSTRAINT CK_VentaDet_cantidad CHECK (cantidad > 0),
        CONSTRAINT CK_VentaDet_precio   CHECK (precio_unitario >= 0),
        CONSTRAINT CK_VentaDet_desc     CHECK (descuento >= 0),
        /* Un producto una sola vez por venta, como en Compras. Si se escanea
           dos veces el mismo articulo, la pantalla suma la cantidad en vez
           de agregar otra linea. */
        CONSTRAINT UQ_VentaDet_producto UNIQUE (codigo_venta, codigo_producto)
    );
    PRINT 'dbo.Ventas_Detalle creada.';
END
GO

/* dbo.tipo_cobros NO TIENE CLAVE PRIMARIA.

   Es una tabla vieja del sistema: codigo_tipo_cobro es IDENTITY pero nunca
   se le puso PK ni indice unico. Una FOREIGN KEY exige que la columna
   referenciada sea PK o unica, asi que el CREATE TABLE de Ventas_Pagos
   fallaba entero con "no hay claves principales o candidatas". Como el
   resto del script sigue corriendo, la tabla quedaba sin crear y recien se
   notaba al cobrar la primera venta: "El nombre de objeto
   'dbo.Ventas_Pagos' no es valido".

   Se le pone la PK antes. Los valores ya son unicos -es IDENTITY-, asi que
   no hay nada que limpiar. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE object_id = OBJECT_ID('dbo.tipo_cobros') AND is_primary_key = 1)
BEGIN
    IF EXISTS (SELECT codigo_tipo_cobro FROM dbo.tipo_cobros
               GROUP BY codigo_tipo_cobro HAVING COUNT(*) > 1)
        THROW 50001, N'dbo.tipo_cobros tiene codigos repetidos: no se le puede poner clave primaria.', 1;

    /* Nada de ALTER COLUMN antes: la columna ya es NOT NULL y es IDENTITY,
       y SQL Server no deja alterar una columna IDENTITY -"Cannot alter
       column because it is 'IDENTITY'"-. Seria justo el mismo error
       silencioso que se esta arreglando. */
    ALTER TABLE dbo.tipo_cobros ADD CONSTRAINT PK_tipo_cobros PRIMARY KEY (codigo_tipo_cobro);
    PRINT 'dbo.tipo_cobros: se le agrego la clave primaria que le faltaba.';
END
GO

IF OBJECT_ID('dbo.Ventas_Pagos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Ventas_Pagos (
        codigo_pago        INT IDENTITY(1,1) NOT NULL,
        codigo_venta       INT           NOT NULL,
        codigo_tipo_cobro  INT           NOT NULL,
        importe            DECIMAL(18,2) NOT NULL,
        referencia         VARCHAR(60)   NULL,   -- nro de transferencia, ultimos 4 de la tarjeta...

        CONSTRAINT PK_Ventas_Pagos PRIMARY KEY (codigo_pago),
        CONSTRAINT FK_VentaPago_Venta FOREIGN KEY (codigo_venta)      REFERENCES dbo.Ventas      (codigo_venta),
        CONSTRAINT FK_VentaPago_Tipo  FOREIGN KEY (codigo_tipo_cobro) REFERENCES dbo.tipo_cobros (codigo_tipo_cobro),
        CONSTRAINT CK_VentaPago_importe CHECK (importe > 0)
    );
    PRINT 'dbo.Ventas_Pagos creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_VentaPago_venta' AND object_id = OBJECT_ID('dbo.Ventas_Pagos'))
    CREATE INDEX IX_VentaPago_venta ON dbo.Ventas_Pagos (codigo_venta) INCLUDE (importe);
GO

/* =========================================================================
   5. dbo.GuardarVenta - cabecera + detalle + pagos + stock, TODO junto

   Una sola llamada y una sola transaccion, como GuardarRecepcion. Es a
   proposito: Compras guarda cabecera y detalle con dos procedimientos y ya
   dejo ordenes con la cabecera guardada y cero lineas. Aca o entra todo o
   no entra nada.

   LOS TOTALES NO VIENEN DE AFUERA. De la pantalla llegan producto,
   cantidad, precio y descuento; las sumas y el IVA los calcula este
   procedimiento. Confiar en los totales del navegador es dejar que
   cualquiera cambie el precio desde el inspector.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarVenta
    @UsuarioID      INT,
    @codclie        INT,
    @codmasc        INT           = NULL,
    @codigo_almacen INT,
    @fecha          DATETIME      = NULL,
    @observacion    VARCHAR(255)  = NULL,
    @lineas         NVARCHAR(MAX),
    @pagos          NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    SET @fecha = ISNULL(@fecha, GETDATE());

    /* ---- 5.1 validaciones de cabecera ---- */
    IF NOT EXISTS (SELECT 1 FROM dbo.Clientes WHERE codclie = @codclie AND fecha_baja IS NULL)
        THROW 50001, N'El cliente no existe o esta dado de baja.', 1;

    IF @codmasc IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND fecha_baja IS NULL)
            THROW 50001, N'La mascota no existe o esta dada de baja.', 1;

        /* La mascota tiene que ser DE ESE cliente. Sin esto, la venta
           aparece en la historia del animal de otra persona. */
        IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND codclie = @codclie)
        BEGIN
            SET @msg = N'La mascota elegida no es de ese cliente.';
            THROW 50001, @msg, 1;
        END
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'El deposito elegido no existe o esta dado de baja.', 1;

    IF @fecha > DATEADD(MINUTE, 5, GETDATE())
        THROW 50001, N'La fecha de la venta no puede ser futura.', 1;

    IF ISJSON(@lineas) <> 1 THROW 50001, N'El detalle de la venta llego mal armado.', 1;
    IF ISJSON(@pagos)  <> 1 THROW 50001, N'Los pagos de la venta llegaron mal armados.', 1;

    /* ---- 5.2 las lineas ---- */
    DECLARE @l TABLE (
        codigo_producto     INT,
        cantidad            DECIMAL(18,4),
        precio_unitario     DECIMAL(18,4),
        descuento           DECIMAL(18,2),
        porcentaje_impuesto DECIMAL(5,2),
        gestiona_stock      BIT,
        total_linea         DECIMAL(18,2),
        iva_linea           DECIMAL(18,2)
    );

    INSERT INTO @l (codigo_producto, cantidad, precio_unitario, descuento)
    SELECT codigo_producto, cantidad, precio_unitario, ISNULL(descuento, 0)
    FROM OPENJSON(@lineas)
    WITH (codigo_producto INT           '$.codigo_producto',
          cantidad        DECIMAL(18,4) '$.cantidad',
          precio_unitario DECIMAL(18,4) '$.precio_unitario',
          descuento       DECIMAL(18,2) '$.descuento');

    DELETE FROM @l WHERE codigo_producto IS NULL OR cantidad IS NULL OR cantidad = 0;

    IF NOT EXISTS (SELECT 1 FROM @l)
        THROW 50001, N'La venta no tiene ninguna linea.', 1;

    IF EXISTS (SELECT 1 FROM @l WHERE cantidad < 0)
        THROW 50001, N'Una cantidad no puede ser negativa.', 1;

    IF EXISTS (SELECT 1 FROM @l WHERE precio_unitario IS NULL OR precio_unitario < 0)
        THROW 50001, N'Hay lineas sin precio. Cargá el precio o saca la linea.', 1;

    IF EXISTS (SELECT codigo_producto FROM @l GROUP BY codigo_producto HAVING COUNT(*) > 1)
        THROW 50001, N'Un producto aparece dos veces en la venta. Sumá la cantidad en una sola linea.', 1;

    /* Los productos tienen que existir y estar vivos. */
    SELECT TOP 1 @msg = N'El producto ' + CAST(l.codigo_producto AS NVARCHAR(20))
                      + N' no existe o esta dado de baja.'
    FROM @l l
    WHERE NOT EXISTS (SELECT 1 FROM dbo.productos p
                      WHERE p.codigo_producto = l.codigo_producto AND p.fecha_baja IS NULL);
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* El descuento no puede ser mayor que la linea: dejaria un total
       negativo y la venta cobraria de menos sin que nadie lo vea. */
    SELECT TOP 1 @msg = N'El descuento de ' + ISNULL(p.nombre, N'una linea')
                      + N' es mayor que el importe de la linea.'
    FROM @l l LEFT JOIN dbo.productos p ON p.codigo_producto = l.codigo_producto
    WHERE l.descuento > l.cantidad * l.precio_unitario;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* ---- 5.3 el IVA, copiado del producto AL MOMENTO DE VENDER ---- */
    UPDATE l
    SET porcentaje_impuesto = ISNULL(ti.porcentaje_impuesto, 0),
        gestiona_stock      = ISNULL(p.gestiona_stock, 0)
    FROM @l l
    JOIN dbo.productos p            ON p.codigo_producto = l.codigo_producto
    LEFT JOIN dbo.tipo_impuesto ti  ON ti.codigo_impuesto = p.codigo_impuesto;

    /* ---- 5.4 los totales, calculados ACA ----

       El precio es CON IVA incluido, asi que el impuesto se saca hacia
       atras: iva = total * pct / (100 + pct). */
    UPDATE @l
    SET total_linea = ROUND(cantidad * precio_unitario - descuento, 2);

    UPDATE @l
    SET iva_linea = ROUND(total_linea * porcentaje_impuesto / (100.0 + porcentaje_impuesto), 2)
    WHERE porcentaje_impuesto > 0;

    UPDATE @l SET iva_linea = 0 WHERE iva_linea IS NULL;

    DECLARE @total       DECIMAL(18,2) = (SELECT SUM(total_linea) FROM @l);
    DECLARE @total_iva   DECIMAL(18,2) = (SELECT SUM(iva_linea)   FROM @l);
    DECLARE @total_desc  DECIMAL(18,2) = (SELECT SUM(descuento)   FROM @l);
    DECLARE @total_exe   DECIMAL(18,2) = (SELECT ISNULL(SUM(total_linea), 0) FROM @l WHERE porcentaje_impuesto = 0);

    IF @total IS NULL OR @total <= 0
        THROW 50001, N'El total de la venta tiene que ser mayor que cero.', 1;

    /* ---- 5.5 los pagos ---- */
    DECLARE @p TABLE (
        codigo_tipo_cobro INT,
        importe           DECIMAL(18,2),
        referencia        VARCHAR(60)
    );

    INSERT INTO @p (codigo_tipo_cobro, importe, referencia)
    SELECT codigo_tipo_cobro, importe, NULLIF(LTRIM(RTRIM(referencia)), '')
    FROM OPENJSON(@pagos)
    WITH (codigo_tipo_cobro INT           '$.codigo_tipo_cobro',
          importe           DECIMAL(18,2) '$.importe',
          referencia        VARCHAR(60)   '$.referencia');

    DELETE FROM @p WHERE codigo_tipo_cobro IS NULL OR importe IS NULL OR importe = 0;

    IF NOT EXISTS (SELECT 1 FROM @p)
        THROW 50001, N'Falta indicar como se cobra la venta.', 1;

    IF EXISTS (SELECT 1 FROM @p WHERE importe < 0)
        THROW 50001, N'Un importe de pago no puede ser negativo.', 1;

    IF EXISTS (SELECT 1 FROM @p p
               WHERE NOT EXISTS (SELECT 1 FROM dbo.tipo_cobros t
                                 WHERE t.codigo_tipo_cobro = p.codigo_tipo_cobro))
        THROW 50001, N'Hay una forma de cobro que no existe.', 1;

    /* LA SUMA DE LOS PAGOS TIENE QUE DAR EXACTO. La venta se cobra entera
       en el acto: no hay saldo pendiente ni pago de mas. El vuelto es
       plata fisica, no un dato del sistema. */
    DECLARE @pagado DECIMAL(18,2) = (SELECT SUM(importe) FROM @p);

    IF @pagado <> @total
    BEGIN
        SET @msg = N'Lo cobrado no coincide con el total. Total '
                 + FORMAT(@total, 'N0', 'es-PY') + N', cobrado '
                 + FORMAT(@pagado, 'N0', 'es-PY') + N': '
                 + CASE WHEN @pagado < @total
                        THEN N'faltan ' + FORMAT(@total - @pagado, 'N0', 'es-PY')
                        ELSE N'sobran '  + FORMAT(@pagado - @total, 'N0', 'es-PY') END
                 + N'.';
        THROW 50001, @msg, 1;
    END

    /* ---- 5.6 escribir ---- */
    DECLARE @codigo_venta INT;
    DECLARE @numero VARCHAR(20);
    DECLARE @lista INT = dbo.ObtenerListaVigente(@codigo_almacen);

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Ventas
            (fecha, codclie, codmasc, codigo_almacen, codigo_lista,
             total_descuento, total_exento, total_iva, total,
             observacion, codusu, fecha_alta)
        VALUES
            (@fecha, @codclie, @codmasc, @codigo_almacen, @lista,
             @total_desc, @total_exe, @total_iva, @total,
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_venta = SCOPE_IDENTITY();
        SET @numero = 'VTA-' + RIGHT('000000' + CAST(@codigo_venta AS VARCHAR(20)), 6);

        UPDATE dbo.Ventas SET numero_venta = @numero WHERE codigo_venta = @codigo_venta;

        INSERT INTO dbo.Ventas_Detalle
            (codigo_venta, codigo_producto, cantidad, precio_unitario, descuento,
             porcentaje_impuesto, total_linea, iva_linea)
        SELECT @codigo_venta, codigo_producto, cantidad, precio_unitario, descuento,
               porcentaje_impuesto, total_linea, iva_linea
        FROM @l;

        INSERT INTO dbo.Ventas_Pagos (codigo_venta, codigo_tipo_cobro, importe, referencia)
        SELECT @codigo_venta, codigo_tipo_cobro, importe, referencia FROM @p;

        /* ---- 5.7 el stock ----

           Solo los productos que llevan stock. Un servicio -una consulta,
           una aplicacion- se cobra y no mueve nada.

           RegistrarSalidaStock se encarga del reparto por lote: con FEFO
           saca primero el que vence antes y, si uno no alcanza, sigue con
           el siguiente. Si no hay stock suficiente, THROW y se deshace la
           venta ENTERA: no queda una venta cobrada sin mercaderia. */
        DECLARE @prod INT, @cant DECIMAL(18,4);

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT codigo_producto, cantidad FROM @l WHERE gestiona_stock = 1;

        OPEN cur;
        FETCH NEXT FROM cur INTO @prod, @cant;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.RegistrarSalidaStock
                 @UsuarioID        = @UsuarioID,
                 @tipo             = 'VENTA',
                 @fecha            = @fecha,
                 @codigo_producto  = @prod,
                 @codigo_almacen   = @codigo_almacen,
                 @cantidad         = @cant,
                 @Codigo_lote      = NULL,
                 @origen           = 'VENTA',
                 @codigo_origen    = @codigo_venta,
                 @numero_documento = @numero,
                 @observacion      = NULL;

            FETCH NEXT FROM cur INTO @prod, @cant;
        END
        CLOSE cur; DEALLOCATE cur;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur') >= 0 BEGIN CLOSE cur; DEALLOCATE cur; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT v.codigo_venta, v.numero_venta, v.total, v.total_iva, v.total_exento
    FROM dbo.Ventas v WHERE v.codigo_venta = @codigo_venta;
END;
GO

/* =========================================================================
   6. dbo.AnularVenta - baja logica + devolver el stock

   El stock se devuelve LEYENDO LOS MOVIMIENTOS ORIGINALES, no recalculando
   del detalle: con FEFO una linea puede haber salido de tres lotes
   distintos, y hay que devolver a cada uno lo que salio de ahi, al mismo
   costo. Igual que EliminarRecepcion.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.AnularVenta
    @UsuarioID    INT,
    @codigo_venta INT,
    @motivo       VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500), @numero VARCHAR(20), @baja DATETIME, @almacen INT;

    SELECT @numero = numero_venta, @baja = fecha_baja, @almacen = codigo_almacen
    FROM dbo.Ventas WHERE codigo_venta = @codigo_venta;

    IF @numero IS NULL AND NOT EXISTS (SELECT 1 FROM dbo.Ventas WHERE codigo_venta = @codigo_venta)
        THROW 50001, N'La venta no existe.', 1;

    IF @baja IS NOT NULL
        THROW 50001, N'La venta ya estaba anulada.', 1;

    DECLARE @devueltos INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* Cada movimiento de esta venta, al revés. La cantidad original es
           NEGATIVA (era una salida), asi que -cantidad es positiva. */
        DECLARE @prod INT, @lote INT, @cant DECIMAL(18,4), @costo DECIMAL(18,4), @alm INT;
        DECLARE @mov INT;

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT m.codigo_producto, m.Codigo_lote, -m.cantidad, m.costo_unitario, m.codigo_almacen
            FROM dbo.Movimientos_Stock m
            WHERE m.origen = 'VENTA' AND m.codigo_origen = @codigo_venta AND m.tipo = 'VENTA';

        OPEN cur;
        FETCH NEXT FROM cur INTO @prod, @lote, @cant, @costo, @alm;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @mov = NULL;

            EXEC dbo.RegistrarMovimiento
                 @UsuarioID        = @UsuarioID,
                 @tipo             = 'ANULA_VENTA',
                 @fecha            = NULL,
                 @codigo_producto  = @prod,
                 @codigo_almacen   = @alm,
                 @Codigo_lote      = @lote,
                 @cantidad         = @cant,
                 @origen           = 'ANULA_VENTA',
                 @codigo_origen    = @codigo_venta,
                 @numero_documento = @numero,
                 @observacion      = @motivo,
                 @codigo_movimiento = @mov OUTPUT;

            SET @devueltos = @devueltos + 1;
            FETCH NEXT FROM cur INTO @prod, @lote, @cant, @costo, @alm;
        END
        CLOSE cur; DEALLOCATE cur;

        UPDATE dbo.Ventas
        SET fecha_baja       = GETDATE(),
            usuario_baja     = @UsuarioID,
            motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
        WHERE codigo_venta = @codigo_venta;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur') >= 0 BEGIN CLOSE cur; DEALLOCATE cur; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_venta AS codigo_venta, @numero AS numero_venta,
           @devueltos AS movimientos_devueltos;
END;
GO

/* =========================================================================
   7. buscar_venta - cabecera + detalle + pagos + el desglose de IVA

   El desglose por tasa se calcula del DETALLE y no se guarda en la
   cabecera: asi sirve para cualquier cantidad de tasas sin cambiar la
   tabla, y el detalle ya tiene el porcentaje congelado de cada linea.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_venta @numero_venta VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cv INT = (SELECT TOP 1 codigo_venta FROM dbo.Ventas
                       WHERE numero_venta = @numero_venta ORDER BY codigo_venta);

    /* Cabecera */
    SELECT v.codigo_venta, v.numero_venta, v.fecha,
           v.codclie, c.nomclie, c.documento, c.telclie,
           v.codmasc, m.nommasc,
           v.codigo_almacen, a.nombre_almacen,
           v.codigo_lista, lp.nombre_lista,
           v.total_descuento, v.total_exento, v.total_iva, v.total,
           v.observacion,
           v.codusu, u1.nomusu AS vendio,
           v.fecha_alta, v.fecha_baja, u2.nomusu AS anulo, v.motivo_anulacion,
           (SELECT nombre_tipo_de_monedas FROM dbo.tipo_de_monedas
            WHERE codigo_tipo_de_monedas = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base','0') AS INT)) AS moneda
    FROM dbo.Ventas v
    LEFT JOIN dbo.Clientes      c  ON c.codclie        = v.codclie
    LEFT JOIN dbo.Mascotas      m  ON m.codmasc        = v.codmasc
    LEFT JOIN dbo.almacenes     a  ON a.codigo_almacen = v.codigo_almacen
    LEFT JOIN dbo.Listas_Precio lp ON lp.codigo_lista  = v.codigo_lista
    LEFT JOIN dbo.Usuarios      u1 ON u1.codusu        = v.codusu
    LEFT JOIN dbo.Usuarios      u2 ON u2.codusu        = v.usuario_baja
    WHERE v.codigo_venta = @cv;

    /* Detalle */
    SELECT d.codigo_detalle_venta, d.codigo_producto, p.nombre AS nombre_producto,
           um.nombre_unidad AS unidad,
           d.cantidad, d.precio_unitario, d.descuento,
           d.porcentaje_impuesto, d.total_linea, d.iva_linea,
           CAST(ISNULL(p.gestiona_stock, 0) AS INT) AS gestiona_stock
    FROM dbo.Ventas_Detalle d
    JOIN dbo.productos p           ON p.codigo_producto = d.codigo_producto
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad  = p.codigo_unidad
    WHERE d.codigo_venta = @cv
    ORDER BY d.codigo_detalle_venta;

    /* Pagos */
    SELECT g.codigo_pago, g.codigo_tipo_cobro, t.nombre_tipo_cobro, g.importe, g.referencia
    FROM dbo.Ventas_Pagos g
    JOIN dbo.tipo_cobros t ON t.codigo_tipo_cobro = g.codigo_tipo_cobro
    WHERE g.codigo_venta = @cv
    ORDER BY g.codigo_pago;

    /* El desglose de IVA por tasa, para el pie del comprobante. */
    SELECT d.porcentaje_impuesto,
           CAST(SUM(d.total_linea) AS DECIMAL(18,2))              AS total_con_iva,
           CAST(SUM(d.iva_linea)   AS DECIMAL(18,2))              AS iva,
           CAST(SUM(d.total_linea - d.iva_linea) AS DECIMAL(18,2)) AS gravado
    FROM dbo.Ventas_Detalle d
    WHERE d.codigo_venta = @cv
    GROUP BY d.porcentaje_impuesto
    ORDER BY d.porcentaje_impuesto;
END;
GO

/* =========================================================================
   8. buscar_productos_venta - el buscador del mostrador

   Devuelve el precio que le corresponde en ESE deposito y el stock que
   queda, porque las dos cosas se deciden juntas: no sirve ofrecer un
   producto que no hay.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_productos_venta
    @texto          VARCHAR(100),
    @codigo_almacen INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @like VARCHAR(102) = '%' + LTRIM(RTRIM(@texto)) + '%';

    SELECT TOP 25
           p.codigo_producto,
           p.nombre,
           p.codigo_barras,
           um.nombre_unidad                                   AS unidad,
           CAST(ISNULL(p.gestiona_stock, 0) AS INT)           AS gestiona_stock,
           ISNULL(ti.porcentaje_impuesto, 0)                  AS porcentaje_impuesto,
           dbo.ObtenerPrecioVenta(p.codigo_producto, @codigo_almacen) AS precio,
           /* Con que criterio salio ese precio: la pantalla lo avisa para
              que el vendedor sepa si es un precio de lista o una cuenta. */
           CASE
             WHEN EXISTS (SELECT 1 FROM dbo.Listas_Precio_Detalle d
                          JOIN dbo.Listas_Precio l ON l.codigo_lista = d.codigo_lista
                          WHERE d.codigo_producto = p.codigo_producto
                            AND l.codigo_almacen = @codigo_almacen
                            AND l.activa = 1 AND l.fecha_baja IS NULL) THEN 'LISTA DEL DEPOSITO'
             WHEN EXISTS (SELECT 1 FROM dbo.Listas_Precio_Detalle d
                          JOIN dbo.Listas_Precio l ON l.codigo_lista = d.codigo_lista
                          WHERE d.codigo_producto = p.codigo_producto
                            AND l.codigo_almacen IS NULL
                            AND l.activa = 1 AND l.fecha_baja IS NULL) THEN 'LISTA GENERAL'
             WHEN p.costo_promedio IS NOT NULL AND p.costo_promedio <> 0  THEN 'COSTO + MARGEN'
             ELSE 'SIN PRECIO'
           END AS origen_precio,
           /* El stock del deposito. Para un servicio no aplica. */
           CASE WHEN ISNULL(p.gestiona_stock, 0) = 0 THEN NULL
                ELSE ISNULL((SELECT SUM(s.cantidad) FROM dbo.Stock s
                             WHERE s.codigo_producto = p.codigo_producto
                               AND s.codigo_almacen  = @codigo_almacen), 0)
           END AS stock
    FROM dbo.productos p
    LEFT JOIN dbo.unidad_medida um  ON um.codigo_unidad   = p.codigo_unidad
    LEFT JOIN dbo.tipo_impuesto ti  ON ti.codigo_impuesto = p.codigo_impuesto
    WHERE p.fecha_baja IS NULL
      AND (p.nombre LIKE @like OR p.codigo_barras LIKE @like
           OR CAST(p.codigo_producto AS VARCHAR(20)) = LTRIM(RTRIM(@texto)))
    ORDER BY p.nombre;
END;
GO

/* =========================================================================
   9. LISTAS DE PRECIO: los procedimientos de su pantalla
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_listas_precio
AS
BEGIN
    SET NOCOUNT ON;

    SELECT l.codigo_lista, l.nombre_lista, l.codigo_almacen, a.nombre_almacen,
           l.vigencia_desde, l.activa, l.observacion,
           (SELECT COUNT(*) FROM dbo.Listas_Precio_Detalle d WHERE d.codigo_lista = l.codigo_lista) AS productos,
           l.fecha_alta, u.nomusu AS creada_por
    FROM dbo.Listas_Precio l
    LEFT JOIN dbo.almacenes a ON a.codigo_almacen = l.codigo_almacen
    LEFT JOIN dbo.Usuarios  u ON u.codusu         = l.codusu
    WHERE l.fecha_baja IS NULL
    ORDER BY CASE WHEN l.codigo_almacen IS NULL THEN 0 ELSE 1 END, a.nombre_almacen, l.nombre_lista;
END;
GO

/* El detalle de una lista, con TODOS los productos vivos: los que ya tienen
   precio y los que no. Asi la pantalla es una sola planilla donde se
   completa, en vez de tener que ir agregando producto por producto. */
CREATE OR ALTER PROCEDURE dbo.buscar_lista_precio_detalle
    @codigo_lista INT,
    @solo_con_precio BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @alm INT = (SELECT codigo_almacen FROM dbo.Listas_Precio WHERE codigo_lista = @codigo_lista);

    SELECT p.codigo_producto,
           p.nombre,
           p.codigo_barras,
           um.nombre_unidad                        AS unidad,
           ISNULL(ti.porcentaje_impuesto, 0)       AS porcentaje_impuesto,
           CAST(p.costo_promedio AS DECIMAL(18,2)) AS costo_promedio,
           p.margen_objetivo,
           d.precio,
           /* El precio que tendria si esta lista no lo tuviera: sirve para
              comparar contra la general o contra el costo mas margen. */
           CASE WHEN d.precio IS NULL
                THEN dbo.ObtenerPrecioVenta(p.codigo_producto, @alm)
                ELSE NULL END                      AS precio_heredado
    FROM dbo.productos p
    LEFT JOIN dbo.unidad_medida um       ON um.codigo_unidad   = p.codigo_unidad
    LEFT JOIN dbo.tipo_impuesto ti       ON ti.codigo_impuesto = p.codigo_impuesto
    LEFT JOIN dbo.Listas_Precio_Detalle d ON d.codigo_producto = p.codigo_producto
                                         AND d.codigo_lista    = @codigo_lista
    WHERE p.fecha_baja IS NULL
      AND (ISNULL(@solo_con_precio, 0) = 0 OR d.precio IS NOT NULL)
    ORDER BY p.nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.GuardarListaPrecio
    @UsuarioID      INT,
    @codigo_lista   INT          = NULL,
    @nombre_lista   VARCHAR(60),
    @codigo_almacen INT          = NULL,
    @vigencia_desde DATE         = NULL,
    @activa         BIT          = 1,
    @observacion    VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);
    SET @nombre_lista = LTRIM(RTRIM(@nombre_lista));
    SET @vigencia_desde = ISNULL(@vigencia_desde, CAST(GETDATE() AS DATE));

    IF @nombre_lista IS NULL OR @nombre_lista = ''
        THROW 50001, N'La lista necesita un nombre.', 1;

    IF @codigo_almacen IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'El deposito elegido no existe o esta dado de baja.', 1;

    /* Una sola lista ACTIVA por deposito. Se avisa con el nombre de la otra
       en vez de dejar saltar el indice unico, que saldria como un error
       crudo del motor. */
    IF ISNULL(@activa, 1) = 1
    BEGIN
        SELECT TOP 1 @msg = N'Ya hay una lista activa para '
                          + ISNULL((SELECT nombre_almacen FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen),
                                   N'todos los depositos')
                          + N': ' + nombre_lista + N'. Desactivala primero.'
        FROM dbo.Listas_Precio
        WHERE activa = 1 AND fecha_baja IS NULL
          AND ((codigo_almacen = @codigo_almacen) OR (codigo_almacen IS NULL AND @codigo_almacen IS NULL))
          AND (@codigo_lista IS NULL OR codigo_lista <> @codigo_lista);
        IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;
    END

    IF ISNULL(@codigo_lista, 0) = 0
    BEGIN
        INSERT INTO dbo.Listas_Precio
            (nombre_lista, codigo_almacen, vigencia_desde, activa, observacion, fecha_alta, codusu)
        VALUES
            (@nombre_lista, @codigo_almacen, @vigencia_desde, ISNULL(@activa, 1),
             NULLIF(LTRIM(RTRIM(@observacion)), ''), GETDATE(), @UsuarioID);

        SET @codigo_lista = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Listas_Precio WHERE codigo_lista = @codigo_lista AND fecha_baja IS NULL)
            THROW 50001, N'La lista no existe o esta dada de baja.', 1;

        UPDATE dbo.Listas_Precio
        SET nombre_lista         = @nombre_lista,
            codigo_almacen       = @codigo_almacen,
            vigencia_desde       = @vigencia_desde,
            activa               = ISNULL(@activa, 1),
            observacion          = NULLIF(LTRIM(RTRIM(@observacion)), ''),
            fecha_modificacion   = GETDATE(),
            usuario_modificacion = @UsuarioID
        WHERE codigo_lista = @codigo_lista;
    END

    SELECT @codigo_lista AS codigo_lista, @nombre_lista AS nombre_lista;
END;
GO

/* Los precios de la lista. Precio vacio o cero = ese producto NO tiene
   precio propio en esta lista y vuelve a heredar el de la general o el
   costo mas margen: borrar la fila es lo mismo que no haberla cargado. */
CREATE OR ALTER PROCEDURE dbo.GuardarListaPrecioDetalle
    @UsuarioID    INT,
    @codigo_lista INT,
    @lineas       NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Listas_Precio WHERE codigo_lista = @codigo_lista AND fecha_baja IS NULL)
        THROW 50001, N'La lista no existe o esta dada de baja.', 1;

    IF ISJSON(@lineas) <> 1
        THROW 50001, N'Los precios llegaron mal armados.', 1;

    DECLARE @l TABLE (codigo_producto INT, precio DECIMAL(18,4));

    INSERT INTO @l (codigo_producto, precio)
    SELECT codigo_producto, precio
    FROM OPENJSON(@lineas)
    WITH (codigo_producto INT           '$.codigo_producto',
          precio          DECIMAL(18,4) '$.precio');

    DELETE FROM @l WHERE codigo_producto IS NULL;

    IF EXISTS (SELECT 1 FROM @l WHERE precio < 0)
        THROW 50001, N'Un precio no puede ser negativo.', 1;

    IF EXISTS (SELECT 1 FROM @l l
               WHERE NOT EXISTS (SELECT 1 FROM dbo.productos p
                                 WHERE p.codigo_producto = l.codigo_producto AND p.fecha_baja IS NULL))
        THROW 50001, N'Hay productos que no existen o estan dados de baja.', 1;

    IF EXISTS (SELECT codigo_producto FROM @l GROUP BY codigo_producto HAVING COUNT(*) > 1)
        THROW 50001, N'Un producto aparece dos veces.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* Precio vacio o cero: se saca de la lista. */
        DELETE d
        FROM dbo.Listas_Precio_Detalle d
        JOIN @l l ON l.codigo_producto = d.codigo_producto
        WHERE d.codigo_lista = @codigo_lista
          AND (l.precio IS NULL OR l.precio = 0);

        UPDATE d
        SET precio = l.precio
        FROM dbo.Listas_Precio_Detalle d
        JOIN @l l ON l.codigo_producto = d.codigo_producto
        WHERE d.codigo_lista = @codigo_lista AND l.precio > 0;

        INSERT INTO dbo.Listas_Precio_Detalle (codigo_lista, codigo_producto, precio)
        SELECT @codigo_lista, l.codigo_producto, l.precio
        FROM @l l
        WHERE l.precio > 0
          AND NOT EXISTS (SELECT 1 FROM dbo.Listas_Precio_Detalle d
                          WHERE d.codigo_lista = @codigo_lista AND d.codigo_producto = l.codigo_producto);

        UPDATE dbo.Listas_Precio
        SET fecha_modificacion = GETDATE(), usuario_modificacion = @UsuarioID
        WHERE codigo_lista = @codigo_lista;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT COUNT(*) AS productos_con_precio
    FROM dbo.Listas_Precio_Detalle WHERE codigo_lista = @codigo_lista;
END;
GO

/* Copiar una lista entera a otra: es como se arma la lista de un deposito
   nuevo, o una lista nueva con un aumento general. @ajuste_pct 10 sube todo
   un 10 por ciento. */
CREATE OR ALTER PROCEDURE dbo.CopiarListaPrecio
    @UsuarioID    INT,
    @desde_lista  INT,
    @hacia_lista  INT,
    @ajuste_pct   DECIMAL(9,4) = 0,
    @pisar        BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @desde_lista = @hacia_lista
        THROW 50001, N'La lista de origen y la de destino son la misma.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Listas_Precio WHERE codigo_lista = @desde_lista AND fecha_baja IS NULL)
        THROW 50001, N'La lista de origen no existe.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Listas_Precio WHERE codigo_lista = @hacia_lista AND fecha_baja IS NULL)
        THROW 50001, N'La lista de destino no existe.', 1;

    DECLARE @f DECIMAL(18,8) = 1 + ISNULL(@ajuste_pct, 0) / 100.0;

    IF @f <= 0
        THROW 50001, N'Ese ajuste dejaria los precios en cero o negativos.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF ISNULL(@pisar, 0) = 1
            UPDATE d
            SET precio = ROUND(o.precio * @f, 4)
            FROM dbo.Listas_Precio_Detalle d
            JOIN dbo.Listas_Precio_Detalle o ON o.codigo_producto = d.codigo_producto
                                            AND o.codigo_lista    = @desde_lista
            WHERE d.codigo_lista = @hacia_lista;

        INSERT INTO dbo.Listas_Precio_Detalle (codigo_lista, codigo_producto, precio)
        SELECT @hacia_lista, o.codigo_producto, ROUND(o.precio * @f, 4)
        FROM dbo.Listas_Precio_Detalle o
        WHERE o.codigo_lista = @desde_lista
          AND NOT EXISTS (SELECT 1 FROM dbo.Listas_Precio_Detalle d
                          WHERE d.codigo_lista = @hacia_lista AND d.codigo_producto = o.codigo_producto);

        UPDATE dbo.Listas_Precio
        SET fecha_modificacion = GETDATE(), usuario_modificacion = @UsuarioID
        WHERE codigo_lista = @hacia_lista;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT COUNT(*) AS productos_con_precio
    FROM dbo.Listas_Precio_Detalle WHERE codigo_lista = @hacia_lista;
END;
GO

CREATE OR ALTER PROCEDURE dbo.EliminarListaPrecio
    @UsuarioID    INT,
    @codigo_lista INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500), @nombre VARCHAR(60);
    SELECT @nombre = nombre_lista FROM dbo.Listas_Precio
    WHERE codigo_lista = @codigo_lista AND fecha_baja IS NULL;

    IF @nombre IS NULL
        THROW 50001, N'La lista no existe o ya estaba dada de baja.', 1;

    /* Una lista que ya se uso para vender no se borra: la venta la nombra
       para poder auditar con que precios se vendio. */
    DECLARE @ventas INT = (SELECT COUNT(*) FROM dbo.Ventas WHERE codigo_lista = @codigo_lista);
    IF @ventas > 0
    BEGIN
        SET @msg = N'La lista ' + @nombre + N' ya se uso en ' + CAST(@ventas AS NVARCHAR(10))
                 + N' venta(s): no se puede dar de baja. Desactivala en vez de borrarla.';
        THROW 50001, @msg, 1;
    END

    UPDATE dbo.Listas_Precio
    SET fecha_baja = GETDATE(), activa = 0, usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
    WHERE codigo_lista = @codigo_lista;

    SELECT @codigo_lista AS codigo_lista;
END;
GO

/* =========================================================================
   10. LAS GRILLAS (dbo.campos)

   Se cumplen las seis reglas de campos_admin.sql:
     - una sola fila con orden = 1, y con estado='SI';
     - el camposjoin en UNA sola fila, la de codcamp mas bajo;
     - TODAS las filas numeradas;
     - nomcamp con prefijo; nomcamp1 con el nombre pelado;
     - ningun nombre de columna repetido.

   LEFT JOIN en mascota y lista, que son opcionales: con INNER, una venta
   de mostrador sin mascota desapareceria del listado.
   ========================================================================= */
DECLARE @ct INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'ventas' ORDER BY codtab);

IF @ct IS NULL
BEGIN
    INSERT INTO dbo.tabla (nomtab) VALUES ('ventas');
    SET @ct = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'ventas' ORDER BY codtab);
END

DELETE FROM dbo.campos WHERE codtab = @ct;

INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
VALUES
/* numero_venta va con visible='SI' a proposito: es el numero del documento,
   lo que el cliente tiene en la mano, y es donde tiene que estar el enlace
   que abre la venta. Con visible='NO' Listar.js corre el enlace a la
   columna siguiente -la fecha- y abrir una venta desde una fecha no se le
   ocurre a nadie. */
('dbo.Ventas.numero_venta', 'numero_venta', 'NÚMERO', 'SI', 'SI', 'SI', 1, @ct,
 'dbo.Ventas
    LEFT JOIN dbo.Clientes      ON dbo.Clientes.codclie            = dbo.Ventas.codclie
    LEFT JOIN dbo.Mascotas      ON dbo.Mascotas.codmasc            = dbo.Ventas.codmasc
    LEFT JOIN dbo.almacenes     ON dbo.almacenes.codigo_almacen    = dbo.Ventas.codigo_almacen
    LEFT JOIN dbo.Usuarios AS u1 ON u1.codusu                      = dbo.Ventas.codusu'),

('dbo.Ventas.fecha',            'fecha',            'FECHA',      'SI', 'SI', 'NO', 2, @ct, 'null'),
('dbo.Clientes.nomclie',        'codclie',          'CLIENTE',    'SI', 'SI', 'SI', 3, @ct, 'null'),
('dbo.Mascotas.nommasc',        'codmasc',          'MASCOTA',    'SI', 'SI', 'SI', 4, @ct, 'null'),
('dbo.almacenes.nombre_almacen','codigo_almacen',   'DEPÓSITO',   'SI', 'SI', 'SI', 5, @ct, 'null'),
('dbo.Ventas.total',            'total',            'TOTAL',      'SI', 'SI', 'NO', 6, @ct, 'null'),
('dbo.Ventas.total_iva',        'total_iva',        'IVA',        'SI', 'SI', 'NO', 7, @ct, 'null'),
('u1.nomusu',                   'codusu',           'VENDIÓ',     'SI', 'SI', 'SI', 8, @ct, 'null'),
('dbo.Ventas.codigo_venta',     'codigo_venta',     'CÓDIGO VENTA', 'NO', 'NO', 'SI', 9, @ct, 'null');

PRINT 'Grilla de ventas cargada en dbo.campos.';
GO

DECLARE @ctl INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'listas_precio' ORDER BY codtab);

IF @ctl IS NULL
BEGIN
    INSERT INTO dbo.tabla (nomtab) VALUES ('listas_precio');
    SET @ctl = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'listas_precio' ORDER BY codtab);
END

DELETE FROM dbo.campos WHERE codtab = @ctl;

INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
VALUES
('dbo.Listas_Precio.codigo_lista', 'codigo_lista', 'CÓDIGO', 'SI', 'NO', 'SI', 1, @ctl,
 'dbo.Listas_Precio
    LEFT JOIN dbo.almacenes ON dbo.almacenes.codigo_almacen = dbo.Listas_Precio.codigo_almacen'),

('dbo.Listas_Precio.nombre_lista',   'nombre_lista',   'LISTA',           'SI', 'SI', 'SI', 2, @ctl, 'null'),
('dbo.almacenes.nombre_almacen',     'codigo_almacen', 'DEPÓSITO',        'SI', 'SI', 'SI', 3, @ctl, 'null'),
('dbo.Listas_Precio.vigencia_desde', 'vigencia_desde', 'VIGENTE DESDE',   'SI', 'SI', 'NO', 4, @ctl, 'null'),
('dbo.Listas_Precio.activa',         'activa',         'ACTIVA',          'SI', 'SI', 'SI', 5, @ctl, 'null'),
('dbo.Listas_Precio.observacion',    'observacion',    'OBSERVACIÓN',     'SI', 'SI', 'NO', 6, @ctl, 'null');

PRINT 'Grilla de listas de precio cargada en dbo.campos.';
GO

/* =========================================================================
   11. EL MENU

   Ventas dentro de Ventas (codmod 3), que ya tiene Clientes, Mascotas y
   Cobros. Las listas de precio van en Productos (codmod 2), que es donde
   estan los productos a los que les pone precio.

   El submodulo 'Registrar Venta' que ya existia tenia url_menu NULL, o sea
   que nunca llevo a ninguna parte: se le pone la url en vez de crear otro
   al lado y dejar dos entradas para lo mismo.
   ========================================================================= */
UPDATE dbo.Submodulos
SET url_menu = '../ventas/', descripcion = 'Venta de mostrador'
WHERE codmod = 3 AND nomsubmod = 'Registrar Venta' AND url_menu IS NULL;

IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 3 AND url_menu = '../ventas/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (3, 'Ventas', 'Venta de mostrador', '../ventas/');
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 2 AND nomsubmod = 'Listas de Precio')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (2, 'Listas de Precio', 'Precios de venta, con listas por deposito', '../listas_precio/');
GO

/* '../ventas/' abre el PUNTO DE VENTA: se entra y ya se esta vendiendo. El
   listado de lo ya registrado es otra pantalla, con su propia entrada de
   menu, porque es otra cosa: una se usa para cobrar y la otra para
   consultar. Desde cada una se llega a la otra con un boton. */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 3 AND url_menu = '../ventas/listado.php')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (3, 'Ventas Registradas', 'Consulta y anulacion de ventas', '../ventas/listado.php');
GO

/* Ventas: Administrador, Empleado y Cajero pueden vender y anular.
   Listas de precio: solo Administrador, porque cambia lo que se cobra. */
;WITH sv(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos
    WHERE codmod = 3 AND url_menu IN ('../ventas/', '../ventas/listado.php')
),
roles_v(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Empleado'
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Cajero'
),
permisos_v(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_v r CROSS JOIN sv s CROSS JOIN permisos_v p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

;WITH sl(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 2 AND nomsubmod = 'Listas de Precio'
),
permisos_l(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Actualizar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT 1, s.codsubmod, p.codper, 'SI'
FROM sl s CROSS JOIN permisos_l p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = 1 AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulos y permisos de Ventas y Listas de Precio al dia.';
GO

/* =========================================================================
   12. COMPROBACION

   LO PRIMERO: que este TODO creado.

   SSMS corre lote por lote y sigue aunque uno falle. Un CREATE TABLE que
   revienta deja el script terminando "bien", con una tabla menos, y el
   error recien aparece meses despues en pantalla. Este bloque tira un error
   ruidoso al final si falta algo, asi que no se puede pasar por alto.
   ========================================================================= */
DECLARE @faltan NVARCHAR(1000) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Listas_Precio'), ('dbo.Listas_Precio_Detalle'),
             ('dbo.Ventas'), ('dbo.Ventas_Detalle'), ('dbo.Ventas_Pagos'),
             ('dbo.ObtenerPrecioVenta'), ('dbo.ObtenerListaVigente'),
             ('dbo.GuardarVenta'), ('dbo.AnularVenta'), ('dbo.buscar_venta'),
             ('dbo.buscar_productos_venta'), ('dbo.buscar_listas_precio'),
             ('dbo.buscar_lista_precio_detalle'), ('dbo.GuardarListaPrecio'),
             ('dbo.GuardarListaPrecioDetalle'), ('dbo.CopiarListaPrecio'),
             ('dbo.EliminarListaPrecio')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan
                + N'-- busca el error mas arriba en la pestana de mensajes.';
    THROW 50001, @faltan, 1;
END

PRINT 'Todo creado: 5 tablas, 2 funciones y 10 procedimientos.';
GO

PRINT '--- impuestos que quedaron vivos ---';
SELECT codigo_impuesto, nombre_impuesto, porcentaje_impuesto
FROM dbo.tipo_impuesto WHERE fecha_baja IS NULL ORDER BY porcentaje_impuesto;
GO

PRINT '--- formas de cobro ---';
SELECT t.codigo_tipo_cobro, t.nombre_tipo_cobro, e.nomesta
FROM dbo.tipo_cobros t LEFT JOIN dbo.estados e ON e.codesta = t.codesta
ORDER BY t.codigo_tipo_cobro;
GO

PRINT '--- listas de precio ---';
EXEC dbo.buscar_listas_precio;
GO

PRINT '--- que precio saldria hoy, por deposito (primeros productos) ---';
SELECT TOP 10 p.codigo_producto, p.nombre, a.nombre_almacen,
       dbo.ObtenerPrecioVenta(p.codigo_producto, a.codigo_almacen) AS precio
FROM dbo.productos p
CROSS JOIN dbo.almacenes a
WHERE p.fecha_baja IS NULL AND a.fecha_baja IS NULL
ORDER BY p.nombre, a.nombre_almacen;
GO

PRINT '--- LA GRILLA DE VENTAS ---';
EXEC dbo.listar 'ventas';
GO

PRINT '--- LA GRILLA DE LISTAS DE PRECIO ---';
EXEC dbo.listar 'listas_precio';
GO

/* =========================================================================
   13. PENDIENTES

   FACTURA LEGAL. Esto genera un comprobante INTERNO numerado 'VTA-000001'.
   Una factura legal en Paraguay necesita timbrado, punto de expedicion,
   numeracion propia por punto y vencimiento del timbrado. Eso es un modulo
   aparte -Comprobantes- que se cuelga de la venta; la venta ya queda lista
   para que le apunte.

   DEVOLUCION PARCIAL. Hoy se anula la venta entera. Devolver dos de cinco
   unidades necesita una tabla de devoluciones que referencie la linea; el
   kardex ya tiene ANULA_VENTA para eso.

   CAJA / CIERRE DE TURNO. Los pagos quedan por venta y por forma de cobro,
   asi que el cierre de caja sale de una consulta sobre Ventas_Pagos. No hay
   apertura ni cierre de turno.

   VUELTO. No se guarda: si el cliente paga 2000 por una venta de 1500, se
   registra un pago de 1500 en efectivo y el vuelto es plata fisica. La
   pantalla tiene una calculadora de vuelto que no persiste nada.

   COSTO DE LA VENTA / MARGEN REAL. El kardex guarda el costo de cada salida
   (costo_unitario del movimiento), asi que el margen real por venta se puede
   sacar cruzando Ventas_Detalle con Movimientos_Stock. No hay informe todavia.
   ========================================================================= */
