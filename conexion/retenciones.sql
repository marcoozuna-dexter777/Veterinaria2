/* ===========================================================================
   PUNTO 9: RETENCIONES SUFRIDAS

   Cuando un cliente que es AGENTE DE RETENCION le paga a la veterinaria, no
   le paga todo: le retiene una parte del IVA y a veces del IRE, la deposita
   el mismo en la DNIT, y le entrega un COMPROBANTE DE RETENCION.

   Para la veterinaria eso NO es una perdida: es plata que ya pago de
   impuesto. Va al ACTIVO, como un credito contra la DNIT, y se descuenta
   despues en la declaracion mensual. Si no se registra, se paga dos veces.

   ===========================================================================
   SOLO LAS SUFRIDAS
   ===========================================================================

   Falta la otra mitad -las retenciones que la veterinaria le PRACTICA a sus
   proveedores- porque eso depende de si la DNIT la designo agente de
   retencion, y eso lo tiene que decir el contador. Las cuentas ya estan
   previstas en el plan (RET_A_DEPOSITAR), asi que agregarlo despues no
   obliga a rehacer nada de esto.

   ===========================================================================
   EL ASIENTO SE HACE AL GUARDAR, NO CON "GENERAR AUTOMATICOS"
   ===========================================================================

   Las ventas y las compras se barren con generar_asientos porque las crean
   otros modulos que no saben nada de contabilidad. Un comprobante de
   retencion se carga a mano en esta misma pantalla, asi que no hay nada que
   barrer: el asiento sale en el mismo momento y el usuario lo ve enseguida.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.GuardarAsiento') IS NULL OR OBJECT_ID('dbo.CuentaDe') IS NULL
BEGIN
    PRINT 'ERROR: falta la contabilidad. Corre antes asientos.sql y config_contable.sql.';
    THROW 59000, 'Falta la contabilidad. No se creo nada.', 1;
END
GO


/* ===========================================================================
   LOTE 1 - LA TABLA
   =========================================================================== */
IF OBJECT_ID('dbo.Retenciones_Sufridas') IS NULL
BEGIN
    CREATE TABLE dbo.Retenciones_Sufridas (
        codigo_retencion     INT IDENTITY(1,1) NOT NULL,

        /* El numero del comprobante LO PONE EL CLIENTE, no la veterinaria:
           el agente de retencion es el que lo emite. Por eso es texto libre
           y no sale de un timbrado propio. */
        numero_comprobante   VARCHAR(40)  NOT NULL,
        fecha                DATE         NOT NULL,
        codclie              INT          NOT NULL,

        /* De que venta salio. Opcional: a veces un comprobante cubre
           varias facturas y no se puede atar a una sola. */
        codigo_venta         INT          NULL,

        iva_retenido         DECIMAL(18,4) NOT NULL CONSTRAINT DF_RetS_iva DEFAULT (0),
        ire_retenido         DECIMAL(18,4) NOT NULL CONSTRAINT DF_RetS_ire DEFAULT (0),

        observacion          VARCHAR(255) NULL,

        /* El asiento que genero. Permite ir del comprobante al asiento y
           saber que hay que revertir al anular. */
        codigo_asiento       INT          NULL,

        codusu               INT          NULL,
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_RetS_alta DEFAULT (SYSDATETIME()),
        fecha_baja           DATETIME     NULL,
        usuario_baja         INT          NULL,
        motivo_anulacion     VARCHAR(200) NULL,
        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,

        CONSTRAINT PK_Retenciones_Sufridas PRIMARY KEY (codigo_retencion),

        /* Un comprobante no se puede cargar dos veces para el mismo
           cliente: duplicarlo seria descontar dos veces el mismo impuesto.
           El indice filtra las anuladas para poder recargar una que se
           anulo por error. */
        CONSTRAINT CK_RetS_importes CHECK (iva_retenido >= 0 AND ire_retenido >= 0),
        CONSTRAINT CK_RetS_algo     CHECK (iva_retenido > 0 OR ire_retenido > 0)
    );

    CREATE UNIQUE INDEX UQ_RetS_comprobante
        ON dbo.Retenciones_Sufridas (codclie, numero_comprobante)
        WHERE fecha_baja IS NULL;

    CREATE INDEX IX_RetS_fecha ON dbo.Retenciones_Sufridas (fecha);

    PRINT 'Tabla dbo.Retenciones_Sufridas creada.';
END
ELSE PRINT 'La tabla dbo.Retenciones_Sufridas ya estaba.';
GO


/* ===========================================================================
   LOTE 2 - EL ASIENTO

   DEBE   IVA Retenciones Sufridas      lo que retuvieron de IVA
   DEBE   Retenciones IRE Sufridas      lo que retuvieron de IRE
   HABER  Deudores por Ventas           porque la retencion cuenta como pago

   El cliente pago menos plata, pero la deuda baja por el total: la
   diferencia la deposito el en la DNIT a nombre de la veterinaria.
   =========================================================================== */
CREATE OR ALTER FUNCTION dbo.DetalleAsientoRetencionSufrida(@codigo_retencion INT)
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @iva DECIMAL(18,4), @ire DECIMAL(18,4), @nro VARCHAR(40);
    SELECT @iva = iva_retenido, @ire = ire_retenido, @nro = numero_comprobante
      FROM dbo.Retenciones_Sufridas WHERE codigo_retencion = @codigo_retencion;

    DECLARE @l TABLE (cuenta INT, debe DECIMAL(18,4), haber DECIMAL(18,4), concepto VARCHAR(255));

    IF @iva > 0.004
        INSERT INTO @l SELECT dbo.CuentaDe('RET_IVA_SUFRIDA'), @iva, 0,
                              LEFT('IVA retenido s/comprobante ' + @nro, 255);

    IF @ire > 0.004
        INSERT INTO @l SELECT dbo.CuentaDe('RET_IRE_SUFRIDA'), @ire, 0,
                              LEFT('IRE retenido s/comprobante ' + @nro, 255);

    /* La contrapartida se calcula como el resto y no como iva+ire: si una
       de las dos cuentas no estuviera mapeada su linea no entra, y asi el
       asiento sigue cuadrando en vez de fallar sin explicar por que. */
    DECLARE @d DECIMAL(18,4) = ISNULL((SELECT SUM(debe) FROM @l WHERE cuenta IS NOT NULL), 0);

    IF @d > 0.004
        INSERT INTO @l SELECT dbo.CuentaDe('CLIENTES'), 0, @d,
                              'Retencion que el cliente deposita por nosotros';

    RETURN (SELECT cuenta, debe, haber, concepto FROM @l WHERE cuenta IS NOT NULL FOR JSON PATH);
END;
GO


/* ===========================================================================
   LOTE 3 - GUARDAR

   Graba el comprobante Y su asiento en la misma transaccion. Si el asiento
   falla, el comprobante tampoco queda: un comprobante sin asiento es
   exactamente el agujero que el punto 4 vino a tapar.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.GuardarRetencionSufrida
    @numero_comprobante VARCHAR(40),
    @fecha              DATE,
    @codclie            INT,
    @codigo_venta       INT = NULL,
    @iva_retenido       DECIMAL(18,4) = 0,
    @ire_retenido       DECIMAL(18,4) = 0,
    @observacion        VARCHAR(255) = NULL,
    @codusu             INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @numero_comprobante = LTRIM(RTRIM(ISNULL(@numero_comprobante, '')));
    SET @iva_retenido = ISNULL(@iva_retenido, 0);
    SET @ire_retenido = ISNULL(@ire_retenido, 0);

    IF @numero_comprobante = ''
        THROW 55001, 'Falta el numero del comprobante de retencion.', 1;

    IF @iva_retenido < 0 OR @ire_retenido < 0
        THROW 55002, 'Los importes retenidos no pueden ser negativos.', 1;

    IF @iva_retenido <= 0.004 AND @ire_retenido <= 0.004
        THROW 55003, 'El comprobante tiene que retener algo: IVA, IRE o las dos cosas.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.clientes WHERE codclie = @codclie AND fecha_baja IS NULL)
        THROW 55004, 'Ese cliente no existe o esta dado de baja.', 1;

    IF @codigo_venta IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Ventas WHERE codigo_venta = @codigo_venta)
            THROW 55005, 'Esa venta no existe.', 1;

        /* Una retencion sobre una venta de otro cliente casi siempre es un
           error de carga, y descontaria el impuesto del cliente equivocado. */
        IF NOT EXISTS (SELECT 1 FROM dbo.Ventas
                        WHERE codigo_venta = @codigo_venta AND codclie = @codclie)
            THROW 55006, 'Esa venta es de otro cliente.', 1;
    END

    IF EXISTS (SELECT 1 FROM dbo.Retenciones_Sufridas
                WHERE codclie = @codclie
                  AND numero_comprobante = @numero_comprobante
                  AND fecha_baja IS NULL)
        /* THROW no acepta una expresion, solo un literal o una variable:
           concatenar con + falla con "Sintaxis incorrecta cerca de '+'". */
        THROW 55007, 'Ese comprobante ya esta cargado para ese cliente. Cargarlo dos veces descontaria dos veces el mismo impuesto.', 1;

    /* Las cuentas tienen que estar antes de grabar nada */
    IF @iva_retenido > 0.004 AND dbo.CuentaDe('RET_IVA_SUFRIDA') IS NULL
        THROW 55008, 'Falta mapear la cuenta RET_IVA_SUFRIDA en Correspondencias.', 1;

    IF @ire_retenido > 0.004 AND dbo.CuentaDe('RET_IRE_SUFRIDA') IS NULL
        THROW 55009, 'Falta mapear la cuenta RET_IRE_SUFRIDA en Correspondencias.', 1;

    IF dbo.CuentaDe('CLIENTES') IS NULL
        THROW 55010, 'Falta mapear la cuenta CLIENTES en Correspondencias.', 1;

    DECLARE @concepto VARCHAR(255) =
        LEFT('Retencion sufrida s/comprobante ' + @numero_comprobante, 255);

    BEGIN TRANSACTION;

    INSERT INTO dbo.Retenciones_Sufridas
        (numero_comprobante, fecha, codclie, codigo_venta,
         iva_retenido, ire_retenido, observacion, codusu)
    VALUES (@numero_comprobante, @fecha, @codclie, @codigo_venta,
            @iva_retenido, @ire_retenido,
            NULLIF(LTRIM(RTRIM(ISNULL(@observacion,''))), ''), @codusu);

    DECLARE @id INT = CAST(SCOPE_IDENTITY() AS INT);

    /* El detalle se arma DESPUES del INSERT porque la funcion lee la fila
       por su codigo, y ese codigo no existe hasta haberla grabado. */
    DECLARE @json NVARCHAR(MAX) = dbo.DetalleAsientoRetencionSufrida(@id);

    DECLARE @r TABLE (codigo_asiento INT, numero INT, codigo_ejercicio INT,
                      total_debe DECIMAL(18,4), total_haber DECIMAL(18,4));

    INSERT INTO @r
    EXEC dbo.GuardarAsiento
            @fecha         = @fecha,
            @tipo          = 'COBRO',
            @concepto      = @concepto,
            @detalle_json  = @json,
            @origen_modulo = 'RETENCION_SUFRIDA',
            @origen_codigo = @id,
            @codusu        = @codusu;

    UPDATE dbo.Retenciones_Sufridas
       SET codigo_asiento = (SELECT TOP 1 codigo_asiento FROM @r)
     WHERE codigo_retencion = @id;

    COMMIT TRANSACTION;

    SELECT codigo_retencion = @id,
           codigo_asiento = (SELECT TOP 1 codigo_asiento FROM @r),
           numero_asiento = (SELECT TOP 1 numero FROM @r),
           total = @iva_retenido + @ire_retenido;
END;
GO


/* ===========================================================================
   LOTE 4 - ANULAR

   El comprobante se marca de baja y su asiento se revierte con el asiento
   contrario. No se borra ninguna de las dos cosas.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.AnularRetencionSufrida
    @codigo_retencion INT,
    @motivo           VARCHAR(200),
    @codusu           INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, '')));
    IF @motivo = '' THROW 55020, 'Hay que escribir por que se anula.', 1;

    DECLARE @baja DATETIME, @asiento INT;
    SELECT @baja = fecha_baja, @asiento = codigo_asiento
      FROM dbo.Retenciones_Sufridas WHERE codigo_retencion = @codigo_retencion;

    IF @@ROWCOUNT = 0 THROW 55021, 'Ese comprobante no existe.', 1;
    IF @baja IS NOT NULL THROW 55022, 'Ese comprobante ya estaba anulado.', 1;

    BEGIN TRANSACTION;

    UPDATE dbo.Retenciones_Sufridas
       SET fecha_baja = SYSDATETIME(), usuario_baja = @codusu, motivo_anulacion = @motivo
     WHERE codigo_retencion = @codigo_retencion;

    /* Si el asiento ya estaba anulado por otro lado, AnularAsiento avisa y
       no pasa nada: el comprobante igual queda de baja. */
    IF @asiento IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.Asientos
                    WHERE codigo_asiento = @asiento AND anulado = 'NO')
        EXEC dbo.AnularAsiento
                @codigo_asiento = @asiento,
                @fecha          = NULL,
                @motivo         = @motivo,
                @codusu         = @codusu;

    COMMIT TRANSACTION;

    SELECT anulada = 1, asiento_revertido = @asiento;
END;
GO


/* ===========================================================================
   LOTE 5 - LISTAR
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.buscar_retenciones_sufridas
    @desde         DATE = NULL,
    @hasta         DATE = NULL,
    @codclie       INT  = NULL,
    @ver_anuladas  CHAR(2) = 'SI',
    @texto         VARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @texto = NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '');

    SELECT  r.codigo_retencion, r.numero_comprobante, r.fecha,
            r.codclie,
            cliente = ISNULL(c.razon_social, c.nomclie),
            ruc = c.ruc,
            r.codigo_venta,
            venta = v.numero_venta,
            r.iva_retenido, r.ire_retenido,
            total = r.iva_retenido + r.ire_retenido,
            r.observacion,
            r.codigo_asiento,
            numero_asiento = a.numero,
            anulada = CASE WHEN r.fecha_baja IS NULL THEN 'NO' ELSE 'SI' END,
            r.motivo_anulacion
    FROM    dbo.Retenciones_Sufridas r
    LEFT    JOIN dbo.clientes c ON c.codclie = r.codclie
    LEFT    JOIN dbo.Ventas   v ON v.codigo_venta = r.codigo_venta
    LEFT    JOIN dbo.Asientos a ON a.codigo_asiento = r.codigo_asiento
    WHERE   (@desde IS NULL OR r.fecha >= @desde)
      AND   (@hasta IS NULL OR r.fecha <= @hasta)
      AND   (@codclie IS NULL OR r.codclie = @codclie)
      AND   (@ver_anuladas = 'SI' OR r.fecha_baja IS NULL)
      AND   (@texto IS NULL
             OR r.numero_comprobante LIKE '%' + @texto + '%'
             OR ISNULL(c.razon_social, c.nomclie) LIKE '%' + @texto + '%'
             OR ISNULL(c.ruc,'') LIKE '%' + @texto + '%')
    ORDER   BY r.fecha DESC, r.codigo_retencion DESC;

    /* El total del periodo es lo que se descuenta en la declaracion. Las
       anuladas NO cuentan, se las este viendo o no. */
    SELECT  cuantas = COUNT(*),
            iva = ISNULL(SUM(r.iva_retenido), 0),
            ire = ISNULL(SUM(r.ire_retenido), 0),
            total = ISNULL(SUM(r.iva_retenido + r.ire_retenido), 0)
    FROM    dbo.Retenciones_Sufridas r
    WHERE   r.fecha_baja IS NULL
      AND   (@desde IS NULL OR r.fecha >= @desde)
      AND   (@hasta IS NULL OR r.fecha <= @hasta)
      AND   (@codclie IS NULL OR r.codclie = @codclie);
END;
GO


/* ===========================================================================
   LOTE 6 - EL MENU Y LOS PERMISOS
   =========================================================================== */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Contabilidad' ORDER BY codmod);

IF @codmod IS NULL
    PRINT 'ERROR: no existe el modulo "Contabilidad".';
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../retenciones/')
    BEGIN
        IF COL_LENGTH('dbo.Submodulos', 'orden') IS NULL
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
            VALUES (@codmod, 'Retenciones Sufridas',
                    'Comprobantes de retencion que nos entregan los clientes', '../retenciones/');
        ELSE
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, orden)
            VALUES (@codmod, 'Retenciones Sufridas',
                    'Comprobantes de retencion que nos entregan los clientes', '../retenciones/', 7);
        PRINT 'Submodulo "Retenciones Sufridas" creado.';
    END
    ELSE PRINT 'El submodulo "Retenciones Sufridas" ya estaba.';

    IF COL_LENGTH('dbo.Submodulos', 'orden') IS NOT NULL
    BEGIN
        UPDATE dbo.Submodulos SET orden = 8  WHERE url_menu = '../libros_fiscales/';
        UPDATE dbo.Submodulos SET orden = 9  WHERE url_menu = '../impuestos/';
        UPDATE dbo.Submodulos SET orden = 10 WHERE url_menu = '../timbrados/';
        UPDATE dbo.Submodulos SET orden = 11 WHERE url_menu = '../monedas/';
        UPDATE dbo.Submodulos SET orden = 12 WHERE url_menu = '../Cotizaciones/';
    END
END
GO

/* La url que se pregunta es LA PROPIA: en pantalla_motivos_ajuste.sql este
   bloque quedo preguntando por otra pantalla y se insertaron cero permisos,
   asi que la pantalla no le aparecia a nadie y no habia ningun error. */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL ORDER BY codrol);
IF @rol_admin IS NULL PRINT 'ERROR: no existe el rol Administrador.';
ELSE
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
    FROM   dbo.Submodulos s CROSS JOIN dbo.Permisos p
    WHERE  s.url_menu = '../retenciones/'
      AND  p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
      AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                        WHERE pr.codrol = @rol_admin AND pr.codsubmod = s.codsubmod
                          AND pr.codper = p.codper);
    PRINT 'Permisos del Administrador agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
END
GO


/* ===========================================================================
   LOTE 7 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(80), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.Retenciones_Sufridas'), ('dbo.DetalleAsientoRetencionSufrida'),
             ('dbo.GuardarRetencionSufrida'), ('dbo.AnularRetencionSufrida'),
             ('dbo.buscar_retenciones_sufridas')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

INSERT INTO @e
SELECT 'LA PANTALLA NO LE APARECE A NADIE', 'Submodulo sin filas en PermisosRoles'
WHERE EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../retenciones/')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
                  WHERE s.url_menu = '../retenciones/');

/* Sin estas cuentas no se puede cargar ningun comprobante. */
INSERT INTO @e
SELECT 'FALTA UNA CUENTA', c.k + ' no esta definida en Correspondencias'
FROM (VALUES ('RET_IVA_SUFRIDA'), ('RET_IRE_SUFRIDA'), ('CLIENTES')) c(k)
WHERE dbo.CuentaDe(c.k) IS NULL;

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN PRINT ''; PRINT '=== TODO BIEN ==='; END
GO

PRINT '';
PRINT '--- LAS CUENTAS QUE VA A USAR ---';
SELECT  clave = c.k,
        cuenta = (SELECT codigo + ' ' + nombre FROM dbo.Plan_Cuentas
                   WHERE codigo_cuenta = dbo.CuentaDe(c.k))
FROM (VALUES ('RET_IVA_SUFRIDA'), ('RET_IRE_SUFRIDA'), ('CLIENTES')) c(k);
GO

PRINT '';
PRINT '--- COMPROBANTES CARGADOS ---';
EXEC dbo.buscar_retenciones_sufridas;
GO
