/* ===========================================================================
   LOS TRES PUNTOS DE LA BASE FISCAL
   Medido el 2026-11-01 sobre C:\xampp\htdocs\Veterinaria2

   Esto NO es el modulo de contabilidad. Es lo que hay que tener bien ANTES,
   porque los libros y la liquidacion de IVA se arman con estos datos, y
   arreglarlo despues de tener seis meses de movimientos cuesta mucho mas.

   PUNTO 1 - el IVA no esta separado por tasa
   PUNTO 2 - el documento del cliente es un campo generico
   PUNTO 3 - los tipos de impuesto estan sucios

   COMO CORRERLO: lote por lote, mirando el resultado de cada uno. Los lotes
   que empiezan con "MIRAR" no cambian nada.

   NOTA SOBRE LAS PRECISIONES: las columnas nuevas van decimal(18,4), que es
   el criterio que ya usa el sistema para importes (costo_promedio guarda 4
   decimales). El guarani no tiene centimos, pero las bases gravadas de una
   factura en dolares si los necesitan.
   =========================================================================== */


/* ###########################################################################
   PUNTO 3 - LIMPIAR LOS TIPOS DE IMPUESTO
   Va primero porque es el mas simple y porque los otros dos lo usan.

   Lo que hay hoy en dbo.tipo_impuesto:

     codigo 1   'iva'     10.00  -> lo usan los 29 productos
     codigo 3   'IVA2'     5.00  -> 0 productos
     codigo 34  'EXENTA'    0.00 -> 0 productos
     codigo 32  'oio'      44.00 -> 0 productos, Y ESTA VIVA
     codigo 5..29 'kkkkk'   5.00 -> 0 productos, ya dadas de baja (24 filas)

   'iva' e 'IVA2' son las dos tasas reales de Paraguay, con nombres que no
   dicen nada. 'oio' al 44% es basura que quedo viva: si alguien la elige sin
   mirar, factura con 44% de IVA.
   ########################################################################### */

/* --- LOTE 1  -  MIRAR, no cambia nada ------------------------------------ */
SELECT  ti.codigo_impuesto, ti.nombre_impuesto, ti.porcentaje_impuesto,
        ti.codesta, ti.fecha_baja,
        productos_que_lo_usan = (SELECT COUNT(*) FROM dbo.productos p
                                  WHERE p.codigo_impuesto = ti.codigo_impuesto)
  FROM  dbo.tipo_impuesto ti
 ORDER BY ti.codigo_impuesto;
GO

/* --- LOTE 2  -  PONERLES EL NOMBRE QUE TIENEN ---------------------------- */
BEGIN TRANSACTION;

    UPDATE dbo.tipo_impuesto SET nombre_impuesto = 'IVA 10%'
     WHERE codigo_impuesto = 1 AND porcentaje_impuesto = 10.00;
    PRINT 'IVA 10%: ' + CAST(@@ROWCOUNT AS varchar(10)) + ' fila(s)';

    UPDATE dbo.tipo_impuesto SET nombre_impuesto = 'IVA 5%'
     WHERE codigo_impuesto = 3 AND porcentaje_impuesto = 5.00;
    PRINT 'IVA 5%: '  + CAST(@@ROWCOUNT AS varchar(10)) + ' fila(s)';

    UPDATE dbo.tipo_impuesto SET nombre_impuesto = 'EXENTA 0%'
     WHERE codigo_impuesto = 34 AND porcentaje_impuesto = 0.00;
    PRINT 'EXENTA 0%: ' + CAST(@@ROWCOUNT AS varchar(10)) + ' fila(s)';

    /* El WHERE pide porcentaje_impuesto adems del codigo: si alguien alguna
       vez cambio las tasas, este lote no renombra nada en vez de ponerle
       "IVA 10%" a una fila que no es del 10%. */
COMMIT;
GO

/* --- LOTE 3  -  DAR DE BAJA LA BASURA VIVA ------------------------------- */
BEGIN TRANSACTION;

    /* 'oio' al 44%. Baja logica, no DELETE: si alguna venta vieja se hizo con
       ella -hoy no, son 0 productos, pero el dato podria estar en
       Ventas_Detalle.porcentaje_impuesto- el nombre tiene que seguir
       existiendo para poder leer esa venta. */
    UPDATE dbo.tipo_impuesto
       SET fecha_baja = SYSDATETIME()
     WHERE fecha_baja IS NULL
       AND codigo_impuesto NOT IN (1, 3, 34)
       AND NOT EXISTS (SELECT 1 FROM dbo.productos p
                        WHERE p.codigo_impuesto = dbo.tipo_impuesto.codigo_impuesto);

    PRINT 'tipos de impuesto dados de baja: ' + CAST(@@ROWCOUNT AS varchar(10));

COMMIT;
GO

/* --- LOTE 4  -  COMPROBAR ------------------------------------------------ */
SELECT  codigo_impuesto, nombre_impuesto, porcentaje_impuesto
  FROM  dbo.tipo_impuesto
 WHERE  fecha_baja IS NULL
 ORDER BY porcentaje_impuesto DESC;
/* Tiene que quedar exactamente: IVA 10%, IVA 5%, EXENTA 0%. */
GO



/* ###########################################################################
   PUNTO 1 - EL IVA SEPARADO POR TASA

   Lo que hace falta para el libro de ventas y para el Formulario 120 es, por
   comprobante: gravado al 10% y su IVA, gravado al 5% y su IVA, y exento.

   LA BUENA NOTICIA: del lado de VENTAS el dato ya esta.
   dbo.Ventas_Detalle guarda porcentaje_impuesto, total_linea e iva_linea POR
   LINEA, y dbo.Notas_Venta_Detalle tambien. O sea que el desglose se puede
   armar de lo que ya hay, incluidas las 12 ventas y las notas ya emitidas.

   POR ESO ESTO NO AGREGA COLUMNAS A Ventas. Denormalizar el desglose en la
   cabecera obligaria a: alterar la tabla, reescribir GuardarVenta y
   GuardarNotaVenta -que son delicados; GuardarVenta tiene @pagos en la
   posicion 8 y moverlo rompe el punto de venta-, rellenar lo viejo, y
   despues mantener los dos lados sincronizados para siempre. Una vista da lo
   mismo, siempre coherente, sin migracion y sin tocar ningun procedimiento.

   LA VISTA SUMA iva_linea, NO LO RECALCULA. Es a proposito: lo que tiene que
   decir el libro es lo que REALMENTE se cobro en ese comprobante. Si se
   recalculara, el redondeo podria dar un guarani distinto al del papel que
   firmo el cliente.

   LO QUE SI FALTA, Y NO SE PUEDE RECONSTRUIR: las facturas de proveedor. NO
   existe Facturas_Proveedor_Detalle -lo verifique: estan
   Facturas_Proveedor, _Compra y _Recepcion, ninguna de lineas-, asi que la
   factura guarda un total_iva solo y no hay de donde sacar el desglose. Eso
   necesita columnas nuevas (lote 7) y que el formulario las pida.
   ########################################################################### */

/* --- LOTE 5  -  MIRAR: que clases de nota hay --------------------------- */
SELECT DISTINCT clase, motivo, COUNT(*) AS cuantas
  FROM dbo.Notas_Venta
 GROUP BY clase, motivo;
/* La vista del lote 6 asume que una nota de CREDITO resta y una de DEBITO
   suma. Si aca aparece otro valor de 'clase', avisame antes de usar la vista
   para un libro de verdad. */
GO

/* --- LOTE 6  -  LA VISTA DEL LIBRO DE VENTAS ---------------------------- */
CREATE OR ALTER VIEW dbo.vw_libro_ventas AS

    /* Las ventas */
    SELECT  tipo_documento   = 'FACTURA',
            codigo           = v.codigo_venta,
            numero           = v.numero_venta,
            fecha            = CAST(v.fecha AS date),
            codclie          = v.codclie,
            signo            = 1,
            gravado_10       = ISNULL(SUM(CASE WHEN d.porcentaje_impuesto = 10 THEN d.total_linea - d.iva_linea END), 0),
            iva_10           = ISNULL(SUM(CASE WHEN d.porcentaje_impuesto = 10 THEN d.iva_linea END), 0),
            gravado_5        = ISNULL(SUM(CASE WHEN d.porcentaje_impuesto = 5  THEN d.total_linea - d.iva_linea END), 0),
            iva_5            = ISNULL(SUM(CASE WHEN d.porcentaje_impuesto = 5  THEN d.iva_linea END), 0),
            exento           = ISNULL(SUM(CASE WHEN d.porcentaje_impuesto = 0  THEN d.total_linea END), 0),
            otras_tasas      = ISNULL(SUM(CASE WHEN d.porcentaje_impuesto NOT IN (0, 5, 10) THEN d.total_linea END), 0),
            total            = v.total,
            anulada          = CASE WHEN v.fecha_baja IS NULL THEN 0 ELSE 1 END
      FROM  dbo.Ventas v
      LEFT JOIN dbo.Ventas_Detalle d ON d.codigo_venta = v.codigo_venta
     GROUP BY v.codigo_venta, v.numero_venta, v.fecha, v.codclie, v.total, v.fecha_baja

    UNION ALL

    /* Las notas de credito y de debito */
    SELECT  tipo_documento   = 'NOTA_' + n.clase,
            codigo           = n.codigo_nota,
            numero           = n.numero_nota,
            fecha            = CAST(n.fecha AS date),
            codclie          = n.codclie,
            signo            = CASE WHEN UPPER(n.clase) LIKE 'CREDITO%' THEN -1 ELSE 1 END,
            gravado_10       = ISNULL(SUM(CASE WHEN nd.porcentaje_impuesto = 10 THEN nd.total_linea - nd.iva_linea END), 0),
            iva_10           = ISNULL(SUM(CASE WHEN nd.porcentaje_impuesto = 10 THEN nd.iva_linea END), 0),
            gravado_5        = ISNULL(SUM(CASE WHEN nd.porcentaje_impuesto = 5  THEN nd.total_linea - nd.iva_linea END), 0),
            iva_5            = ISNULL(SUM(CASE WHEN nd.porcentaje_impuesto = 5  THEN nd.iva_linea END), 0),
            exento           = ISNULL(SUM(CASE WHEN nd.porcentaje_impuesto = 0  THEN nd.total_linea END), 0),
            otras_tasas      = ISNULL(SUM(CASE WHEN nd.porcentaje_impuesto NOT IN (0, 5, 10) THEN nd.total_linea END), 0),
            total            = n.total,
            anulada          = CASE WHEN n.fecha_baja IS NULL THEN 0 ELSE 1 END
      FROM  dbo.Notas_Venta n
      LEFT JOIN dbo.Notas_Venta_Detalle nd ON nd.codigo_nota = n.codigo_nota
     GROUP BY n.codigo_nota, n.numero_nota, n.fecha, n.codclie, n.total, n.fecha_baja, n.clase;
GO

/* LAS ANULADAS SALEN EN LA VISTA, con su flag y con sus importes.
   No se esconden a proposito: el numero se uso, y un libro que saltea
   numeros no cuadra. El informe las suma o no segun corresponda, con
   WHERE anulada = 0.

   'otras_tasas' existe para que nada quede afuera en silencio: si aparece
   con algo distinto de cero, hay lineas con una tasa que no es 0, 5 ni 10 y
   hay que mirarlas antes de declarar. */

/* --- LOTE 7  -  COMPROBAR QUE LA VISTA CUADRA CON LAS CABECERAS --------- */
SELECT  v.codigo_venta, v.numero_venta,
        iva_en_la_cabecera = v.total_iva,
        iva_en_la_vista    = lv.iva_10 + lv.iva_5,
        diferencia         = v.total_iva - (lv.iva_10 + lv.iva_5),
        exento_cabecera    = v.total_exento,
        exento_vista       = lv.exento,
        total_cabecera     = v.total,
        total_vista        = lv.gravado_10 + lv.iva_10 + lv.gravado_5 + lv.iva_5 + lv.exento + lv.otras_tasas
  FROM  dbo.Ventas v
  JOIN  dbo.vw_libro_ventas lv ON lv.codigo = v.codigo_venta AND lv.tipo_documento = 'FACTURA'
 WHERE  v.total_iva <> (lv.iva_10 + lv.iva_5)
    OR  v.total_exento <> lv.exento;
/* TIENE QUE DAR CERO FILAS. Si da alguna, el desglose no cuadra con lo que
   quedo grabado en la cabecera y hay que mirar esa venta antes de usar la
   vista para declarar. Avisame y la miro. */
GO

/* --- LOTE 8  -  EL DESGLOSE EN LAS FACTURAS DE PROVEEDOR --------------- */
/* Esto SI necesita columnas nuevas: no hay tabla de lineas de donde sacarlo.

   Van NULL-ables a proposito. NULL no significa cero: significa "esta
   factura no esta desglosada", que es la verdad de las que ya estan
   cargadas. Poner cero seria afirmar que no tenian IVA al 10%. */
IF COL_LENGTH('dbo.Facturas_Proveedor', 'gravado_10') IS NULL
    ALTER TABLE dbo.Facturas_Proveedor ADD gravado_10 decimal(18,4) NULL;
GO
IF COL_LENGTH('dbo.Facturas_Proveedor', 'iva_10') IS NULL
    ALTER TABLE dbo.Facturas_Proveedor ADD iva_10 decimal(18,4) NULL;
GO
IF COL_LENGTH('dbo.Facturas_Proveedor', 'gravado_5') IS NULL
    ALTER TABLE dbo.Facturas_Proveedor ADD gravado_5 decimal(18,4) NULL;
GO
IF COL_LENGTH('dbo.Facturas_Proveedor', 'iva_5') IS NULL
    ALTER TABLE dbo.Facturas_Proveedor ADD iva_5 decimal(18,4) NULL;
GO

/* --- LOTE 9  -  LA VISTA DEL LIBRO DE COMPRAS -------------------------- */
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
               factura puede estar en dolares, y DOS de las cinco que hay lo
               estan (moneda 1012 = USD). Sumar dolares con guaranies da un
               numero sin sentido, y la vista no los convierte a proposito:
               el tipo de cambio que corresponde para el libro es el del dia
               de la factura, y eso sale de dbo.Cotizaciones mas una regla
               que tiene que confirmar el contador. Mientras eso no este
               decidido, la vista muestra la moneda para que nadie sume de
               mas.

               SIN ESTA COLUMNA no se pueden crear buscar_libro_compras ni
               liquidacion_iva: fallan con "Msg 207: El nombre de columna
               'codigo_tipo_de_monedas' no es valido". Paso el 2026-11-05. */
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

/* --- LOTE 10  -  CUANTAS FACTURAS QUEDAN SIN DESGLOSAR ----------------- */
SELECT  desglosado, cuantas = COUNT(*)
  FROM  dbo.vw_libro_compras
 GROUP BY desglosado;
GO



/* ###########################################################################
   PUNTO 2 - EL DOCUMENTO DEL CLIENTE

   Hoy dbo.Clientes tiene un solo campo: documento varchar. No distingue RUC
   de cedula, no tiene digito verificador, no tiene razon social aparte del
   nombre, ni la condicion del cliente frente al IVA.

   MIGRAR ES BARATO AHORA: son 8 clientes. 3 tienen solo digitos (largo 3 a
   7: son cedulas) y 5 estan vacios. Dentro de un ano con mil clientes esto
   es otra conversacion.

   El modelo lo da la casa: dbo.Proveedores ya guarda su 'ruc' en una columna
   propia. Se usa el mismo nombre.
   ########################################################################### */

/* --- LOTE 11  -  LAS COLUMNAS ------------------------------------------ */
IF COL_LENGTH('dbo.Clientes', 'tipo_documento') IS NULL
    ALTER TABLE dbo.Clientes ADD tipo_documento varchar(10) NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'ruc') IS NULL
    ALTER TABLE dbo.Clientes ADD ruc varchar(20) NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'dv') IS NULL
    ALTER TABLE dbo.Clientes ADD dv tinyint NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'razon_social') IS NULL
    ALTER TABLE dbo.Clientes ADD razon_social varchar(200) NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'condicion_iva') IS NULL
    ALTER TABLE dbo.Clientes ADD condicion_iva varchar(20) NULL;
GO

/* NO SE TOCA LA COLUMNA documento. Queda como estaba, con sus 3 valores: es
   el respaldo de la migracion. Borrarla el dia que las nuevas esten
   completas y revisadas, no hoy. */

/* --- LOTE 12  -  LA FUNCION DEL DIGITO VERIFICADOR -------------------- */
/* Modulo 11 de la DNIT: se multiplica cada digito por un factor de 2 a 11
   empezando por la DERECHA, se suman los productos, y el resto de dividir
   por 11 da el digito: si el resto es mayor que 1 el DV es 11 menos el
   resto, y si es 0 o 1 el DV es 0.

   Los RUC viejos que terminan en letra reemplazan esa letra por su codigo
   ASCII antes de calcular. Esta funcion lo hace.

   SI ALGUN RUC REAL TUYO DA DISTINTO, AVISAME: la regla es de la DNIT y la
   funcion se ajusta en un minuto. Es mejor eso que una validacion que
   rechaza clientes buenos. */
CREATE OR ALTER FUNCTION dbo.DigitoVerificadorRUC (@base varchar(20))
RETURNS tinyint
AS
BEGIN
    DECLARE @limpio varchar(60) = '';
    DECLARE @i int = 1, @ch char(1);

    /* Letras -> codigo ASCII. Lo demas que no sea digito se descarta
       (puntos y guiones de la escritura habitual). */
    WHILE @i <= LEN(@base)
    BEGIN
        SET @ch = SUBSTRING(@base, @i, 1);
        IF @ch LIKE '[0-9]'               SET @limpio = @limpio + @ch;
        ELSE IF UPPER(@ch) LIKE '[A-Z]'   SET @limpio = @limpio + CAST(ASCII(UPPER(@ch)) AS varchar(3));
        SET @i = @i + 1;
    END

    IF LEN(@limpio) = 0 RETURN NULL;

    DECLARE @suma int = 0, @factor int = 2;
    SET @i = LEN(@limpio);

    WHILE @i >= 1
    BEGIN
        SET @suma  = @suma + CAST(SUBSTRING(@limpio, @i, 1) AS int) * @factor;
        SET @factor = @factor + 1;
        IF @factor > 11 SET @factor = 2;
        SET @i = @i - 1;
    END

    DECLARE @resto int = @suma % 11;
    RETURN CASE WHEN @resto > 1 THEN 11 - @resto ELSE 0 END;
END
GO

/* --- LOTE 13  -  PROBAR LA FUNCION ANTES DE USARLA -------------------- */
/* Pone aca RUCs TUYOS de verdad -el de la veterinaria, el de dos
   proveedores- y compara con el digito que ya conoces. Si los tres dan
   bien, la funcion sirve. */
SELECT  p.nomprov,
        p.ruc,
        base_sin_dv  = CASE WHEN CHARINDEX('-', p.ruc) > 0
                            THEN LEFT(p.ruc, CHARINDEX('-', p.ruc) - 1) ELSE p.ruc END,
        dv_cargado   = CASE WHEN CHARINDEX('-', p.ruc) > 0
                            THEN SUBSTRING(p.ruc, CHARINDEX('-', p.ruc) + 1, 5) ELSE NULL END,
        dv_calculado = dbo.DigitoVerificadorRUC(
                            CASE WHEN CHARINDEX('-', p.ruc) > 0
                                 THEN LEFT(p.ruc, CHARINDEX('-', p.ruc) - 1) ELSE p.ruc END)
  FROM  dbo.Proveedores p
 WHERE  p.ruc IS NOT NULL AND LTRIM(RTRIM(p.ruc)) <> '';
GO

/* --- LOTE 14  -  MIGRAR LOS 8 CLIENTES QUE HAY ------------------------ */
BEGIN TRANSACTION;

    /* Solo digitos y de 3 a 8 de largo: es una cedula. No se le inventa un
       digito verificador, porque la cedula no lo tiene. */
    UPDATE dbo.Clientes
       SET tipo_documento = 'CI',
           ruc            = LTRIM(RTRIM(documento))
     WHERE tipo_documento IS NULL
       AND documento IS NOT NULL
       AND LTRIM(RTRIM(documento)) <> ''
       AND LTRIM(RTRIM(documento)) NOT LIKE '%[^0-9]%'
       AND LEN(LTRIM(RTRIM(documento))) BETWEEN 3 AND 8;
    PRINT 'clientes migrados como cedula: ' + CAST(@@ROWCOUNT AS varchar(10));

    /* Con guion: se parte en base y DV, y se marca como RUC. Hoy no hay
       ninguno asi, pero el lote queda para cuando se carguen. */
    UPDATE dbo.Clientes
       SET tipo_documento = 'RUC',
           ruc            = LTRIM(RTRIM(LEFT(documento, CHARINDEX('-', documento) - 1))),
           dv             = TRY_CAST(LTRIM(RTRIM(SUBSTRING(documento, CHARINDEX('-', documento) + 1, 5))) AS tinyint)
     WHERE tipo_documento IS NULL
       AND documento LIKE '%[-]%';
    PRINT 'clientes migrados como RUC: ' + CAST(@@ROWCOUNT AS varchar(10));

    /* Vacios: se marcan explicitamente, para distinguir "no tiene documento"
       de "falta migrar". No es lo mismo y el libro lo nota. */
    UPDATE dbo.Clientes
       SET tipo_documento = 'SIN'
     WHERE tipo_documento IS NULL
       AND (documento IS NULL OR LTRIM(RTRIM(documento)) = '');
    PRINT 'clientes sin documento: ' + CAST(@@ROWCOUNT AS varchar(10));

    /* La razon social arranca igual al nombre: es lo unico que se sabe. Para
       una persona fisica es correcto; para una empresa habra que corregirlo
       a mano, y por eso no se inventa nada mas. */
    UPDATE dbo.Clientes
       SET razon_social = nomclie
     WHERE razon_social IS NULL;
    PRINT 'razon social copiada del nombre: ' + CAST(@@ROWCOUNT AS varchar(10));

COMMIT;
GO

/* --- LOTE 15  -  COMPROBAR LA MIGRACION ------------------------------- */
SELECT  tipo_documento, cuantos = COUNT(*),
        con_ruc = SUM(CASE WHEN ruc IS NOT NULL THEN 1 ELSE 0 END),
        con_dv  = SUM(CASE WHEN dv  IS NOT NULL THEN 1 ELSE 0 END)
  FROM  dbo.Clientes
 GROUP BY tipo_documento;

/* Y los que quedaron sin clasificar: tiene que dar cero filas. */
SELECT codclie, nomclie, documento
  FROM dbo.Clientes
 WHERE tipo_documento IS NULL;
GO


/* ===========================================================================
   LO QUE QUEDA DEL LADO DEL SISTEMA, DESPUES DE CORRER ESTO

   1. El formulario de Clientes tiene que pedir tipo de documento, RUC, DV,
      razon social y condicion frente al IVA, y validar el DV. Eso lo hago yo
      en PHP y JS en cuanto el script este corrido, y lo pruebo en la
      pantalla.

   2. El formulario de Facturas de Proveedor tiene que pedir el desglose por
      tasa, y avisar si no suma el IVA total. Lo mismo.

   3. Las 29 fichas de producto estan TODAS en IVA 10%. Si alguno va al 5% o
      exento -medicamentos, segun lo que diga tu contador- hay que
      cambiarselo, y eso es decision suya, no mia.

   4. La condicion del cliente ('CONTRIBUYENTE' / 'NO_CONTRIBUYENTE' /
      'EXTERIOR') la decide tu contador. Si para la veterinaria alcanza con
      dos valores, mejor dos.
   =========================================================================== */
