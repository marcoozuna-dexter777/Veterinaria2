/* ===========================================================================
   LIBRO DE VENTAS, LIBRO DE COMPRAS Y LIQUIDACION DE IVA

   Va despues de base_fiscal_tres_puntos.sql y base_fiscal_pantallas.sql, que
   ya corriste. Se apoya en las dos vistas que quedaron de ahi:

     dbo.vw_libro_ventas   - ventas y notas, con el IVA separado por tasa,
                             armado de Ventas_Detalle. Verificado: cuadra con
                             las 12 cabeceras, cero diferencias.
     dbo.vw_libro_compras  - facturas de proveedor, con el flag desglosado.

   TRES DECISIONES QUE CONVIENE LEER ANTES DE USAR LOS NUMEROS:

   1. LAS ANULADAS APARECEN Y NO SUMAN. Un libro que saltea numeros no cuadra:
      el numero se uso. Salen con su marca y los totales las excluyen.

   2. LAS NOTAS DE CREDITO RESTAN. Es lo que hace la columna 'signo' de la
      vista. Una nota de debito suma.

   3. LO QUE NO SE PUEDE CALCULAR SE INFORMA APARTE, NO SE ESTIMA. Dos casos
      concretos:

      - Una factura de proveedor SIN DESGLOSAR tiene un total_iva pero no se
        sabe cuanto es del 10% y cuanto del 5%. NO se asume que todo es 10%:
        su IVA va a una columna propia, "credito sin desglosar", y el
        resultado dice cuantas facturas faltan. Asumir el 10% daria un
        numero prolijo y falso.

      - Una factura en MONEDA EXTRANJERA no se convierte. Todavia no esta
        decidido que cotizacion se usa ni se guarda en la factura. Se informa
        aparte y no entra en los totales en guaranies.

   LA LIQUIDACION NO ES UNA DECLARACION. Es la base para armarla. Lo que se
   presenta a la DNIT lo decide el contador.
   =========================================================================== */


/* ###########################################################################
   LOTE 1  -  EL LIBRO DE VENTAS
   ########################################################################### */
CREATE OR ALTER PROCEDURE dbo.buscar_libro_ventas
    @desde DATE,
    @hasta DATE
AS
BEGIN
    SET NOCOUNT ON;

    IF @desde IS NULL OR @hasta IS NULL
        THROW 50001, N'Hay que indicar el periodo: desde y hasta.', 1;

    IF @hasta < @desde
        THROW 50001, N'El "hasta" no puede ser anterior al "desde".', 1;

    SELECT  lv.fecha,
            lv.tipo_documento,
            lv.numero,
            /* El nombre que va al libro es la RAZON SOCIAL, que es como
               figura en el RUC. Si no esta cargada se cae al nombre de
               siempre: un libro con un cliente en blanco no sirve. */
            cliente        = ISNULL(NULLIF(LTRIM(RTRIM(c.razon_social)), ''), c.nomclie),
            tipo_doc_cliente = c.tipo_documento,
            documento      = c.documento,
            condicion_iva  = c.condicion_iva,
            lv.signo,
            lv.gravado_10, lv.iva_10,
            lv.gravado_5,  lv.iva_5,
            lv.exento,
            lv.otras_tasas,
            lv.total,
            lv.anulada,
            /* Lo mismo que los totales van a sumar: ya con el signo aplicado
               y en cero si esta anulada. Asi la pantalla no tiene que
               repetir la regla, y el libro y sus totales no pueden decir
               cosas distintas. */
            computa_gravado_10 = CASE WHEN lv.anulada = 1 THEN 0 ELSE lv.gravado_10 * lv.signo END,
            computa_iva_10     = CASE WHEN lv.anulada = 1 THEN 0 ELSE lv.iva_10     * lv.signo END,
            computa_gravado_5  = CASE WHEN lv.anulada = 1 THEN 0 ELSE lv.gravado_5  * lv.signo END,
            computa_iva_5      = CASE WHEN lv.anulada = 1 THEN 0 ELSE lv.iva_5      * lv.signo END,
            computa_exento     = CASE WHEN lv.anulada = 1 THEN 0 ELSE lv.exento     * lv.signo END,
            computa_total      = CASE WHEN lv.anulada = 1 THEN 0 ELSE lv.total      * lv.signo END
      FROM  dbo.vw_libro_ventas lv
      LEFT JOIN dbo.Clientes c ON c.codclie = lv.codclie
     WHERE  lv.fecha BETWEEN @desde AND @hasta
     ORDER BY lv.fecha, lv.tipo_documento, lv.numero;

    /* Segundo conjunto: los totales. Se calculan ACA y no en el navegador.
       Sumar en JavaScript los numeros de la pagina que se esta viendo da el
       total de ESA pagina, y con el paginado puesto eso es un numero que no
       significa nada. */
    SELECT  documentos        = COUNT(*),
            anuladas          = SUM(CAST(lv.anulada AS INT)),
            gravado_10        = ISNULL(SUM(CASE WHEN lv.anulada = 0 THEN lv.gravado_10 * lv.signo END), 0),
            iva_10            = ISNULL(SUM(CASE WHEN lv.anulada = 0 THEN lv.iva_10     * lv.signo END), 0),
            gravado_5         = ISNULL(SUM(CASE WHEN lv.anulada = 0 THEN lv.gravado_5  * lv.signo END), 0),
            iva_5             = ISNULL(SUM(CASE WHEN lv.anulada = 0 THEN lv.iva_5      * lv.signo END), 0),
            exento            = ISNULL(SUM(CASE WHEN lv.anulada = 0 THEN lv.exento     * lv.signo END), 0),
            otras_tasas       = ISNULL(SUM(CASE WHEN lv.anulada = 0 THEN lv.otras_tasas * lv.signo END), 0),
            total             = ISNULL(SUM(CASE WHEN lv.anulada = 0 THEN lv.total      * lv.signo END), 0),
            debito_fiscal     = ISNULL(SUM(CASE WHEN lv.anulada = 0 THEN (lv.iva_10 + lv.iva_5) * lv.signo END), 0),
            /* Cuantos documentos no tienen el cliente identificado. Para el
               libro importa: un comprobante sin documento del cliente es un
               problema a la hora de declarar, y es mejor saber cuantos son
               antes de mandarlo. */
            sin_documento     = SUM(CASE WHEN c.documento IS NULL
                                           OR LTRIM(RTRIM(c.documento)) = '' THEN 1 ELSE 0 END)
      FROM  dbo.vw_libro_ventas lv
      LEFT JOIN dbo.Clientes c ON c.codclie = lv.codclie
     WHERE  lv.fecha BETWEEN @desde AND @hasta;
END;
GO


/* ###########################################################################
   LOTE 2  -  EL LIBRO DE COMPRAS
   ########################################################################### */
CREATE OR ALTER PROCEDURE dbo.buscar_libro_compras
    @desde DATE,
    @hasta DATE
AS
BEGIN
    SET NOCOUNT ON;

    IF @desde IS NULL OR @hasta IS NULL
        THROW 50001, N'Hay que indicar el periodo: desde y hasta.', 1;

    IF @hasta < @desde
        THROW 50001, N'El "hasta" no puede ser anterior al "desde".', 1;

    /* ===== QUE CUENTA COMO MONEDA BASE, Y POR QUE POR NOMBRE =====

       La moneda base sale de la configuracion, igual que en
       GuardarFacturaProveedor: hoy es el codigo 4.

       Pero dbo.tipo_de_monedas esta sucia: PYG aparece DOS VECES, con los
       codigos 4 y 5, y los dos con decimales = 0. Tambien hay 'eps' tres
       veces, 'RAL', 'bbb' y 'pes'. Si se comparara por codigo, una factura
       cargada con la moneda 5 -que ES guaranies- quedaria marcada como "otra
       moneda" y se caeria del libro sin que nadie lo note.

       Asi que se compara por NOMBRE: cuenta como base cualquier moneda que se
       llame igual que la base. Una factura sin moneda tambien, que es lo que
       significa NULL en una base que opera en guaranies.

       Medido el 2026-11-03: de las 5 facturas de proveedor, 3 estan en la
       moneda 4 (PYG) y 2 en la 1012 (USD). O sea que el caso de la moneda
       extranjera es real y no un artefacto del catalogo duplicado.

       CONVIENE LIMPIAR tipo_de_monedas, igual que se limpio tipo_impuesto.
       Mientras no se limpie, esto lo aguanta. */
    DECLARE @moneda_base INT = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT);
    DECLARE @nombre_base NVARCHAR(200) =
            (SELECT nombre_tipo_de_monedas FROM dbo.tipo_de_monedas
              WHERE codigo_tipo_de_monedas = @moneda_base);

    ;WITH c AS (
        SELECT  lc.*,
                moneda  = m.nombre_tipo_de_monedas,
                es_base = CASE WHEN lc.codigo_tipo_de_monedas IS NULL
                                 OR m.nombre_tipo_de_monedas = @nombre_base
                               THEN 1 ELSE 0 END
          FROM  dbo.vw_libro_compras lc
          LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = lc.codigo_tipo_de_monedas
         WHERE  lc.fecha BETWEEN @desde AND @hasta
    )
    SELECT  c.fecha,
            c.numero,
            proveedor = p.nomprov,
            ruc       = p.ruc,
            c.gravado_10, c.iva_10,
            c.gravado_5,  c.iva_5,
            c.exento,
            c.iva_declarado,
            c.total,
            c.desglosado,
            c.descuadre,
            c.moneda,
            es_moneda_base = c.es_base,
            c.anulada,
            /* Por que una factura no computa, en una sola columna y en
               castellano. Es lo que la pantalla muestra al lado de la fila:
               mucho mejor que dejar al usuario comparando tres flags.

               El orden importa: una factura anulada en dolares y sin
               desglosar tiene tres motivos, y el que hay que mostrar es el
               primero que la saca del libro. */
            motivo_no_computa =
                CASE WHEN c.anulada = 1       THEN 'Anulada'
                     WHEN c.es_base = 0       THEN 'En ' + ISNULL(c.moneda, 'otra moneda')
                                                   + ': falta decidir la cotizacion'
                     WHEN c.desglosado = 0    THEN 'Sin desglosar por tasa'
                     ELSE NULL END
      FROM  c
      LEFT JOIN dbo.Proveedores p ON p.codprov = c.codprov
     ORDER BY c.fecha, c.numero;

    /* Los totales. El credito fiscal se parte en DOS a proposito: el que se
       puede llevar separado por tasa, y el de las facturas que todavia no
       estan desglosadas. El segundo no se reparte inventando. */
    ;WITH c AS (
        SELECT  lc.*,
                es_base = CASE WHEN lc.codigo_tipo_de_monedas IS NULL
                                 OR m.nombre_tipo_de_monedas = @nombre_base
                               THEN 1 ELSE 0 END
          FROM  dbo.vw_libro_compras lc
          LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = lc.codigo_tipo_de_monedas
         WHERE  lc.fecha BETWEEN @desde AND @hasta
    )
    SELECT  documentos = COUNT(*),
            anuladas   = SUM(CAST(c.anulada AS INT)),

            gravado_10 = ISNULL(SUM(CASE WHEN c.anulada = 0 AND c.desglosado = 1 AND c.es_base = 1
                                         THEN c.gravado_10 END), 0),
            iva_10     = ISNULL(SUM(CASE WHEN c.anulada = 0 AND c.desglosado = 1 AND c.es_base = 1
                                         THEN c.iva_10 END), 0),
            gravado_5  = ISNULL(SUM(CASE WHEN c.anulada = 0 AND c.desglosado = 1 AND c.es_base = 1
                                         THEN c.gravado_5 END), 0),
            iva_5      = ISNULL(SUM(CASE WHEN c.anulada = 0 AND c.desglosado = 1 AND c.es_base = 1
                                         THEN c.iva_5 END), 0),
            exento     = ISNULL(SUM(CASE WHEN c.anulada = 0 AND c.es_base = 1
                                         THEN c.exento END), 0),
            total      = ISNULL(SUM(CASE WHEN c.anulada = 0 AND c.es_base = 1
                                         THEN c.total END), 0),

            credito_fiscal = ISNULL(SUM(CASE WHEN c.anulada = 0 AND c.desglosado = 1 AND c.es_base = 1
                                             THEN c.iva_10 + c.iva_5 END), 0),

            /* El IVA que existe pero todavia no se puede repartir por tasa. */
            credito_sin_desglosar = ISNULL(SUM(CASE WHEN c.anulada = 0 AND c.desglosado = 0 AND c.es_base = 1
                                                    THEN c.iva_declarado END), 0),
            facturas_sin_desglosar = SUM(CASE WHEN c.anulada = 0 AND c.desglosado = 0 THEN 1 ELSE 0 END),

            en_otra_moneda = SUM(CASE WHEN c.anulada = 0 AND c.es_base = 0 THEN 1 ELSE 0 END),

            /* Facturas desglosadas cuyo desglose NO suma el IVA declarado.
               No deberia haber ninguna -el procedimiento que graba el
               desglose lo impide- pero si alguna se cargo antes de ese
               control, conviene verla. */
            descuadradas = SUM(CASE WHEN c.descuadre IS NOT NULL AND ABS(c.descuadre) > 1
                                    THEN 1 ELSE 0 END),

            sin_ruc = SUM(CASE WHEN p.ruc IS NULL OR LTRIM(RTRIM(p.ruc)) = ''
                               THEN 1 ELSE 0 END)
      FROM  c
      LEFT JOIN dbo.Proveedores p ON p.codprov = c.codprov;
END;
GO


/* ###########################################################################
   LOTE 3  -  LA LIQUIDACION DE IVA

   Debito fiscal (ventas) menos credito fiscal (compras). Devuelve UNA fila
   con todo, mas las columnas que dicen que le falta para estar completa.

   ESTO NO ES UNA DECLARACION. Es la base para armarla, y hay dos cosas que
   el sistema no sabe y el contador si:

     - la proporcionalidad del credito fiscal cuando hay ventas exentas
     - los saldos a favor de periodos anteriores

   Por eso el resultado se llama 'resultado_del_periodo' y no 'a pagar'.
   ########################################################################### */
CREATE OR ALTER PROCEDURE dbo.liquidacion_iva
    @desde DATE,
    @hasta DATE
AS
BEGIN
    SET NOCOUNT ON;

    IF @desde IS NULL OR @hasta IS NULL
        THROW 50001, N'Hay que indicar el periodo: desde y hasta.', 1;

    IF @hasta < @desde
        THROW 50001, N'El "hasta" no puede ser anterior al "desde".', 1;

    /* Igual que en buscar_libro_compras: la moneda base se compara por
       NOMBRE, porque tipo_de_monedas tiene PYG dos veces (codigos 4 y 5). */
    DECLARE @moneda_base INT = TRY_CAST(dbo.ObtenerConfiguracion('moneda_base', '0') AS INT);
    DECLARE @nombre_base NVARCHAR(200) =
            (SELECT nombre_tipo_de_monedas FROM dbo.tipo_de_monedas
              WHERE codigo_tipo_de_monedas = @moneda_base);

    /* ---------- ventas ---------- */
    DECLARE @v_grav10 DECIMAL(18,4) = 0, @v_iva10 DECIMAL(18,4) = 0;
    DECLARE @v_grav5  DECIMAL(18,4) = 0, @v_iva5  DECIMAL(18,4) = 0;
    DECLARE @v_exento DECIMAL(18,4) = 0, @v_otras DECIMAL(18,4) = 0;
    DECLARE @v_docs INT = 0, @v_anul INT = 0;

    SELECT  @v_grav10 = ISNULL(SUM(CASE WHEN anulada = 0 THEN gravado_10 * signo END), 0),
            @v_iva10  = ISNULL(SUM(CASE WHEN anulada = 0 THEN iva_10     * signo END), 0),
            @v_grav5  = ISNULL(SUM(CASE WHEN anulada = 0 THEN gravado_5  * signo END), 0),
            @v_iva5   = ISNULL(SUM(CASE WHEN anulada = 0 THEN iva_5      * signo END), 0),
            @v_exento = ISNULL(SUM(CASE WHEN anulada = 0 THEN exento     * signo END), 0),
            @v_otras  = ISNULL(SUM(CASE WHEN anulada = 0 THEN otras_tasas * signo END), 0),
            @v_docs   = COUNT(*),
            @v_anul   = SUM(CAST(anulada AS INT))
      FROM  dbo.vw_libro_ventas
     WHERE  fecha BETWEEN @desde AND @hasta;

    /* ---------- compras ---------- */
    DECLARE @c_grav10 DECIMAL(18,4) = 0, @c_iva10 DECIMAL(18,4) = 0;
    DECLARE @c_grav5  DECIMAL(18,4) = 0, @c_iva5  DECIMAL(18,4) = 0;
    DECLARE @c_exento DECIMAL(18,4) = 0, @c_sin_desglosar DECIMAL(18,4) = 0;
    DECLARE @c_docs INT = 0, @c_anul INT = 0, @c_faltan INT = 0, @c_otra_moneda INT = 0;

    ;WITH c AS (
        SELECT  lc.*,
                es_base = CASE WHEN lc.codigo_tipo_de_monedas IS NULL
                                 OR m.nombre_tipo_de_monedas = @nombre_base
                               THEN 1 ELSE 0 END
          FROM  dbo.vw_libro_compras lc
          LEFT JOIN dbo.tipo_de_monedas m ON m.codigo_tipo_de_monedas = lc.codigo_tipo_de_monedas
         WHERE  lc.fecha BETWEEN @desde AND @hasta
    )
    SELECT  @c_grav10 = ISNULL(SUM(CASE WHEN anulada = 0 AND desglosado = 1 AND es_base = 1
                                        THEN gravado_10 END), 0),
            @c_iva10  = ISNULL(SUM(CASE WHEN anulada = 0 AND desglosado = 1 AND es_base = 1
                                        THEN iva_10 END), 0),
            @c_grav5  = ISNULL(SUM(CASE WHEN anulada = 0 AND desglosado = 1 AND es_base = 1
                                        THEN gravado_5 END), 0),
            @c_iva5   = ISNULL(SUM(CASE WHEN anulada = 0 AND desglosado = 1 AND es_base = 1
                                        THEN iva_5 END), 0),
            @c_exento = ISNULL(SUM(CASE WHEN anulada = 0 AND es_base = 1
                                        THEN exento END), 0),
            @c_sin_desglosar = ISNULL(SUM(CASE WHEN anulada = 0 AND desglosado = 0 AND es_base = 1
                                               THEN iva_declarado END), 0),
            @c_docs   = COUNT(*),
            @c_anul   = SUM(CAST(anulada AS INT)),
            @c_faltan = SUM(CASE WHEN anulada = 0 AND desglosado = 0 THEN 1 ELSE 0 END),
            @c_otra_moneda = SUM(CASE WHEN anulada = 0 AND es_base = 0 THEN 1 ELSE 0 END)
      FROM  c;

    DECLARE @debito  DECIMAL(18,4) = @v_iva10 + @v_iva5;
    DECLARE @credito DECIMAL(18,4) = @c_iva10 + @c_iva5;

    SELECT  periodo_desde = @desde,
            periodo_hasta = @hasta,

            /* ventas */
            ventas_documentos  = @v_docs,
            ventas_anuladas    = @v_anul,
            ventas_gravado_10  = @v_grav10,
            ventas_iva_10      = @v_iva10,
            ventas_gravado_5   = @v_grav5,
            ventas_iva_5       = @v_iva5,
            ventas_exento      = @v_exento,
            ventas_otras_tasas = @v_otras,
            debito_fiscal      = @debito,

            /* compras */
            compras_documentos = @c_docs,
            compras_anuladas   = @c_anul,
            compras_gravado_10 = @c_grav10,
            compras_iva_10     = @c_iva10,
            compras_gravado_5  = @c_grav5,
            compras_iva_5      = @c_iva5,
            compras_exento     = @c_exento,
            credito_fiscal     = @credito,

            /* el resultado, y lo que le falta para ser confiable */
            resultado_del_periodo = @debito - @credito,

            credito_sin_desglosar  = @c_sin_desglosar,
            facturas_sin_desglosar = @c_faltan,
            compras_en_otra_moneda = @c_otra_moneda,

            /* Cuanto podria cambiar el resultado cuando se desglose lo que
               falta. No es una estimacion del reparto por tasa: es el IVA
               que ya existe en esas facturas y todavia no se puede llevar
               separado. */
            resultado_si_se_desglosa_todo = @debito - @credito - @c_sin_desglosar,

            esta_completa = CASE WHEN @c_faltan = 0 AND @c_otra_moneda = 0
                                 THEN 1 ELSE 0 END;
END;
GO


/* ###########################################################################
   LOTE 4  -  LA ENTRADA DE MENU

   Modulo nuevo "Contabilidad", con un submodulo: "Libros Fiscales". Una sola
   pantalla con tres pestanas -ventas, compras y liquidacion- y no tres
   entradas: los tres se miran del mismo periodo y uno al lado del otro.

   El modulo se crea ahora porque es donde va a vivir el resto de la
   contabilidad cuando este el plan de cuentas.

   Idempotente: se puede correr dos veces sin duplicar nada.
   ########################################################################### */
DECLARE @codmod INT;

SELECT @codmod = codmod FROM dbo.Modulos WHERE nommod = 'Contabilidad';

IF @codmod IS NULL
BEGIN
    INSERT INTO dbo.Modulos (nommod) VALUES ('Contabilidad');
    SET @codmod = SCOPE_IDENTITY();
    PRINT 'Modulo Contabilidad creado, codmod ' + CAST(@codmod AS varchar(10));
END
ELSE
    PRINT 'El modulo Contabilidad ya existia, codmod ' + CAST(@codmod AS varchar(10));

DECLARE @codsubmod INT;

SELECT @codsubmod = codsubmod FROM dbo.Submodulos
 WHERE url_menu = '../libros_fiscales/';

IF @codsubmod IS NULL
BEGIN
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, url_menu)
    VALUES (@codmod, 'Libros Fiscales', '../libros_fiscales/');
    SET @codsubmod = SCOPE_IDENTITY();
    PRINT 'Submodulo Libros Fiscales creado, codsubmod ' + CAST(@codsubmod AS varchar(10));
END
ELSE
    PRINT 'El submodulo ya existia, codsubmod ' + CAST(@codsubmod AS varchar(10));

/* Los permisos del Administrador. Sin esto la pantalla existe y NO APARECE en
   el menu: la consulta del menu exige un permiso con estado 'SI' y codper = 1.
   Es lo que le pasa hoy a "Motivos de Ajuste". */
IF COLUMNPROPERTY(OBJECT_ID('dbo.PermisosRoles'), 'codperrol', 'IsIdentity') = 1
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT 1, @codsubmod, p.codper, 'SI'
      FROM (VALUES (1), (2), (3), (4)) AS p(codper)
     WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles x
                        WHERE x.codrol = 1 AND x.codsubmod = @codsubmod AND x.codper = p.codper);
    PRINT 'permisos agregados al Administrador: ' + CAST(@@ROWCOUNT AS varchar(10));
END
ELSE
    PRINT 'OJO: dbo.PermisosRoles.codperrol no es IDENTITY. Avisame y lo adapto.';
GO


/* ###########################################################################
   LOTE 5  -  MIRAR: los tres procedimientos contra los datos de hoy

   Con el periodo abierto de par en par, para que entre todo lo que hay.
   ########################################################################### */
EXEC dbo.liquidacion_iva @desde = '2000-01-01', @hasta = '2100-12-31';
GO

SELECT  pantalla_en_el_menu = CASE WHEN EXISTS (
            SELECT 1 FROM dbo.Submodulos s
              JOIN dbo.PermisosRoles pr ON pr.codsubmod = s.codsubmod
             WHERE s.url_menu = '../libros_fiscales/'
               AND pr.codper = 1 AND pr.estado = 'SI') THEN 'ok' ELSE 'FALTA' END,
        sp_ventas     = CASE WHEN OBJECT_ID('dbo.buscar_libro_ventas')  IS NULL THEN 'FALTA' ELSE 'ok' END,
        sp_compras    = CASE WHEN OBJECT_ID('dbo.buscar_libro_compras') IS NULL THEN 'FALTA' ELSE 'ok' END,
        sp_liquidacion = CASE WHEN OBJECT_ID('dbo.liquidacion_iva')     IS NULL THEN 'FALTA' ELSE 'ok' END;
GO
