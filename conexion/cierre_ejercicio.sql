/* ===========================================================================
   PUNTO 5: CIERRE DE EJERCICIO

   Cerrar es vaciar los grupos 4, 5 y 6 contra "Resultado del Ejercicio". Las
   cuentas de ingresos y gastos miden UN periodo: el 1 de enero tienen que
   arrancar en cero, o el ano que viene se estaria sumando lo del anterior.
   Las de los grupos 1, 2 y 3 NO se tocan: esas son saldos, no movimientos.

   ===========================================================================
   NO HAY ASIENTO DE APERTURA, Y ES A PROPOSITO
   ===========================================================================

   Muchos sistemas hacen un asiento de cierre que lleva todo a cero y otro de
   apertura que lo vuelve a cargar. Aca NO, porque el mayor y el balance
   calculan el saldo sumando TODOS los movimientos desde el principio: un
   asiento de apertura haria contar dos veces cada saldo patrimonial, y el
   balance del ano siguiente saldria al doble sin ningun error a la vista.

   Los saldos de los grupos 1, 2 y 3 siguen solos de un ejercicio al otro.

   ===========================================================================
   CERRAR NO BORRA NI EDITA NADA
   ===========================================================================

   El cierre es un asiento mas, de tipo CIERRE, que se ve en el Libro Diario
   como cualquier otro. Reabrir tampoco borra: hace el ASIENTO CONTRARIO,
   igual que una anulacion. Es lo que pide el articulo 77 de la Ley 1034/83 y
   es lo unico que permite entender despues que paso.

   ===========================================================================
   LO QUE PASA DESPUES EN EL BALANCE GENERAL
   ===========================================================================

   Cerrado el ejercicio, los grupos 4, 5 y 6 quedan en cero, asi que la linea
   "Resultado del ejercicio" del Balance General pasa a dar CERO y el importe
   aparece en el Patrimonio Neto, en la cuenta 3.3.01.002. No se cuenta dos
   veces: antes del cierre estaba calculado, despues esta asentado. El total
   del activo no se mueve.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.GuardarAsiento') IS NULL OR OBJECT_ID('dbo.AnularAsiento') IS NULL
BEGIN
    PRINT 'ERROR: faltan los asientos. Corre antes conexion/asientos.sql.';
    THROW 57000, 'Faltan los asientos. No se creo nada.', 1;
END
GO


/* ===========================================================================
   LOTE 1 - QUE DOCUMENTOS QUEDARON SIN ASENTAR

   Es una FUNCION DE TABLA y no una llamada a asientos_pendientes a
   proposito: esa es un procedimiento, y traerla con INSERT ... EXEC desde
   el control del cierre obligaria a anidar dos INSERT ... EXEC, cosa que
   SQL Server NO PERMITE. El cierre fallaria recien al apretar el boton.

   Aca solo interesa CUALES faltan, no por que; el "por que" lo sigue
   explicando asientos_pendientes en la pantalla de Asientos.
   =========================================================================== */
CREATE OR ALTER FUNCTION dbo.DocumentosSinAsiento()
RETURNS TABLE
AS
RETURN
    SELECT modulo = 'VENTA', codigo = v.codigo_venta, fecha = CAST(v.fecha AS DATE)
      FROM dbo.Ventas v
     WHERE v.fecha_baja IS NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                        WHERE a.origen_modulo = 'VENTA' AND a.origen_codigo = v.codigo_venta
                          AND a.anulado = 'NO')
    UNION ALL
    SELECT 'NOTA_VENTA', n.codigo_nota, CAST(n.fecha AS DATE)
      FROM dbo.Notas_Venta n
     WHERE n.fecha_baja IS NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                        WHERE a.origen_modulo = 'NOTA_VENTA' AND a.origen_codigo = n.codigo_nota
                          AND a.anulado = 'NO')
    UNION ALL
    SELECT 'FACTURA_PROVEEDOR', f.codigo_factura, CAST(f.fecha AS DATE)
      FROM dbo.Facturas_Proveedor f
     WHERE f.fecha_baja IS NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                        WHERE a.origen_modulo = 'FACTURA_PROVEEDOR' AND a.origen_codigo = f.codigo_factura
                          AND a.anulado = 'NO')
    UNION ALL
    SELECT 'PAGO_PROVEEDOR', p.codigo_pago, CAST(p.fecha AS DATE)
      FROM dbo.Pagos_Proveedor p
     WHERE p.fecha_baja IS NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                        WHERE a.origen_modulo = 'PAGO_PROVEEDOR' AND a.origen_codigo = p.codigo_pago
                          AND a.anulado = 'NO');
GO


/* ---------------------------------------------------------------------------
   Y LOS QUE SE ANULARON SIN HABERSE ASENTADO NUNCA

   Esos NO son un pendiente: un documento que se anulo antes de llegar a la
   contabilidad no tuvo ningun efecto contable, asi que no le corresponde
   ningun asiento, ni hoy ni nunca. Por eso la funcion de arriba los deja
   afuera: si no, bloquearian el cierre para siempre.

   Distinto es el documento que SI se asento y despues se anulo: ese tiene
   asiento vivo, no cae en la funcion de arriba, y lo que le corresponde es
   el contra-asiento.

   Se cuentan aparte para poder decir cuantos se ignoraron, en vez de que
   desaparezcan en silencio.
   --------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.DocumentosAnuladosSinAsiento()
RETURNS TABLE
AS
RETURN
    SELECT modulo = 'VENTA', codigo = v.codigo_venta, fecha = CAST(v.fecha AS DATE)
      FROM dbo.Ventas v
     WHERE v.fecha_baja IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                        WHERE a.origen_modulo = 'VENTA' AND a.origen_codigo = v.codigo_venta)
    UNION ALL
    SELECT 'NOTA_VENTA', n.codigo_nota, CAST(n.fecha AS DATE)
      FROM dbo.Notas_Venta n
     WHERE n.fecha_baja IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                        WHERE a.origen_modulo = 'NOTA_VENTA' AND a.origen_codigo = n.codigo_nota)
    UNION ALL
    SELECT 'FACTURA_PROVEEDOR', f.codigo_factura, CAST(f.fecha AS DATE)
      FROM dbo.Facturas_Proveedor f
     WHERE f.fecha_baja IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                        WHERE a.origen_modulo = 'FACTURA_PROVEEDOR' AND a.origen_codigo = f.codigo_factura)
    UNION ALL
    SELECT 'PAGO_PROVEEDOR', p.codigo_pago, CAST(p.fecha AS DATE)
      FROM dbo.Pagos_Proveedor p
     WHERE p.fecha_baja IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Asientos a
                        WHERE a.origen_modulo = 'PAGO_PROVEEDOR' AND a.origen_codigo = p.codigo_pago);
GO


/* ===========================================================================
   LOTE 2 - QUE IMPIDE CERRAR

   Devuelve UN SOLO conjunto, el de los problemas, para que el cierre pueda
   volver a correrlo con INSERT ... EXEC sin anidar nada. El resumen de lo
   que se va a cerrar lo arma control_cierre, mas abajo.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.problemas_cierre
    @codigo_ejercicio INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @p TABLE (gravedad VARCHAR(10), problema VARCHAR(500));
    DECLARE @ini DATE, @fin DATE, @estado VARCHAR(10), @nombre VARCHAR(40);

    SELECT @ini = fecha_desde, @fin = fecha_hasta, @estado = estado, @nombre = nombre
      FROM dbo.Ejercicios WHERE codigo_ejercicio = @codigo_ejercicio;

    IF @ini IS NULL
    BEGIN
        INSERT INTO @p VALUES ('IMPIDE', 'Ese ejercicio no existe.');
        SELECT * FROM @p;
        RETURN;
    END

    IF @estado = 'CERRADO'
        INSERT INTO @p VALUES ('IMPIDE', 'El ejercicio ya esta cerrado.');

    /* --- 1. Que el libro cuadre. Si no cuadra, el resultado es inventado. --- */
    DECLARE @debe DECIMAL(18,4), @haber DECIMAL(18,4);
    SELECT @debe = ISNULL(SUM(d.debe), 0), @haber = ISNULL(SUM(d.haber), 0)
      FROM dbo.Asientos_Detalle d
      JOIN dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
     WHERE a.codigo_ejercicio = @codigo_ejercicio;

    IF ABS(@debe - @haber) > 0.004
        INSERT INTO @p
        SELECT 'IMPIDE', 'El libro del ejercicio no cuadra: el debe da '
             + CAST(@debe AS VARCHAR(30)) + ' y el haber ' + CAST(@haber AS VARCHAR(30))
             + '. Revisalo en el Balance de Sumas y Saldos antes de cerrar.';

    /* --- 2. Documentos sin asentar. Es el que mas importa: cerrar con
             ventas sin asentar da un resultado mas bajo que el real. --- */
    DECLARE @cuantos INT =
        (SELECT COUNT(*) FROM dbo.DocumentosSinAsiento() WHERE fecha BETWEEN @ini AND @fin);

    IF @cuantos > 0
        INSERT INTO @p
        SELECT 'IMPIDE', 'Hay ' + CAST(@cuantos AS VARCHAR(10))
             + ' documento(s) del ejercicio sin asiento generado. Corre primero '
             + '"Generar automaticos" en Asientos, o el resultado va a salir mal.';

    /* --- 3. Que no se haya cerrado ya a mano --- */
    IF EXISTS (SELECT 1 FROM dbo.Asientos
                WHERE codigo_ejercicio = @codigo_ejercicio
                  AND tipo = 'CIERRE' AND anulado = 'NO')
        INSERT INTO @p VALUES ('IMPIDE',
            'Este ejercicio ya tiene un asiento de cierre vivo. Si lo queres rehacer, '
          + 'reabri el ejercicio primero.');

    /* --- 4. La cuenta donde cae el resultado --- */
    DECLARE @cta_res INT = dbo.CuentaDe('RESULTADO_EJERCICIO');

    IF @cta_res IS NULL
        INSERT INTO @p VALUES ('IMPIDE',
            'No esta definida la cuenta RESULTADO_EJERCICIO en Correspondencias.');
    ELSE IF NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas
                         WHERE codigo_cuenta = @cta_res
                           AND imputable = 'SI' AND fecha_baja IS NULL)
        INSERT INTO @p VALUES ('IMPIDE',
            'La cuenta RESULTADO_EJERCICIO no es imputable o esta dada de baja.');

    /* --- 5. Avisos: no impiden, pero conviene mirarlos --- */
    DECLARE @ing DECIMAL(18,4), @cos DECIMAL(18,4), @gas DECIMAL(18,4);
    /* El ELSE 0 no es decoracion: sin el, SUM() recibe NULL en cada fila que
       no es de ese grupo y SQL Server imprime "valor NULL eliminado por el
       agregado" tres veces. El resultado es el mismo, pero esas
       advertencias tapan las de verdad. */
    SELECT @ing = ISNULL(SUM(CASE WHEN p.grupo='4' THEN d.haber-d.debe ELSE 0 END), 0),
           @cos = ISNULL(SUM(CASE WHEN p.grupo='5' THEN d.debe-d.haber ELSE 0 END), 0),
           @gas = ISNULL(SUM(CASE WHEN p.grupo='6' THEN d.debe-d.haber ELSE 0 END), 0)
      FROM dbo.Asientos_Detalle d
      JOIN dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
      JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
     WHERE a.codigo_ejercicio = @codigo_ejercicio;

    DECLARE @anul INT =
        (SELECT COUNT(*) FROM dbo.DocumentosAnuladosSinAsiento() WHERE fecha BETWEEN @ini AND @fin);

    IF @anul > 0
        INSERT INTO @p
        SELECT 'AVISO', 'Se ignoran ' + CAST(@anul AS VARCHAR(10))
             + ' documento(s) anulados que nunca se asentaron. No les corresponde ningun '
             + 'asiento: se anularon antes de llegar a la contabilidad.';

    /* Cerrar un ejercicio que todavia no termino no esta prohibido -a veces
       se hace para ver como viene- pero casi nunca es lo que se quiso. */
    IF @fin > CAST(GETDATE() AS DATE)
        INSERT INTO @p
        SELECT 'AVISO', 'El ejercicio termina el ' + CONVERT(VARCHAR(10), @fin, 103)
             + ' y todavia no llego esa fecha. Si lo cerras ahora, lo que se cargue '
             + 'despues no va a poder entrar en este ejercicio.';

    IF @ing <> 0 AND @cos = 0
        INSERT INTO @p VALUES ('AVISO',
            'Hay ventas pero NINGUN costo de mercaderia vendida. El resultado que se va '
          + 'a cerrar esta inflado. Falta mapear los tipos de producto en Correspondencias.');

    /* Una cuenta del activo con saldo acreedor, o del pasivo con saldo
       deudor, casi siempre es una correspondencia mal puesta. */
    INSERT INTO @p
    SELECT 'AVISO', 'La cuenta ' + p.codigo + ' ' + p.nombre
         + ' tiene saldo al reves de lo que corresponde a su grupo ('
         + CAST(CAST(SUM(d.debe) - SUM(d.haber) AS DECIMAL(18,2)) AS VARCHAR(30)) + ').'
      FROM dbo.Asientos_Detalle d
      JOIN dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
      JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
     WHERE a.fecha <= @fin AND p.grupo IN ('1','2')
     GROUP BY p.codigo, p.nombre, p.grupo
    HAVING (p.grupo = '1' AND SUM(d.debe) - SUM(d.haber) < -0.004)
        OR (p.grupo = '2' AND SUM(d.haber) - SUM(d.debe) < -0.004);

    SELECT * FROM @p ORDER BY gravedad, problema;
END;
GO


/* ===========================================================================
   LOTE 3 - EL CONTROL QUE MIRA LA PANTALLA

   Los problemas mas el resumen de lo que se va a cerrar. Son DOS conjuntos,
   asi que el PHP tiene que avanzar con nextRowset().
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.control_cierre
    @codigo_ejercicio INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @p TABLE (gravedad VARCHAR(10), problema VARCHAR(500));
    INSERT INTO @p EXEC dbo.problemas_cierre @codigo_ejercicio = @codigo_ejercicio;

    SELECT * FROM @p ORDER BY gravedad, problema;

    DECLARE @ini DATE, @fin DATE, @estado VARCHAR(10), @nombre VARCHAR(40);
    SELECT @ini = fecha_desde, @fin = fecha_hasta, @estado = estado, @nombre = nombre
      FROM dbo.Ejercicios WHERE codigo_ejercicio = @codigo_ejercicio;

    DECLARE @ing DECIMAL(18,4), @cos DECIMAL(18,4), @gas DECIMAL(18,4);
    /* El ELSE 0 no es decoracion: sin el, SUM() recibe NULL en cada fila que
       no es de ese grupo y SQL Server imprime "valor NULL eliminado por el
       agregado" tres veces. El resultado es el mismo, pero esas
       advertencias tapan las de verdad. */
    SELECT @ing = ISNULL(SUM(CASE WHEN p.grupo='4' THEN d.haber-d.debe ELSE 0 END), 0),
           @cos = ISNULL(SUM(CASE WHEN p.grupo='5' THEN d.debe-d.haber ELSE 0 END), 0),
           @gas = ISNULL(SUM(CASE WHEN p.grupo='6' THEN d.debe-d.haber ELSE 0 END), 0)
      FROM dbo.Asientos_Detalle d
      JOIN dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
      JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
     WHERE a.codigo_ejercicio = @codigo_ejercicio;

    DECLARE @cta_res INT = dbo.CuentaDe('RESULTADO_EJERCICIO');

    SELECT ejercicio = @nombre, desde = @ini, hasta = @fin, estado = @estado,
           ingresos = @ing, costos = @cos, gastos = @gas,
           resultado = @ing - @cos - @gas,
           cuenta_resultado = (SELECT codigo + ' ' + nombre FROM dbo.Plan_Cuentas
                                WHERE codigo_cuenta = @cta_res),
           impedimentos = (SELECT COUNT(*) FROM @p WHERE gravedad = 'IMPIDE'),
           avisos       = (SELECT COUNT(*) FROM @p WHERE gravedad = 'AVISO');
END;
GO


/* ===========================================================================
   LOTE 4 - CERRAR

   @simular = 1 arma el asiento y lo devuelve SIN grabar nada. Es lo que
   muestra la pantalla antes de que alguien apriete el boton: un cierre mal
   hecho no se borra, se deshace con otro asiento.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.CerrarEjercicio
    @codigo_ejercicio INT,
    @codusu           INT = NULL,
    @simular          BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @ini DATE, @fin DATE, @estado VARCHAR(10), @nombre VARCHAR(40);
    SELECT @ini = fecha_desde, @fin = fecha_hasta, @estado = estado, @nombre = nombre
      FROM dbo.Ejercicios WHERE codigo_ejercicio = @codigo_ejercicio;

    IF @ini IS NULL   THROW 54001, 'Ese ejercicio no existe.', 1;
    IF @estado = 'CERRADO' THROW 54002, 'El ejercicio ya esta cerrado.', 1;

    /* Los mismos controles que muestra la pantalla, otra vez aca: la
       pantalla se puede saltear, el procedimiento no. */
    DECLARE @ctrl TABLE (gravedad VARCHAR(10), problema VARCHAR(500));
    INSERT INTO @ctrl EXEC dbo.problemas_cierre @codigo_ejercicio = @codigo_ejercicio;

    DECLARE @impedimento VARCHAR(500) =
        (SELECT TOP 1 problema FROM @ctrl WHERE gravedad = 'IMPIDE' ORDER BY problema);

    IF @impedimento IS NOT NULL
        THROW 54003, @impedimento, 1;

    DECLARE @cta_res INT = dbo.CuentaDe('RESULTADO_EJERCICIO');

    /* ---- Las lineas: cada cuenta de 4, 5 y 6 se vacia por su saldo ---- */
    DECLARE @l TABLE (cuenta INT, debe DECIMAL(18,4), haber DECIMAL(18,4),
                      concepto VARCHAR(255));

    INSERT INTO @l (cuenta, debe, haber, concepto)
    SELECT d.codigo_cuenta,
           /* Un ingreso tiene saldo acreedor: para vaciarlo se lo DEBITA.
              Un gasto tiene saldo deudor: se lo ACREDITA. Y una cuenta que
              quedo al reves (una devolucion neta mayor que la venta) se
              vacia tambien al reves, sola, sin ningun caso especial. */
           CASE WHEN SUM(d.haber) - SUM(d.debe) > 0
                THEN SUM(d.haber) - SUM(d.debe) ELSE 0 END,
           CASE WHEN SUM(d.haber) - SUM(d.debe) < 0
                THEN SUM(d.debe) - SUM(d.haber) ELSE 0 END,
           'Cierre ' + @nombre
      FROM dbo.Asientos_Detalle d
      JOIN dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
      JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
     WHERE a.codigo_ejercicio = @codigo_ejercicio
       AND p.grupo IN ('4','5','6')
     GROUP BY d.codigo_cuenta
    HAVING ABS(SUM(d.haber) - SUM(d.debe)) > 0.004;

    IF NOT EXISTS (SELECT 1 FROM @l)
        THROW 54004, 'No hay nada que cerrar: el ejercicio no tiene ingresos, costos ni gastos.', 1;

    /* ---- La contrapartida: el resultado ---- */
    DECLARE @res DECIMAL(18,4) =
        (SELECT SUM(debe) - SUM(haber) FROM @l);

    /* Si las lineas suman mas al debe, es que habia mas ingresos que gastos:
       ganancia, y el resultado va al HABER. */
    INSERT INTO @l (cuenta, debe, haber, concepto)
    SELECT @cta_res,
           CASE WHEN @res < 0 THEN -@res ELSE 0 END,
           CASE WHEN @res > 0 THEN  @res ELSE 0 END,
           CASE WHEN @res > 0 THEN 'Ganancia del ejercicio ' + @nombre
                              ELSE 'Perdida del ejercicio ' + @nombre END;

    IF @simular = 1
    BEGIN
        SELECT p.codigo, p.nombre, l.debe, l.haber, l.concepto
          FROM @l l JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = l.cuenta
         ORDER BY p.ruta;

        SELECT simulacion = 1, fecha = @fin, ejercicio = @nombre,
               total_debe = (SELECT SUM(debe) FROM @l),
               total_haber = (SELECT SUM(haber) FROM @l),
               resultado = @res,
               que_es = CASE WHEN @res > 0 THEN 'GANANCIA'
                             WHEN @res < 0 THEN 'PERDIDA' ELSE 'NI GANANCIA NI PERDIDA' END;
        RETURN;
    END

    /* ---- Grabar ---- */
    DECLARE @json NVARCHAR(MAX) =
        (SELECT cuenta, debe, haber, concepto FROM @l FOR JSON PATH);

    DECLARE @r TABLE (codigo_asiento INT, numero INT, codigo_ejercicio INT,
                      total_debe DECIMAL(18,4), total_haber DECIMAL(18,4));

    BEGIN TRANSACTION;

    /* El asiento se graba ANTES de marcar el ejercicio como cerrado:
       GuardarAsiento rechaza cualquier asiento de un ejercicio cerrado, asi
       que al reves se rechazaria a si mismo. */
    INSERT INTO @r
    EXEC dbo.GuardarAsiento
            @fecha        = @fin,
            @tipo         = 'CIERRE',
            @concepto     = 'Cierre del ejercicio',
            @detalle_json = @json,
            @codusu       = @codusu;

    UPDATE dbo.Ejercicios
       SET estado          = 'CERRADO',
           bloqueado_hasta = @fin,
           fecha_cierre    = SYSDATETIME(),
           usuario_modificacion = @codusu,
           fecha_modificacion   = SYSDATETIME()
     WHERE codigo_ejercicio = @codigo_ejercicio;

    COMMIT TRANSACTION;

    SELECT cerrado = 1, codigo_asiento = (SELECT TOP 1 codigo_asiento FROM @r),
           numero = (SELECT TOP 1 numero FROM @r),
           fecha = @fin, resultado = @res,
           que_es = CASE WHEN @res > 0 THEN 'GANANCIA'
                         WHEN @res < 0 THEN 'PERDIDA' ELSE 'NI GANANCIA NI PERDIDA' END;
END;
GO


/* ===========================================================================
   LOTE 5 - REABRIR

   No borra el asiento de cierre: hace el contrario, igual que una anulacion.
   Los dos quedan en el Libro Diario y se entiende que paso.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.ReabrirEjercicio
    @codigo_ejercicio INT,
    @motivo           VARCHAR(200) = NULL,
    @codusu           INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @estado VARCHAR(10), @fin DATE;
    SELECT @estado = estado, @fin = fecha_hasta
      FROM dbo.Ejercicios WHERE codigo_ejercicio = @codigo_ejercicio;

    IF @estado IS NULL      THROW 54010, 'Ese ejercicio no existe.', 1;
    IF @estado = 'ABIERTO'  THROW 54011, 'El ejercicio ya esta abierto.', 1;

    DECLARE @cierre INT =
        (SELECT TOP 1 codigo_asiento FROM dbo.Asientos
          WHERE codigo_ejercicio = @codigo_ejercicio
            AND tipo = 'CIERRE' AND anulado = 'NO'
          ORDER BY codigo_asiento DESC);

    IF @cierre IS NULL
        THROW 54012, 'No se encuentra el asiento de cierre de ese ejercicio.', 1;

    BEGIN TRANSACTION;

    /* Se abre PRIMERO: AnularAsiento graba el contra-asiento con
       GuardarAsiento, que rechaza todo asiento de un ejercicio cerrado. */
    UPDATE dbo.Ejercicios
       SET estado          = 'ABIERTO',
           bloqueado_hasta = NULL,
           fecha_cierre    = NULL,
           usuario_modificacion = @codusu,
           fecha_modificacion   = SYSDATETIME()
     WHERE codigo_ejercicio = @codigo_ejercicio;

    EXEC dbo.AnularAsiento
            @codigo_asiento = @cierre,
            @fecha          = @fin,
            @motivo         = @motivo,
            @codusu         = @codusu;

    COMMIT TRANSACTION;

    SELECT reabierto = 1, cierre_revertido = @cierre;
END;
GO


/* ===========================================================================
   LOTE 6 - PASAR EL RESULTADO A RESULTADOS ACUMULADOS

   Despues del cierre, la ganancia queda en 3.3.01.002 "Resultado del
   Ejercicio". Si no se la mueve, al ano siguiente esa cuenta va a tener dos
   resultados sumados y el Balance General va a decir "Resultado del
   Ejercicio" por un importe que es de dos ejercicios.

   Este asiento la vacia contra 3.3.01.001 "Resultados Acumulados" y va con
   fecha del ejercicio NUEVO, no del cerrado: el cerrado esta bloqueado, y
   ademas la decision de que hacer con la ganancia se toma despues.

   Lo que se reparte a los socios o se manda a reserva legal NO lo hace este
   procedimiento: eso es un asiento manual, porque depende de una decision
   que el sistema no puede adivinar.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.DistribuirResultado
    @fecha   DATE,
    @codusu  INT = NULL,
    @simular BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @cta_res INT = dbo.CuentaDe('RESULTADO_EJERCICIO');
    DECLARE @cta_acu INT = dbo.CuentaDe('RESULTADOS_ACUM');

    IF @cta_res IS NULL OR @cta_acu IS NULL
        THROW 54020, 'Faltan las cuentas RESULTADO_EJERCICIO o RESULTADOS_ACUM en Correspondencias.', 1;

    /* El saldo de la cuenta de resultado hasta la fecha. Acreedor = ganancia. */
    DECLARE @saldo DECIMAL(18,4) =
        (SELECT ISNULL(SUM(d.haber - d.debe), 0)
           FROM dbo.Asientos_Detalle d
           JOIN dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
          WHERE d.codigo_cuenta = @cta_res AND a.fecha <= @fecha);

    IF ABS(@saldo) <= 0.004
        THROW 54021, 'La cuenta Resultado del Ejercicio ya esta en cero: no hay nada que pasar.', 1;

    DECLARE @json NVARCHAR(MAX) =
        (SELECT * FROM (
            /* Se vacia por el lado contrario a su saldo */
            SELECT cuenta = @cta_res,
                   debe   = CASE WHEN @saldo > 0 THEN  @saldo ELSE 0 END,
                   haber  = CASE WHEN @saldo < 0 THEN -@saldo ELSE 0 END,
                   concepto = 'Cancelacion del resultado del ejercicio'
            UNION ALL
            SELECT @cta_acu,
                   CASE WHEN @saldo < 0 THEN -@saldo ELSE 0 END,
                   CASE WHEN @saldo > 0 THEN  @saldo ELSE 0 END,
                   'Traslado a resultados acumulados'
         ) x FOR JSON PATH);

    IF @simular = 1
    BEGIN
        SELECT p.codigo, p.nombre, j.debe, j.haber, j.concepto
          FROM OPENJSON(@json)
               WITH (cuenta INT '$.cuenta', debe DECIMAL(18,4) '$.debe',
                     haber DECIMAL(18,4) '$.haber', concepto VARCHAR(255) '$.concepto') j
          JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = j.cuenta;
        SELECT simulacion = 1, saldo = @saldo;
        RETURN;
    END

    DECLARE @r TABLE (codigo_asiento INT, numero INT, codigo_ejercicio INT,
                      total_debe DECIMAL(18,4), total_haber DECIMAL(18,4));
    INSERT INTO @r
    EXEC dbo.GuardarAsiento
            @fecha        = @fecha,
            @tipo         = 'AJUSTE',
            @concepto     = 'Traslado del resultado a resultados acumulados',
            @detalle_json = @json,
            @codusu       = @codusu;

    SELECT hecho = 1, codigo_asiento = (SELECT TOP 1 codigo_asiento FROM @r),
           importe = ABS(@saldo);
END;
GO


/* ===========================================================================
   LOTE 7 - EL MENU Y LOS PERMISOS
   =========================================================================== */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Contabilidad' ORDER BY codmod);

IF @codmod IS NULL
    PRINT 'ERROR: no existe el modulo "Contabilidad".';
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../cierre/')
    BEGIN
        IF COL_LENGTH('dbo.Submodulos', 'orden') IS NULL
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
            VALUES (@codmod, 'Cierre de Ejercicio',
                    'Cerrar y reabrir el ejercicio contable', '../cierre/');
        ELSE
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, orden)
            VALUES (@codmod, 'Cierre de Ejercicio',
                    'Cerrar y reabrir el ejercicio contable', '../cierre/', 6);
        PRINT 'Submodulo "Cierre de Ejercicio" creado.';
    END
    ELSE PRINT 'El submodulo "Cierre de Ejercicio" ya estaba.';

    /* Entra como 6, asi que lo de 6 en adelante corre uno. */
    IF COL_LENGTH('dbo.Submodulos', 'orden') IS NOT NULL
    BEGIN
        UPDATE dbo.Submodulos SET orden = 7  WHERE url_menu = '../libros_fiscales/';
        UPDATE dbo.Submodulos SET orden = 8  WHERE url_menu = '../impuestos/';
        UPDATE dbo.Submodulos SET orden = 9  WHERE url_menu = '../timbrados/';
        UPDATE dbo.Submodulos SET orden = 10 WHERE url_menu = '../monedas/';
        UPDATE dbo.Submodulos SET orden = 11 WHERE url_menu = '../Cotizaciones/';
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
    WHERE  s.url_menu = '../cierre/'
      AND  p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
      AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                        WHERE pr.codrol = @rol_admin AND pr.codsubmod = s.codsubmod
                          AND pr.codper = p.codper);
    PRINT 'Permisos del Administrador agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
END
GO


/* ===========================================================================
   LOTE 8 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(80), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.DocumentosSinAsiento'), ('dbo.DocumentosAnuladosSinAsiento'),
             ('dbo.problemas_cierre'),
             ('dbo.control_cierre'), ('dbo.CerrarEjercicio'),
             ('dbo.ReabrirEjercicio'), ('dbo.DistribuirResultado')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

INSERT INTO @e
SELECT 'LA PANTALLA NO LE APARECE A NADIE', 'Submodulo sin filas en PermisosRoles'
WHERE EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../cierre/')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
                  WHERE s.url_menu = '../cierre/');

/* Sin estas dos cuentas el cierre no puede correr. */
INSERT INTO @e
SELECT 'FALTA UNA CUENTA', c.k + ' no esta definida en Correspondencias'
FROM (VALUES ('RESULTADO_EJERCICIO'), ('RESULTADOS_ACUM')) c(k)
WHERE dbo.CuentaDe(c.k) IS NULL;

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN PRINT ''; PRINT '=== TODO BIEN ==='; END
GO

/* Control del ejercicio abierto, sin tocar nada. */
DECLARE @ej INT = (SELECT TOP 1 codigo_ejercicio FROM dbo.Ejercicios
                    WHERE estado = 'ABIERTO' ORDER BY fecha_desde DESC);
IF @ej IS NOT NULL
BEGIN
    PRINT '';
    PRINT '--- QUE IMPIDE CERRAR EL EJERCICIO ABIERTO ---';
    EXEC dbo.control_cierre @codigo_ejercicio = @ej;

    PRINT '';
    PRINT '--- COMO QUEDARIA EL ASIENTO DE CIERRE (SIMULACION, NO GRABA) ---';
    EXEC dbo.CerrarEjercicio @codigo_ejercicio = @ej, @simular = 1;
END
GO
