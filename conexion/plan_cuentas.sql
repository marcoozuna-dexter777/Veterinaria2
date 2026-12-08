/* ===========================================================================
   PUNTO 1 DEL MODULO DE CONTABILIDAD: EL PLAN DE CUENTAS

   Es el cimiento. Todo lo que sigue -asientos, mayor, balance- imputa contra
   una cuenta de aca, asi que cambiar el plan despues obliga a rehacer los
   asientos ya generados. Por eso conviene que el contador lo revise ANTES de
   que se cargue el primer asiento, no despues.

   QUE TRAE ESTE SCRIPT
     1. La tabla dbo.Plan_Cuentas y sus reglas.
     2. Un plan de cuentas sembrado, armado para una veterinaria paraguaya.
     3. Los procedimientos que usa la pantalla.
     4. La entrada en el menu, en Contabilidad, y los permisos.

   ES IDEMPOTENTE: se puede correr de nuevo sin duplicar nada. La siembra
   solo agrega las cuentas que faltan y NO pisa las que ya estan: si el
   contador renombro una, se respeta.

   ===========================================================================
   LAS DOS REGLAS QUE VAN EN LA BASE Y NO EN LA PANTALLA
   ===========================================================================

   1. SOLO LAS CUENTAS IMPUTABLES (las hojas del arbol) ACEPTAN ASIENTOS.
      Si se pudiera imputar contra "1 ACTIVO", el balance dejaria de sumar:
      el importe estaria en el total y en ningun detalle. La pantalla lo
      muestra, pero quien lo impide es el procedimiento.

   2. UNA CUENTA CON HIJAS NO PUEDE SER IMPUTABLE. Es la misma regla vista
      al reves. Cuando se le cuelga la primera hija a una cuenta imputable,
      deja de serlo automaticamente -salvo que ya tenga movimientos, y
      entonces se rechaza en vez de dejar el libro inconsistente.

   ===========================================================================
   COMO SE NUMERA
   ===========================================================================

       1          grupo           1 ACTIVO
       1.1        rubro           1.1 ACTIVO CORRIENTE
       1.1.01     cuenta          1.1.01 Disponibilidades
       1.1.01.001 subcuenta       1.1.01.001 Caja Guaranies   <- imputable

   El codigo ES la jerarquia: el padre de '1.1.01.001' es '1.1.01'. Por eso
   la siembra de abajo no escribe ni un codigo de padre a mano; los resuelve
   un UPDATE a partir del texto. Escribirlos a mano es como se llega a una
   cuenta colgada del padre equivocado sin que nadie lo note.

   Los seis grupos son los de uso corriente en Paraguay:
     1 Activo   2 Pasivo   3 Patrimonio   4 Ingresos   5 Costos   6 Gastos
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO

/* ===========================================================================
   LOTE 1 - LA TABLA
   =========================================================================== */
IF OBJECT_ID('dbo.Plan_Cuentas') IS NULL
BEGIN
    CREATE TABLE dbo.Plan_Cuentas (
        codigo_cuenta        INT IDENTITY(1,1) NOT NULL,
        codigo               VARCHAR(20)  NOT NULL,
        nombre               VARCHAR(120) NOT NULL,
        codigo_padre         INT          NULL,
        nivel                TINYINT      NOT NULL,
        grupo                CHAR(1)      NOT NULL,
        imputable            CHAR(2)      NOT NULL CONSTRAINT DF_PlanCuentas_imputable DEFAULT ('NO'),
        naturaleza           CHAR(1)      NOT NULL,
        descripcion          VARCHAR(255) NULL,

        /* ORDENAR EL ARBOL. No se puede ordenar por "codigo" a secas: es
           texto, y en texto '1.10' cae entre '1.1' y '1.2'. Hoy no hay
           ningun grupo con diez rubros, pero el dia que lo haya el plan
           entero sale desordenado y nadie va a saber por que.

           "ruta" es el mismo codigo con cada tramo rellenado a 6 lugares
           ('1.1.01.001' -> '000001.000001.000001.000001.'), y eso SI ordena
           bien siempre. Lo calcula dbo.RutaCuenta y lo mantienen la siembra
           y el procedimiento de guardar; nadie lo escribe a mano. */
        ruta                 VARCHAR(160) NULL,

        /* Auditoria: las mismas columnas que el resto de la casa. */
        codusu               INT          NULL,
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_PlanCuentas_alta DEFAULT (SYSDATETIME()),
        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,
        fecha_baja           DATETIME     NULL,

        CONSTRAINT PK_Plan_Cuentas PRIMARY KEY (codigo_cuenta),

        /* El codigo no se puede repetir: es como se identifica una cuenta en
           el papel y en cualquier informe. */
        CONSTRAINT UQ_Plan_Cuentas_codigo UNIQUE (codigo),

        CONSTRAINT FK_Plan_Cuentas_padre FOREIGN KEY (codigo_padre)
            REFERENCES dbo.Plan_Cuentas (codigo_cuenta),

        CONSTRAINT CK_Plan_Cuentas_imputable  CHECK (imputable  IN ('SI','NO')),
        CONSTRAINT CK_Plan_Cuentas_naturaleza CHECK (naturaleza IN ('D','A')),
        CONSTRAINT CK_Plan_Cuentas_grupo      CHECK (grupo IN ('1','2','3','4','5','6')),
        CONSTRAINT CK_Plan_Cuentas_nivel      CHECK (nivel BETWEEN 1 AND 6)
    );

    /* Buscar por codigo y listar el arbol ordenado es lo que hace la
       pantalla todo el tiempo. */
    CREATE INDEX IX_Plan_Cuentas_codigo ON dbo.Plan_Cuentas (codigo);
    CREATE INDEX IX_Plan_Cuentas_padre  ON dbo.Plan_Cuentas (codigo_padre);
    CREATE INDEX IX_Plan_Cuentas_ruta   ON dbo.Plan_Cuentas (ruta);

    PRINT 'Tabla dbo.Plan_Cuentas creada.';
END
ELSE
    PRINT 'dbo.Plan_Cuentas ya existia: no se toca.';
GO

/* Por si la tabla ya existia de una corrida anterior sin esta columna. */
IF COL_LENGTH('dbo.Plan_Cuentas', 'ruta') IS NULL
BEGIN
    ALTER TABLE dbo.Plan_Cuentas ADD ruta VARCHAR(160) NULL;
    PRINT 'Columna ruta agregada.';
END
GO

/* ===========================================================================
   LOTE 2 - LA SIEMBRA

   Un plan pensado para una veterinaria paraguaya. NO es una verdad
   revelada: es un punto de partida razonable para que el contador tache,
   renombre y agregue. Lo que no conviene cambiar es la ESTRUCTURA de seis
   grupos ni la numeracion por niveles.

   Solo se insertan las cuentas que faltan. Una cuenta que ya exista con ese
   codigo se deja exactamente como esta.

   La naturaleza va cuenta por cuenta y no por grupo, porque hay
   regularizadoras que van al reves que su grupo: la "Prevision para
   Incobrables" esta en el Activo pero es acreedora, y las "Devoluciones"
   estan en Ingresos pero son deudoras. Si se pusiera la del grupo, el
   balance restaria donde tiene que sumar.
   =========================================================================== */

DECLARE @plan TABLE (codigo VARCHAR(20), nombre VARCHAR(120),
                     imputable CHAR(2), naturaleza CHAR(1));

INSERT INTO @plan (codigo, nombre, imputable, naturaleza) VALUES
/* ---------------------------------------------------------------- 1 ACTIVO */
('1',          'ACTIVO',                               'NO','D'),
('1.1',        'ACTIVO CORRIENTE',                     'NO','D'),
('1.1.01',     'Disponibilidades',                     'NO','D'),
('1.1.01.001', 'Caja Guaranies',                       'SI','D'),
('1.1.01.002', 'Caja Chica',                           'SI','D'),
('1.1.01.003', 'Caja Dolares',                         'SI','D'),
('1.1.01.004', 'Bancos Cuenta Corriente',              'SI','D'),
('1.1.01.005', 'Bancos Caja de Ahorro',                'SI','D'),
('1.1.02',     'Creditos por Ventas',                  'NO','D'),
('1.1.02.001', 'Deudores por Ventas',                  'SI','D'),
('1.1.02.002', 'Deudores Morosos',                     'SI','D'),
('1.1.02.003', '(-) Prevision para Incobrables',       'SI','A'),
('1.1.03',     'Creditos Fiscales',                    'NO','D'),
('1.1.03.001', 'IVA Credito Fiscal 10%',               'SI','D'),
('1.1.03.002', 'IVA Credito Fiscal 5%',                'SI','D'),
('1.1.03.003', 'IVA Retenciones Sufridas',             'SI','D'),
('1.1.03.004', 'Anticipos IRE',                        'SI','D'),
('1.1.03.005', 'Retenciones IRE Sufridas',             'SI','D'),
('1.1.04',     'Bienes de Cambio',                     'NO','D'),
('1.1.04.001', 'Mercaderias',                          'SI','D'),
('1.1.04.002', 'Medicamentos',                         'SI','D'),
('1.1.04.003', 'Insumos y Descartables',               'SI','D'),
('1.1.04.004', 'Alimentos Balanceados',                'SI','D'),
('1.1.05',     'Otros Creditos',                       'NO','D'),
('1.1.05.001', 'Anticipos a Proveedores',              'SI','D'),
('1.1.05.002', 'Anticipos al Personal',                'SI','D'),
('1.1.05.003', 'Gastos Pagados por Adelantado',        'SI','D'),
('1.2',        'ACTIVO NO CORRIENTE',                  'NO','D'),
('1.2.01',     'Bienes de Uso',                        'NO','D'),
('1.2.01.001', 'Inmuebles',                            'SI','D'),
('1.2.01.002', 'Muebles y Utiles',                     'SI','D'),
('1.2.01.003', 'Equipos de Veterinaria',               'SI','D'),
('1.2.01.004', 'Equipos de Informatica',               'SI','D'),
('1.2.01.005', 'Rodados',                              'SI','D'),
('1.2.02',     'Depreciaciones Acumuladas',            'NO','A'),
('1.2.02.001', '(-) Deprec. Acum. Inmuebles',          'SI','A'),
('1.2.02.002', '(-) Deprec. Acum. Muebles y Utiles',   'SI','A'),
('1.2.02.003', '(-) Deprec. Acum. Equipos Veterinaria','SI','A'),
('1.2.02.004', '(-) Deprec. Acum. Equipos Informatica','SI','A'),
('1.2.02.005', '(-) Deprec. Acum. Rodados',            'SI','A'),

/* ---------------------------------------------------------------- 2 PASIVO */
('2',          'PASIVO',                               'NO','A'),
('2.1',        'PASIVO CORRIENTE',                     'NO','A'),
('2.1.01',     'Deudas Comerciales',                   'NO','A'),
('2.1.01.001', 'Proveedores',                          'SI','A'),
('2.1.01.002', 'Proveedores del Exterior',             'SI','A'),
('2.1.02',     'Deudas Fiscales',                      'NO','A'),
('2.1.02.001', 'IVA Debito Fiscal 10%',                'SI','A'),
('2.1.02.002', 'IVA Debito Fiscal 5%',                 'SI','A'),
('2.1.02.003', 'IVA a Pagar',                          'SI','A'),
('2.1.02.004', 'IRE a Pagar',                          'SI','A'),
('2.1.02.005', 'Retenciones a Depositar',              'SI','A'),
('2.1.03',     'Deudas Laborales y Sociales',          'NO','A'),
('2.1.03.001', 'Sueldos a Pagar',                      'SI','A'),
('2.1.03.002', 'IPS a Pagar',                          'SI','A'),
('2.1.03.003', 'Aguinaldo a Pagar',                    'SI','A'),
('2.1.03.004', 'Vacaciones a Pagar',                   'SI','A'),
('2.1.04',     'Deudas Financieras',                   'NO','A'),
('2.1.04.001', 'Prestamos Bancarios Corto Plazo',      'SI','A'),
('2.1.04.002', 'Intereses a Pagar',                    'SI','A'),
('2.2',        'PASIVO NO CORRIENTE',                  'NO','A'),
('2.2.01',     'Deudas a Largo Plazo',                 'NO','A'),
('2.2.01.001', 'Prestamos Bancarios Largo Plazo',      'SI','A'),

/* ----------------------------------------------------------- 3 PATRIMONIO */
('3',          'PATRIMONIO NETO',                      'NO','A'),
('3.1',        'Capital',                              'NO','A'),
('3.1.01',     'Capital',                              'NO','A'),
('3.1.01.001', 'Capital Social',                       'SI','A'),
('3.1.01.002', 'Aportes no Capitalizados',             'SI','A'),
('3.2',        'Reservas',                             'NO','A'),
('3.2.01',     'Reservas',                             'NO','A'),
('3.2.01.001', 'Reserva Legal',                        'SI','A'),
('3.3',        'Resultados',                           'NO','A'),
('3.3.01',     'Resultados',                           'NO','A'),
('3.3.01.001', 'Resultados Acumulados',                'SI','A'),
('3.3.01.002', 'Resultado del Ejercicio',              'SI','A'),

/* ------------------------------------------------------------- 4 INGRESOS */
('4',          'INGRESOS',                             'NO','A'),
('4.1',        'Ingresos Operativos',                  'NO','A'),
('4.1.01',     'Venta de Productos',                   'NO','A'),
('4.1.01.001', 'Venta de Medicamentos',                'SI','A'),
('4.1.01.002', 'Venta de Alimentos Balanceados',       'SI','A'),
('4.1.01.003', 'Venta de Accesorios',                  'SI','A'),
('4.1.01.004', 'Venta de Productos Exentos',           'SI','A'),
('4.1.02',     'Servicios Veterinarios',               'NO','A'),
('4.1.02.001', 'Consultas',                            'SI','A'),
('4.1.02.002', 'Cirugias',                             'SI','A'),
('4.1.02.003', 'Internacion',                          'SI','A'),
('4.1.02.004', 'Vacunacion',                           'SI','A'),
('4.1.02.005', 'Analisis y Estudios',                  'SI','A'),
('4.1.02.006', 'Peluqueria y Bano',                    'SI','A'),
('4.1.03',     'Deducciones sobre Ventas',             'NO','D'),
('4.1.03.001', '(-) Devoluciones y Notas de Credito',  'SI','D'),
('4.1.03.002', '(-) Descuentos Concedidos',            'SI','D'),
('4.2',        'Ingresos No Operativos',               'NO','A'),
('4.2.01',     'Otros Ingresos',                       'NO','A'),
('4.2.01.001', 'Intereses Ganados',                    'SI','A'),
('4.2.01.002', 'Diferencia de Cambio Ganada',          'SI','A'),
('4.2.01.003', 'Otros Ingresos',                       'SI','A'),

/* --------------------------------------------------------------- 5 COSTOS */
('5',          'COSTOS',                               'NO','D'),
('5.1',        'Costo de Ventas',                      'NO','D'),
('5.1.01',     'Costo de Mercaderias Vendidas',        'NO','D'),
('5.1.01.001', 'Costo de Medicamentos Vendidos',       'SI','D'),
('5.1.01.002', 'Costo de Alimentos Vendidos',          'SI','D'),
('5.1.01.003', 'Costo de Accesorios Vendidos',         'SI','D'),
('5.1.02',     'Costo de Servicios',                   'NO','D'),
('5.1.02.001', 'Insumos Aplicados en Servicios',       'SI','D'),
('5.1.02.002', 'Honorarios Profesionales Veterinarios','SI','D'),

/* --------------------------------------------------------------- 6 GASTOS */
('6',          'GASTOS',                               'NO','D'),
('6.1',        'Gastos de Administracion',             'NO','D'),
('6.1.01',     'Personal',                             'NO','D'),
('6.1.01.001', 'Sueldos y Jornales',                   'SI','D'),
('6.1.01.002', 'Aguinaldo',                            'SI','D'),
('6.1.01.003', 'IPS Aporte Patronal',                  'SI','D'),
('6.1.01.004', 'Vacaciones',                           'SI','D'),
('6.1.01.005', 'Otros Beneficios al Personal',         'SI','D'),
('6.1.02',     'Servicios Basicos',                    'NO','D'),
('6.1.02.001', 'Alquileres',                           'SI','D'),
('6.1.02.002', 'Energia Electrica',                    'SI','D'),
('6.1.02.003', 'Agua',                                 'SI','D'),
('6.1.02.004', 'Telefono e Internet',                  'SI','D'),
('6.1.02.005', 'Limpieza y Seguridad',                 'SI','D'),
('6.1.03',     'Honorarios Profesionales',             'NO','D'),
('6.1.03.001', 'Honorarios Contables',                 'SI','D'),
('6.1.03.002', 'Honorarios Legales',                   'SI','D'),
('6.1.04',     'Gastos Generales',                     'NO','D'),
('6.1.04.001', 'Papeleria y Utiles',                   'SI','D'),
('6.1.04.002', 'Mantenimiento y Reparaciones',         'SI','D'),
('6.1.04.003', 'Combustible y Movilidad',              'SI','D'),
('6.1.04.004', 'Seguros',                              'SI','D'),
('6.1.04.005', 'Gastos de Representacion',             'SI','D'),
('6.1.05',     'Depreciaciones',                       'NO','D'),
('6.1.05.001', 'Depreciacion de Bienes de Uso',        'SI','D'),
('6.1.06',     'Tributos',                             'NO','D'),
('6.1.06.001', 'Impuestos Municipales (Patente)',      'SI','D'),
('6.1.06.002', 'Tasas y Contribuciones',               'SI','D'),
('6.1.06.003', 'IVA no Recuperable',                   'SI','D'),
('6.2',        'Gastos de Comercializacion',           'NO','D'),
('6.2.01',     'Comercializacion',                     'NO','D'),
('6.2.01.001', 'Publicidad y Promocion',               'SI','D'),
('6.2.01.002', 'Fletes y Envios',                      'SI','D'),
('6.2.01.003', 'Comisiones sobre Ventas',              'SI','D'),
('6.3',        'Gastos Financieros',                   'NO','D'),
('6.3.01',     'Financieros',                          'NO','D'),
('6.3.01.001', 'Intereses Bancarios',                  'SI','D'),
('6.3.01.002', 'Comisiones y Gastos Bancarios',        'SI','D'),
('6.3.01.003', 'Diferencia de Cambio Perdida',         'SI','D');


/* Se insertan en orden de codigo para que el padre siempre exista antes que
   la hija. nivel y grupo salen del codigo, no se escriben a mano. */
INSERT INTO dbo.Plan_Cuentas (codigo, nombre, nivel, grupo, imputable, naturaleza)
SELECT p.codigo, p.nombre,
       LEN(p.codigo) - LEN(REPLACE(p.codigo, '.', '')) + 1,
       LEFT(p.codigo, 1),
       p.imputable, p.naturaleza
FROM   @plan p
WHERE  NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas c WHERE c.codigo = p.codigo);

PRINT 'Cuentas sembradas: ' + CAST(@@ROWCOUNT AS varchar(10));


/* El padre se resuelve del texto del codigo: todo lo que esta antes del
   ultimo punto. Asi no hay forma de colgar una cuenta del padre equivocado.
   Se recalcula siempre, tambien para las que ya estaban. */
UPDATE h
   SET h.codigo_padre = p.codigo_cuenta
FROM dbo.Plan_Cuentas h
JOIN dbo.Plan_Cuentas p
  ON p.codigo = LEFT(h.codigo, LEN(h.codigo) - CHARINDEX('.', REVERSE(h.codigo)))
WHERE CHARINDEX('.', h.codigo) > 0
  AND (h.codigo_padre IS NULL OR h.codigo_padre <> p.codigo_cuenta);

PRINT 'Padres resueltos: ' + CAST(@@ROWCOUNT AS varchar(10));
GO

/* ===========================================================================
   LOTE 3 - dbo.RutaCuenta: la clave de ordenamiento

   Toma '1.1.01.001' y devuelve '000001.000001.000001.000001.'. Con eso el
   arbol sale siempre en orden, aunque un grupo llegue a tener mas de nueve
   rubros.

   Seis lugares por tramo y no tres: un tramo de cuatro digitos recortado a
   tres ordenaria mal y, peor, dos cuentas distintas quedarian con la misma
   ruta.
   =========================================================================== */
CREATE OR ALTER FUNCTION dbo.RutaCuenta(@codigo VARCHAR(20))
RETURNS VARCHAR(160)
AS
BEGIN
    DECLARE @r VARCHAR(160) = '';
    DECLARE @resto VARCHAR(20) = ISNULL(@codigo, '');
    DECLARE @seg VARCHAR(20);
    DECLARE @p INT;

    WHILE LEN(@resto) > 0
    BEGIN
        SET @p = CHARINDEX('.', @resto);
        IF @p > 0
        BEGIN
            SET @seg   = LEFT(@resto, @p - 1);
            SET @resto = SUBSTRING(@resto, @p + 1, 20);
        END
        ELSE
        BEGIN
            SET @seg   = @resto;
            SET @resto = '';
        END
        SET @r = @r + RIGHT(REPLICATE('0', 6) + @seg, 6) + '.';
    END

    RETURN @r;
END;
GO

/* Se calcula para todo lo que ya este cargado, incluida la siembra. */
UPDATE dbo.Plan_Cuentas
   SET ruta = dbo.RutaCuenta(codigo)
 WHERE ruta IS NULL OR ruta <> dbo.RutaCuenta(codigo);
PRINT 'Rutas calculadas: ' + CAST(@@ROWCOUNT AS varchar(10));
GO


/* ===========================================================================
   LOTE 4 - LEER EL PLAN

   Devuelve el arbol entero, ordenado, con dos datos que la pantalla necesita
   y no estan en la tabla:

     hijas       cuantas cuentas cuelgan de esta. Si tiene hijas no se puede
                 dar de baja ni volver imputable.
     movimientos cuantos asientos la usan. Hoy da 0 siempre porque todavia no
                 existe dbo.Asientos_Detalle; cuando exista, esta consulta
                 empieza a contestar sola y la cuenta deja de poder borrarse.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.buscar_plan_cuentas
    @incluir_bajas CHAR(2) = 'SI'
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @hay_asientos BIT =
        CASE WHEN OBJECT_ID('dbo.Asientos_Detalle') IS NULL THEN 0 ELSE 1 END;

    IF @hay_asientos = 0
    BEGIN
        SELECT  c.codigo_cuenta, c.codigo, c.nombre, c.codigo_padre, c.nivel,
                c.grupo, c.imputable, c.naturaleza, c.descripcion, c.fecha_baja,
                hijas = (SELECT COUNT(*) FROM dbo.Plan_Cuentas h
                          WHERE h.codigo_padre = c.codigo_cuenta),
                movimientos = 0
        FROM    dbo.Plan_Cuentas c
        WHERE   (@incluir_bajas = 'SI' OR c.fecha_baja IS NULL)
        ORDER   BY c.ruta;
        RETURN;
    END

    /* Con la tabla de asientos ya creada. Se escribe aparte y no con SQL
       dinamico: un procedimiento que se arma con cadenas no se puede
       revisar de un vistazo, y esto lo va a leer alguien dentro de un ano. */
    EXEC sp_executesql N'
        SELECT  c.codigo_cuenta, c.codigo, c.nombre, c.codigo_padre, c.nivel,
                c.grupo, c.imputable, c.naturaleza, c.descripcion, c.fecha_baja,
                hijas = (SELECT COUNT(*) FROM dbo.Plan_Cuentas h
                          WHERE h.codigo_padre = c.codigo_cuenta),
                movimientos = (SELECT COUNT(*) FROM dbo.Asientos_Detalle d
                                WHERE d.codigo_cuenta = c.codigo_cuenta)
        FROM    dbo.Plan_Cuentas c
        WHERE   (@ib = ''SI'' OR c.fecha_baja IS NULL)
        ORDER   BY c.ruta;',
        N'@ib CHAR(2)', @ib = @incluir_bajas;
END;
GO


/* ===========================================================================
   LOTE 5 - EL SIGUIENTE CODIGO LIBRE

   Para que la pantalla proponga el codigo en vez de pedirselo a alguien.
   Escribir codigos a mano es como se llega a huecos, repetidos y cuentas
   colgadas del padre equivocado.

   Devuelve el ultimo tramo usado + 1, con el mismo ancho que usan las
   hermanas: si las hermanas son '001','002', propone '003'; si son '01','02',
   propone '03'.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.siguiente_codigo_cuenta
    @codigo_padre INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cod_padre VARCHAR(20) =
        (SELECT codigo FROM dbo.Plan_Cuentas WHERE codigo_cuenta = @codigo_padre);

    IF @cod_padre IS NULL
    BEGIN
        SELECT codigo = CAST(NULL AS VARCHAR(20)),
               error  = 'No existe la cuenta padre.';
        RETURN;
    END

    /* El ultimo tramo de cada hermana, como numero y como texto. */
    DECLARE @ancho INT, @siguiente INT;

    SELECT  @ancho     = MAX(LEN(REVERSE(LEFT(REVERSE(h.codigo),
                              CHARINDEX('.', REVERSE(h.codigo)) - 1)))),
            @siguiente = MAX(TRY_CAST(REVERSE(LEFT(REVERSE(h.codigo),
                              CHARINDEX('.', REVERSE(h.codigo)) - 1)) AS INT))
    FROM    dbo.Plan_Cuentas h
    WHERE   h.codigo_padre = @codigo_padre
      AND   CHARINDEX('.', h.codigo) > 0;

    /* Sin hermanas todavia: el ancho lo decide el nivel. Los rubros del
       segundo nivel van de a un digito (1.1, 1.2) y de ahi para abajo con
       tres (1.1.01 es historico, las subcuentas usan 001). */
    IF @siguiente IS NULL
    BEGIN
        SET @siguiente = 1;
        SET @ancho = CASE WHEN CHARINDEX('.', @cod_padre) = 0 THEN 1 ELSE 3 END;
    END
    ELSE
        SET @siguiente = @siguiente + 1;

    SELECT codigo = @cod_padre + '.' + RIGHT(REPLICATE('0', @ancho)
                                           + CAST(@siguiente AS VARCHAR(10)), @ancho),
           error  = CAST(NULL AS VARCHAR(200));
END;
GO

/* ===========================================================================
   LOTE 6 - GUARDAR UNA CUENTA

   Aca viven las reglas. No en el javascript: el javascript avisa rapido,
   pero cualquiera puede mandar un POST sin pasar por la pantalla.

   LO QUE SE RECHAZA, Y POR QUE:

     - codigo o nombre vacios.
     - codigo repetido: es como se identifica la cuenta en todos lados.
     - el codigo no cuelga del padre: si el padre es '1.1.01', el codigo
       tiene que empezar con '1.1.01.'. Una cuenta cuyo codigo no coincide
       con su padre es una bomba de tiempo: el arbol se dibuja por el padre
       y el informe se ordena por el codigo, y van a decir cosas distintas.
     - una cuenta CON HIJAS marcada como imputable: se podria imputar contra
       el total y contra el detalle a la vez.
     - cambiarle el codigo a una cuenta que tiene hijas: dejaria a las hijas
       con un codigo que ya no cuelga de nadie.
     - cambiarle el codigo o el padre a una cuenta QUE YA TIENE ASIENTOS.
     - de nivel 1 (los seis grupos) no se crea ni se borra ninguno.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.GuardarCuenta
    @codigo_cuenta INT           = NULL,   -- NULL o 0 = alta
    @codigo        VARCHAR(20),
    @nombre        VARCHAR(120),
    @codigo_padre  INT           = NULL,
    @imputable     CHAR(2)       = 'SI',
    @naturaleza    CHAR(1)       = 'D',
    @descripcion   VARCHAR(255)  = NULL,
    @codusu        INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = LTRIM(RTRIM(@codigo));
    SET @nombre = LTRIM(RTRIM(@nombre));
    IF @codigo_cuenta = 0 SET @codigo_cuenta = NULL;

    IF @codigo = '' THROW 51001, 'La cuenta necesita un codigo.', 1;
    IF @nombre = '' THROW 51002, 'La cuenta necesita un nombre.', 1;
    IF @imputable  NOT IN ('SI','NO') THROW 51003, 'Imputable tiene que ser SI o NO.', 1;
    IF @naturaleza NOT IN ('D','A')   THROW 51004, 'La naturaleza tiene que ser D o A.', 1;

    /* El codigo solo puede tener digitos y puntos. Un espacio o una letra
       en el medio rompe el calculo de la ruta y el del padre. */
    IF @codigo LIKE '%[^0-9.]%' THROW 51005, 'El codigo solo puede tener numeros y puntos.', 1;
    IF @codigo LIKE '%..%' OR LEFT(@codigo,1) = '.' OR RIGHT(@codigo,1) = '.'
        THROW 51006, 'El codigo tiene un punto de mas o mal puesto.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Plan_Cuentas
                WHERE codigo = @codigo
                  AND (@codigo_cuenta IS NULL OR codigo_cuenta <> @codigo_cuenta))
        THROW 51007, 'Ya hay otra cuenta con ese codigo.', 1;

    /* ---- El padre ---- */
    DECLARE @cod_padre VARCHAR(20), @imp_padre CHAR(2), @nivel TINYINT;

    IF @codigo_padre IS NOT NULL
    BEGIN
        SELECT @cod_padre = codigo, @imp_padre = imputable
          FROM dbo.Plan_Cuentas WHERE codigo_cuenta = @codigo_padre;

        IF @cod_padre IS NULL THROW 51008, 'La cuenta padre no existe.', 1;

        IF @codigo_cuenta IS NOT NULL AND @codigo_padre = @codigo_cuenta
            THROW 51009, 'Una cuenta no puede colgar de si misma.', 1;

        IF @codigo NOT LIKE @cod_padre + '.%'
            THROW 51010, 'El codigo no cuelga del padre. Tiene que empezar con el codigo del padre y un punto.', 1;
    END
    ELSE
    BEGIN
        /* Sin padre = cuenta de nivel 1, uno de los seis grupos. */
        IF CHARINDEX('.', @codigo) > 0
            THROW 51011, 'Una cuenta con punto en el codigo necesita una cuenta padre.', 1;
        IF @codigo NOT IN ('1','2','3','4','5','6')
            THROW 51012, 'Los grupos son del 1 al 6 y ya estan todos creados.', 1;
    END

    SET @nivel = LEN(@codigo) - LEN(REPLACE(@codigo, '.', '')) + 1;

    /* ---- Reglas que dependen de lo que ya hay ---- */
    DECLARE @hijas INT = 0, @movs INT = 0;

    IF @codigo_cuenta IS NOT NULL
    BEGIN
        SELECT @hijas = COUNT(*) FROM dbo.Plan_Cuentas WHERE codigo_padre = @codigo_cuenta;

        IF OBJECT_ID('dbo.Asientos_Detalle') IS NOT NULL
        BEGIN
            DECLARE @n INT;
            EXEC sp_executesql
                N'SELECT @n = COUNT(*) FROM dbo.Asientos_Detalle WHERE codigo_cuenta = @c;',
                N'@c INT, @n INT OUTPUT', @c = @codigo_cuenta, @n = @n OUTPUT;
            SET @movs = ISNULL(@n, 0);
        END

        IF @hijas > 0 AND @imputable = 'SI'
            THROW 51013, 'Esta cuenta tiene subcuentas, asi que no puede ser imputable. Los asientos van contra las subcuentas.', 1;

        IF @hijas > 0 AND EXISTS (SELECT 1 FROM dbo.Plan_Cuentas
                                   WHERE codigo_cuenta = @codigo_cuenta AND codigo <> @codigo)
            THROW 51014, 'No se le puede cambiar el codigo a una cuenta que tiene subcuentas: las subcuentas quedarian colgadas.', 1;

        IF @movs > 0 AND EXISTS (SELECT 1 FROM dbo.Plan_Cuentas
                                  WHERE codigo_cuenta = @codigo_cuenta
                                    AND (codigo <> @codigo
                                     OR ISNULL(codigo_padre, -1) <> ISNULL(@codigo_padre, -1)))
            THROW 51015, 'Esta cuenta ya tiene asientos: no se le puede cambiar el codigo ni moverla de lugar. Se le puede cambiar el nombre.', 1;

        IF @movs > 0 AND @imputable = 'NO'
            THROW 51016, 'Esta cuenta ya tiene asientos, asi que tiene que seguir siendo imputable.', 1;
    END

    /* Si el padre era imputable y recien ahora le cuelga una hija, deja de
       serlo solo -salvo que ya tenga asientos, y ahi hay que frenar. */
    IF @codigo_padre IS NOT NULL AND @imp_padre = 'SI'
    BEGIN
        DECLARE @movs_padre INT = 0;
        IF OBJECT_ID('dbo.Asientos_Detalle') IS NOT NULL
        BEGIN
            DECLARE @m INT;
            EXEC sp_executesql
                N'SELECT @m = COUNT(*) FROM dbo.Asientos_Detalle WHERE codigo_cuenta = @c;',
                N'@c INT, @m INT OUTPUT', @c = @codigo_padre, @m = @m OUTPUT;
            SET @movs_padre = ISNULL(@m, 0);
        END

        IF @movs_padre > 0
            THROW 51017, 'La cuenta padre ya tiene asientos propios: no se le pueden colgar subcuentas. Elegi otro padre.', 1;

        UPDATE dbo.Plan_Cuentas SET imputable = 'NO' WHERE codigo_cuenta = @codigo_padre;
    END

    /* ---- Grabar ---- */
    IF @codigo_cuenta IS NULL
    BEGIN
        INSERT INTO dbo.Plan_Cuentas
            (codigo, nombre, codigo_padre, nivel, grupo, imputable, naturaleza,
             descripcion, ruta, codusu)
        VALUES
            (@codigo, @nombre, @codigo_padre, @nivel, LEFT(@codigo,1), @imputable,
             @naturaleza, NULLIF(@descripcion,''), dbo.RutaCuenta(@codigo), @codusu);

        SELECT codigo_cuenta = CAST(SCOPE_IDENTITY() AS INT), era_alta = 1;
    END
    ELSE
    BEGIN
        UPDATE dbo.Plan_Cuentas
           SET codigo               = @codigo,
               nombre               = @nombre,
               codigo_padre         = @codigo_padre,
               nivel                = @nivel,
               grupo                = LEFT(@codigo, 1),
               imputable            = @imputable,
               naturaleza           = @naturaleza,
               descripcion          = NULLIF(@descripcion, ''),
               ruta                 = dbo.RutaCuenta(@codigo),
               fecha_modificacion   = SYSDATETIME(),
               usuario_modificacion = @codusu
         WHERE codigo_cuenta = @codigo_cuenta;

        SELECT codigo_cuenta = @codigo_cuenta, era_alta = 0;
    END
END;
GO


/* ===========================================================================
   LOTE 7 - BAJA Y REACTIVACION

   LA BAJA ES LOGICA Y NO ES UNA PREFERENCIA: una cuenta con asientos no se
   puede borrar sin romper el libro. Se le pone fecha_baja: deja de ofrecerse
   para asientos nuevos y los viejos siguen pudiendo leerse.
   =========================================================================== */
CREATE OR ALTER PROCEDURE dbo.BajaCuenta
    @codigo_cuenta INT,
    @codusu        INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas WHERE codigo_cuenta = @codigo_cuenta)
        THROW 51020, 'Esa cuenta no existe.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Plan_Cuentas
                WHERE codigo_padre = @codigo_cuenta AND fecha_baja IS NULL)
        THROW 51021, 'Esta cuenta tiene subcuentas activas. Hay que dar de baja las subcuentas primero.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Plan_Cuentas WHERE codigo_cuenta = @codigo_cuenta AND nivel = 1)
        THROW 51022, 'Los seis grupos no se dan de baja.', 1;

    UPDATE dbo.Plan_Cuentas
       SET fecha_baja = SYSDATETIME(), usuario_modificacion = @codusu
     WHERE codigo_cuenta = @codigo_cuenta AND fecha_baja IS NULL;

    SELECT filas = @@ROWCOUNT;
END;
GO

CREATE OR ALTER PROCEDURE dbo.ReactivarCuenta
    @codigo_cuenta INT,
    @codusu        INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    /* No se puede reactivar una cuenta cuyo padre sigue dado de baja: el
       arbol quedaria con una rama viva colgando de una muerta. */
    IF EXISTS (SELECT 1 FROM dbo.Plan_Cuentas h
               JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = h.codigo_padre
               WHERE h.codigo_cuenta = @codigo_cuenta AND p.fecha_baja IS NOT NULL)
        THROW 51023, 'La cuenta padre esta dada de baja. Hay que reactivar la padre primero.', 1;

    UPDATE dbo.Plan_Cuentas
       SET fecha_baja = NULL, fecha_modificacion = SYSDATETIME(), usuario_modificacion = @codusu
     WHERE codigo_cuenta = @codigo_cuenta AND fecha_baja IS NOT NULL;

    SELECT filas = @@ROWCOUNT;
END;
GO

/* ===========================================================================
   LOTE 8 - LA ENTRADA EN EL MENU Y LOS PERMISOS

   Va en Contabilidad, primera, antes de Libros Fiscales: el plan es el
   cimiento y es lo que hay que mirar antes que nada.

   El modulo se busca POR NOMBRE y no por numero: el codmod no es el mismo
   en dos instalaciones y un numero escrito a mano cuelga la pantalla del
   modulo equivocado.
   =========================================================================== */
DECLARE @codmod INT = (SELECT TOP 1 codmod FROM dbo.Modulos
                       WHERE nommod = 'Contabilidad' ORDER BY codmod);

IF @codmod IS NULL
BEGIN
    PRINT 'ERROR: no existe el modulo "Contabilidad". Corre antes conexion/libros_fiscales.sql.';
    PRINT 'Los modulos que hay son:';
    SELECT codmod, nommod FROM dbo.Modulos ORDER BY codmod;
END
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../plan_cuentas/')
    BEGIN
        /* La columna "orden" la crea conexion/menu_orden.sql. Si todavia no
           esta, se inserta sin ella y la pantalla igual aparece. */
        IF COL_LENGTH('dbo.Submodulos', 'orden') IS NULL
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
            VALUES (@codmod, 'Plan de Cuentas',
                    'El arbol de cuentas contra el que se imputan los asientos',
                    '../plan_cuentas/');
        ELSE
            INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, orden)
            VALUES (@codmod, 'Plan de Cuentas',
                    'El arbol de cuentas contra el que se imputan los asientos',
                    '../plan_cuentas/', 1);

        PRINT 'Submodulo "Plan de Cuentas" creado.';
    END
    ELSE
        PRINT 'El submodulo "Plan de Cuentas" ya estaba.';

    /* Libros Fiscales y las demas de Contabilidad corren un lugar. */
    IF COL_LENGTH('dbo.Submodulos', 'orden') IS NOT NULL
    BEGIN
        UPDATE dbo.Submodulos SET orden = 2 WHERE url_menu = '../libros_fiscales/';
        UPDATE dbo.Submodulos SET orden = 3 WHERE url_menu = '../impuestos/';
        UPDATE dbo.Submodulos SET orden = 4 WHERE url_menu = '../timbrados/';
        UPDATE dbo.Submodulos SET orden = 5 WHERE url_menu = '../monedas/';
        UPDATE dbo.Submodulos SET orden = 6 WHERE url_menu = '../Cotizaciones/';
    END
END
GO

/* ---------------------------------------------------------------------------
   LOS PERMISOS

   Solo Administrador. El plan de cuentas no es un catalogo de operacion:
   quien lo toca cambia donde van a parar TODOS los asientos que se generen
   despues.

   OJO CON ESTE BLOQUE: en conexion/pantalla_motivos_ajuste.sql el mismo
   bloque quedo preguntando por url_menu = '../configuracion/' en vez de por
   su propia pantalla. Como esas filas ya existian, el NOT EXISTS las filtro
   todas y se insertaron CERO permisos. Por eso la pantalla de Motivos de
   Ajuste nunca aparecio en el menu, aunque el submodulo estaba creado.
   Aca la url es la propia, y abajo hay una comprobacion que lo verifica.
   --------------------------------------------------------------------------- */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL
                          ORDER BY codrol);

IF @rol_admin IS NULL
    PRINT 'ERROR: no existe el rol Administrador; no hay a quien darle el permiso.';
ELSE
BEGIN
    INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
    SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
    FROM   dbo.Submodulos s
    CROSS  JOIN dbo.Permisos p
    WHERE  s.url_menu = '../plan_cuentas/'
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

   Existir y estar bien no son lo mismo. Esto no pregunta si los objetos
   existen: pregunta si el plan quedo COHERENTE.
   =========================================================================== */
DECLARE @errores TABLE (que VARCHAR(80), detalle VARCHAR(400));

/* Los objetos */
INSERT INTO @errores
SELECT 'FALTA UN OBJETO', o.n
FROM (VALUES ('dbo.Plan_Cuentas'), ('dbo.RutaCuenta'), ('dbo.buscar_plan_cuentas'),
             ('dbo.siguiente_codigo_cuenta'), ('dbo.GuardarCuenta'),
             ('dbo.BajaCuenta'), ('dbo.ReactivarCuenta')) o(n)
WHERE OBJECT_ID(o.n) IS NULL;

/* Toda cuenta con punto tiene que tener padre */
INSERT INTO @errores
SELECT 'CUENTA SIN PADRE', codigo + ' - ' + nombre
FROM   dbo.Plan_Cuentas
WHERE  CHARINDEX('.', codigo) > 0 AND codigo_padre IS NULL;

/* El codigo tiene que colgar del padre */
INSERT INTO @errores
SELECT 'CODIGO QUE NO CUELGA DEL PADRE', h.codigo + ' bajo ' + p.codigo
FROM   dbo.Plan_Cuentas h JOIN dbo.Plan_Cuentas p ON p.codigo_cuenta = h.codigo_padre
WHERE  h.codigo NOT LIKE p.codigo + '.%';

/* Ninguna cuenta con hijas puede ser imputable */
INSERT INTO @errores
SELECT 'IMPUTABLE CON SUBCUENTAS', c.codigo + ' - ' + c.nombre
FROM   dbo.Plan_Cuentas c
WHERE  c.imputable = 'SI'
  AND  EXISTS (SELECT 1 FROM dbo.Plan_Cuentas h WHERE h.codigo_padre = c.codigo_cuenta);

/* Toda hoja tiene que ser imputable: si no, es una cuenta a la que no se
   puede imputar nada y que tampoco agrupa nada. No sirve para nada. */
INSERT INTO @errores
SELECT 'HOJA NO IMPUTABLE', c.codigo + ' - ' + c.nombre
FROM   dbo.Plan_Cuentas c
WHERE  c.imputable = 'NO'
  AND  NOT EXISTS (SELECT 1 FROM dbo.Plan_Cuentas h WHERE h.codigo_padre = c.codigo_cuenta);

/* La ruta tiene que estar calculada */
INSERT INTO @errores
SELECT 'SIN RUTA', codigo FROM dbo.Plan_Cuentas
WHERE ruta IS NULL OR ruta <> dbo.RutaCuenta(codigo);

/* El permiso, que es lo que falló en motivos_ajuste */
INSERT INTO @errores
SELECT 'LA PANTALLA NO LE APARECE A NADIE',
       'Submodulo creado pero sin ninguna fila en PermisosRoles'
WHERE EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../plan_cuentas/')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  JOIN dbo.Submodulos s ON s.codsubmod = pr.codsubmod
                  WHERE s.url_menu = '../plan_cuentas/');

IF EXISTS (SELECT 1 FROM @errores)
BEGIN
    PRINT '';
    PRINT '*** HAY PROBLEMAS. Mandame esta lista: ***';
    SELECT * FROM @errores;
END
ELSE
BEGIN
    PRINT '';
    PRINT '=== TODO BIEN ===';
END
GO

PRINT '';
PRINT '--- Resumen del plan por grupo ---';
SELECT  grupo,
        nombre_grupo = (SELECT TOP 1 nombre FROM dbo.Plan_Cuentas g
                         WHERE g.codigo = c.grupo),
        cuentas      = COUNT(*),
        imputables   = SUM(CASE WHEN imputable = 'SI' THEN 1 ELSE 0 END)
FROM    dbo.Plan_Cuentas c
GROUP   BY grupo
ORDER   BY grupo;
GO

PRINT '';
PRINT '--- El arbol, como lo va a mostrar la pantalla ---';
SELECT  REPLICATE('    ', nivel - 1) + codigo + '  ' + nombre AS cuenta,
        imputable, naturaleza
FROM    dbo.Plan_Cuentas
ORDER   BY ruta;
GO
