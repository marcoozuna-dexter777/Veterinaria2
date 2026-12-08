/* ===========================================================================
   ARREGLO: LA VISTA DEL LIBRO DE COMPRAS LE FALTABA LA MONEDA

   Que paso, medido el 2026-11-05 sobre tu base:

   dbo.vw_libro_compras existe, pero SIN la columna codigo_tipo_de_monedas.
   Sus columnas son: codigo, numero, fecha, codprov, gravado_10, iva_10,
   gravado_5, iva_5, exento, iva_declarado, total, desglosado, descuadre,
   anulada.

   Esa columna la agregue a base_fiscal_tres_puntos.sql DESPUES de que vos
   corrieras el archivo, asi que la vista quedo con la version anterior. Por
   eso buscar_libro_compras y liquidacion_iva -que la usan para saber que
   factura esta en guaranies y cual no- no se pudieron crear:

       Msg 207: El nombre de columna 'codigo_tipo_de_monedas' no es valido.

   Y como liquidacion_iva no llego a crearse, el lote 5 tampoco pudo
   ejecutarla: "No se encontro el procedimiento almacenado".

   ERROR MIO Y VALE ANOTARLO: cuando verifique aquel script comprobe que la
   vista EXISTIA, no que tuviera las columnas que tenia que tener. Existir y
   estar bien no son lo mismo. Por eso el lote 1 de aca revisa las columnas
   ANTES de crear nada, y el lote 4 lo vuelve a revisar al final.

   LO QUE SI QUEDO BIEN y este script no toca:
     - buscar_libro_ventas
     - el modulo Contabilidad (codmod 9)
     - el submodulo Libros Fiscales (codsubmod 1048) y sus 4 permisos
   =========================================================================== */


/* ###########################################################################
   LOTE 1  -  MIRAR: como esta la vista hoy
   No cambia nada. Tiene que decir FALTA en la columna de la moneda.
   ########################################################################### */
SELECT  vista_existe = CASE WHEN OBJECT_ID('dbo.vw_libro_compras') IS NULL
                            THEN 'FALTA' ELSE 'ok' END,
        columna_moneda = CASE WHEN EXISTS (
            SELECT 1 FROM sys.columns
             WHERE object_id = OBJECT_ID('dbo.vw_libro_compras')
               AND name = 'codigo_tipo_de_monedas') THEN 'ok' ELSE 'FALTA' END,
        sp_ventas  = CASE WHEN OBJECT_ID('dbo.buscar_libro_ventas')  IS NULL THEN 'FALTA' ELSE 'ok' END,
        sp_compras = CASE WHEN OBJECT_ID('dbo.buscar_libro_compras') IS NULL THEN 'FALTA' ELSE 'ok' END,
        sp_liquid  = CASE WHEN OBJECT_ID('dbo.liquidacion_iva')      IS NULL THEN 'FALTA' ELSE 'ok' END;
GO


/* ###########################################################################
   LOTE 2  -  LA VISTA, AHORA CON LA MONEDA

   Es la misma de antes mas una columna. No se toca nada mas.
   ########################################################################### */
CREATE OR ALTER VIEW dbo.vw_libro_compras AS
    SELECT  codigo        = f.codigo_factura,
            numero        = f.numero_factura,
            fecha         = CAST(f.fecha AS date),
            codprov       = f.codprov,
            gravado_10    = f.gravado_10,
            iva_10        = f.iva_10,
            gravado_5     = f.gravado_5,
            iva_5         = f.iva_5,
            exento        = f.total_exento,
            iva_declarado = f.total_iva,
            total         = f.total,

            /* LA MONEDA SALE EN LA VISTA Y NO SE CONVIERTE.

               dbo.Facturas_Proveedor tiene codigo_tipo_de_monedas: una
               factura puede estar en dolares, y de hecho DOS de las cinco
               que hay lo estan (moneda 1012 = USD).

               Sumar dolares con guaranies da un numero sin sentido, y la
               vista no los convierte a proposito: el tipo de cambio que
               corresponde para el libro es el del dia de la factura, y eso
               sale de dbo.Cotizaciones mas una regla que tiene que confirmar
               el contador. Mientras eso no este decidido, la vista muestra la
               moneda para que nadie sume de mas. */
            codigo_tipo_de_monedas = f.codigo_tipo_de_monedas,

            /* 1 = tiene el desglose cargado. 0 = solo se sabe el IVA total, y
               esa factura no se puede llevar al Formulario 120 separada por
               tasa: hay que abrirla y completarla a mano. */
            desglosado    = CASE WHEN f.iva_10 IS NOT NULL OR f.iva_5 IS NOT NULL
                                 THEN 1 ELSE 0 END,

            /* Para cazar las que se carguen mal: el desglose tiene que sumar
               el IVA que declara la cabecera. */
            descuadre     = CASE WHEN f.iva_10 IS NULL AND f.iva_5 IS NULL THEN NULL
                                 ELSE f.total_iva - (ISNULL(f.iva_10,0) + ISNULL(f.iva_5,0)) END,

            anulada       = CASE WHEN f.fecha_baja IS NULL THEN 0 ELSE 1 END
      FROM  dbo.Facturas_Proveedor f;
GO


/* ###########################################################################
   LOTE 3  -  LA COMPROBACION QUE FALTABA

   Antes de volver a crear los procedimientos se revisa que la vista tenga la
   columna. Si no la tiene, se corta ACA con un mensaje claro, en vez de
   dejar que los dos CREATE fallen con "Msg 207" como la vez pasada.
   ########################################################################### */
IF NOT EXISTS (SELECT 1 FROM sys.columns
                WHERE object_id = OBJECT_ID('dbo.vw_libro_compras')
                  AND name = 'codigo_tipo_de_monedas')
BEGIN
    THROW 50001, N'La vista vw_libro_compras sigue sin la columna codigo_tipo_de_monedas. El lote 2 no se aplico: corrrelo de nuevo antes de seguir.', 1;
END
ELSE
    PRINT 'La vista tiene la columna de la moneda. Se puede seguir.';
GO


/* ###########################################################################
   LOTE 4  -  EL LIBRO DE COMPRAS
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
               castellano. El orden importa: una factura anulada en dolares y
               sin desglosar tiene tres motivos, y el que hay que mostrar es
               el primero que la saca del libro. */
            motivo_no_computa =
                CASE WHEN c.anulada = 1    THEN 'Anulada'
                     WHEN c.es_base = 0    THEN 'En ' + ISNULL(c.moneda, 'otra moneda')
                                                + ': falta decidir la cotizacion'
                     WHEN c.desglosado = 0 THEN 'Sin desglosar por tasa'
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

            descuadradas = SUM(CASE WHEN c.descuadre IS NOT NULL AND ABS(c.descuadre) > 1
                                    THEN 1 ELSE 0 END),

            sin_ruc = SUM(CASE WHEN p.ruc IS NULL OR LTRIM(RTRIM(p.ruc)) = ''
                               THEN 1 ELSE 0 END)
      FROM  c
      LEFT JOIN dbo.Proveedores p ON p.codprov = c.codprov;
END;
GO


/* ###########################################################################
   LOTE 5  -  LA LIQUIDACION DE IVA

   Debito fiscal (ventas) menos credito fiscal (compras). Devuelve UNA fila
   con todo, mas las columnas que dicen que le falta para estar completa.

   ESTO NO ES UNA DECLARACION. Es la base para armarla, y hay dos cosas que
   el sistema no sabe y el contador si: la proporcionalidad del credito
   fiscal cuando hay ventas exentas, y los saldos a favor de periodos
   anteriores. Por eso el resultado se llama 'resultado_del_periodo' y no
   'a pagar'.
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

            ventas_documentos  = @v_docs,
            ventas_anuladas    = @v_anul,
            ventas_gravado_10  = @v_grav10,
            ventas_iva_10      = @v_iva10,
            ventas_gravado_5   = @v_grav5,
            ventas_iva_5       = @v_iva5,
            ventas_exento      = @v_exento,
            ventas_otras_tasas = @v_otras,
            debito_fiscal      = @debito,

            compras_documentos = @c_docs,
            compras_anuladas   = @c_anul,
            compras_gravado_10 = @c_grav10,
            compras_iva_10     = @c_iva10,
            compras_gravado_5  = @c_grav5,
            compras_iva_5      = @c_iva5,
            compras_exento     = @c_exento,
            credito_fiscal     = @credito,

            resultado_del_periodo = @debito - @credito,

            credito_sin_desglosar  = @c_sin_desglosar,
            facturas_sin_desglosar = @c_faltan,
            compras_en_otra_moneda = @c_otra_moneda,

            /* Cuanto podria cambiar el resultado cuando se desglose lo que
               falta. No es una estimacion del reparto por tasa: es el IVA que
               ya existe en esas facturas y todavia no se puede llevar
               separado. */
            resultado_si_se_desglosa_todo = @debito - @credito - @c_sin_desglosar,

            esta_completa = CASE WHEN @c_faltan = 0 AND @c_otra_moneda = 0
                                 THEN 1 ELSE 0 END;
END;
GO


/* ###########################################################################
   LOTE 6  -  COMPROBAR: los tres tienen que decir ok
   ########################################################################### */
SELECT  columna_moneda = CASE WHEN EXISTS (
            SELECT 1 FROM sys.columns
             WHERE object_id = OBJECT_ID('dbo.vw_libro_compras')
               AND name = 'codigo_tipo_de_monedas') THEN 'ok' ELSE 'FALTA' END,
        sp_ventas  = CASE WHEN OBJECT_ID('dbo.buscar_libro_ventas')  IS NULL THEN 'FALTA' ELSE 'ok' END,
        sp_compras = CASE WHEN OBJECT_ID('dbo.buscar_libro_compras') IS NULL THEN 'FALTA' ELSE 'ok' END,
        sp_liquid  = CASE WHEN OBJECT_ID('dbo.liquidacion_iva')      IS NULL THEN 'FALTA' ELSE 'ok' END,
        pantalla_en_el_menu = CASE WHEN EXISTS (
            SELECT 1 FROM dbo.Submodulos s
              JOIN dbo.PermisosRoles pr ON pr.codsubmod = s.codsubmod
             WHERE s.url_menu = '../libros_fiscales/'
               AND pr.codper = 1 AND pr.estado = 'SI') THEN 'ok' ELSE 'FALTA' END;
GO


/* ###########################################################################
   LOTE 7  -  LA LIQUIDACION CONTRA TUS DATOS, con el periodo abierto
   ########################################################################### */
EXEC dbo.liquidacion_iva @desde = '2000-01-01', @hasta = '2100-12-31';
GO
