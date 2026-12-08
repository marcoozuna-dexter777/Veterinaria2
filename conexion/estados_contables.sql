/* ===========================================================================
   PUNTO 8: BALANCE GENERAL Y ESTADO DE RESULTADOS

   Los dos estados contables. Obligatorios para presentar a la DNIT si la
   veterinaria esta en IRE General; utiles igual si esta en IRE SIMPLE,
   porque son los unicos que contestan "cuanto tengo" y "cuanto gane".

   NO AGREGAN NI UN DATO: salen de los mismos asientos, igual que el Mayor.

   ===========================================================================
   LA PIEZA QUE SE OLVIDA: EL RESULTADO VA EN EL PATRIMONIO
   ===========================================================================

   El Balance General tiene que cumplir  ACTIVO = PASIVO + PATRIMONIO.

   Pero el resultado del ejercicio TODAVIA NO ESTA ASENTADO en ningun lado:
   eso lo hace el cierre, que es el punto 5 y no existe. Las ganancias estan
   repartidas en las cuentas de los grupos 4, 5 y 6.

   Si el Balance General mostrara solo los grupos 1, 2 y 3, NO CUADRARIA, y
   la diferencia seria exactamente la ganancia. Medido con los datos de hoy:

       Activo                     5.934.303,18
       Pasivo                       539.482,11
       Patrimonio                          0
       Pasivo + Patrimonio          539.482,11   <- no da

   Por eso el Balance General calcula el resultado y lo muestra DENTRO del
   Patrimonio Neto, como una linea propia:

       Pasivo                       539.482,11
       Patrimonio                          0
       Resultado del ejercicio    5.394.821,07
       Total                      5.934.303,18   <- ahora si

   Esto no es un truco para que cierre: es como se presenta un balance antes
   del cierre, y es lo que va a asentar el punto 5 cuando exista.

   ===========================================================================
   EL CASO QUE NADIE MIRA: RESULTADOS DE EJERCICIOS SIN CERRAR
   ===========================================================================

   El resultado se calcula sobre los movimientos de los grupos 4, 5 y 6
   DENTRO del ejercicio. Si quedo un ejercicio anterior sin cerrar, esos
   grupos arrastran saldos de antes que no caen en esa ventana y se
   perderian en silencio: el balance no cuadraria y nadie sabria por que.

   Por eso se calculan aparte y se muestran en su propia linea,
   "resultados de ejercicios anteriores sin cerrar". Hoy da cero. El dia que
   no de cero, es que falta cerrar un ejercicio.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Asientos_Detalle') IS NULL OR OBJECT_ID('dbo.Ejercicios') IS NULL
BEGIN
    PRINT 'ERROR: faltan los asientos. Corre antes conexion/asientos.sql.';
    THROW 56000, 'Faltan los asientos. No se creo nada.', 1;
END
GO


/* ===========================================================================
   LOTE 1 - ESTADO DE RESULTADOS

   Ingresos menos costos menos gastos, abierto por rubro. Se muestra con la
   jerarquia del plan para que se lea por rubro y no como 90 lineas sueltas.

   LOS IMPORTES SE PRESENTAN EN POSITIVO cuando van en el sentido natural de
   su grupo: un ingreso con saldo acreedor suma, un gasto con saldo deudor
   suma. Un ingreso que diera saldo DEUDOR (una devolucion neta mayor que la
   venta) sale en negativo, y esta bien que se vea: es una senal.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.estado_resultados
    @desde DATE = NULL,
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @m TABLE (codigo_cuenta INT PRIMARY KEY, debe DECIMAL(18,4), haber DECIMAL(18,4));

    INSERT INTO @m
    SELECT  d.codigo_cuenta, SUM(d.debe), SUM(d.haber)
    FROM    dbo.Asientos_Detalle d
    JOIN    dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
    WHERE   (@desde IS NULL OR a.fecha >= @desde)
      AND   (@hasta IS NULL OR a.fecha <= @hasta)
    GROUP   BY d.codigo_cuenta;

    /* Cada cuenta con lo de toda su rama. La ruta de una hija empieza con
       la del padre, asi que un LIKE trae la rama sin recursion. */
    ;WITH tot AS (
        SELECT  p.codigo_cuenta, p.codigo, p.nombre, p.nivel, p.grupo, p.imputable, p.ruta,
                debe  = ISNULL((SELECT SUM(m.debe) FROM @m m
                                JOIN dbo.Plan_Cuentas h ON h.codigo_cuenta = m.codigo_cuenta
                                WHERE h.ruta LIKE p.ruta + '%'), 0),
                haber = ISNULL((SELECT SUM(m.haber) FROM @m m
                                JOIN dbo.Plan_Cuentas h ON h.codigo_cuenta = m.codigo_cuenta
                                WHERE h.ruta LIKE p.ruta + '%'), 0)
        FROM    dbo.Plan_Cuentas p
        WHERE   p.grupo IN ('4','5','6')
    )
    SELECT  codigo_cuenta, codigo, nombre, nivel, grupo, imputable,
            seccion = CASE grupo WHEN '4' THEN 'INGRESOS'
                                 WHEN '5' THEN 'COSTOS' ELSE 'GASTOS' END,
            debe, haber,
            /* El ingreso se lee del lado del haber; el costo y el gasto, del
               debe. Asi los tres salen en positivo cuando van como se
               espera, y el que no, se nota. */
            importe = CASE WHEN grupo = '4' THEN haber - debe ELSE debe - haber END
    FROM    tot
    WHERE   debe <> 0 OR haber <> 0
    ORDER   BY ruta;

    /* El veredicto */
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
   LOTE 2 - BALANCE GENERAL (Estado de Situacion Patrimonial)

   Una foto a una fecha, no un periodo: todo lo asentado hasta @hasta.

   CORRIENTE Y NO CORRIENTE sale del segundo nivel del plan, que ya esta
   armado asi: 1.1 ACTIVO CORRIENTE, 1.2 ACTIVO NO CORRIENTE, 2.1 PASIVO
   CORRIENTE, 2.2 PASIVO NO CORRIENTE. No hace falta una columna nueva.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.balance_general
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @hasta IS NULL SET @hasta = CAST(GETDATE() AS DATE);

    /* El ejercicio al que pertenece la fecha. Define desde cuando se cuenta
       el resultado: lo de antes ya deberia estar cerrado. */
    DECLARE @ej INT, @ini DATE, @fin DATE, @nombre VARCHAR(100);
    SELECT TOP 1 @ej = codigo_ejercicio, @ini = fecha_desde,
                 @fin = fecha_hasta, @nombre = nombre
    FROM   dbo.Ejercicios
    WHERE  @hasta BETWEEN fecha_desde AND fecha_hasta
    ORDER  BY fecha_desde DESC;

    /* Saldos acumulados de patrimonial (1, 2, 3) hasta la fecha */
    DECLARE @m TABLE (codigo_cuenta INT PRIMARY KEY, debe DECIMAL(18,4), haber DECIMAL(18,4));
    INSERT INTO @m
    SELECT  d.codigo_cuenta, SUM(d.debe), SUM(d.haber)
    FROM    dbo.Asientos_Detalle d
    JOIN    dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
    JOIN    dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
    WHERE   a.fecha <= @hasta AND p.grupo IN ('1','2','3')
    GROUP   BY d.codigo_cuenta;

    /* El resultado del ejercicio: movimientos de 4, 5 y 6 DENTRO del
       ejercicio. Es lo que el cierre (punto 5) va a pasar al patrimonio. */
    DECLARE @resultado DECIMAL(18,4) = 0;
    SELECT  @resultado = ISNULL(SUM(d.haber - d.debe), 0)
    FROM    dbo.Asientos_Detalle d
    JOIN    dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
    JOIN    dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
    WHERE   p.grupo IN ('4','5','6')
      AND   a.fecha <= @hasta
      AND   (@ini IS NULL OR a.fecha >= @ini);

    /* Lo que quedo en 4/5/6 de ANTES del ejercicio: un ejercicio sin cerrar.
       Si no se mostrara, el balance no cuadraria y nadie sabria por que. */
    DECLARE @arrastre DECIMAL(18,4) = 0;
    IF @ini IS NOT NULL
        SELECT  @arrastre = ISNULL(SUM(d.haber - d.debe), 0)
        FROM    dbo.Asientos_Detalle d
        JOIN    dbo.Asientos a ON a.codigo_asiento = d.codigo_asiento
        JOIN    dbo.Plan_Cuentas p ON p.codigo_cuenta = d.codigo_cuenta
        WHERE   p.grupo IN ('4','5','6') AND a.fecha < @ini;

    /* --- 1 - las lineas del balance, con la jerarquia del plan --- */
    ;WITH tot AS (
        SELECT  p.codigo_cuenta, p.codigo, p.nombre, p.nivel, p.grupo, p.imputable, p.ruta,
                debe  = ISNULL((SELECT SUM(m.debe) FROM @m m
                                JOIN dbo.Plan_Cuentas h ON h.codigo_cuenta = m.codigo_cuenta
                                WHERE h.ruta LIKE p.ruta + '%'), 0),
                haber = ISNULL((SELECT SUM(m.haber) FROM @m m
                                JOIN dbo.Plan_Cuentas h ON h.codigo_cuenta = m.codigo_cuenta
                                WHERE h.ruta LIKE p.ruta + '%'), 0)
        FROM    dbo.Plan_Cuentas p
        WHERE   p.grupo IN ('1','2','3')
    )
    SELECT  codigo_cuenta, codigo, nombre, nivel, grupo, imputable,
            seccion = CASE grupo WHEN '1' THEN 'ACTIVO'
                                 WHEN '2' THEN 'PASIVO' ELSE 'PATRIMONIO NETO' END,
            /* El 1 es deudor; el 2 y el 3, acreedores. Asi los tres salen en
               positivo cuando van como se espera. */
            importe = CASE WHEN grupo = '1' THEN debe - haber ELSE haber - debe END,
            debe, haber
    FROM    tot
    WHERE   debe <> 0 OR haber <> 0
    ORDER   BY ruta;

    /* --- 2 - los totales, con el resultado donde corresponde --- */
    DECLARE @activo DECIMAL(18,4), @pasivo DECIMAL(18,4), @patri DECIMAL(18,4);

    /* El ELSE 0 evita el "valor NULL eliminado por el agregado": sin el,
       SUM() recibe NULL en cada fila que no es de ese grupo. El resultado
       es el mismo, pero la advertencia tapa a las de verdad. */
    SELECT  @activo = ISNULL(SUM(CASE WHEN p.grupo = '1' THEN m.debe - m.haber ELSE 0 END), 0),
            @pasivo = ISNULL(SUM(CASE WHEN p.grupo = '2' THEN m.haber - m.debe ELSE 0 END), 0),
            @patri  = ISNULL(SUM(CASE WHEN p.grupo = '3' THEN m.haber - m.debe ELSE 0 END), 0)
    FROM    @m m JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = m.codigo_cuenta;

    SELECT  ejercicio = @nombre, ejercicio_desde = @ini, ejercicio_hasta = @fin,
            fecha = @hasta,
            activo = @activo, pasivo = @pasivo, patrimonio = @patri,
            resultado_ejercicio = @resultado,
            resultado_anterior_sin_cerrar = @arrastre,
            /* Lo que tiene que igualar al activo */
            total_pasivo_y_patrimonio = @pasivo + @patri + @resultado + @arrastre,
            diferencia = @activo - (@pasivo + @patri + @resultado + @arrastre),
            cuadra = CASE WHEN ABS(@activo - (@pasivo + @patri + @resultado + @arrastre)) < 0.005
                          THEN 1 ELSE 0 END,
            sin_ejercicio = CASE WHEN @ej IS NULL THEN 1 ELSE 0 END;
END;
GO

/* ===========================================================================
   LOTE 3 - EL MENU Y LOS PERMISOS
   =========================================================================== */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Contabilidad' ORDER BY codmod);

IF @codmod IS NULL
    PRINT 'ERROR: no existe el modulo "Contabilidad".';
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../estados_contables/')
    BEGIN
        IF COL_LENGTH('dbo.Submodulos', 'orden') IS NULL
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
            VALUES (@codmod, 'Estados Contables',
                    'Balance General y Estado de Resultados', '../estados_contables/');
        ELSE
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, orden)
            VALUES (@codmod, 'Estados Contables',
                    'Balance General y Estado de Resultados', '../estados_contables/', 5);
        PRINT 'Submodulo "Estados Contables" creado.';
    END
    ELSE PRINT 'El submodulo "Estados Contables" ya estaba.';

    /* Entra como 5, asi que lo que estaba de 5 en adelante corre uno. */
    IF COL_LENGTH('dbo.Submodulos', 'orden') IS NOT NULL
    BEGIN
        UPDATE dbo.Submodulos SET orden = 6 WHERE url_menu = '../libros_fiscales/';
        UPDATE dbo.Submodulos SET orden = 7 WHERE url_menu = '../impuestos/';
        UPDATE dbo.Submodulos SET orden = 8 WHERE url_menu = '../timbrados/';
        UPDATE dbo.Submodulos SET orden = 9 WHERE url_menu = '../monedas/';
        UPDATE dbo.Submodulos SET orden = 10 WHERE url_menu = '../Cotizaciones/';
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
    WHERE  s.url_menu = '../estados_contables/'
      AND  p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
      AND  NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                        WHERE pr.codrol = @rol_admin AND pr.codsubmod = s.codsubmod
                          AND pr.codper = p.codper);
    PRINT 'Permisos del Administrador agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
END
GO


/* ===========================================================================
   LOTE 4 - COMPROBAR
   =========================================================================== */
DECLARE @e TABLE (que VARCHAR(80), detalle VARCHAR(400));

INSERT INTO @e
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.estado_resultados'), ('dbo.balance_general')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

INSERT INTO @e
SELECT 'LA PANTALLA NO LE APARECE A NADIE', 'Submodulo sin filas en PermisosRoles'
WHERE EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../estados_contables/')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
                  WHERE s.url_menu = '../estados_contables/');

/* Si no hay ejercicio, el balance no sabe desde cuando contar el resultado
   y lo calcula sobre todo. Avisa, no es un error. */
INSERT INTO @e
SELECT 'NO HAY NINGUN EJERCICIO', 'Crealo en Asientos; sin el, el corte del resultado no es el correcto'
WHERE NOT EXISTS (SELECT 1 FROM dbo.Ejercicios);

IF EXISTS (SELECT 1 FROM @e)
BEGIN
    PRINT ''; PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @e;
END
ELSE
BEGIN PRINT ''; PRINT '=== TODO BIEN ==='; END
GO

PRINT '';
PRINT '--- ESTADO DE RESULTADOS ---';
EXEC dbo.estado_resultados;
GO

PRINT '';
PRINT '--- BALANCE GENERAL ---';
EXEC dbo.balance_general;
GO
