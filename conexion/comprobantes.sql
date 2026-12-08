/* =========================================================================
   comprobantes.sql   -   2026-09-27

   NUMERACION FISCAL: TIMBRADOS Y PUNTOS DE EXPEDICION

   La base compartida de las notas de credito, las notas de debito y las
   notas de remision: de donde sale el 001-001-0000123 y el timbrado que va
   impreso al lado.

   ORDEN DE EJECUCION: antes de notas_venta.sql, notas_proveedor.sql y
   remisiones.sql. Se puede correr cuando sea.

   CUATRO DECISIONES QUE VALE LA PENA DEJAR ESCRITAS

   A. EL NUMERO SE SACA CON UN SOLO UPDATE, NO CON UN SELECT + UPDATE. Dos
      cajeros emitiendo al mismo tiempo con un SELECT MAX se llevan el mismo
      numero, y un numero fiscal repetido es un problema con la SET, no un
      detalle. La forma correcta es un UPDATE con OUTPUT: el motor lo
      resuelve en una sola operacion atomica y nadie puede meterse en el
      medio.

   B. UN TIMBRADO POR TIPO DE COMPROBANTE Y PUNTO DE EXPEDICION. La factura,
      la nota de credito y la remision tienen numeraciones separadas, y cada
      punto de expedicion la suya. Por eso el unico es sobre
      (tipo, establecimiento, punto) y no sobre el numero de timbrado solo.

   C. SE CONTROLA LA VIGENCIA Y EL RANGO, Y SE AVISA ANTES DE QUE SE TERMINE.
      Un timbrado vencido o un numero fuera del rango autorizado invalida el
      comprobante. El SP lo rechaza con un mensaje que dice que hacer, en vez
      de emitir un papel que no sirve.

   D. ESTO NO TOCA LAS VENTAS. dbo.Ventas sigue con su numeracion interna
      VTA-000001 y sin timbrado, como estaba. Ponerle numeracion fiscal a la
      venta es otra decision, mas grande, y conviene tomarla aparte: ver los
      pendientes al final.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LOS TIMBRADOS
   ========================================================================= */
IF OBJECT_ID('dbo.Timbrados', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Timbrados (
        codigo_timbrado   INT IDENTITY(1,1) NOT NULL,
        tipo_comprobante  VARCHAR(20)  NOT NULL,   -- FACTURA | NOTA_CREDITO | NOTA_DEBITO | NOTA_REMISION
        numero_timbrado   VARCHAR(20)  NOT NULL,   -- el que da la SET
        establecimiento   CHAR(3)      NOT NULL CONSTRAINT DF_Timb_est  DEFAULT ('001'),
        punto_expedicion  CHAR(3)      NOT NULL CONSTRAINT DF_Timb_pto  DEFAULT ('001'),
        desde_numero      INT          NOT NULL CONSTRAINT DF_Timb_desde DEFAULT (1),
        hasta_numero      INT          NULL,       -- NULL = sin tope autorizado
        proximo_numero    INT          NOT NULL,   -- el que se va a usar en la proxima emision
        vigencia_desde    DATE         NOT NULL,
        vigencia_hasta    DATE         NULL,       -- NULL = sin vencimiento
        activo            BIT          NOT NULL CONSTRAINT DF_Timb_activo DEFAULT (1),
        observacion       VARCHAR(255) NULL,

        codusu               INT      NULL,
        fecha_alta           DATETIME NOT NULL CONSTRAINT DF_Timb_alta DEFAULT (GETDATE()),
        fecha_modificacion   DATETIME NULL,
        usuario_modificacion INT      NULL,
        fecha_baja           DATETIME NULL,

        CONSTRAINT PK_Timbrados PRIMARY KEY (codigo_timbrado),
        CONSTRAINT CK_Timb_tipo CHECK (tipo_comprobante IN
            ('FACTURA','NOTA_CREDITO','NOTA_DEBITO','NOTA_REMISION')),
        CONSTRAINT CK_Timb_rango CHECK (hasta_numero IS NULL OR hasta_numero >= desde_numero),
        CONSTRAINT CK_Timb_proximo CHECK (proximo_numero >= desde_numero),
        CONSTRAINT CK_Timb_vigencia CHECK (vigencia_hasta IS NULL OR vigencia_hasta >= vigencia_desde)
    );
    PRINT 'dbo.Timbrados creada.';
END
GO

/* Ver nota B. El unico va FILTRADO por fecha_baja: un timbrado dado de baja
   no tiene que bloquear la carga del que lo reemplaza, con el mismo punto de
   expedicion. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Timb_punto' AND object_id = OBJECT_ID('dbo.Timbrados'))
    CREATE UNIQUE INDEX UX_Timb_punto
        ON dbo.Timbrados (tipo_comprobante, establecimiento, punto_expedicion)
        WHERE activo = 1 AND fecha_baja IS NULL;
GO


/* =========================================================================
   2. DAR EL SIGUIENTE NUMERO

   Ver nota A: UN SOLO UPDATE con OUTPUT. `deleted.proximo_numero` es el
   valor que habia ANTES de sumar uno, o sea el numero que le toca a este
   comprobante. Entre el UPDATE y el OUTPUT no se puede meter nadie.

   Devuelve el numero formateado (001-001-0000123), el timbrado y su
   vigencia, que es lo que va impreso.

   DEVUELVE LO MISMO DE DOS FORMAS: como conjunto de resultados, para que lo
   lea la pantalla, y por PARAMETROS DE SALIDA, para que lo use otro
   procedimiento. Los de salida no son un adorno: capturar el conjunto desde
   otro SP obligaria a un INSERT ... EXEC, y este procedimiento usa
   UPDATE ... OUTPUT INTO adentro. Las dos cosas juntas son justo la
   combinacion que SQL Server no admite, y el error saldria recien al emitir
   la primera nota.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.SiguienteNumeroComprobante
    @tipo_comprobante  VARCHAR(20),
    @codigo_timbrado   INT = NULL OUTPUT,   -- entra vacio, vuelve con el que se uso
    @fecha             DATE = NULL,
    @numero_formateado VARCHAR(20) = NULL OUTPUT,
    @numero_timbrado   VARCHAR(20) = NULL OUTPUT,
    @numero            INT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    SET @fecha = ISNULL(@fecha, CAST(GETDATE() AS DATE));
    SET @tipo_comprobante = UPPER(LTRIM(RTRIM(ISNULL(@tipo_comprobante, ''))));

    SET @numero_formateado = NULL;
    SET @numero_timbrado   = NULL;
    SET @numero            = NULL;

    IF @tipo_comprobante NOT IN ('FACTURA','NOTA_CREDITO','NOTA_DEBITO','NOTA_REMISION')
        THROW 50001, N'Ese tipo de comprobante no existe.', 1;

    /* Si no se eligio timbrado, se toma el activo de ese tipo. Con mas de un
       punto de expedicion habilitado hay que elegir: emitir "por el que
       aparezca primero" es la clase de cosa que se descubre recien cuando la
       SET pregunta. */
    IF @codigo_timbrado IS NULL
    BEGIN
        DECLARE @cuantos INT = (SELECT COUNT(*) FROM dbo.Timbrados
                                WHERE tipo_comprobante = @tipo_comprobante
                                  AND activo = 1 AND fecha_baja IS NULL);

        IF @cuantos = 0
        BEGIN
            SET @msg = N'No hay ningun timbrado activo para ' + @tipo_comprobante
                     + N'. Cargalo en Timbrados antes de emitir.';
            THROW 50001, @msg, 1;
        END

        IF @cuantos > 1
            THROW 50001, N'Hay mas de un punto de expedicion activo para ese comprobante: elegi con cual emitir.', 1;

        SET @codigo_timbrado = (SELECT codigo_timbrado FROM dbo.Timbrados
                                WHERE tipo_comprobante = @tipo_comprobante
                                  AND activo = 1 AND fecha_baja IS NULL);
    END

    DECLARE @t_tipo VARCHAR(20), @t_desde DATE, @t_hasta DATE, @t_hasta_num INT,
            @t_activo BIT, @t_baja DATETIME;

    SELECT @t_tipo = tipo_comprobante, @t_desde = vigencia_desde, @t_hasta = vigencia_hasta,
           @t_hasta_num = hasta_numero, @t_activo = activo, @t_baja = fecha_baja
    FROM dbo.Timbrados WHERE codigo_timbrado = @codigo_timbrado;

    IF @t_tipo IS NULL
        THROW 50001, N'El timbrado no existe.', 1;

    IF @t_baja IS NOT NULL OR @t_activo = 0
        THROW 50001, N'Ese timbrado esta dado de baja: no se puede emitir con el.', 1;

    IF @t_tipo <> @tipo_comprobante
    BEGIN
        SET @msg = N'Ese timbrado es de ' + @t_tipo + N', no de ' + @tipo_comprobante + N'.';
        THROW 50001, @msg, 1;
    END

    /* Ver nota C. Un comprobante emitido fuera de vigencia no vale. */
    IF @fecha < @t_desde
    BEGIN
        SET @msg = N'El timbrado recien empieza a valer el ' + CONVERT(NVARCHAR(10), @t_desde, 103) + N'.';
        THROW 50001, @msg, 1;
    END

    IF @t_hasta IS NOT NULL AND @fecha > @t_hasta
    BEGIN
        SET @msg = N'El timbrado vencio el ' + CONVERT(NVARCHAR(10), @t_hasta, 103)
                 + N'. Cargá el nuevo en Timbrados antes de emitir.';
        THROW 50001, @msg, 1;
    END

    /* El UPDATE atomico. La condicion del rango va en el WHERE: si el
       timbrado ya se agoto, no actualiza nada y no entrega numero. */
    DECLARE @dado TABLE (numero INT);

    UPDATE dbo.Timbrados
    SET proximo_numero = proximo_numero + 1
    OUTPUT deleted.proximo_numero INTO @dado(numero)
    WHERE codigo_timbrado = @codigo_timbrado
      AND (hasta_numero IS NULL OR proximo_numero <= hasta_numero);

    SET @numero = (SELECT TOP 1 numero FROM @dado);

    IF @numero IS NULL
    BEGIN
        SET @msg = N'Se agoto la numeracion de ese timbrado (llego a '
                 + CAST(ISNULL(@t_hasta_num, 0) AS NVARCHAR(20))
                 + N'). Cargá un timbrado nuevo antes de emitir.';
        THROW 50001, @msg, 1;
    END

    SELECT @numero_formateado = t.establecimiento + '-' + t.punto_expedicion + '-'
                              + RIGHT('0000000' + CAST(@numero AS VARCHAR(10)), 7),
           @numero_timbrado   = t.numero_timbrado
    FROM dbo.Timbrados t
    WHERE t.codigo_timbrado = @codigo_timbrado;

    SELECT t.codigo_timbrado,
           t.tipo_comprobante,
           t.numero_timbrado,
           t.establecimiento,
           t.punto_expedicion,
           @numero AS numero,
           /* Lo que va impreso. */
           t.establecimiento + '-' + t.punto_expedicion + '-'
               + RIGHT('0000000' + CAST(@numero AS VARCHAR(10)), 7) AS numero_formateado,
           t.vigencia_desde,
           t.vigencia_hasta,
           /* Ver nota C: avisar ANTES de que se termine, no cuando ya paso. */
           CASE WHEN t.hasta_numero IS NULL THEN NULL
                ELSE t.hasta_numero - @numero END AS quedan
    FROM dbo.Timbrados t
    WHERE t.codigo_timbrado = @codigo_timbrado;
END;
GO


/* =========================================================================
   3. LEER LOS TIMBRADOS

   Cada fila dice su situacion con una PALABRA: VIGENTE, POR VENCER,
   VENCIDO, AGOTADO, POR AGOTARSE, DE BAJA. El color acompaña; quien imprime
   esta lista la lee en blanco y negro.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_timbrados
    @tipo_comprobante VARCHAR(20) = NULL,
    @solo_activos     BIT         = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT t.codigo_timbrado, t.tipo_comprobante, t.numero_timbrado,
           t.establecimiento, t.punto_expedicion,
           t.establecimiento + '-' + t.punto_expedicion AS punto,
           t.desde_numero, t.hasta_numero, t.proximo_numero,
           t.establecimiento + '-' + t.punto_expedicion + '-'
               + RIGHT('0000000' + CAST(t.proximo_numero AS VARCHAR(10)), 7) AS proximo_formateado,
           t.vigencia_desde, t.vigencia_hasta, t.activo, t.observacion,
           CASE WHEN t.hasta_numero IS NULL THEN NULL
                ELSE t.hasta_numero - t.proximo_numero + 1 END AS quedan,
           CASE
               WHEN t.fecha_baja IS NOT NULL OR t.activo = 0            THEN 'DE BAJA'
               WHEN t.vigencia_hasta IS NOT NULL
                    AND t.vigencia_hasta < @hoy                          THEN 'VENCIDO'
               WHEN t.hasta_numero IS NOT NULL
                    AND t.proximo_numero > t.hasta_numero                THEN 'AGOTADO'
               WHEN t.hasta_numero IS NOT NULL
                    AND t.hasta_numero - t.proximo_numero + 1 <= 50      THEN 'POR AGOTARSE'
               WHEN t.vigencia_hasta IS NOT NULL
                    AND t.vigencia_hasta <= DATEADD(DAY, 30, @hoy)       THEN 'POR VENCER'
               ELSE 'VIGENTE'
           END AS situacion,
           u.nomusu AS cargado_por, t.fecha_alta
    FROM dbo.Timbrados t
    LEFT JOIN dbo.Usuarios u ON u.codusu = t.codusu
    WHERE (@tipo_comprobante IS NULL OR @tipo_comprobante = ''
           OR t.tipo_comprobante = @tipo_comprobante)
      AND (@solo_activos = 0 OR (t.activo = 1 AND t.fecha_baja IS NULL))
    ORDER BY t.tipo_comprobante, t.establecimiento, t.punto_expedicion, t.codigo_timbrado DESC;
END;
GO


/* =========================================================================
   4. CARGAR O EDITAR UN TIMBRADO

   proximo_numero se puede mover a mano SOLO hacia adelante y solo mientras
   no se emitio nada con ese timbrado. Retroceder la numeracion es emitir dos
   comprobantes con el mismo numero.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarTimbrado
    @UsuarioID        INT,
    @codigo_timbrado  INT          = NULL,
    @tipo_comprobante VARCHAR(20),
    @numero_timbrado  VARCHAR(20),
    @establecimiento  CHAR(3)      = '001',
    @punto_expedicion CHAR(3)      = '001',
    @desde_numero     INT          = 1,
    @hasta_numero     INT          = NULL,
    @proximo_numero   INT          = NULL,
    @vigencia_desde   DATE         = NULL,
    @vigencia_hasta   DATE         = NULL,
    @activo           BIT          = 1,
    @observacion      VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    SET @tipo_comprobante = UPPER(LTRIM(RTRIM(ISNULL(@tipo_comprobante, ''))));
    SET @numero_timbrado  = NULLIF(LTRIM(RTRIM(ISNULL(@numero_timbrado, ''))), '');
    SET @vigencia_desde   = ISNULL(@vigencia_desde, CAST(GETDATE() AS DATE));
    SET @desde_numero     = ISNULL(NULLIF(@desde_numero, 0), 1);
    SET @proximo_numero   = ISNULL(@proximo_numero, @desde_numero);

    IF @tipo_comprobante NOT IN ('FACTURA','NOTA_CREDITO','NOTA_DEBITO','NOTA_REMISION')
        THROW 50001, N'Ese tipo de comprobante no existe.', 1;

    IF @numero_timbrado IS NULL
        THROW 50001, N'Falta el numero de timbrado.', 1;

    /* Tres digitos y solo digitos: es el formato del establecimiento y del
       punto de expedicion, y con otra cosa el numero impreso sale torcido. */
    IF @establecimiento  IS NULL OR @establecimiento  NOT LIKE '[0-9][0-9][0-9]'
        THROW 50001, N'El establecimiento tiene que ser de tres digitos, por ejemplo 001.', 1;

    IF @punto_expedicion IS NULL OR @punto_expedicion NOT LIKE '[0-9][0-9][0-9]'
        THROW 50001, N'El punto de expedicion tiene que ser de tres digitos, por ejemplo 001.', 1;

    IF @hasta_numero IS NOT NULL AND @hasta_numero < @desde_numero
        THROW 50001, N'El numero final no puede ser menor que el inicial.', 1;

    IF @proximo_numero < @desde_numero
        THROW 50001, N'El proximo numero no puede ser menor que el inicial del rango.', 1;

    IF @vigencia_hasta IS NOT NULL AND @vigencia_hasta < @vigencia_desde
        THROW 50001, N'La vigencia no puede terminar antes de empezar.', 1;

    /* ---------- alta ---------- */
    IF @codigo_timbrado IS NULL
    BEGIN
        IF @activo = 1 AND EXISTS (SELECT 1 FROM dbo.Timbrados
                                   WHERE tipo_comprobante = @tipo_comprobante
                                     AND establecimiento  = @establecimiento
                                     AND punto_expedicion = @punto_expedicion
                                     AND activo = 1 AND fecha_baja IS NULL)
        BEGIN
            SET @msg = N'Ya hay un timbrado activo de ' + @tipo_comprobante + N' para el punto '
                     + @establecimiento + N'-' + @punto_expedicion
                     + N'. Dale de baja al viejo antes de activar el nuevo.';
            THROW 50001, @msg, 1;
        END

        INSERT INTO dbo.Timbrados
            (tipo_comprobante, numero_timbrado, establecimiento, punto_expedicion,
             desde_numero, hasta_numero, proximo_numero, vigencia_desde, vigencia_hasta,
             activo, observacion, codusu, fecha_alta)
        VALUES
            (@tipo_comprobante, @numero_timbrado, @establecimiento, @punto_expedicion,
             @desde_numero, @hasta_numero, @proximo_numero, @vigencia_desde, @vigencia_hasta,
             ISNULL(@activo, 1), NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_timbrado = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        DECLARE @actual INT, @emitidos BIT;

        SELECT @actual = proximo_numero,
               @emitidos = CASE WHEN proximo_numero > desde_numero THEN 1 ELSE 0 END
        FROM dbo.Timbrados WHERE codigo_timbrado = @codigo_timbrado;

        IF @actual IS NULL
            THROW 50001, N'El timbrado no existe.', 1;

        /* Ver el comentario del encabezado de esta seccion. */
        IF @proximo_numero < @actual
            THROW 50001, N'El proximo numero no se puede retroceder: emitirias dos comprobantes con el mismo numero.', 1;

        IF @emitidos = 1 AND @desde_numero <> (SELECT desde_numero FROM dbo.Timbrados WHERE codigo_timbrado = @codigo_timbrado)
            THROW 50001, N'Ya se emitio con este timbrado: el numero inicial del rango no se puede cambiar.', 1;

        IF @activo = 1 AND EXISTS (SELECT 1 FROM dbo.Timbrados
                                   WHERE tipo_comprobante = @tipo_comprobante
                                     AND establecimiento  = @establecimiento
                                     AND punto_expedicion = @punto_expedicion
                                     AND activo = 1 AND fecha_baja IS NULL
                                     AND codigo_timbrado <> @codigo_timbrado)
            THROW 50001, N'Ya hay otro timbrado activo para ese mismo punto de expedicion.', 1;

        UPDATE dbo.Timbrados
        SET tipo_comprobante     = @tipo_comprobante,
            numero_timbrado      = @numero_timbrado,
            establecimiento      = @establecimiento,
            punto_expedicion     = @punto_expedicion,
            desde_numero         = @desde_numero,
            hasta_numero         = @hasta_numero,
            proximo_numero       = @proximo_numero,
            vigencia_desde       = @vigencia_desde,
            vigencia_hasta       = @vigencia_hasta,
            activo               = ISNULL(@activo, 1),
            observacion          = NULLIF(LTRIM(RTRIM(@observacion)), ''),
            fecha_modificacion   = GETDATE(),
            usuario_modificacion = @UsuarioID
        WHERE codigo_timbrado = @codigo_timbrado;
    END

    SELECT codigo_timbrado, tipo_comprobante, numero_timbrado,
           establecimiento + '-' + punto_expedicion AS punto, proximo_numero
    FROM dbo.Timbrados WHERE codigo_timbrado = @codigo_timbrado;
END;
GO


CREATE OR ALTER PROCEDURE dbo.DarDeBajaTimbrado
    @UsuarioID       INT,
    @codigo_timbrado INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Timbrados
                   WHERE codigo_timbrado = @codigo_timbrado AND fecha_baja IS NULL)
        THROW 50001, N'El timbrado no existe o ya estaba dado de baja.', 1;

    /* No se borra: los comprobantes ya emitidos apuntan aca y tienen que
       poder decir con que timbrado salieron. */
    UPDATE dbo.Timbrados
    SET activo = 0, fecha_baja = GETDATE(), usuario_modificacion = @UsuarioID
    WHERE codigo_timbrado = @codigo_timbrado;

    SELECT @codigo_timbrado AS codigo_timbrado;
END;
GO


/* Los timbrados activos, para los combos de las pantallas de emision. */
CREATE OR ALTER PROCEDURE dbo.buscar_timbrados_activos
    @tipo_comprobante VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT t.codigo_timbrado, t.numero_timbrado,
           t.establecimiento + '-' + t.punto_expedicion AS punto,
           t.establecimiento + '-' + t.punto_expedicion + '-'
               + RIGHT('0000000' + CAST(t.proximo_numero AS VARCHAR(10)), 7) AS proximo_formateado,
           t.vigencia_hasta,
           CASE WHEN t.hasta_numero IS NULL THEN NULL
                ELSE t.hasta_numero - t.proximo_numero + 1 END AS quedan
    FROM dbo.Timbrados t
    WHERE t.tipo_comprobante = @tipo_comprobante
      AND t.activo = 1 AND t.fecha_baja IS NULL
      AND t.vigencia_desde <= @hoy
      AND (t.vigencia_hasta IS NULL OR t.vigencia_hasta >= @hoy)
      AND (t.hasta_numero IS NULL OR t.proximo_numero <= t.hasta_numero)
    ORDER BY t.establecimiento, t.punto_expedicion;
END;
GO


/* =========================================================================
   5. EL MENU  -  modulo 6 = Configuracion
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 6 AND url_menu = '../timbrados/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (6, 'Timbrados', 'Numeracion fiscal de notas y remisiones', '../timbrados/');
GO

;WITH st(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 6 AND url_menu = '../timbrados/'
),
permisos_t(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Actualizar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT 1, s.codsubmod, p.codper, 'SI'
FROM st s CROSS JOIN permisos_t p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = 1 AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos de Timbrados al dia (solo Administrador).';
GO


/* =========================================================================
   6. COMPROBACION
   ========================================================================= */
DECLARE @faltan NVARCHAR(600) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Timbrados'), ('dbo.SiguienteNumeroComprobante'),
             ('dbo.buscar_timbrados'), ('dbo.buscar_timbrados_activos'),
             ('dbo.GuardarTimbrado'), ('dbo.DarDeBajaTimbrado')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan + N'-- busca el error mas arriba en la pestana Messages.';
    THROW 50001, @faltan, 1;
END

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'UX_Timb_punto' AND object_id = OBJECT_ID('dbo.Timbrados'))
    THROW 50001, N'Falta UX_Timb_punto: sin ese indice se pueden activar dos timbrados para el mismo punto.', 1;

PRINT 'Comprobantes: 1 tabla, 1 indice y 5 procedimientos al dia.';
GO

PRINT '--- timbrados cargados (hay que cargar al menos uno por tipo antes de emitir) ---';
SELECT tipo_comprobante, numero_timbrado,
       establecimiento + '-' + punto_expedicion AS punto, proximo_numero, vigencia_hasta
FROM dbo.Timbrados WHERE fecha_baja IS NULL
ORDER BY tipo_comprobante;
GO


/* =========================================================================
   7. PENDIENTES CONSCIENTES

   - HAY QUE CARGAR LOS TIMBRADOS antes de emitir la primera nota o
     remision. Se hace desde Configuracion > Timbrados, o a mano:

       EXEC dbo.GuardarTimbrado
            @UsuarioID = 1, @tipo_comprobante = 'NOTA_CREDITO',
            @numero_timbrado = '12345678', @establecimiento = '001',
            @punto_expedicion = '001', @desde_numero = 1, @hasta_numero = 1000,
            @vigencia_desde = '2026-01-01', @vigencia_hasta = '2026-12-31';

     Y lo mismo para NOTA_DEBITO y NOTA_REMISION.

   - LA VENTA SIGUE SIN TIMBRADO. dbo.Ventas usa VTA-000001 interno. Ponerle
     numeracion fiscal significa tocar GuardarVenta y decidir que pasa con
     las ventas ya hechas: es una decision aparte, no un agregado.

   - FACTURA ELECTRONICA (e-Kuatia): esto es numeracion de talonario
     preimpreso o autoimpresor. La factura electronica no numera asi -el CDC
     lo asigna el sistema de la SET- asi que si algun dia se va para ese
     lado, esta tabla queda para el historico y la numeracion pasa a venir
     de afuera.

   - NO SE CONTROLA EL SALTO DE NUMERACION. Si un comprobante se anula, su
     numero queda usado y no se reutiliza, que es lo correcto. Lo que no hay
     es un informe de "numeros emitidos vs. anulados" para presentar.
   ========================================================================= */
