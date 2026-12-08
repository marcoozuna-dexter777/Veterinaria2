/* ===========================================================================
   PUNTOS 6 Y 7: EL LIBRO MAYOR Y EL BALANCE DE SUMAS Y SALDOS

   Van juntos porque son la misma cuenta mirada de dos maneras: el Mayor es
   el movimiento de UNA cuenta en el tiempo, y el Balance de Sumas y Saldos
   es el total de TODAS a una fecha. Si uno sale bien y el otro no, el error
   esta en el filtro, no en los datos.

   NO AGREGAN NI UN DATO. Todo sale de dbo.Asientos y dbo.Asientos_Detalle.
   Por eso no hay tablas nuevas: un mayor guardado aparte seria un segundo
   lugar donde la verdad puede diferir.

   ===========================================================================
   LA DECISION QUE MAS IMPORTA: LOS ANULADOS ENTRAN
   ===========================================================================

   Un asiento anulado sigue teniendo sus lineas, y ADEMAS existe su
   contra-asiento. Las dos cosas estan en el libro a proposito (punto 3).

   Entonces hay tres opciones y solo una es correcta:

     - Incluir los dos  -> se cancelan entre si. CORRECTO.
     - Excluir los dos  -> tambien cuadra, pero el Mayor miente: no muestra
                           que la cuenta se movio y se desmovio, que es
                           justamente lo que hay que poder auditar.
     - Excluir el anulado y dejar el reverso -> EL LIBRO NO CUADRA, y el
                           error aparece recien en el Balance, lejos de su
                           causa.

   Asi que entra todo, y el Mayor marca cada linea anulada para que se vea.
   Es la misma decision que se tomo en vw_libro_ventas con las ventas
   anuladas y en el Libro Diario.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Asientos_Detalle') IS NULL
BEGIN
    PRINT 'ERROR: falta dbo.Asientos_Detalle. Corre antes conexion/asientos.sql.';
    THROW 55000, 'Faltan los asientos. No se creo nada.', 1;
END
GO


/* ===========================================================================
   LOTE 1 - EL LIBRO MAYOR DE UNA CUENTA

   Devuelve tres conjuntos:
     1. la cuenta y su saldo ANTERIOR al periodo
     2. los movimientos del periodo, con saldo acumulado linea por linea
     3. los totales

   EL SALDO ANTERIOR NO ES OPCIONAL. Un mayor que arranca en cero el 1 de
   octubre dice que la caja tenia cero el 30 de septiembre, que es falso.
   Sin el, los saldos del periodo no significan nada.

   EL SALDO ACUMULADO SE CALCULA CON SUM() OVER (ORDER BY ...) y no con un
   cursor: es una sola pasada y el orden del acumulado es exactamente el
   orden en que se muestra, que es lo unico que lo hace verificable a ojo.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.libro_mayor
    @codigo_cuenta INT,
    @desde         DATE = NULL,
    @hasta         DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @nat CHAR(1) = (SELECT naturaleza FROM dbo.Plan_Cuentas WHERE codigo_cuenta = @codigo_cuenta);

    IF @nat IS NULL
    BEGIN
        SELECT error = 'Esa cuenta no existe.';
        RETURN;
    END

    /* ---- 1) La cuenta y lo que traia de antes ---- */
    DECLARE @ant_debe  DECIMAL(18,4) = 0;
    DECLARE @ant_haber DECIMAL(18,4) = 0;

    IF @desde IS NOT NULL
        SELECT @ant_debe  = ISNULL(SUM(d.debe), 0),
               @ant_haber = ISNULL(SUM(d.haber), 0)
          FROM dbo.Asientos_Detalle d
          JOIN dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
         WHERE d.codigo_cuenta = @codigo_cuenta
           AND a.fecha < @desde;

    SELECT  p.codigo_cuenta, p.codigo, p.nombre, p.naturaleza, p.imputable,
            anterior_debe  = @ant_debe,
            anterior_haber = @ant_haber,
            /* El saldo se presenta SEGUN LA NATURALEZA de la cuenta: una
               cuenta deudora con 100 en el debe tiene saldo +100; una
               acreedora con 100 en el haber tambien tiene saldo +100. Si se
               mostrara siempre debe - haber, todas las cuentas de pasivo
               aparecerian en negativo y nadie las podria leer. */
            saldo_anterior = CASE WHEN p.naturaleza = 'D'
                                  THEN @ant_debe - @ant_haber
                                  ELSE @ant_haber - @ant_debe END
    FROM    dbo.Plan_Cuentas p
    WHERE   p.codigo_cuenta = @codigo_cuenta;

    /* ---- 2) Los movimientos ---- */
    DECLARE @signo INT = CASE WHEN @nat = 'D' THEN 1 ELSE -1 END;
    DECLARE @saldo0 DECIMAL(18,4) = CASE WHEN @nat = 'D'
                                         THEN @ant_debe - @ant_haber
                                         ELSE @ant_haber - @ant_debe END;

    SELECT  a.codigo_asiento, a.numero, a.fecha, a.tipo,
            concepto = ISNULL(d.concepto, a.concepto),
            concepto_asiento = a.concepto,
            d.debe, d.haber,
            a.anulado,
            a.origen_modulo, a.origen_codigo,
            /* ROWS UNBOUNDED PRECEDING es obligatorio: sin eso el marco por
               defecto es RANGE, y con dos asientos de la misma fecha el
               acumulado les da a los dos el mismo valor -el del final del
               dia- en vez de ir sumando uno por uno. */
            saldo = @saldo0 + SUM(@signo * (d.debe - d.haber))
                              OVER (ORDER BY a.fecha, a.numero, d.linea
                                    ROWS UNBOUNDED PRECEDING)
    FROM    dbo.Asientos_Detalle d
    JOIN    dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
    WHERE   d.codigo_cuenta = @codigo_cuenta
      AND   (@desde IS NULL OR a.fecha >= @desde)
      AND   (@hasta IS NULL OR a.fecha <= @hasta)
    ORDER   BY a.fecha, a.numero, d.linea;

    /* ---- 3) Los totales ---- */
    SELECT  movimientos = COUNT(*),
            total_debe  = ISNULL(SUM(d.debe), 0),
            total_haber = ISNULL(SUM(d.haber), 0),
            saldo_final = @saldo0 + ISNULL(SUM(@signo * (d.debe - d.haber)), 0),
            saldo_anterior = @saldo0,
            naturaleza = @nat
    FROM    dbo.Asientos_Detalle d
    JOIN    dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
    WHERE   d.codigo_cuenta = @codigo_cuenta
      AND   (@desde IS NULL OR a.fecha >= @desde)
      AND   (@hasta IS NULL OR a.fecha <= @hasta);
END;
GO

/* ===========================================================================
   LOTE 2 - EL BALANCE DE SUMAS Y SALDOS

   Es lo que DEMUESTRA que la contabilidad cuadra. Cuatro columnas por
   cuenta: suma del debe, suma del haber, y el saldo de un lado o del otro.
   Las dos sumas tienen que dar igual, y los dos saldos tambien. Si no dan,
   hay un asiento mal y el balance no sirve hasta arreglarlo.

   CON SUBTOTALES POR RUBRO. Un balance de 96 lineas sueltas no se lee; lo
   que se mira primero es cuanto hay en Disponibilidades, no cuanto en Caja
   Chica. Los totales de las cuentas que agrupan se calculan sumando las
   hojas que cuelgan de ellas, y eso se resuelve con la columna "ruta":
   la ruta de una hija EMPIEZA con la ruta de su padre. Un LIKE sobre ruta
   trae toda la rama de una, sin recursion y sin saber cuantos niveles hay.

   @solo_imputables = 1 devuelve nada mas las hojas, que es el formato en
   que se presenta un balance al contador.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.balance_sumas_saldos
    @desde            DATE = NULL,
    @hasta            DATE = NULL,
    @solo_imputables  BIT  = 0,
    @ocultar_sin_movimiento BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    /* Los movimientos del periodo, por cuenta imputable. */
    DECLARE @m TABLE (codigo_cuenta INT PRIMARY KEY,
                      debe DECIMAL(18,4), haber DECIMAL(18,4));

    INSERT INTO @m
    SELECT  d.codigo_cuenta, SUM(d.debe), SUM(d.haber)
    FROM    dbo.Asientos_Detalle d
    JOIN    dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
    WHERE   (@desde IS NULL OR a.fecha >= @desde)
      AND   (@hasta IS NULL OR a.fecha <= @hasta)
    GROUP   BY d.codigo_cuenta;

    /* Cada cuenta con lo suyo MAS lo de toda su rama. Para una hoja, la
       rama es ella misma. */
    ;WITH tot AS (
        SELECT  p.codigo_cuenta, p.codigo, p.nombre, p.nivel, p.grupo,
                p.naturaleza, p.imputable, p.ruta, p.fecha_baja,
                debe  = ISNULL((SELECT SUM(m.debe)  FROM @m m
                                JOIN dbo.Plan_Cuentas h ON h.codigo_cuenta = m.codigo_cuenta
                                WHERE h.ruta LIKE p.ruta + '%'), 0),
                haber = ISNULL((SELECT SUM(m.haber) FROM @m m
                                JOIN dbo.Plan_Cuentas h ON h.codigo_cuenta = m.codigo_cuenta
                                WHERE h.ruta LIKE p.ruta + '%'), 0)
        FROM    dbo.Plan_Cuentas p
    )
    SELECT  t.codigo_cuenta, t.codigo, t.nombre, t.nivel, t.grupo,
            t.naturaleza, t.imputable,
            dada_de_baja = CASE WHEN t.fecha_baja IS NULL THEN 'NO' ELSE 'SI' END,
            t.debe, t.haber,
            /* El saldo cae de un lado o del otro segun que suma sea mayor,
               NO segun la naturaleza de la cuenta: una caja con mas haber
               que debe esta sobregirada y el balance lo tiene que mostrar
               del lado acreedor, no como un saldo deudor negativo. Esconder
               eso es esconder un error de carga. */
            saldo_deudor   = CASE WHEN t.debe > t.haber THEN t.debe - t.haber ELSE 0 END,
            saldo_acreedor = CASE WHEN t.haber > t.debe THEN t.haber - t.debe ELSE 0 END
    FROM    tot t
    WHERE   (@solo_imputables = 0 OR t.imputable = 'SI')
      AND   (@ocultar_sin_movimiento = 0 OR t.debe <> 0 OR t.haber <> 0)
    ORDER   BY t.ruta;

    /* El veredicto. Se suma SOLO sobre las imputables: sumar tambien las que
       agrupan contaria cada importe una vez por nivel y daria el cuadruple. */
    ;WITH hojas AS (
        SELECT  p.codigo_cuenta,
                debe  = ISNULL(m.debe, 0),
                haber = ISNULL(m.haber, 0)
        FROM    dbo.Plan_Cuentas p
        LEFT JOIN @m m ON m.codigo_cuenta = p.codigo_cuenta
        WHERE   p.imputable = 'SI'
    )
    SELECT  cuentas_con_movimiento = SUM(CASE WHEN debe <> 0 OR haber <> 0 THEN 1 ELSE 0 END),
            suma_debe   = ISNULL(SUM(debe), 0),
            suma_haber  = ISNULL(SUM(haber), 0),
            dif_sumas   = ISNULL(SUM(debe), 0) - ISNULL(SUM(haber), 0),
            saldo_deudor   = ISNULL(SUM(CASE WHEN debe > haber THEN debe - haber ELSE 0 END), 0),
            saldo_acreedor = ISNULL(SUM(CASE WHEN haber > debe THEN haber - debe ELSE 0 END), 0),
            dif_saldos  = ISNULL(SUM(CASE WHEN debe > haber THEN debe - haber ELSE 0 END), 0)
                        - ISNULL(SUM(CASE WHEN haber > debe THEN haber - debe ELSE 0 END), 0),
            cuadra = CASE WHEN ISNULL(SUM(debe), 0) = ISNULL(SUM(haber), 0) THEN 1 ELSE 0 END
    FROM    hojas;
END;
GO


/* ===========================================================================
   LOTE 3 - EL RESUMEN POR GRUPO

   Las seis familias con su saldo. Es lo que contesta de un vistazo si el
   ejercicio da ganancia o perdida, sin tener que armar el Estado de
   Resultados todavia.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.resumen_por_grupo
    @desde DATE = NULL,
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    /* EL FILTRO DE FECHA VA EN UN EXISTS Y NO EN EL ON DEL LEFT JOIN A
       dbo.Asientos. Con un LEFT JOIN, una linea cuyo asiento queda fuera
       del periodo NO desaparece: se queda con el asiento en NULL y sus
       importes se siguen sumando. O sea que el filtro por fechas no
       filtraba nada y el resumen daba siempre el total historico. */
    ;WITH m AS (
        SELECT  p.grupo,
                debe  = ISNULL(SUM(d.debe), 0),
                haber = ISNULL(SUM(d.haber), 0)
        FROM    dbo.Plan_Cuentas p
        LEFT JOIN dbo.Asientos_Detalle d
               ON d.codigo_cuenta = p.codigo_cuenta
              AND EXISTS (SELECT 1 FROM dbo.Asientos a
                           WHERE a.codigo_asiento = d.codigo_asiento
                             AND (@desde IS NULL OR a.fecha >= @desde)
                             AND (@hasta IS NULL OR a.fecha <= @hasta))
        WHERE   p.imputable = 'SI'
        GROUP   BY p.grupo
    )
    SELECT  grupo,
            nombre = CASE grupo WHEN '1' THEN 'ACTIVO'     WHEN '2' THEN 'PASIVO'
                                WHEN '3' THEN 'PATRIMONIO' WHEN '4' THEN 'INGRESOS'
                                WHEN '5' THEN 'COSTOS'     ELSE 'GASTOS' END,
            debe, haber,
            /* Por grupo si corresponde mirar de que lado se lee: el Activo,
               los Costos y los Gastos en positivo cuando manda el debe; el
               Pasivo, el Patrimonio y los Ingresos cuando manda el haber.
               Asi ningun grupo aparece en negativo por naturaleza. */
            saldo = CASE WHEN grupo IN ('1','5','6') THEN debe - haber
                         ELSE haber - debe END
    FROM    m
    ORDER   BY grupo;

    /* Ganancia o perdida del periodo.

       resultado = ingresos - costos - gastos. Desarrollado:
         ingresos         =  SUM(haber - debe)  sobre el grupo 4
         - costos         = -SUM(debe - haber)  = SUM(haber - debe) sobre el 5
         - gastos         = -SUM(debe - haber)  = SUM(haber - debe) sobre el 6
       o sea, la misma resta para los tres grupos. Escribirlo asi evita la
       cuenta enredada que tenia antes, que era dificil de verificar a ojo.

       Todavia NO esta asentado en ningun lado: eso es el cierre (punto 5).
       Esto lo calcula para poder mirarlo. */
    SELECT  ingresos  = ISNULL(SUM(CASE WHEN p.grupo = '4' THEN d.haber - d.debe ELSE 0 END), 0),
            costos    = ISNULL(SUM(CASE WHEN p.grupo = '5' THEN d.debe - d.haber ELSE 0 END), 0),
            gastos    = ISNULL(SUM(CASE WHEN p.grupo = '6' THEN d.debe - d.haber ELSE 0 END), 0),
            resultado = ISNULL(SUM(CASE WHEN p.grupo IN ('4','5','6')
                                        THEN d.haber - d.debe ELSE 0 END), 0)
    FROM    dbo.Asientos_Detalle d
    JOIN    dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
    JOIN    dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
    WHERE   (@desde IS NULL OR a.fecha >= @desde)
      AND   (@hasta IS NULL OR a.fecha <= @hasta);
END;
GO


/* ===========================================================================
   LOTE 4 - EL MENU Y LOS PERMISOS
   =========================================================================== */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Contabilidad' ORDER BY codmod);

IF @codmod IS NULL
    PRINT 'ERROR: no existe el modulo "Contabilidad".';
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../mayor/')
    BEGIN
        IF COL_LENGTH('dbo.Submodulos', 'orden') IS NULL
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
            VALUES (@codmod, 'Mayor y Balance',
                    'El movimiento de cada cuenta y el balance de sumas y saldos', '../mayor/');
        ELSE
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, orden)
            VALUES (@codmod, 'Mayor y Balance',
                    'El movimiento de cada cuenta y el balance de sumas y saldos', '../mayor/', 4);
        PRINT 'Submodulo "Mayor y Balance" creado.';
    END
    ELSE PRINT 'El submodulo "Mayor y Balance" ya estaba.';

    IF COL_LENGTH('dbo.Submodulos', 'orden') IS NOT NULL
    BEGIN
        UPDATE dbo.Submodulos SET orden = 1 WHERE url_menu = '../plan_cuentas/';
        UPDATE dbo.Submodulos SET orden = 2 WHERE url_menu = '../config_contable/';
        UPDATE dbo.Submodulos SET orden = 3 WHERE url_menu = '../asientos/';
        UPDATE dbo.Submodulos SET orden = 5 WHERE url_menu = '../libros_fiscales/';
        UPDATE dbo.Submodulos SET orden = 6 WHERE url_menu = '../impuestos/';
        UPDATE dbo.Submodulos SET orden = 7 WHERE url_menu = '../timbrados/';
        UPDATE dbo.Submodulos SET orden = 8 WHERE url_menu = '../monedas/';
        UPDATE dbo.Submodulos SET orden = 9 WHERE url_menu = '../Cotizaciones/';
    END
END
GO

/* La url que se pregunta es LA PROPIA: en pantalla_motivos_ajuste.sql este
   bloque quedo preguntando por otra pantalla y se insertaron cero permisos. */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL ORDER BY codrol);
IF @rol_admin IS NULL PRINT 'ERROR: no existe el rol Administrador.';
ELSE
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
    FROM   dbo.Submodulos s CROSS JOIN dbo.Permisos p
    WHERE  s.url_menu = '../mayor/'
      AND  p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
      AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                        WHERE pr.codrol = @rol_admin AND pr.codsubmod = s.codsubmod
                          AND pr.codper = p.codper);
    PRINT 'Permisos del Administrador agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
END
GO


/* ===========================================================================
   LOTE 5 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(80), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.libro_mayor'), ('dbo.balance_sumas_saldos'), ('dbo.resumen_por_grupo')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

/* La columna ruta es lo que hace funcionar los subtotales. Sin ella un
   padre sumaria cero y el balance jerarquico mentiria en silencio. */
INSERT INTO @e
SELECT 'CUENTA SIN RUTA', codigo FROM dbo.Plan_Cuentas WHERE ruta IS NULL;

INSERT INTO @e
SELECT 'LA PANTALLA NO LE APARECE A NADIE', 'Submodulo sin filas en PermisosRoles'
WHERE EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../mayor/')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
                  WHERE s.url_menu = '../mayor/');

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN PRINT ''; PRINT '=== TODO BIEN ==='; END
GO

PRINT '';
PRINT '--- BALANCE DE SUMAS Y SALDOS (todo el ejercicio) ---';
EXEC dbo.balance_sumas_saldos;
GO

PRINT '';
PRINT '--- RESUMEN POR GRUPO ---';
EXEC dbo.resumen_por_grupo;
GO
