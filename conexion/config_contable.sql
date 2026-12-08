/* ===========================================================================
   PUNTO 2 DEL MODULO DE CONTABILIDAD: LAS CORRESPONDENCIAS

   Marco decidio que los asientos SE CARGAN SOLOS. Para que eso sea posible,
   cada cosa del sistema tiene que saber contra que cuenta se imputa. Esta es
   esa tabla, y es el punto que se olvida: sin ella el generador de asientos
   del punto 4 no tiene donde imputar y hay que escribir la cuenta a mano en
   cada asiento, que es exactamente lo que no se quiere.

   Necesita que ya este corrido conexion/plan_cuentas.sql.

   ===========================================================================
   DOS TABLAS, PORQUE HAY DOS CLASES DE CORRESPONDENCIA
   ===========================================================================

   1. dbo.Config_Contable - LAS CUENTAS FIJAS DEL SISTEMA.
      Una lista cerrada de claves: la cuenta de clientes, la de proveedores,
      el IVA debito al 10%, el credito al 5%, la diferencia de cambio... Son
      siempre las mismas y no dependen de ningun catalogo.

   2. dbo.Cuentas_Catalogo - UNA CUENTA POR FILA DE UN CATALOGO.
      "EFECTIVO" va a Caja y "TRANSFERENCIA" va a Bancos; cada tipo de
      producto tiene su cuenta de venta, su cuenta de costo y su cuenta de
      stock. Son cuatro catalogos distintos con la misma forma, asi que va
      una sola tabla y no cuatro: cuatro tablas serian el mismo codigo
      copiado cuatro veces.

   ===========================================================================
   "SUGERIDA" NO ES LO MISMO QUE "CONFIRMADA"
   ===========================================================================

   Este script deja propuestas razonables: EFECTIVO a Caja Guaranies, el IVA
   debito al 10% a 2.1.02.001, y asi. Pero las deja marcadas
   confirmada = 'NO'.

   Una cuenta mal mapeada no falla: imputa mal en silencio, en todos los
   asientos, hasta que alguien mira el balance meses despues. Por eso una
   propuesta mia no cuenta como decision: el contador entra a la pantalla,
   la mira y la confirma. El informe de estado cuenta las sin confirmar
   aparte de las vacias, y el generador de asientos del punto 4 va a poder
   negarse a arrancar si quedan sin confirmar.

   Las propuestas se siembran UNA SOLA VEZ. Volver a correr el script no
   pisa nada de lo que el contador haya tocado.
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Plan_Cuentas') IS NULL
BEGIN
    PRINT 'ERROR: falta dbo.Plan_Cuentas. Corre antes conexion/plan_cuentas.sql.';
    THROW 52000, 'Falta el plan de cuentas. No se creo nada.', 1;
END
GO


/* ===========================================================================
   LOTE 1 - LAS CUENTAS FIJAS DEL SISTEMA
   =========================================================================== */
IF OBJECT_ID('dbo.Config_Contable') IS NULL
BEGIN
    CREATE TABLE dbo.Config_Contable (
        clave                VARCHAR(40)  NOT NULL,
        descripcion          VARCHAR(255) NOT NULL,
        codigo_cuenta        INT          NULL,
        obligatoria          CHAR(2)      NOT NULL CONSTRAINT DF_ConfigCont_oblig DEFAULT ('SI'),
        confirmada           CHAR(2)      NOT NULL CONSTRAINT DF_ConfigCont_conf  DEFAULT ('NO'),
        grupo_sugerido       CHAR(1)      NULL,   -- para filtrar el combo de la pantalla
        orden                INT          NOT NULL CONSTRAINT DF_ConfigCont_orden DEFAULT (99),

        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,

        CONSTRAINT PK_Config_Contable PRIMARY KEY (clave),
        CONSTRAINT FK_Config_Contable_cuenta FOREIGN KEY (codigo_cuenta)
            REFERENCES dbo.Plan_Cuentas (codigo_cuenta),
        CONSTRAINT CK_Config_Contable_oblig CHECK (obligatoria IN ('SI','NO')),
        CONSTRAINT CK_Config_Contable_conf  CHECK (confirmada  IN ('SI','NO'))
    );
    PRINT 'Tabla dbo.Config_Contable creada.';
END
ELSE PRINT 'dbo.Config_Contable ya existia.';
GO


/* ===========================================================================
   LOTE 2 - UNA CUENTA POR FILA DE CATALOGO
   =========================================================================== */
IF OBJECT_ID('dbo.Cuentas_Catalogo') IS NULL
BEGIN
    CREATE TABLE dbo.Cuentas_Catalogo (
        codigo_mapeo         INT IDENTITY(1,1) NOT NULL,

        /* Que catalogo: TIPO_COBRO, TIPO_PAGO, TIPO_PRODUCTO, MOTIVO_AJUSTE.
           Va como texto y no como numero a proposito: un numero obliga a
           mirar otra tabla para saber que se esta mapeando, y esto lo va a
           leer alguien que no escribio el codigo. */
        catalogo             VARCHAR(20)  NOT NULL,

        /* La clave primaria de la fila EN SU PROPIA TABLA. No hay clave
           foranea posible porque apunta a cuatro tablas distintas segun el
           catalogo; por eso el informe de estado de abajo comprueba que la
           fila siga existiendo. */
        codigo_registro      INT          NOT NULL,

        /* Para que se usa esa cuenta. Un tipo de cobro necesita una sola
           (UNICA); un tipo de producto necesita tres. */
        rol                  VARCHAR(10)  NOT NULL CONSTRAINT DF_CuentasCat_rol DEFAULT ('UNICA'),

        codigo_cuenta        INT          NULL,
        confirmada           CHAR(2)      NOT NULL CONSTRAINT DF_CuentasCat_conf DEFAULT ('NO'),

        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,

        CONSTRAINT PK_Cuentas_Catalogo PRIMARY KEY (codigo_mapeo),
        CONSTRAINT UQ_Cuentas_Catalogo UNIQUE (catalogo, codigo_registro, rol),
        CONSTRAINT FK_Cuentas_Catalogo_cuenta FOREIGN KEY (codigo_cuenta)
            REFERENCES dbo.Plan_Cuentas (codigo_cuenta),
        CONSTRAINT CK_Cuentas_Catalogo_cat CHECK
            (catalogo IN ('TIPO_COBRO','TIPO_PAGO','TIPO_PRODUCTO','MOTIVO_AJUSTE')),
        CONSTRAINT CK_Cuentas_Catalogo_rol CHECK
            (rol IN ('UNICA','INGRESO','COSTO','STOCK')),
        CONSTRAINT CK_Cuentas_Catalogo_conf CHECK (confirmada IN ('SI','NO'))
    );
    PRINT 'Tabla dbo.Cuentas_Catalogo creada.';
END
ELSE PRINT 'dbo.Cuentas_Catalogo ya existia.';
GO

/* ===========================================================================
   LOTE 3 - LAS CLAVES DEL SISTEMA

   Lista cerrada. Solo se agregan las que falten: una clave que ya este
   NO se toca, asi se puede volver a correr el script sin pisar nada.
   =========================================================================== */
DECLARE @claves TABLE (clave VARCHAR(40), descripcion VARCHAR(255),
                       obligatoria CHAR(2), grupo CHAR(1), orden INT,
                       sugerida VARCHAR(20));

INSERT INTO @claves VALUES
/* --- Lo que se le debe y lo que se debe --------------------------------- */
('CLIENTES',            'Contra que cuenta se carga lo que un cliente queda debiendo al facturarle a credito.',
                        'SI','1',10,'1.1.02.001'),
('PROVEEDORES',         'Contra que cuenta se acredita lo que se le queda debiendo a un proveedor.',
                        'SI','2',20,'2.1.01.001'),

/* --- IVA. Se mapea POR TASA y no por fila de tipo_impuesto: Ventas_Detalle
       guarda el PORCENTAJE, no el codigo del impuesto, asi que la tasa es
       el unico dato con el que cuenta el generador de asientos. --------- */
('IVA_DEBITO_10',       'IVA que se cobra al facturar al 10%. Es una deuda con la DNIT.',
                        'SI','2',30,'2.1.02.001'),
('IVA_DEBITO_5',        'IVA que se cobra al facturar al 5%.',
                        'SI','2',31,'2.1.02.002'),
('IVA_CREDITO_10',      'IVA que paga la veterinaria al comprar al 10%. Se descuenta del que cobro.',
                        'SI','1',40,'1.1.03.001'),
('IVA_CREDITO_5',       'IVA que paga la veterinaria al comprar al 5%.',
                        'SI','1',41,'1.1.03.002'),

/* --- Ventas y sus deducciones ------------------------------------------ */
('VENTAS_DEFECTO',      'Cuenta de venta para los productos cuyo tipo no tenga una propia.',
                        'SI','4',50,'4.1.01.001'),
('DEVOLUCIONES',        'Donde van las notas de credito. Resta de las ventas, no es un gasto.',
                        'SI','4',51,'4.1.03.001'),
('DESCUENTOS',          'Descuentos concedidos al cliente en la venta.',
                        'NO','4',52,'4.1.03.002'),

/* --- Mercaderia -------------------------------------------------------- */
('STOCK_DEFECTO',       'Cuenta de mercaderia para los productos cuyo tipo no tenga una propia.',
                        'SI','1',60,'1.1.04.001'),
('COSTO_DEFECTO',       'Costo de la mercaderia vendida, para los tipos que no tengan cuenta propia.',
                        'SI','5',61,'5.1.01.001'),
('AJUSTE_FALTANTE',     'Que se debita cuando un conteo de inventario da MENOS de lo que decia el sistema.',
                        'SI','6',62,'6.1.04.002'),
('AJUSTE_SOBRANTE',     'Que se acredita cuando un conteo da MAS de lo que decia el sistema.',
                        'SI','4',63,'4.2.01.003'),

/* --- Moneda y redondeo -------------------------------------------------- */
('DIF_CAMBIO_GANADA',   'Ganancia por diferencia de cotizacion entre la fecha de la factura y la del pago.',
                        'NO','4',70,'4.2.01.002'),
('DIF_CAMBIO_PERDIDA',  'Perdida por diferencia de cotizacion.',
                        'NO','6',71,'6.3.01.003'),
('REDONDEO',            'Los guaranies sueltos que sobran o faltan al redondear. El guarani no tiene decimales, asi que esto aparece.',
                        'NO','6',72,'6.3.01.002'),

/* --- Retenciones -------------------------------------------------------- */
('RET_IVA_SUFRIDA',     'IVA que un cliente agente de retencion le retuvo a la veterinaria. Es un credito.',
                        'NO','1',80,'1.1.03.003'),
('RET_IRE_SUFRIDA',     'IRE retenido a la veterinaria. Tambien es un credito.',
                        'NO','1',81,'1.1.03.005'),
('RET_A_DEPOSITAR',     'Lo que la veterinaria retuvo a otros y tiene que depositar.',
                        'NO','2',82,'2.1.02.005'),

/* --- Cierre -------------------------------------------------------------- */
('RESULTADO_EJERCICIO', 'Donde se vuelcan ingresos, costos y gastos al cerrar el ejercicio.',
                        'SI','3',90,'3.3.01.002'),
('RESULTADOS_ACUM',     'Resultados de ejercicios anteriores.',
                        'SI','3',91,'3.3.01.001');

INSERT INTO dbo.Config_Contable (clave, descripcion, obligatoria, grupo_sugerido, orden,
                                 codigo_cuenta, confirmada)
SELECT k.clave, k.descripcion, k.obligatoria, k.grupo, k.orden,
       /* La propuesta se resuelve por CODIGO de cuenta. Si el contador ya
          borro o renombro esa cuenta, queda NULL y la pantalla la pide. */
       (SELECT TOP 1 c.codigo_cuenta FROM dbo.Plan_Cuentas c
         WHERE c.codigo = k.sugerida AND c.imputable = 'SI' AND c.fecha_baja IS NULL),
       'NO'
FROM   @claves k
WHERE  NOT EXISTS (SELECT 1 FROM dbo.Config_Contable x WHERE x.clave = k.clave);

PRINT 'Claves del sistema agregadas: ' + CAST(@@ROWCOUNT AS varchar(10));
GO


/* ===========================================================================
   LOTE 4 - UNA FILA POR CADA COSA DE CADA CATALOGO

   Se crean las filas VACIAS para todo lo que hay vivo en cada catalogo, asi
   la pantalla muestra la lista completa y se ve de un vistazo que falta.

   Las propuestas se hacen SOLO por nombre exacto y conocido (EFECTIVO,
   TRANSFERENCIA, CHEQUE...). Un tipo de cobro con un nombre que no conozco
   queda vacio: adivinarle la cuenta es peor que dejarlo en blanco, porque
   una cuenta mal mapeada imputa mal en silencio.
   =========================================================================== */

DECLARE @caja   INT = (SELECT TOP 1 codigo_cuenta FROM dbo.Plan_Cuentas WHERE codigo = '1.1.01.001');
DECLARE @bancos INT = (SELECT TOP 1 codigo_cuenta FROM dbo.Plan_Cuentas WHERE codigo = '1.1.01.004');

/* --- TIPOS DE COBRO: con que te pagan. Van todos al Activo. --- */
INSERT INTO dbo.Cuentas_Catalogo (catalogo, codigo_registro, rol, codigo_cuenta, confirmada)
SELECT 'TIPO_COBRO', t.codigo_tipo_cobro, 'UNICA',
       CASE UPPER(LTRIM(RTRIM(t.nombre_tipo_cobro)))
            WHEN 'EFECTIVO'           THEN @caja
            WHEN 'TRANSFERENCIA'      THEN @bancos
            WHEN 'CHEQUE'             THEN @bancos
            WHEN 'TARJETA DE DEBITO'  THEN @bancos
            WHEN 'TARJETA DE CREDITO' THEN @bancos
            WHEN 'QR / BILLETERA'     THEN @bancos
            ELSE NULL
       END,
       'NO'
FROM   dbo.tipo_cobros t
WHERE  t.fecha_baja IS NULL
  AND  NOT EXISTS (SELECT 1 FROM dbo.Cuentas_Catalogo x
                    WHERE x.catalogo = 'TIPO_COBRO'
                      AND x.codigo_registro = t.codigo_tipo_cobro AND x.rol = 'UNICA');
PRINT 'Tipos de cobro: ' + CAST(@@ROWCOUNT AS varchar(10));

/* --- TIPOS DE PAGO: con que pagas vos. --- */
INSERT INTO dbo.Cuentas_Catalogo (catalogo, codigo_registro, rol, codigo_cuenta, confirmada)
SELECT 'TIPO_PAGO', t.codigo_tipo_pago, 'UNICA',
       CASE UPPER(LTRIM(RTRIM(t.nombre_tipo_pago)))
            WHEN 'EFECTIVO'           THEN @caja
            WHEN 'TRANSFERENCIA'      THEN @bancos
            WHEN 'CHEQUE'             THEN @bancos
            WHEN 'DEBITO AUTOMATICO'  THEN @bancos
            WHEN 'TARJETA DE CREDITO' THEN @bancos
            ELSE NULL
       END,
       'NO'
FROM   dbo.tipo_pagos t
WHERE  t.fecha_baja IS NULL
  AND  NOT EXISTS (SELECT 1 FROM dbo.Cuentas_Catalogo x
                    WHERE x.catalogo = 'TIPO_PAGO'
                      AND x.codigo_registro = t.codigo_tipo_pago AND x.rol = 'UNICA');
PRINT 'Tipos de pago: ' + CAST(@@ROWCOUNT AS varchar(10));

/* --- TIPOS DE PRODUCTO: tres cuentas cada uno.

   INGRESO  la cuenta de venta
   COSTO    el costo de lo vendido
   STOCK    donde esta valorizada la mercaderia mientras no se vendio

   No se propone ninguna: los 23 tipos de producto son del negocio y solo el
   contador sabe cual va a medicamentos, cual a alimentos y cual a servicios.
   Quedan vacias y valen las cuentas por defecto del lote 3 hasta que se
   completen, que es un comportamiento razonable y no un error. --- */
INSERT INTO dbo.Cuentas_Catalogo (catalogo, codigo_registro, rol, codigo_cuenta, confirmada)
SELECT 'TIPO_PRODUCTO', t.codtip, r.rol, NULL, 'NO'
FROM   dbo.tipodeproducto t
CROSS  JOIN (VALUES ('INGRESO'),('COSTO'),('STOCK')) r(rol)
WHERE  t.fecha_baja IS NULL
  AND  NOT EXISTS (SELECT 1 FROM dbo.Cuentas_Catalogo x
                    WHERE x.catalogo = 'TIPO_PRODUCTO'
                      AND x.codigo_registro = t.codtip AND x.rol = r.rol);
PRINT 'Tipos de producto (x3 roles): ' + CAST(@@ROWCOUNT AS varchar(10));

/* --- MOTIVOS DE AJUSTE: contra que se imputa una perdida por vencimiento,
   una rotura o un robo. Sin esto todos los ajustes caen en la misma cuenta
   y se pierde justo lo que el motivo venia a contestar. --- */
IF OBJECT_ID('dbo.Motivos_Ajuste') IS NOT NULL
BEGIN
    INSERT INTO dbo.Cuentas_Catalogo (catalogo, codigo_registro, rol, codigo_cuenta, confirmada)
    SELECT 'MOTIVO_AJUSTE', m.codigo_motivo, 'UNICA', NULL, 'NO'
    FROM   dbo.Motivos_Ajuste m
    WHERE  m.fecha_baja IS NULL
      AND  NOT EXISTS (SELECT 1 FROM dbo.Cuentas_Catalogo x
                        WHERE x.catalogo = 'MOTIVO_AJUSTE'
                          AND x.codigo_registro = m.codigo_motivo AND x.rol = 'UNICA');
    PRINT 'Motivos de ajuste: ' + CAST(@@ROWCOUNT AS varchar(10));
END
GO

/* ===========================================================================
   LOTE 5 - RESOLVER UNA CUENTA

   Son las dos funciones que va a usar el generador de asientos del punto 4.
   Estan aca y no alla a proposito: la regla de "que cuenta corresponde" es
   de este punto, y el generador solo pregunta.
   =========================================================================== */

/* La cuenta de una clave fija. Devuelve NULL si no esta mapeada: el que
   llama tiene que decidir si eso es un error -casi siempre lo es-. */
CREATE OR ALTER FUNCTION dbo.CuentaDe(@clave VARCHAR(40))
RETURNS INT
AS
BEGIN
    RETURN (SELECT TOP 1 c.codigo_cuenta
              FROM dbo.Config_Contable c
              JOIN dbo.Plan_Cuentas    p ON p.codigo_cuenta = c.codigo_cuenta
             WHERE c.clave = @clave
               AND p.imputable = 'SI'
               AND p.fecha_baja IS NULL);
END;
GO

/* La cuenta de una fila de catalogo, CON RESPALDO.

   Si el tipo de producto 7 no tiene cuenta de ingreso propia, se usa la de
   VENTAS_DEFECTO. Eso es a proposito: obliga a mapear los 23 tipos de
   producto antes de poder facturar seria frenar el sistema por una cuestion
   de detalle contable. El informe de estado igual los muestra como
   pendientes.

   El respaldo NO aplica a los tipos de cobro y de pago: ahi no hay un
   "por defecto" razonable -no se puede adivinar si entro a caja o al banco-
   y devolver cualquier cosa seria peor que devolver NULL. */
CREATE OR ALTER FUNCTION dbo.CuentaDeCatalogo(
    @catalogo        VARCHAR(20),
    @codigo_registro INT,
    @rol             VARCHAR(10))
RETURNS INT
AS
BEGIN
    DECLARE @cta INT;

    SELECT TOP 1 @cta = cc.codigo_cuenta
      FROM dbo.Cuentas_Catalogo cc
      JOIN dbo.Plan_Cuentas     p ON p.codigo_cuenta = cc.codigo_cuenta
     WHERE cc.catalogo        = @catalogo
       AND cc.codigo_registro = @codigo_registro
       AND cc.rol             = @rol
       AND p.imputable = 'SI'
       AND p.fecha_baja IS NULL;

    IF @cta IS NOT NULL RETURN @cta;

    IF @catalogo = 'TIPO_PRODUCTO'
        RETURN dbo.CuentaDe(CASE @rol
                                WHEN 'INGRESO' THEN 'VENTAS_DEFECTO'
                                WHEN 'COSTO'   THEN 'COSTO_DEFECTO'
                                WHEN 'STOCK'   THEN 'STOCK_DEFECTO'
                            END);

    IF @catalogo = 'MOTIVO_AJUSTE'
        RETURN dbo.CuentaDe('AJUSTE_FALTANTE');

    RETURN NULL;
END;
GO


/* ===========================================================================
   LOTE 6 - QUE FALTA PARA PODER GENERAR ASIENTOS

   Es el procedimiento mas util de este punto. Contesta, en una lista, que
   queda por mapear y por que importa. La pantalla lo muestra arriba de todo
   y el generador de asientos lo va a consultar antes de arrancar.

   Distingue TRES estados y no dos:
     FALTA         no hay cuenta elegida. No se puede generar el asiento.
     SIN CONFIRMAR hay una cuenta, pero la propuso el script, no una persona.
     INVALIDA      hay una cuenta elegida que despues se dio de baja o dejo
                   de ser imputable. Es la que nadie mira y la que rompe
                   meses despues.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.estado_config_contable
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @r TABLE (estado VARCHAR(14), origen VARCHAR(20), que VARCHAR(160),
                      detalle VARCHAR(300), obligatoria CHAR(2));

    /* --- Las claves fijas --- */
    INSERT INTO @r
    SELECT CASE
             WHEN c.codigo_cuenta IS NULL THEN 'FALTA'
             WHEN NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas p
                               WHERE p.codigo_cuenta = c.codigo_cuenta
                                 AND p.imputable = 'SI' AND p.fecha_baja IS NULL)
                  THEN 'INVALIDA'
             WHEN c.confirmada = 'NO' THEN 'SIN CONFIRMAR'
             ELSE 'OK'
           END,
           'Sistema', c.clave, c.descripcion, c.obligatoria
    FROM   dbo.Config_Contable c;

    /* --- Tipos de cobro --- */
    INSERT INTO @r
    SELECT CASE
             WHEN cc.codigo_cuenta IS NULL THEN 'FALTA'
             WHEN NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas p
                               WHERE p.codigo_cuenta = cc.codigo_cuenta
                                 AND p.imputable = 'SI' AND p.fecha_baja IS NULL)
                  THEN 'INVALIDA'
             WHEN cc.confirmada = 'NO' THEN 'SIN CONFIRMAR'
             ELSE 'OK'
           END,
           'Tipo de cobro', t.nombre_tipo_cobro,
           'Contra que cuenta entra la plata cobrada con este medio.', 'SI'
    FROM   dbo.Cuentas_Catalogo cc
    JOIN   dbo.tipo_cobros t ON t.codigo_tipo_cobro = cc.codigo_registro
    WHERE  cc.catalogo = 'TIPO_COBRO' AND t.fecha_baja IS NULL;

    /* --- Tipos de pago --- */
    INSERT INTO @r
    SELECT CASE
             WHEN cc.codigo_cuenta IS NULL THEN 'FALTA'
             WHEN NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas p
                               WHERE p.codigo_cuenta = cc.codigo_cuenta
                                 AND p.imputable = 'SI' AND p.fecha_baja IS NULL)
                  THEN 'INVALIDA'
             WHEN cc.confirmada = 'NO' THEN 'SIN CONFIRMAR'
             ELSE 'OK'
           END,
           'Tipo de pago', t.nombre_tipo_pago,
           'De que cuenta sale la plata pagada con este medio.', 'SI'
    FROM   dbo.Cuentas_Catalogo cc
    JOIN   dbo.tipo_pagos t ON t.codigo_tipo_pago = cc.codigo_registro
    WHERE  cc.catalogo = 'TIPO_PAGO' AND t.fecha_baja IS NULL;

    /* --- Tipos de producto. NO son obligatorios: si falta, vale la cuenta
       por defecto. Se listan igual para que se vean. --- */
    INSERT INTO @r
    SELECT CASE
             WHEN cc.codigo_cuenta IS NULL THEN 'FALTA'
             WHEN NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas p
                               WHERE p.codigo_cuenta = cc.codigo_cuenta
                                 AND p.imputable = 'SI' AND p.fecha_baja IS NULL)
                  THEN 'INVALIDA'
             WHEN cc.confirmada = 'NO' THEN 'SIN CONFIRMAR'
             ELSE 'OK'
           END,
           'Tipo de producto', t.nomtip + ' - ' + cc.rol,
           CASE cc.rol
                WHEN 'INGRESO' THEN 'Cuenta de venta. Si falta se usa VENTAS_DEFECTO.'
                WHEN 'COSTO'   THEN 'Costo de lo vendido. Si falta se usa COSTO_DEFECTO.'
                ELSE                'Donde se valoriza el stock. Si falta se usa STOCK_DEFECTO.'
           END, 'NO'
    FROM   dbo.Cuentas_Catalogo cc
    JOIN   dbo.tipodeproducto t ON t.codtip = cc.codigo_registro
    WHERE  cc.catalogo = 'TIPO_PRODUCTO' AND t.fecha_baja IS NULL;

    /* --- Motivos de ajuste --- */
    IF OBJECT_ID('dbo.Motivos_Ajuste') IS NOT NULL
        INSERT INTO @r
        SELECT CASE
                 WHEN cc.codigo_cuenta IS NULL THEN 'FALTA'
                 WHEN NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas p
                                   WHERE p.codigo_cuenta = cc.codigo_cuenta
                                     AND p.imputable = 'SI' AND p.fecha_baja IS NULL)
                      THEN 'INVALIDA'
                 WHEN cc.confirmada = 'NO' THEN 'SIN CONFIRMAR'
                 ELSE 'OK'
               END,
               'Motivo de ajuste', m.nombre_motivo,
               'Contra que se imputa la perdida o la ganancia de este ajuste. Si falta se usa AJUSTE_FALTANTE.', 'NO'
        FROM   dbo.Cuentas_Catalogo cc
        JOIN   dbo.Motivos_Ajuste m ON m.codigo_motivo = cc.codigo_registro
        WHERE  cc.catalogo = 'MOTIVO_AJUSTE' AND m.fecha_baja IS NULL;

    /* Primero lo que rompe, despues lo que falta, despues lo tibio. */
    SELECT estado, origen, que, detalle, obligatoria
    FROM   @r
    ORDER  BY CASE estado WHEN 'INVALIDA' THEN 1 WHEN 'FALTA' THEN 2
                          WHEN 'SIN CONFIRMAR' THEN 3 ELSE 4 END,
              CASE obligatoria WHEN 'SI' THEN 1 ELSE 2 END,
              origen, que;

    /* Segundo conjunto: el resumen, para el cartel de arriba. */
    SELECT listo = CASE WHEN SUM(CASE WHEN estado IN ('FALTA','INVALIDA')
                                       AND obligatoria = 'SI' THEN 1 ELSE 0 END) = 0
                        THEN 1 ELSE 0 END,
           invalidas     = SUM(CASE WHEN estado = 'INVALIDA' THEN 1 ELSE 0 END),
           faltan        = SUM(CASE WHEN estado = 'FALTA' THEN 1 ELSE 0 END),
           faltan_obliga = SUM(CASE WHEN estado = 'FALTA' AND obligatoria = 'SI' THEN 1 ELSE 0 END),
           sin_confirmar = SUM(CASE WHEN estado = 'SIN CONFIRMAR' THEN 1 ELSE 0 END),
           ok            = SUM(CASE WHEN estado = 'OK' THEN 1 ELSE 0 END),
           total         = COUNT(*)
    FROM   @r;
END;
GO

/* ===========================================================================
   LOTE 7 - LEER Y GUARDAR, lo que usa la pantalla
   =========================================================================== */

/* Todo lo mapeable, en una sola lista, con el nombre de la cuenta ya
   resuelto. La pantalla no tiene que hacer una consulta por fila. */
CREATE OR ALTER PROCEDURE dbo.buscar_config_contable
AS
BEGIN
    SET NOCOUNT ON;

    /* 1) Las claves del sistema */
    SELECT  tipo = 'SISTEMA',
            clave          = c.clave,
            codigo_mapeo   = CAST(NULL AS INT),
            catalogo       = CAST(NULL AS VARCHAR(20)),
            codigo_registro= CAST(NULL AS INT),
            rol            = CAST(NULL AS VARCHAR(10)),
            etiqueta       = c.clave,
            descripcion    = c.descripcion,
            obligatoria    = c.obligatoria,
            confirmada     = c.confirmada,
            grupo_sugerido = c.grupo_sugerido,
            codigo_cuenta  = c.codigo_cuenta,
            cuenta_codigo  = p.codigo,
            cuenta_nombre  = p.nombre,
            cuenta_valida  = CASE WHEN c.codigo_cuenta IS NULL THEN CAST(NULL AS CHAR(2))
                                  WHEN p.imputable = 'SI' AND p.fecha_baja IS NULL THEN 'SI'
                                  ELSE 'NO' END,
            orden          = c.orden
    FROM    dbo.Config_Contable c
    LEFT JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = c.codigo_cuenta
    ORDER BY c.orden, c.clave;

    /* 2) Las filas de catalogo */
    SELECT  tipo = 'CATALOGO',
            clave          = CAST(NULL AS VARCHAR(40)),
            codigo_mapeo   = cc.codigo_mapeo,
            catalogo       = cc.catalogo,
            codigo_registro= cc.codigo_registro,
            rol            = cc.rol,
            etiqueta       = CASE cc.catalogo
                                WHEN 'TIPO_COBRO'    THEN tc.nombre_tipo_cobro
                                WHEN 'TIPO_PAGO'     THEN tp.nombre_tipo_pago
                                WHEN 'TIPO_PRODUCTO' THEN td.nomtip
                                WHEN 'MOTIVO_AJUSTE' THEN ma.nombre_motivo
                             END,
            descripcion    = CAST(NULL AS VARCHAR(255)),
            obligatoria    = CASE WHEN cc.catalogo IN ('TIPO_COBRO','TIPO_PAGO') THEN 'SI' ELSE 'NO' END,
            confirmada     = cc.confirmada,
            grupo_sugerido = CASE
                                WHEN cc.catalogo IN ('TIPO_COBRO','TIPO_PAGO') THEN '1'
                                WHEN cc.rol = 'INGRESO' THEN '4'
                                WHEN cc.rol = 'COSTO'   THEN '5'
                                WHEN cc.rol = 'STOCK'   THEN '1'
                                ELSE NULL END,
            codigo_cuenta  = cc.codigo_cuenta,
            cuenta_codigo  = p.codigo,
            cuenta_nombre  = p.nombre,
            cuenta_valida  = CASE WHEN cc.codigo_cuenta IS NULL THEN CAST(NULL AS CHAR(2))
                                  WHEN p.imputable = 'SI' AND p.fecha_baja IS NULL THEN 'SI'
                                  ELSE 'NO' END,
            orden          = 0
    FROM    dbo.Cuentas_Catalogo cc
    LEFT JOIN dbo.Plan_Cuentas  p  ON p.codigo_cuenta       = cc.codigo_cuenta
    LEFT JOIN dbo.tipo_cobros   tc ON cc.catalogo = 'TIPO_COBRO'    AND tc.codigo_tipo_cobro = cc.codigo_registro
    LEFT JOIN dbo.tipo_pagos    tp ON cc.catalogo = 'TIPO_PAGO'     AND tp.codigo_tipo_pago  = cc.codigo_registro
    LEFT JOIN dbo.tipodeproducto td ON cc.catalogo = 'TIPO_PRODUCTO' AND td.codtip           = cc.codigo_registro
    LEFT JOIN dbo.Motivos_Ajuste ma ON cc.catalogo = 'MOTIVO_AJUSTE' AND ma.codigo_motivo    = cc.codigo_registro
    /* Una fila cuyo registro de origen ya no existe o se dio de baja no se
       muestra: mapear algo que ya nadie usa solo agrega ruido. */
    WHERE   CASE cc.catalogo
                WHEN 'TIPO_COBRO'    THEN CASE WHEN tc.codigo_tipo_cobro IS NOT NULL AND tc.fecha_baja IS NULL THEN 1 ELSE 0 END
                WHEN 'TIPO_PAGO'     THEN CASE WHEN tp.codigo_tipo_pago  IS NOT NULL AND tp.fecha_baja IS NULL THEN 1 ELSE 0 END
                WHEN 'TIPO_PRODUCTO' THEN CASE WHEN td.codtip            IS NOT NULL AND td.fecha_baja IS NULL THEN 1 ELSE 0 END
                WHEN 'MOTIVO_AJUSTE' THEN CASE WHEN ma.codigo_motivo     IS NOT NULL AND ma.fecha_baja IS NULL THEN 1 ELSE 0 END
                ELSE 0 END = 1
    ORDER BY cc.catalogo,
             CASE cc.catalogo
                WHEN 'TIPO_COBRO'    THEN tc.nombre_tipo_cobro
                WHEN 'TIPO_PAGO'     THEN tp.nombre_tipo_pago
                WHEN 'TIPO_PRODUCTO' THEN td.nomtip
                WHEN 'MOTIVO_AJUSTE' THEN ma.nombre_motivo
             END,
             CASE cc.rol WHEN 'INGRESO' THEN 1 WHEN 'COSTO' THEN 2 WHEN 'STOCK' THEN 3 ELSE 0 END;

    /* 3) Las cuentas que se pueden elegir: solo las imputables y vivas.
       Las demas no pueden recibir un asiento, asi que ofrecerlas seria
       ofrecer un error. */
    SELECT codigo_cuenta, codigo, nombre, grupo, naturaleza
    FROM   dbo.Plan_Cuentas
    WHERE  imputable = 'SI' AND fecha_baja IS NULL
    ORDER  BY ruta;
END;
GO


/* Guardar una correspondencia. Una sola, la que se acaba de tocar.

   GUARDAR CONFIRMA. Elegir una cuenta en la pantalla y apretar guardar es
   exactamente el acto de que una persona se haga cargo, asi que pone
   confirmada = 'SI'. Lo unico que queda en 'NO' es lo que sembro el script
   y nadie miro todavia. */
CREATE OR ALTER PROCEDURE dbo.GuardarConfigContable
    @tipo          VARCHAR(10),          -- 'SISTEMA' | 'CATALOGO'
    @clave         VARCHAR(40) = NULL,   -- si es SISTEMA
    @codigo_mapeo  INT         = NULL,   -- si es CATALOGO
    @codigo_cuenta INT         = NULL,   -- NULL = dejarla sin mapear
    @codusu        INT         = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @tipo NOT IN ('SISTEMA','CATALOGO')
        THROW 52010, 'Tipo de correspondencia desconocido.', 1;

    /* La cuenta tiene que poder recibir asientos. Sin esto se puede mapear
       contra "1 ACTIVO" y el error aparece recien al generar el asiento. */
    IF @codigo_cuenta IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas
                        WHERE codigo_cuenta = @codigo_cuenta
                          AND imputable = 'SI' AND fecha_baja IS NULL)
        THROW 52011, 'Esa cuenta no puede recibir asientos: o no es imputable o esta dada de baja.', 1;

    IF @tipo = 'SISTEMA'
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Config_Contable WHERE clave = @clave)
            THROW 52012, 'Esa clave no existe.', 1;

        UPDATE dbo.Config_Contable
           SET codigo_cuenta        = @codigo_cuenta,
               confirmada           = CASE WHEN @codigo_cuenta IS NULL THEN 'NO' ELSE 'SI' END,
               fecha_modificacion   = SYSDATETIME(),
               usuario_modificacion = @codusu
         WHERE clave = @clave;
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Cuentas_Catalogo WHERE codigo_mapeo = @codigo_mapeo)
            THROW 52013, 'Esa correspondencia no existe.', 1;

        UPDATE dbo.Cuentas_Catalogo
           SET codigo_cuenta        = @codigo_cuenta,
               confirmada           = CASE WHEN @codigo_cuenta IS NULL THEN 'NO' ELSE 'SI' END,
               fecha_modificacion   = SYSDATETIME(),
               usuario_modificacion = @codusu
         WHERE codigo_mapeo = @codigo_mapeo;
    END

    SELECT filas = @@ROWCOUNT;
END;
GO


/* Confirmar de una vez todas las propuestas que el script dejo marcadas.
   Es para cuando el contador ya las reviso de arriba a abajo y esta de
   acuerdo: hacer veintiun clics para decir "si" a todo es como se llega a
   que alguien confirme sin mirar. Solo toca las que YA tienen cuenta. */
CREATE OR ALTER PROCEDURE dbo.ConfirmarTodoConfigContable
    @codusu INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @a INT, @b INT;

    UPDATE dbo.Config_Contable
       SET confirmada = 'SI', fecha_modificacion = SYSDATETIME(), usuario_modificacion = @codusu
     WHERE confirmada = 'NO' AND codigo_cuenta IS NOT NULL;
    SET @a = @@ROWCOUNT;

    UPDATE dbo.Cuentas_Catalogo
       SET confirmada = 'SI', fecha_modificacion = SYSDATETIME(), usuario_modificacion = @codusu
     WHERE confirmada = 'NO' AND codigo_cuenta IS NOT NULL;
    SET @b = @@ROWCOUNT;

    SELECT filas = @a + @b;
END;
GO

/* ===========================================================================
   LOTE 8 - LA ENTRADA EN EL MENU Y LOS PERMISOS

   En Contabilidad, segunda, justo despues del Plan de Cuentas: se completa
   apenas el plan esta listo y antes de que exista un solo asiento.
   =========================================================================== */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Contabilidad' ORDER BY codmod);

IF @codmod IS NULL
BEGIN
    PRINT 'ERROR: no existe el modulo "Contabilidad".';
    SELECT codmod, nommod FROM dbo.Modulos ORDER BY codmod;
END
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../config_contable/')
    BEGIN
        IF COL_LENGTH('dbo.Submodulos', 'orden') IS NULL
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
            VALUES (@codmod, 'Correspondencias',
                    'Contra que cuenta se imputa cada cosa del sistema', '../config_contable/');
        ELSE
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, orden)
            VALUES (@codmod, 'Correspondencias',
                    'Contra que cuenta se imputa cada cosa del sistema', '../config_contable/', 2);
        PRINT 'Submodulo "Correspondencias" creado.';
    END
    ELSE PRINT 'El submodulo "Correspondencias" ya estaba.';

    /* El resto de Contabilidad corre un lugar. */
    IF COL_LENGTH('dbo.Submodulos', 'orden') IS NOT NULL
    BEGIN
        UPDATE dbo.Submodulos SET orden = 1 WHERE url_menu = '../plan_cuentas/';
        UPDATE dbo.Submodulos SET orden = 3 WHERE url_menu = '../libros_fiscales/';
        UPDATE dbo.Submodulos SET orden = 4 WHERE url_menu = '../impuestos/';
        UPDATE dbo.Submodulos SET orden = 5 WHERE url_menu = '../timbrados/';
        UPDATE dbo.Submodulos SET orden = 6 WHERE url_menu = '../monedas/';
        UPDATE dbo.Submodulos SET orden = 7 WHERE url_menu = '../Cotizaciones/';
    END
END
GO

/* Solo Administrador: quien toca esto decide donde van a parar TODOS los
   asientos que se generen despues.

   La url que se pregunta es LA PROPIA. En pantalla_motivos_ajuste.sql este
   mismo bloque quedo preguntando por '../configuracion/' y se insertaron
   cero permisos, asi que esa pantalla nunca aparecio en el menu. */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL
                          ORDER BY codrol);

IF @rol_admin IS NULL
    PRINT 'ERROR: no existe el rol Administrador.';
ELSE
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
    FROM   dbo.Submodulos s
    CROSS  JOIN dbo.Permisos p
    WHERE  s.url_menu = '../config_contable/'
      AND  p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
      AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                        WHERE pr.codrol = @rol_admin
                          AND pr.codsubmod = s.codsubmod
                          AND pr.codper = p.codper);
    PRINT 'Permisos del Administrador agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
END
GO


/* ===========================================================================
   LOTE 9 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(80), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.Config_Contable'), ('dbo.Cuentas_Catalogo'), ('dbo.CuentaDe'),
             ('dbo.CuentaDeCatalogo'), ('dbo.estado_config_contable'),
             ('dbo.buscar_config_contable'), ('dbo.GuardarConfigContable'),
             ('dbo.ConfirmarTodoConfigContable')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

/* Ninguna correspondencia puede apuntar a una cuenta que no sea imputable */
INSERT INTO @e
SELECT 'MAPEADO A UNA CUENTA QUE NO IMPUTA', c.clave + ' -> ' + p.codigo
FROM   dbo.Config_Contable c JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = c.codigo_cuenta
WHERE  p.imputable <> 'SI' OR p.fecha_baja IS NOT NULL;

INSERT INTO @e
SELECT 'MAPEADO A UNA CUENTA QUE NO IMPUTA', cc.catalogo + ' #' + CAST(cc.codigo_registro AS varchar(10)) + ' -> ' + p.codigo
FROM   dbo.Cuentas_Catalogo cc JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = cc.codigo_cuenta
WHERE  p.imputable <> 'SI' OR p.fecha_baja IS NOT NULL;

/* La pantalla tiene que aparecerle a alguien */
INSERT INTO @e
SELECT 'LA PANTALLA NO LE APARECE A NADIE', 'Submodulo creado pero sin filas en PermisosRoles'
WHERE EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../config_contable/')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
                  WHERE s.url_menu = '../config_contable/');

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN
    PRINT ''; PRINT '=== TODO BIEN ===';
END
GO

PRINT '';
PRINT '--- QUE FALTA PARA PODER GENERAR ASIENTOS ---';
EXEC dbo.estado_config_contable;
GO
