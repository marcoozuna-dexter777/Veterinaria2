/* =========================================================================
   compras_sin_oc.sql   -   2026-09-27

   DOS COSAS QUE PIDIO MARCO

   1. QUE LA FACTURA DEL PROVEEDOR SE PUEDA ENGANCHAR A UNA ORDEN DE
      COMPRA y tomar los valores de ahi, SIN que la OC sea obligatoria:
      hay compras que no pasan por una OC.

   2. QUE SE PUEDA METER MERCADERIA AL STOCK SIN EL PROCESO DE COMPRAS.
      Hoy la unica puerta de entrada es la Recepcion de Mercaderias, y
      Recepciones_Mercaderia.codigo_compras es NOT NULL: sin OC no hay
      forma de que algo entre al deposito.

   ORDEN DE EJECUCION:
     ... -> stock.sql -> ... -> proveedores_pagos.sql -> ESTE.

   POR QUE NO SE CREA UNA TABLA NUEVA PARA EL INGRESO DIRECTO

   Se penso en una tabla aparte y se descarto. La mercaderia tiene que
   entrar por UNA sola puerta: si hay dos tablas de ingreso, todo lo que
   mira "lo que entro" -el kardex, el aviso de recepciones sin facturar, el
   vinculo con la factura, la anulacion que devuelve el stock- hay que
   escribirlo dos veces, y la segunda siempre queda atras.

   Asi que el ingreso sin OC usa las MISMAS tablas
   -Recepciones_Mercaderia y Detalles_Recepcion-, solo que con la OC en
   NULL. Lo que cambia es de donde sale el precio: con OC viene de la linea
   de la orden; sin OC lo escribe el usuario, y por eso Detalles_Recepcion
   gana una columna `precio`.

   EL PROCEDIMIENTO DE LA RECEPCION CON OC NO SE TOCA. dbo.GuardarRecepcion
   queda exactamente como esta: el camino que ya funciona y que ya tiene
   mercaderia adentro no se mueve. El ingreso sin OC es un procedimiento
   nuevo al lado.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LA OC PASA A SER OPCIONAL EN LA RECEPCION

   OJO CON LOS INDICES. Un ALTER COLUMN falla si la columna esta dentro de
   un indice, y en SSMS el lote se cae y el script sigue como si nada. Por
   eso cada indice se tira ANTES y se rehace despues, a proposito y no de
   casualidad.

   Los indices involucrados, medidos sobre la base real:
     - IX_Recepciones_compra   (codigo_compras) INCLUDE (fecha_baja)
     - UQ_DetRecepcion_linea   UNIQUE (codigo_recepcion, codigo_detalle_compra)
     - IX_DetRecepcion_lineaOC (codigo_detalle_compra) INCLUDE (codigo_recepcion, cantidad)
   ========================================================================= */

/* ---- Detalles_Recepcion ---- */
IF EXISTS (SELECT 1 FROM sys.key_constraints
           WHERE name = 'UQ_DetRecepcion_linea' AND parent_object_id = OBJECT_ID('dbo.Detalles_Recepcion'))
BEGIN
    ALTER TABLE dbo.Detalles_Recepcion DROP CONSTRAINT UQ_DetRecepcion_linea;
    PRINT 'UQ_DetRecepcion_linea sacado (se rehace filtrado).';
END
GO

IF EXISTS (SELECT 1 FROM sys.indexes
           WHERE name = 'IX_DetRecepcion_lineaOC' AND object_id = OBJECT_ID('dbo.Detalles_Recepcion'))
    DROP INDEX IX_DetRecepcion_lineaOC ON dbo.Detalles_Recepcion;
GO

IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID('dbo.Detalles_Recepcion')
             AND name = 'codigo_detalle_compra' AND is_nullable = 0)
BEGIN
    ALTER TABLE dbo.Detalles_Recepcion ALTER COLUMN codigo_detalle_compra INT NULL;
    PRINT 'Detalles_Recepcion.codigo_detalle_compra ahora acepta NULL.';
END
GO

/* El unico vuelve FILTRADO.

   Sin el filtro, un UNIQUE comun de SQL Server trata dos NULL como IGUALES:
   un ingreso directo de tres productos -las tres lineas con
   codigo_detalle_compra NULL- reventaria en la segunda linea. Con el filtro,
   la regla sigue valiendo donde importa -una linea de OC una sola vez por
   recepcion- y no molesta donde no hay OC. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'UX_DetRecepcion_linea' AND object_id = OBJECT_ID('dbo.Detalles_Recepcion'))
    CREATE UNIQUE INDEX UX_DetRecepcion_linea
        ON dbo.Detalles_Recepcion (codigo_recepcion, codigo_detalle_compra)
        WHERE codigo_detalle_compra IS NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'IX_DetRecepcion_lineaOC' AND object_id = OBJECT_ID('dbo.Detalles_Recepcion'))
    CREATE INDEX IX_DetRecepcion_lineaOC ON dbo.Detalles_Recepcion (codigo_detalle_compra)
        INCLUDE (codigo_recepcion, cantidad) WHERE codigo_detalle_compra IS NOT NULL;
GO

/* EL PRECIO DE LA LINEA.

   Con OC el precio sale de Detalles_Compras. Sin OC no hay de donde
   sacarlo, asi que lo escribe el usuario y se guarda aca.

   Ademas se rellena para las lineas viejas: el precio de la OC puede
   cambiar despues, y lo que entro al stock entro al precio de ese dia. Que
   el detalle de la recepcion lo tenga congelado es lo que hace que el
   valor de una recepcion vieja siga siendo el de entonces. */
IF COL_LENGTH('dbo.Detalles_Recepcion', 'precio') IS NULL
BEGIN
    ALTER TABLE dbo.Detalles_Recepcion ADD precio DECIMAL(18,4) NULL;
    PRINT 'dbo.Detalles_Recepcion.precio creada.';
END
GO

UPDATE dr
SET dr.precio = dc.precio
FROM dbo.Detalles_Recepcion dr
JOIN dbo.Detalles_Compras dc ON dc.codigo_detalle_compra = dr.codigo_detalle_compra
WHERE dr.precio IS NULL;
GO

/* ---- Recepciones_Mercaderia ---- */
IF EXISTS (SELECT 1 FROM sys.indexes
           WHERE name = 'IX_Recepciones_compra' AND object_id = OBJECT_ID('dbo.Recepciones_Mercaderia'))
    DROP INDEX IX_Recepciones_compra ON dbo.Recepciones_Mercaderia;
GO

IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID('dbo.Recepciones_Mercaderia')
             AND name = 'codigo_compras' AND is_nullable = 0)
BEGIN
    ALTER TABLE dbo.Recepciones_Mercaderia ALTER COLUMN codigo_compras INT NULL;
    PRINT 'Recepciones_Mercaderia.codigo_compras ahora acepta NULL.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'IX_Recepciones_compra' AND object_id = OBJECT_ID('dbo.Recepciones_Mercaderia'))
    CREATE INDEX IX_Recepciones_compra ON dbo.Recepciones_Mercaderia (codigo_compras)
        INCLUDE (fecha_baja) WHERE codigo_compras IS NOT NULL;
GO

/* Sin OC, el proveedor y la moneda no se pueden deducir de ningun lado:
   van en la recepcion. */
IF COL_LENGTH('dbo.Recepciones_Mercaderia', 'codprov') IS NULL
BEGIN
    ALTER TABLE dbo.Recepciones_Mercaderia ADD codprov INT NULL;
    PRINT 'dbo.Recepciones_Mercaderia.codprov creada.';
END
GO

IF COL_LENGTH('dbo.Recepciones_Mercaderia', 'codigo_tipo_de_monedas') IS NULL
BEGIN
    ALTER TABLE dbo.Recepciones_Mercaderia ADD codigo_tipo_de_monedas INT NULL;
    PRINT 'dbo.Recepciones_Mercaderia.codigo_tipo_de_monedas creada.';
END
GO

IF COL_LENGTH('dbo.Recepciones_Mercaderia', 'origen') IS NULL
BEGIN
    ALTER TABLE dbo.Recepciones_Mercaderia
        ADD origen VARCHAR(10) NOT NULL CONSTRAINT DF_Recepciones_origen DEFAULT ('OC');
    PRINT 'dbo.Recepciones_Mercaderia.origen creada.';
END
GO

/* Las recepciones que ya existian son todas con OC: se les copia el
   proveedor y la moneda de su orden, para que las consultas no tengan que
   preguntarse de donde sacarlos segun el caso. */
UPDATE rm
SET rm.codprov                = c.codprov,
    rm.codigo_tipo_de_monedas = c.codigo_tipo_de_monedas,
    rm.origen                 = 'OC'
FROM dbo.Recepciones_Mercaderia rm
JOIN dbo.Compras c ON c.codigo_compras = rm.codigo_compras
WHERE rm.codprov IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Recepciones_Proveedor')
    ALTER TABLE dbo.Recepciones_Mercaderia
        ADD CONSTRAINT FK_Recepciones_Proveedor FOREIGN KEY (codprov) REFERENCES dbo.Proveedores (codprov);
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Recepciones_Moneda')
    ALTER TABLE dbo.Recepciones_Mercaderia
        ADD CONSTRAINT FK_Recepciones_Moneda FOREIGN KEY (codigo_tipo_de_monedas)
            REFERENCES dbo.tipo_de_monedas (codigo_tipo_de_monedas);
GO

/* La regla en la base, no solo en la pantalla: con OC hay OC; sin OC hay
   proveedor y NO hay OC. Una fila que no sea ninguna de las dos cosas es
   una recepcion de la que no se sabe a quien se le compro. */
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Recepciones_origen')
    ALTER TABLE dbo.Recepciones_Mercaderia
        ADD CONSTRAINT CK_Recepciones_origen CHECK (
            (origen = 'OC'      AND codigo_compras IS NOT NULL) OR
            (origen = 'DIRECTO' AND codigo_compras IS NULL AND codprov IS NOT NULL));
GO


/* =========================================================================
   2. dbo.GuardarIngresoDirecto

   Mercaderia que entra SIN orden de compra. Hace lo mismo que
   GuardarRecepcion pero sin nada que descontar de una OC: el producto, la
   cantidad y el PRECIO los trae la pantalla.

   Escribe en las mismas tablas y con el mismo origen ('RECEPCION') en el
   kardex, asi que la anulacion, el aviso de "sin facturar" y el vinculo
   con la factura funcionan igual sin tocar nada.

   @lineas: [{"codigo_producto":1,"cantidad":10,"precio":25000,
              "numero_lote":"L1","fecha_vencimiento":"2027-01-31"}, ...]
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarIngresoDirecto
    @UsuarioID       INT,
    @codprov         INT,
    @codigo_almacen  INT,
    @fecha           DATE          = NULL,
    @numero_remito   VARCHAR(30)   = NULL,
    @codigo_moneda   INT           = NULL,
    @observacion     VARCHAR(255)  = NULL,
    @lineas          NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    SET @fecha = ISNULL(@fecha, CAST(GETDATE() AS DATE));
    SET @codigo_moneda = ISNULL(@codigo_moneda,
                         TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT));

    IF NOT EXISTS (SELECT 1 FROM dbo.Proveedores WHERE codprov = @codprov AND fecha_baja IS NULL)
        THROW 50001, N'El proveedor no existe o esta dado de baja.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.almacenes WHERE codigo_almacen = @codigo_almacen AND fecha_baja IS NULL)
        THROW 50001, N'El deposito no existe o esta dado de baja.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.tipo_de_monedas WHERE codigo_tipo_de_monedas = @codigo_moneda)
        THROW 50001, N'La moneda elegida no existe.', 1;

    IF @fecha > DATEADD(DAY, 1, CAST(GETDATE() AS DATE))
        THROW 50001, N'La fecha del ingreso esta en el futuro.', 1;

    IF ISJSON(@lineas) <> 1
        THROW 50001, N'El detalle del ingreso llego mal armado.', 1;

    DECLARE @l TABLE (
        codigo_producto   INT,
        cantidad          INT,
        precio            DECIMAL(18,4),
        numero_lote       VARCHAR(50),
        fecha_vencimiento DATE
    );

    INSERT INTO @l (codigo_producto, cantidad, precio, numero_lote, fecha_vencimiento)
    SELECT codigo_producto, cantidad, precio,
           NULLIF(LTRIM(RTRIM(numero_lote)), ''), fecha_vencimiento
    FROM OPENJSON(@lineas)
    WITH (codigo_producto   INT           '$.codigo_producto',
          cantidad          INT           '$.cantidad',
          precio            DECIMAL(18,4) '$.precio',
          numero_lote       VARCHAR(50)   '$.numero_lote',
          fecha_vencimiento DATE          '$.fecha_vencimiento');

    DELETE FROM @l WHERE codigo_producto IS NULL OR ISNULL(cantidad, 0) = 0;

    IF NOT EXISTS (SELECT 1 FROM @l)
        THROW 50001, N'El ingreso no tiene ninguna linea.', 1;

    IF EXISTS (SELECT 1 FROM @l WHERE cantidad < 0)
        THROW 50001, N'Una cantidad no puede ser negativa.', 1;

    IF EXISTS (SELECT 1 FROM @l WHERE precio IS NULL OR precio < 0)
        THROW 50001, N'Hay lineas sin precio. Sin precio no se puede calcular el costo del stock.', 1;

    /* Un producto dos veces en el mismo ingreso, con el mismo lote, es casi
       siempre una linea cargada dos veces. Con lotes distintos es legitimo
       -dos cajas de vencimientos distintos-, asi que la regla mira el lote. */
    IF EXISTS (SELECT codigo_producto, ISNULL(numero_lote, '') FROM @l
               GROUP BY codigo_producto, ISNULL(numero_lote, '') HAVING COUNT(*) > 1)
        THROW 50001, N'Un producto aparece dos veces con el mismo lote. Suma la cantidad en una sola linea.', 1;

    SELECT TOP 1 @msg = N'El producto ' + CAST(l.codigo_producto AS NVARCHAR(20)) + N' no existe o esta dado de baja.'
    FROM @l l
    WHERE NOT EXISTS (SELECT 1 FROM dbo.productos p
                      WHERE p.codigo_producto = l.codigo_producto AND p.fecha_baja IS NULL);
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    DECLARE @codigo_recepcion INT, @numero_rm VARCHAR(20);

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Recepciones_Mercaderia
            (codigo_compras, codprov, codigo_tipo_de_monedas, origen,
             fecha, codigo_almacen, numero_remito, observacion, codusu, fecha_alta)
        VALUES
            (NULL, @codprov, @codigo_moneda, 'DIRECTO',
             @fecha, @codigo_almacen, NULLIF(LTRIM(RTRIM(@numero_remito)), ''),
             NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_recepcion = SCOPE_IDENTITY();
        SET @numero_rm = 'RM-' + RIGHT('000000' + CAST(@codigo_recepcion AS VARCHAR(20)), 6);

        UPDATE dbo.Recepciones_Mercaderia SET numero_rm = @numero_rm
        WHERE codigo_recepcion = @codigo_recepcion;

        INSERT INTO dbo.Detalles_Recepcion
            (codigo_recepcion, codigo_detalle_compra, codigo_producto, cantidad,
             precio, numero_lote, fecha_vencimiento)
        SELECT @codigo_recepcion, NULL, l.codigo_producto, l.cantidad,
               l.precio, l.numero_lote, l.fecha_vencimiento
        FROM @l l;

        /* ---- STOCK ----
           Igual que la recepcion con OC: cada linea entra al deposito, en
           su lote, al precio de la linea. Todo dentro de ESTA transaccion:
           si una linea no puede entrar -falta la cotizacion, un lote con
           otro vencimiento- no entra ninguna y el ingreso tampoco se
           graba. */
        DECLARE @fecha_mov DATETIME = CAST(@fecha AS DATETIME) + CAST(CAST(GETDATE() AS TIME) AS DATETIME);

        DECLARE @d_id INT, @d_prod INT, @d_cant DECIMAL(18,4), @d_lote_num VARCHAR(50),
                @d_venc DATE, @d_precio DECIMAL(18,4), @d_lote INT;

        DECLARE cur_ing CURSOR LOCAL FAST_FORWARD FOR
            SELECT dr.codigo_detalle_recepcion, dr.codigo_producto, dr.cantidad,
                   dr.numero_lote, dr.fecha_vencimiento, dr.precio
            FROM dbo.Detalles_Recepcion dr
            WHERE dr.codigo_recepcion = @codigo_recepcion
            ORDER BY dr.codigo_detalle_recepcion;

        OPEN cur_ing;
        FETCH NEXT FROM cur_ing INTO @d_id, @d_prod, @d_cant, @d_lote_num, @d_venc, @d_precio;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.ObtenerOCrearLote @UsuarioID, @d_prod, @d_lote_num, @d_venc, @d_lote OUTPUT;

            IF @d_lote IS NOT NULL
                UPDATE dr
                SET dr.Codigo_lote = @d_lote, dr.numero_lote = l.numero_lote
                FROM dbo.Detalles_Recepcion dr
                JOIN dbo.lote_productos l ON l.Codigo_lote = @d_lote
                WHERE dr.codigo_detalle_recepcion = @d_id;

            /* origen 'RECEPCION', igual que la recepcion con OC: asi la
               anulacion que ya existe -y que busca por ese origen- devuelve
               el stock de un ingreso directo sin ningun cambio. */
            EXEC dbo.RegistrarMovimiento @UsuarioID, 'RECEPCION', @fecha_mov, @d_prod, @codigo_almacen, @d_lote,
                 @d_cant, @d_precio, @codigo_moneda, 'RECEPCION', @d_id, @numero_rm, NULL, 0;

            FETCH NEXT FROM cur_ing INTO @d_id, @d_prod, @d_cant, @d_lote_num, @d_venc, @d_precio;
        END
        CLOSE cur_ing;
        DEALLOCATE cur_ing;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur_ing') >= 0 BEGIN CLOSE cur_ing; DEALLOCATE cur_ing; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT r.codigo_recepcion, r.numero_rm,
           (SELECT CAST(SUM(dr.cantidad * dr.precio) AS DECIMAL(18,2))
            FROM dbo.Detalles_Recepcion dr WHERE dr.codigo_recepcion = r.codigo_recepcion) AS valor
    FROM dbo.Recepciones_Mercaderia r WHERE r.codigo_recepcion = @codigo_recepcion;
END;
GO


/* =========================================================================
   3. dbo.EliminarRecepcion - arreglado para las que no tienen OC

   El procedimiento que estaba usaba "@codigo_compras IS NULL" como prueba
   de que la recepcion no existe. Con la OC opcional eso da un falso
   positivo: un ingreso directo tiene codigo_compras NULL de verdad, y
   anularlo contestaba "la recepcion no existe o ya esta anulada".

   Se cambia por una prueba de existencia de verdad, y el recalculo del
   estado de la OC solo corre si hay OC.

   El resto -la devolucion del stock- queda igual que estaba.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.EliminarRecepcion
    @UsuarioID        INT,
    @codigo_recepcion INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);

    IF NOT EXISTS (SELECT 1
                   FROM dbo.UsuariosRoles ur
                   JOIN dbo.PermisosRoles pr ON pr.codrol = ur.codrol AND pr.estado = 'SI'
                   JOIN dbo.Permisos p       ON p.codper  = pr.codper
                   WHERE ur.codusu = @UsuarioID AND p.nomper = 'Eliminar')
        THROW 50001, N'No tienes permiso para anular recepciones.', 1;

    /* La prueba de existencia mira la FILA, no una columna que ahora puede
       ser NULL con todo derecho. */
    IF NOT EXISTS (SELECT 1 FROM dbo.Recepciones_Mercaderia
                   WHERE codigo_recepcion = @codigo_recepcion AND fecha_baja IS NULL)
        THROW 50001, N'La recepcion no existe o ya esta anulada.', 1;

    DECLARE @codigo_compras INT, @numero_rm VARCHAR(20);

    SELECT @codigo_compras = codigo_compras, @numero_rm = numero_rm
    FROM dbo.Recepciones_Mercaderia
    WHERE codigo_recepcion = @codigo_recepcion;

    /* Si la mercaderia ya esta en una factura viva, anular la entrada
       dejaria una deuda sin respaldo. */
    SELECT TOP 1 @msg = N'Esta recepcion esta en la factura ' + f.numero_factura
                      + N'. Sacala de la factura antes de anularla.'
    FROM dbo.Facturas_Proveedor_Recepcion fr
    JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = fr.codigo_factura
    WHERE fr.codigo_recepcion = @codigo_recepcion AND f.fecha_baja IS NULL;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    DECLARE @base INT = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT);

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE dbo.Recepciones_Mercaderia
        SET fecha_baja = GETDATE(), usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
        WHERE codigo_recepcion = @codigo_recepcion;

        /* Cada entrada de stock de esta recepcion que todavia no se haya
           revertido sale por el mismo deposito y lote y al costo al que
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

        /* Solo si venia de una OC: un ingreso directo no tiene estado de
           recepcion que recalcular. */
        IF @codigo_compras IS NOT NULL
            EXEC dbo.RecalcularRecepcionCompra @codigo_compras;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','cur_anula') >= 0 BEGIN CLOSE cur_anula; DEALLOCATE cur_anula; END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @codigo_recepcion AS CodigoRecepcion;
END;
GO


/* =========================================================================
   4. LA FACTURA SE PUEDE ENGANCHAR A UNA ORDEN DE COMPRA

   Igual que con las recepciones: N a N, opcional, e informativo. Una
   factura puede cubrir varias OC, y una OC grande puede venir facturada en
   partes.

   El monto sigue siendo el del papel. La OC sirve para proponer el total y
   para rastrear.
   ========================================================================= */
IF OBJECT_ID('dbo.Facturas_Proveedor_Compra', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Facturas_Proveedor_Compra (
        codigo_factura INT NOT NULL,
        codigo_compras INT NOT NULL,

        CONSTRAINT PK_FactProvCompra PRIMARY KEY (codigo_factura, codigo_compras),
        CONSTRAINT FK_FactProvCompra_Factura FOREIGN KEY (codigo_factura)
            REFERENCES dbo.Facturas_Proveedor (codigo_factura),
        CONSTRAINT FK_FactProvCompra_Compra FOREIGN KEY (codigo_compras)
            REFERENCES dbo.Compras (codigo_compras)
    );
    PRINT 'dbo.Facturas_Proveedor_Compra creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'IX_FactProvCompra_compra' AND object_id = OBJECT_ID('dbo.Facturas_Proveedor_Compra'))
    CREATE INDEX IX_FactProvCompra_compra ON dbo.Facturas_Proveedor_Compra (codigo_compras);
GO


/* Ordenes de compra que todavia no estan en ninguna factura.

   Solo las APROBADAS: una OC que no paso la aprobacion todavia no es una
   obligacion con nadie. */
CREATE OR ALTER PROCEDURE dbo.buscar_compras_sin_factura
    @codprov INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.codigo_compras, c.numero_oc, c.fecha, c.codprov, p.nomprov,
           c.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas AS moneda,
           CAST(c.total_compras AS DECIMAL(18,2)) AS total,
           c.estado_recepcion,
           /* Cuanto de esa OC entro de verdad al deposito. Si la factura
              llega por la OC entera pero solo se recibio la mitad, esto lo
              deja a la vista. */
           CAST(ISNULL((SELECT SUM(dr.cantidad * ISNULL(dr.precio, dc.precio))
                        FROM dbo.Detalles_Recepcion dr
                        JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = dr.codigo_recepcion
                        JOIN dbo.Detalles_Compras dc ON dc.codigo_detalle_compra = dr.codigo_detalle_compra
                        WHERE dc.codigo_compras = c.codigo_compras AND rm.fecha_baja IS NULL), 0)
                AS DECIMAL(18,2)) AS recibido,
           DATEDIFF(DAY, c.fecha, CAST(GETDATE() AS DATE)) AS dias
    FROM dbo.Compras c
    LEFT JOIN dbo.Proveedores     p ON p.codprov = c.codprov
    LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = c.codigo_tipo_de_monedas
    WHERE c.fecha_baja IS NULL
      AND ISNULL(c.estado_aprobacion, 'APROBADA') = 'APROBADA'
      AND (@codprov IS NULL OR c.codprov = @codprov)
      AND NOT EXISTS (SELECT 1
                      FROM dbo.Facturas_Proveedor_Compra fc
                      JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = fc.codigo_factura
                      WHERE fc.codigo_compras = c.codigo_compras AND f.fecha_baja IS NULL)
    ORDER BY c.fecha;
END;
GO


/* =========================================================================
   5. GuardarFacturaProveedor - ahora tambien acepta ordenes de compra

   Se reemplaza entero. Lo unico que cambia respecto de la version de
   proveedores_pagos.sql es el parametro @compras y su bloque de
   validacion y grabado, al lado del de @recepciones.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarFacturaProveedor
    @UsuarioID         INT,
    @codigo_factura    INT           = NULL,
    @codprov           INT,
    @numero_factura    VARCHAR(30),
    @timbrado          VARCHAR(20)   = NULL,
    @fecha             DATE,
    @fecha_vencimiento DATE          = NULL,
    @codigo_moneda     INT           = NULL,
    @total             DECIMAL(18,2),
    @total_iva         DECIMAL(18,2) = 0,
    @total_exento      DECIMAL(18,2) = 0,
    @observacion       VARCHAR(255)  = NULL,
    @recepciones       NVARCHAR(MAX) = NULL,
    @compras           NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);

    SET @numero_factura = LTRIM(RTRIM(@numero_factura));
    SET @codigo_moneda  = ISNULL(@codigo_moneda,
                          TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT));

    IF @numero_factura IS NULL OR @numero_factura = ''
        THROW 50001, N'La factura necesita el numero que viene impreso en el papel.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Proveedores WHERE codprov = @codprov AND fecha_baja IS NULL)
        THROW 50001, N'El proveedor no existe o esta dado de baja.', 1;

    IF @total IS NULL OR @total <= 0
        THROW 50001, N'El total de la factura tiene que ser mayor que cero.', 1;

    IF ISNULL(@total_iva, 0) < 0 OR ISNULL(@total_exento, 0) < 0
        THROW 50001, N'El IVA y el exento no pueden ser negativos.', 1;

    IF ISNULL(@total_iva, 0) > @total
        THROW 50001, N'El IVA no puede ser mayor que el total de la factura.', 1;

    IF @fecha > DATEADD(DAY, 1, CAST(GETDATE() AS DATE))
        THROW 50001, N'La fecha de la factura esta en el futuro.', 1;

    IF @fecha_vencimiento IS NOT NULL AND @fecha_vencimiento < @fecha
        THROW 50001, N'El vencimiento no puede ser anterior a la fecha de la factura.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.tipo_de_monedas WHERE codigo_tipo_de_monedas = @codigo_moneda)
        THROW 50001, N'La moneda elegida no existe.', 1;

    SELECT TOP 1 @msg = N'El proveedor ya tiene cargada la factura ' + numero_factura
                      + N' del ' + CONVERT(VARCHAR(10), fecha, 103) + N'.'
    FROM dbo.Facturas_Proveedor
    WHERE codprov = @codprov AND numero_factura = @numero_factura AND fecha_baja IS NULL
      AND (@codigo_factura IS NULL OR codigo_factura <> @codigo_factura);
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    IF @recepciones IS NOT NULL AND ISJSON(@recepciones) <> 1
        THROW 50001, N'Las recepciones llegaron mal armadas.', 1;

    IF @compras IS NOT NULL AND ISJSON(@compras) <> 1
        THROW 50001, N'Las ordenes de compra llegaron mal armadas.', 1;

    DECLARE @rec TABLE (codigo_recepcion INT PRIMARY KEY);
    DECLARE @com TABLE (codigo_compras   INT PRIMARY KEY);

    IF @recepciones IS NOT NULL
        INSERT INTO @rec (codigo_recepcion)
        SELECT DISTINCT TRY_CAST(value AS INT) FROM OPENJSON(@recepciones)
        WHERE TRY_CAST(value AS INT) IS NOT NULL;

    IF @compras IS NOT NULL
        INSERT INTO @com (codigo_compras)
        SELECT DISTINCT TRY_CAST(value AS INT) FROM OPENJSON(@compras)
        WHERE TRY_CAST(value AS INT) IS NOT NULL;

    /* ---- recepciones ---- */
    SELECT TOP 1 @msg = N'La recepcion ' + ISNULL(rm.numero_rm, CAST(rm.codigo_recepcion AS NVARCHAR(10)))
                      + N' no es de este proveedor.'
    FROM @rec r
    JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = r.codigo_recepcion
    LEFT JOIN dbo.Compras c ON c.codigo_compras = rm.codigo_compras
    /* El proveedor sale de la OC cuando la hay, y de la recepcion cuando
       es un ingreso directo. */
    WHERE ISNULL(c.codprov, rm.codprov) <> @codprov;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    SELECT TOP 1 @msg = N'La recepcion ' + ISNULL(rm.numero_rm, CAST(rm.codigo_recepcion AS NVARCHAR(10)))
                      + N' ya esta en la factura ' + f.numero_factura + N'.'
    FROM @rec r
    JOIN dbo.Facturas_Proveedor_Recepcion fr ON fr.codigo_recepcion = r.codigo_recepcion
    JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = fr.codigo_factura
    JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = r.codigo_recepcion
    WHERE f.fecha_baja IS NULL
      AND (@codigo_factura IS NULL OR f.codigo_factura <> @codigo_factura);
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    /* ---- ordenes de compra ---- */
    SELECT TOP 1 @msg = N'La orden ' + ISNULL(c.numero_oc, CAST(c.codigo_compras AS NVARCHAR(10)))
                      + N' no es de este proveedor.'
    FROM @com o
    JOIN dbo.Compras c ON c.codigo_compras = o.codigo_compras
    WHERE c.codprov <> @codprov;
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    SELECT TOP 1 @msg = N'La orden ' + ISNULL(c.numero_oc, CAST(c.codigo_compras AS NVARCHAR(10)))
                      + N' ya esta en la factura ' + f.numero_factura + N'.'
    FROM @com o
    JOIN dbo.Facturas_Proveedor_Compra fc ON fc.codigo_compras = o.codigo_compras
    JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = fc.codigo_factura
    JOIN dbo.Compras c ON c.codigo_compras = o.codigo_compras
    WHERE f.fecha_baja IS NULL
      AND (@codigo_factura IS NULL OR f.codigo_factura <> @codigo_factura);
    IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF ISNULL(@codigo_factura, 0) = 0
        BEGIN
            INSERT INTO dbo.Facturas_Proveedor
                (codprov, numero_factura, timbrado, fecha, fecha_vencimiento,
                 codigo_tipo_de_monedas, total, total_iva, total_exento, origen,
                 observacion, codusu, fecha_alta)
            VALUES
                (@codprov, @numero_factura, NULLIF(LTRIM(RTRIM(@timbrado)), ''), @fecha, @fecha_vencimiento,
                 @codigo_moneda, @total, ISNULL(@total_iva, 0), ISNULL(@total_exento, 0),
                 CASE WHEN EXISTS (SELECT 1 FROM @rec) OR EXISTS (SELECT 1 FROM @com)
                      THEN 'RECEPCION' ELSE 'MANUAL' END,
                 NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

            SET @codigo_factura = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.Facturas_Proveedor
                           WHERE codigo_factura = @codigo_factura AND fecha_baja IS NULL)
                THROW 50001, N'La factura no existe o esta anulada.', 1;

            DECLARE @pagado DECIMAL(18,2) =
                ISNULL((SELECT SUM(d.importe_aplicado)
                        FROM dbo.Pagos_Proveedor_Detalle d
                        JOIN dbo.Pagos_Proveedor p ON p.codigo_pago = d.codigo_pago
                        WHERE d.codigo_factura = @codigo_factura AND p.fecha_baja IS NULL), 0);

            IF @total < @pagado
            BEGIN
                SET @msg = N'Esta factura ya tiene pagos por ' + FORMAT(@pagado, 'N2')
                         + N'. No se puede dejar el total en ' + FORMAT(@total, 'N2')
                         + N'. Anula los pagos primero, o anula la factura y cargala de nuevo.';
                THROW 50001, @msg, 1;
            END

            UPDATE dbo.Facturas_Proveedor
            SET codprov                = @codprov,
                numero_factura         = @numero_factura,
                timbrado               = NULLIF(LTRIM(RTRIM(@timbrado)), ''),
                fecha                  = @fecha,
                fecha_vencimiento      = @fecha_vencimiento,
                codigo_tipo_de_monedas = @codigo_moneda,
                total                  = @total,
                total_iva              = ISNULL(@total_iva, 0),
                total_exento           = ISNULL(@total_exento, 0),
                observacion            = NULLIF(LTRIM(RTRIM(@observacion)), ''),
                fecha_modificacion     = GETDATE(),
                usuario_modificacion   = @UsuarioID
            WHERE codigo_factura = @codigo_factura;
        END

        /* Los vinculos se rehacen enteros: mas simple y mas seguro que
           averiguar cuales se agregaron y cuales se sacaron. */
        DELETE FROM dbo.Facturas_Proveedor_Recepcion WHERE codigo_factura = @codigo_factura;
        DELETE FROM dbo.Facturas_Proveedor_Compra    WHERE codigo_factura = @codigo_factura;

        INSERT INTO dbo.Facturas_Proveedor_Recepcion (codigo_factura, codigo_recepcion)
        SELECT @codigo_factura, r.codigo_recepcion
        FROM @rec r
        WHERE EXISTS (SELECT 1 FROM dbo.Recepciones_Mercaderia rm
                      WHERE rm.codigo_recepcion = r.codigo_recepcion AND rm.fecha_baja IS NULL);

        INSERT INTO dbo.Facturas_Proveedor_Compra (codigo_factura, codigo_compras)
        SELECT @codigo_factura, o.codigo_compras
        FROM @com o
        WHERE EXISTS (SELECT 1 FROM dbo.Compras c
                      WHERE c.codigo_compras = o.codigo_compras AND c.fecha_baja IS NULL);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT f.codigo_factura, f.numero_factura, f.total,
           dbo.SaldoFacturaProveedor(f.codigo_factura) AS saldo
    FROM dbo.Facturas_Proveedor f WHERE f.codigo_factura = @codigo_factura;
END;
GO


/* =========================================================================
   6. LAS CONSULTAS QUE TENIAN QUE ENTERARSE

   Tres cosas cambiaron y estas consultas las daban por sentadas:
     - el precio de una linea puede estar en la propia recepcion;
     - el proveedor puede venir de la recepcion y no de la OC;
     - una factura tambien puede tener ordenes de compra colgadas.
   ========================================================================= */

/* Recepciones que nadie facturo. Ahora incluye los ingresos directos. */
CREATE OR ALTER PROCEDURE dbo.buscar_recepciones_sin_factura
    @codprov INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT rm.codigo_recepcion, rm.numero_rm, rm.fecha, rm.numero_remito,
           ISNULL(c.codprov, rm.codprov)                               AS codprov,
           p.nomprov, rm.codigo_compras, c.numero_oc, rm.origen,
           ISNULL(c.codigo_tipo_de_monedas, rm.codigo_tipo_de_monedas) AS codigo_tipo_de_monedas,
           m.nombre_tipo_de_monedas                                    AS moneda,
           /* El precio congelado en la linea de la recepcion; si es una
              recepcion vieja que todavia no lo tiene, el de la OC. */
           CAST(ISNULL((SELECT SUM(dr.cantidad * ISNULL(dr.precio, dc.precio))
                        FROM dbo.Detalles_Recepcion dr
                        LEFT JOIN dbo.Detalles_Compras dc ON dc.codigo_detalle_compra = dr.codigo_detalle_compra
                        WHERE dr.codigo_recepcion = rm.codigo_recepcion), 0) AS DECIMAL(18,2)) AS valor,
           DATEDIFF(DAY, rm.fecha, CAST(GETDATE() AS DATE)) AS dias_sin_facturar
    FROM dbo.Recepciones_Mercaderia rm
    LEFT JOIN dbo.Compras     c ON c.codigo_compras = rm.codigo_compras
    LEFT JOIN dbo.Proveedores p ON p.codprov = ISNULL(c.codprov, rm.codprov)
    LEFT JOIN dbo.tipo_de_monedas m
           ON m.codigo_tipo_de_monedas = ISNULL(c.codigo_tipo_de_monedas, rm.codigo_tipo_de_monedas)
    WHERE rm.fecha_baja IS NULL
      AND (@codprov IS NULL OR ISNULL(c.codprov, rm.codprov) = @codprov)
      AND NOT EXISTS (SELECT 1
                      FROM dbo.Facturas_Proveedor_Recepcion fr
                      JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = fr.codigo_factura
                      WHERE fr.codigo_recepcion = rm.codigo_recepcion AND f.fecha_baja IS NULL)
    ORDER BY rm.fecha;
END;
GO


/* Una factura entera. Ahora devuelve CUATRO conjuntos: cabecera,
   recepciones, ORDENES DE COMPRA y pagos. */
CREATE OR ALTER PROCEDURE dbo.buscar_factura_proveedor
    @codigo_factura INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT f.codigo_factura, f.codprov, p.nomprov, p.ruc, p.telefono,
           f.numero_factura, f.timbrado, f.fecha, f.fecha_vencimiento,
           f.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas AS moneda,
           f.total, f.total_iva, f.total_exento,
           dbo.SaldoFacturaProveedor(f.codigo_factura) AS saldo,
           f.origen, f.observacion,
           f.codusu, u.nomusu AS cargo, f.fecha_alta,
           f.fecha_baja, ub.nomusu AS anulo, f.motivo_anulacion,
           CASE WHEN f.fecha_vencimiento IS NOT NULL AND f.fecha_vencimiento < @hoy
                     AND ISNULL(dbo.SaldoFacturaProveedor(f.codigo_factura), 0) > 0
                THEN 1 ELSE 0 END AS vencida
    FROM dbo.Facturas_Proveedor f
    LEFT JOIN dbo.Proveedores     p  ON p.codprov = f.codprov
    LEFT JOIN dbo.tipo_de_monedas m  ON m.codigo_tipo_de_monedas = f.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios        u  ON u.codusu = f.codusu
    LEFT JOIN dbo.Usuarios        ub ON ub.codusu = f.usuario_baja
    WHERE f.codigo_factura = @codigo_factura;

    SELECT rm.codigo_recepcion, rm.numero_rm, rm.fecha, rm.numero_remito,
           rm.codigo_compras, c.numero_oc, rm.origen,
           CAST(ISNULL((SELECT SUM(dr.cantidad * ISNULL(dr.precio, dc.precio))
                        FROM dbo.Detalles_Recepcion dr
                        LEFT JOIN dbo.Detalles_Compras dc ON dc.codigo_detalle_compra = dr.codigo_detalle_compra
                        WHERE dr.codigo_recepcion = rm.codigo_recepcion), 0) AS DECIMAL(18,2)) AS valor
    FROM dbo.Facturas_Proveedor_Recepcion fr
    JOIN dbo.Recepciones_Mercaderia rm ON rm.codigo_recepcion = fr.codigo_recepcion
    LEFT JOIN dbo.Compras c ON c.codigo_compras = rm.codigo_compras
    WHERE fr.codigo_factura = @codigo_factura
    ORDER BY rm.fecha;

    SELECT c.codigo_compras, c.numero_oc, c.fecha, c.estado_recepcion,
           CAST(c.total_compras AS DECIMAL(18,2)) AS total
    FROM dbo.Facturas_Proveedor_Compra fc
    JOIN dbo.Compras c ON c.codigo_compras = fc.codigo_compras
    WHERE fc.codigo_factura = @codigo_factura
    ORDER BY c.fecha;

    SELECT p.codigo_pago, p.numero_pago, p.fecha, p.referencia,
           tp.nombre_tipo_pago, d.importe_aplicado,
           p.fecha_baja, p.motivo_anulacion,
           CASE WHEN p.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulado,
           u.nomusu AS pago
    FROM dbo.Pagos_Proveedor_Detalle d
    JOIN dbo.Pagos_Proveedor p  ON p.codigo_pago = d.codigo_pago
    LEFT JOIN dbo.tipo_pagos tp ON tp.codigo_tipo_pago = p.codigo_tipo_pago
    LEFT JOIN dbo.Usuarios   u  ON u.codusu = p.codusu
    WHERE d.codigo_factura = @codigo_factura
    ORDER BY p.fecha DESC;
END;
GO


/* Anular la factura suelta tambien las ordenes de compra. */
CREATE OR ALTER PROCEDURE dbo.AnularFacturaProveedor
    @UsuarioID      INT,
    @codigo_factura INT,
    @motivo         VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);

    IF NOT EXISTS (SELECT 1 FROM dbo.Facturas_Proveedor
                   WHERE codigo_factura = @codigo_factura AND fecha_baja IS NULL)
        THROW 50001, N'La factura no existe o ya esta anulada.', 1;

    SELECT TOP 1 @msg = N'Esta factura tiene ' + CAST(COUNT(*) AS NVARCHAR(10))
                      + N' pago(s) aplicados por ' + FORMAT(SUM(d.importe_aplicado), 'N2')
                      + N'. Anula esos pagos antes de anular la factura.'
    FROM dbo.Pagos_Proveedor_Detalle d
    JOIN dbo.Pagos_Proveedor p ON p.codigo_pago = d.codigo_pago
    WHERE d.codigo_factura = @codigo_factura AND p.fecha_baja IS NULL
    HAVING COUNT(*) > 0;
    IF @msg IS NOT NULL THROW 50001, @msg, 1;

    UPDATE dbo.Facturas_Proveedor
    SET fecha_baja       = GETDATE(),
        usuario_baja     = @UsuarioID,
        motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
    WHERE codigo_factura = @codigo_factura;

    DELETE FROM dbo.Facturas_Proveedor_Recepcion WHERE codigo_factura = @codigo_factura;
    DELETE FROM dbo.Facturas_Proveedor_Compra    WHERE codigo_factura = @codigo_factura;

    SELECT @codigo_factura AS codigo_factura;
END;
GO


/* =========================================================================
   7. CONSULTAS DEL INGRESO DIRECTO
   ========================================================================= */

/* El listado de la pantalla: solo los ingresos SIN OC. Los que vienen de
   una orden se miran en Recepcion de Mercaderias, que es su pantalla. */
CREATE OR ALTER PROCEDURE dbo.buscar_ingresos_directos
    @codprov INT = NULL,
    @desde   DATE = NULL,
    @hasta   DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT rm.codigo_recepcion, rm.numero_rm, rm.fecha, rm.numero_remito,
           rm.codprov, p.nomprov,
           rm.codigo_almacen, a.nombre_almacen,
           m.nombre_tipo_de_monedas AS moneda,
           CAST(ISNULL((SELECT SUM(dr.cantidad * dr.precio)
                        FROM dbo.Detalles_Recepcion dr
                        WHERE dr.codigo_recepcion = rm.codigo_recepcion), 0) AS DECIMAL(18,2)) AS valor,
           (SELECT COUNT(*) FROM dbo.Detalles_Recepcion dr
            WHERE dr.codigo_recepcion = rm.codigo_recepcion) AS lineas,
           rm.observacion, rm.fecha_alta, u.nomusu AS cargo,
           CASE WHEN EXISTS (SELECT 1 FROM dbo.Facturas_Proveedor_Recepcion fr
                             JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = fr.codigo_factura
                             WHERE fr.codigo_recepcion = rm.codigo_recepcion AND f.fecha_baja IS NULL)
                THEN 1 ELSE 0 END AS facturado
    FROM dbo.Recepciones_Mercaderia rm
    LEFT JOIN dbo.Proveedores     p ON p.codprov = rm.codprov
    LEFT JOIN dbo.almacenes       a ON a.codigo_almacen = rm.codigo_almacen
    LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = rm.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios        u ON u.codusu = rm.codusu
    WHERE rm.fecha_baja IS NULL
      AND rm.origen = 'DIRECTO'
      AND (@codprov IS NULL OR rm.codprov = @codprov)
      AND (@desde IS NULL OR rm.fecha >= @desde)
      AND (@hasta IS NULL OR rm.fecha <= @hasta)
    ORDER BY rm.fecha DESC, rm.codigo_recepcion DESC;
END;
GO


/* Un ingreso entero: cabecera y lineas. */
CREATE OR ALTER PROCEDURE dbo.buscar_ingreso_directo
    @numero_rm VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cr INT = (SELECT TOP 1 codigo_recepcion FROM dbo.Recepciones_Mercaderia
                       WHERE numero_rm = @numero_rm ORDER BY codigo_recepcion);

    SELECT rm.codigo_recepcion, rm.numero_rm, rm.fecha, rm.numero_remito, rm.origen,
           rm.codprov, p.nomprov, p.ruc,
           rm.codigo_almacen, a.nombre_almacen,
           rm.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas AS moneda,
           rm.observacion, rm.codusu, u.nomusu AS cargo, rm.fecha_alta,
           rm.fecha_baja,
           CASE WHEN rm.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulado,
           (SELECT TOP 1 f.numero_factura
            FROM dbo.Facturas_Proveedor_Recepcion fr
            JOIN dbo.Facturas_Proveedor f ON f.codigo_factura = fr.codigo_factura
            WHERE fr.codigo_recepcion = rm.codigo_recepcion AND f.fecha_baja IS NULL) AS en_factura
    FROM dbo.Recepciones_Mercaderia rm
    LEFT JOIN dbo.Proveedores     p ON p.codprov = rm.codprov
    LEFT JOIN dbo.almacenes       a ON a.codigo_almacen = rm.codigo_almacen
    LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = rm.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios        u ON u.codusu = rm.codusu
    WHERE rm.codigo_recepcion = @cr;

    SELECT dr.codigo_detalle_recepcion, dr.codigo_producto, pr.nombre AS nombre_producto,
           pr.codigo_barras, um.nombre_unidad AS unidad,
           dr.cantidad, dr.precio,
           CAST(dr.cantidad * ISNULL(dr.precio, 0) AS DECIMAL(18,2)) AS total_linea,
           dr.numero_lote, dr.fecha_vencimiento, dr.Codigo_lote
    FROM dbo.Detalles_Recepcion dr
    LEFT JOIN dbo.productos     pr ON pr.codigo_producto = dr.codigo_producto
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = pr.codigo_unidad
    WHERE dr.codigo_recepcion = @cr
    ORDER BY dr.codigo_detalle_recepcion;
END;
GO


/* Buscador de productos para la pantalla de ingreso. Trae el ultimo costo
   conocido, para que el usuario no tenga que acordarse del precio. */
CREATE OR ALTER PROCEDURE dbo.buscar_productos_ingreso
    @texto          VARCHAR(100),
    @codigo_almacen INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @like VARCHAR(102) = '%' + LTRIM(RTRIM(@texto)) + '%';

    SELECT TOP 25
           p.codigo_producto, p.nombre, p.codigo_barras,
           um.nombre_unidad AS unidad,
           CAST(ISNULL(p.costo_promedio, 0) AS DECIMAL(18,2)) AS costo_promedio,
           CAST(ISNULL(p.gestiona_stock, 0) AS INT)           AS gestiona_stock,
           CAST(CASE WHEN ISNULL(p.requiere_lote, 0) = 1 OR ISNULL(p.requiere_caducidad, 0) = 1
                     THEN 1 ELSE 0 END AS INT)                AS pide_lote,
           CASE WHEN @codigo_almacen IS NULL THEN NULL
                ELSE ISNULL((SELECT SUM(s.cantidad) FROM dbo.Stock s
                             WHERE s.codigo_producto = p.codigo_producto
                               AND s.codigo_almacen = @codigo_almacen), 0) END AS stock
    FROM dbo.productos p
    LEFT JOIN dbo.unidad_medida um ON um.codigo_unidad = p.codigo_unidad
    WHERE p.fecha_baja IS NULL
      AND (p.nombre LIKE @like OR p.codigo_barras LIKE @like
           OR CAST(p.codigo_producto AS VARCHAR(20)) = LTRIM(RTRIM(@texto)))
    ORDER BY p.nombre;
END;
GO


/* =========================================================================
   8. LA GRILLA Y EL MENU DEL INGRESO DIRECTO
   ========================================================================= */
DECLARE @cti INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'ingresos_directos' ORDER BY codtab);

IF @cti IS NULL
BEGIN
    INSERT INTO dbo.tabla (nomtab) VALUES ('ingresos_directos');
    SET @cti = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'ingresos_directos' ORDER BY codtab);
END

DELETE FROM dbo.campos WHERE codtab = @cti;

INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
VALUES
('dbo.Recepciones_Mercaderia.numero_rm', 'numero_rm', 'Nº INGRESO', 'SI', 'SI', 'SI', 1, @cti,
 'dbo.Recepciones_Mercaderia
    LEFT JOIN dbo.Proveedores     ON dbo.Proveedores.codprov = dbo.Recepciones_Mercaderia.codprov
    LEFT JOIN dbo.almacenes       ON dbo.almacenes.codigo_almacen = dbo.Recepciones_Mercaderia.codigo_almacen
    LEFT JOIN dbo.tipo_de_monedas ON dbo.tipo_de_monedas.codigo_tipo_de_monedas = dbo.Recepciones_Mercaderia.codigo_tipo_de_monedas
    LEFT JOIN dbo.Usuarios AS ui  ON ui.codusu = dbo.Recepciones_Mercaderia.codusu'),

('dbo.Recepciones_Mercaderia.fecha',         'fecha',                  'FECHA',     'SI', 'SI', 'NO', 2, @cti, 'null'),
('dbo.Proveedores.nomprov',                  'codprov',                'PROVEEDOR', 'SI', 'SI', 'SI', 3, @cti, 'null'),
('dbo.almacenes.nombre_almacen',             'codigo_almacen',         'DEPÓSITO',  'SI', 'SI', 'SI', 4, @cti, 'null'),
('dbo.Recepciones_Mercaderia.numero_remito', 'numero_remito',          'REMITO',    'SI', 'SI', 'SI', 5, @cti, 'null'),
('dbo.tipo_de_monedas.nombre_tipo_de_monedas','codigo_tipo_de_monedas','MONEDA',    'SI', 'SI', 'SI', 6, @cti, 'null'),
('ui.nomusu',                                'codusu',                 'CARGÓ',     'SI', 'SI', 'SI', 7, @cti, 'null');

PRINT 'Grilla de ingresos directos cargada en dbo.campos.';
GO

/* OJO: esta grilla sale por dbo.listar, que no sabe de la columna origen,
   asi que mostraria TAMBIEN las recepciones con OC. El filtro por
   origen='DIRECTO' lo hace la consulta propia del modulo
   -buscar_ingresos_directos-, que es la que usa la pantalla. La grilla
   queda cargada igual porque el sistema la necesita para armar los <th> y
   para "Insertar Campos". */

IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 5 AND url_menu = '../ingreso_directo/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (5, 'Ingreso sin OC', 'Meter mercaderia al stock sin orden de compra', '../ingreso_directo/');
GO

;WITH si(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 5 AND url_menu = '../ingreso_directo/'
),
roles_i(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Empleado'
),
permisos_i(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_i r CROSS JOIN si s CROSS JOIN permisos_i p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos de Ingreso sin OC al dia.';
GO


/* =========================================================================
   9. COMPROBACION

   SSMS corre lote por lote y sigue aunque uno falle. Este bloque tira un
   error ruidoso al final si falta algo.
   ========================================================================= */
DECLARE @faltan NVARCHAR(1000) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Facturas_Proveedor_Compra'),
             ('dbo.GuardarIngresoDirecto'), ('dbo.EliminarRecepcion'),
             ('dbo.GuardarFacturaProveedor'), ('dbo.AnularFacturaProveedor'),
             ('dbo.buscar_compras_sin_factura'), ('dbo.buscar_recepciones_sin_factura'),
             ('dbo.buscar_factura_proveedor'), ('dbo.buscar_ingresos_directos'),
             ('dbo.buscar_ingreso_directo'), ('dbo.buscar_productos_ingreso')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan + N'-- busca el error mas arriba en los mensajes.';
    THROW 50001, @faltan, 1;
END

/* Y que los ALTER hayan entrado: si alguno fallo, el modulo queda a medias
   y se nota recien al primer ingreso. */
IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID('dbo.Recepciones_Mercaderia')
             AND name = 'codigo_compras' AND is_nullable = 0)
    THROW 50001, N'Recepciones_Mercaderia.codigo_compras sigue siendo NOT NULL: el ALTER no entro.', 1;

IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id = OBJECT_ID('dbo.Detalles_Recepcion')
             AND name = 'codigo_detalle_compra' AND is_nullable = 0)
    THROW 50001, N'Detalles_Recepcion.codigo_detalle_compra sigue siendo NOT NULL: el ALTER no entro.', 1;

IF COL_LENGTH('dbo.Detalles_Recepcion', 'precio') IS NULL
    THROW 50001, N'Falta dbo.Detalles_Recepcion.precio.', 1;

IF COL_LENGTH('dbo.Recepciones_Mercaderia', 'origen') IS NULL
    THROW 50001, N'Falta dbo.Recepciones_Mercaderia.origen.', 1;

PRINT 'Todo al dia: 1 tabla, 4 ALTER y 11 procedimientos.';
GO

PRINT '--- recepciones, con su origen ---';
SELECT codigo_recepcion, numero_rm, origen, codigo_compras, codprov, fecha
FROM dbo.Recepciones_Mercaderia ORDER BY codigo_recepcion;
GO

PRINT '--- ordenes de compra sin factura ---';
EXEC dbo.buscar_compras_sin_factura;
GO

PRINT '--- recepciones sin factura ---';
EXEC dbo.buscar_recepciones_sin_factura;
GO


/* =========================================================================
   10. PENDIENTES CONSCIENTES

   - LAS CANTIDADES SIGUEN SIENDO ENTERAS. Detalles_Recepcion.cantidad es
     INT, igual que Detalles_Compras.cantidad: toda la cadena de compra es
     por unidades. Para recibir 2,5 kg habria que pasar las dos columnas a
     DECIMAL, y eso toca el modulo de Compras entero. Se deja como esta a
     proposito, no por olvido.
   - Una factura enganchada a una OC Y a las recepciones de esa misma OC
     contaria dos veces al proponer el total. La pantalla no las suma dos
     veces -descuenta las recepciones cuya OC ya esta puesta-, pero el
     vinculo en si no lo prohibe: es informativo.
   - El ingreso directo no pasa por ninguna aprobacion. Es a proposito -es
     la compra de mostrador que se resuelve en el momento-, pero conviene
     que el permiso este acotado.
   ========================================================================= */
