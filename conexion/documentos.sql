/* =========================================================================
   documentos.sql   -   2026-09-27

   RECETAS Y CERTIFICADOS IMPRIMIBLES

   El papel que hoy se hace a mano: la receta que se lleva el dueno, el
   certificado de vacunacion, el certificado de salud para viajar.

   ORDEN DE EJECUCION: despues de clinica.sql (ya corrio: Atenciones,
   Aplicaciones, Tipos_Vacuna y Turnos estan creadas).

   TRES DECISIONES QUE VALE LA PENA DEJAR ESCRITAS

   A. LO QUE SE IMPRIME SE GUARDA. Un certificado no es una consulta que se
      arma al vuelo cada vez que se abre: es un documento que alguien firmo
      un dia y que puede tener que reimprimirse igual meses despues.

      El caso claro es el certificado de vacunacion. Si se armara leyendo
      las aplicaciones de HOY, reimprimir el del mes pasado mostraria
      vacunas que en ese momento no estaban puestas: el papel diria una
      cosa distinta de la que se firmo. Por eso la consulta de impresion
      filtra las aplicaciones con `ap.fecha <= d.fecha`.

   B. EL MEDICAMENTO DE UNA RECETA NO TIENE QUE ESTAR EN EL CATALOGO. Se
      receta lo que hace falta, venda o no la veterinaria. Por eso la linea
      guarda una DESCRIPCION de texto y el codigo_producto es opcional:
      sirve solo cuando ademas se vende.

   C. LOS DATOS DE LA VETERINARIA VAN EN dbo.Configuracion. No hay tabla de
      empresa en el sistema -dbo.empleados son personas, no la clinica-, y
      crear una tabla de una sola fila para seis datos es mas maquinaria que
      la que el problema pide. Configuracion ya existe, ya tiene su funcion
      de lectura y ya se edita.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LOS DATOS QUE VAN EN EL ENCABEZADO DEL PAPEL
   ========================================================================= */
INSERT INTO dbo.Configuracion (clave, valor, descripcion, valores_validos)
SELECT n.clave, n.valor, n.descripcion, NULL
FROM (VALUES
    ('clinica_nombre',    'VETERINARIA', 'Nombre de la veterinaria, como sale impreso en recetas y certificados.'),
    ('clinica_ruc',       '',            'RUC de la veterinaria. Vacio = no se imprime esa linea.'),
    ('clinica_direccion', '',            'Direccion que sale en el encabezado de los documentos impresos.'),
    ('clinica_telefono',  '',            'Telefono que sale en el encabezado de los documentos impresos.'),
    ('clinica_ciudad',    '',            'Ciudad. Se usa en la linea de la firma: "Ciudad, 27 de setiembre de 2026".'),
    ('clinica_pie',       '',            'Texto libre al pie de los documentos impresos. Vacio = no se imprime.')
) n(clave, valor, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Configuracion c WHERE c.clave = n.clave);
GO

PRINT 'Configuracion de la clinica sembrada.';
GO

/* La matricula del veterinario: sin eso una receta no vale nada. */
IF COL_LENGTH('dbo.Usuarios', 'matricula') IS NULL
BEGIN
    ALTER TABLE dbo.Usuarios ADD matricula VARCHAR(30) NULL;
    PRINT 'dbo.Usuarios.matricula creada.';
END
GO


/* =========================================================================
   2. EL DOCUMENTO
   ========================================================================= */
IF OBJECT_ID('dbo.Documentos_Clinicos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Documentos_Clinicos (
        codigo_documento   INT IDENTITY(1,1) NOT NULL,
        numero_documento   VARCHAR(20)   NULL,          -- 'DOC-000001'
        tipo               VARCHAR(20)   NOT NULL,      -- RECETA | CERT_VACUNACION | CERT_SALUD | CONSTANCIA
        fecha              DATE          NOT NULL,
        codmasc            INT           NOT NULL,
        codclie            INT           NULL,          -- el dueno del dia del documento
        codigo_atencion    INT           NULL,          -- si salio de una consulta
        codigo_veterinario INT           NULL,
        matricula          VARCHAR(30)   NULL,          -- copiada al firmar; ver nota A
        diagnostico        VARCHAR(500)  NULL,
        cuerpo             VARCHAR(4000) NULL,          -- el texto que se imprime; ver nota A
        vigencia_hasta     DATE          NULL,          -- los certificados de salud vencen
        observacion        VARCHAR(500)  NULL,

        codusu             INT           NOT NULL,
        fecha_alta         DATETIME      NOT NULL CONSTRAINT DF_DocClin_alta DEFAULT (GETDATE()),
        fecha_baja         DATETIME      NULL,
        usuario_baja       INT           NULL,
        motivo_anulacion   VARCHAR(255)  NULL,

        CONSTRAINT PK_Documentos_Clinicos PRIMARY KEY (codigo_documento),
        CONSTRAINT FK_DocClin_Mascota  FOREIGN KEY (codmasc)            REFERENCES dbo.Mascotas (codmasc),
        CONSTRAINT FK_DocClin_Cliente  FOREIGN KEY (codclie)            REFERENCES dbo.Clientes (codclie),
        CONSTRAINT FK_DocClin_Atencion FOREIGN KEY (codigo_atencion)    REFERENCES dbo.Atenciones (codigo_atencion),
        CONSTRAINT FK_DocClin_Vet      FOREIGN KEY (codigo_veterinario) REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT FK_DocClin_Usuario  FOREIGN KEY (codusu)             REFERENCES dbo.Usuarios (codusu),
        CONSTRAINT CK_DocClin_tipo CHECK (tipo IN ('RECETA','CERT_VACUNACION','CERT_SALUD','CONSTANCIA')),
        CONSTRAINT CK_DocClin_vigencia CHECK (vigencia_hasta IS NULL OR vigencia_hasta >= fecha)
    );
    PRINT 'dbo.Documentos_Clinicos creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_DocClin_numero' AND object_id = OBJECT_ID('dbo.Documentos_Clinicos'))
    CREATE UNIQUE INDEX UX_DocClin_numero ON dbo.Documentos_Clinicos (numero_documento)
        WHERE numero_documento IS NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_DocClin_mascota' AND object_id = OBJECT_ID('dbo.Documentos_Clinicos'))
    CREATE INDEX IX_DocClin_mascota ON dbo.Documentos_Clinicos (codmasc, fecha DESC)
        INCLUDE (tipo) WHERE fecha_baja IS NULL;
GO


/* =========================================================================
   3. LAS LINEAS DE LA RECETA

   descripcion es NOT NULL y codigo_producto es opcional: se receta lo que
   hace falta, venda o no la veterinaria. Ver nota B del encabezado.
   ========================================================================= */
IF OBJECT_ID('dbo.Documentos_Clinicos_Detalle', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Documentos_Clinicos_Detalle (
        codigo_detalle   INT IDENTITY(1,1) NOT NULL,
        codigo_documento INT           NOT NULL,
        orden            INT           NOT NULL CONSTRAINT DF_DocClinDet_orden DEFAULT (1),
        codigo_producto  INT           NULL,       -- solo si ademas se vende
        descripcion      VARCHAR(200)  NOT NULL,   -- el medicamento, como se escribe en la receta
        dosis            VARCHAR(100)  NULL,       -- '1 comprimido', '0,5 ml'
        frecuencia       VARCHAR(100)  NULL,       -- 'cada 12 horas'
        duracion         VARCHAR(100)  NULL,       -- 'por 7 dias'
        indicaciones     VARCHAR(255)  NULL,       -- 'con comida'

        CONSTRAINT PK_DocClinDet PRIMARY KEY (codigo_detalle),
        CONSTRAINT FK_DocClinDet_Doc FOREIGN KEY (codigo_documento)
            REFERENCES dbo.Documentos_Clinicos (codigo_documento),
        CONSTRAINT FK_DocClinDet_Producto FOREIGN KEY (codigo_producto)
            REFERENCES dbo.productos (codigo_producto)
    );
    PRINT 'dbo.Documentos_Clinicos_Detalle creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_DocClinDet_doc' AND object_id = OBJECT_ID('dbo.Documentos_Clinicos_Detalle'))
    CREATE INDEX IX_DocClinDet_doc ON dbo.Documentos_Clinicos_Detalle (codigo_documento, orden);
GO


/* =========================================================================
   4. GUARDAR

   @lineas: [{"descripcion":"Amoxicilina 500mg","dosis":"1 comprimido",
              "frecuencia":"cada 12 horas","duracion":"por 7 dias",
              "indicaciones":"con comida","codigo_producto":null}, ...]

   Un documento NO se edita despues de emitido: se anula y se hace otro. Un
   papel firmado que cambia de contenido sin dejar rastro no sirve como
   respaldo de nada.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarDocumentoClinico
    @UsuarioID          INT,
    @tipo               VARCHAR(20),
    @codmasc            INT,
    @codigo_atencion    INT           = NULL,
    @codigo_veterinario INT           = NULL,
    @fecha              DATE          = NULL,
    @diagnostico        VARCHAR(500)  = NULL,
    @cuerpo             VARCHAR(4000) = NULL,
    @vigencia_hasta     DATE          = NULL,
    @observacion        VARCHAR(500)  = NULL,
    @lineas             NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    SET @fecha = ISNULL(@fecha, CAST(GETDATE() AS DATE));
    SET @tipo  = UPPER(LTRIM(RTRIM(ISNULL(@tipo, ''))));

    IF @tipo NOT IN ('RECETA','CERT_VACUNACION','CERT_SALUD','CONSTANCIA')
        THROW 50001, N'Ese tipo de documento no existe.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND fecha_baja IS NULL)
        THROW 50001, N'La mascota no existe o esta dada de baja.', 1;

    IF @fecha > DATEADD(DAY, 1, CAST(GETDATE() AS DATE))
        THROW 50001, N'La fecha del documento esta en el futuro.', 1;

    IF @vigencia_hasta IS NOT NULL AND @vigencia_hasta < @fecha
        THROW 50001, N'La vigencia no puede terminar antes de la fecha del documento.', 1;

    IF @codigo_atencion IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.Atenciones
                       WHERE codigo_atencion = @codigo_atencion AND fecha_baja IS NULL)
        THROW 50001, N'La atencion indicada no existe o esta anulada.', 1;

    IF @lineas IS NOT NULL AND ISJSON(@lineas) <> 1
        THROW 50001, N'El detalle del documento llego mal armado.', 1;

    DECLARE @l TABLE (
        orden           INT IDENTITY(1,1),
        codigo_producto INT,
        descripcion     VARCHAR(200),
        dosis           VARCHAR(100),
        frecuencia      VARCHAR(100),
        duracion        VARCHAR(100),
        indicaciones    VARCHAR(255)
    );

    IF @lineas IS NOT NULL
        INSERT INTO @l (codigo_producto, descripcion, dosis, frecuencia, duracion, indicaciones)
        SELECT j.codigo_producto,
               NULLIF(LTRIM(RTRIM(j.descripcion)), ''),
               NULLIF(LTRIM(RTRIM(j.dosis)), ''),
               NULLIF(LTRIM(RTRIM(j.frecuencia)), ''),
               NULLIF(LTRIM(RTRIM(j.duracion)), ''),
               NULLIF(LTRIM(RTRIM(j.indicaciones)), '')
        FROM OPENJSON(@lineas)
        WITH (codigo_producto INT          '$.codigo_producto',
              descripcion     VARCHAR(200) '$.descripcion',
              dosis           VARCHAR(100) '$.dosis',
              frecuencia      VARCHAR(100) '$.frecuencia',
              duracion        VARCHAR(100) '$.duracion',
              indicaciones    VARCHAR(255) '$.indicaciones') j;

    DELETE FROM @l WHERE descripcion IS NULL;

    /* Una receta sin nada recetado es un papel en blanco con una firma. */
    IF @tipo = 'RECETA' AND NOT EXISTS (SELECT 1 FROM @l)
        THROW 50001, N'Una receta necesita al menos un medicamento.', 1;

    SELECT TOP 1 @msg = N'El producto ' + CAST(l.codigo_producto AS NVARCHAR(20)) + N' no existe.'
    FROM @l l
    WHERE l.codigo_producto IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM dbo.productos p WHERE p.codigo_producto = l.codigo_producto);
    IF @msg IS NOT NULL THROW 50001, @msg, 1;

    DECLARE @codclie INT = (SELECT codclie FROM dbo.Mascotas WHERE codmasc = @codmasc);

    /* La matricula se COPIA al firmar. Si el veterinario la cambia el mes
       que viene, el papel ya emitido conserva la que tenia ese dia. */
    DECLARE @matricula VARCHAR(30) = (SELECT matricula FROM dbo.Usuarios WHERE codusu = @codigo_veterinario);

    DECLARE @codigo_documento INT, @numero VARCHAR(20);

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.Documentos_Clinicos
            (tipo, fecha, codmasc, codclie, codigo_atencion, codigo_veterinario, matricula,
             diagnostico, cuerpo, vigencia_hasta, observacion, codusu, fecha_alta)
        VALUES
            (@tipo, @fecha, @codmasc, @codclie, @codigo_atencion, @codigo_veterinario, @matricula,
             NULLIF(LTRIM(RTRIM(@diagnostico)), ''), NULLIF(LTRIM(RTRIM(@cuerpo)), ''),
             @vigencia_hasta, NULLIF(LTRIM(RTRIM(@observacion)), ''), @UsuarioID, GETDATE());

        SET @codigo_documento = SCOPE_IDENTITY();
        SET @numero = 'DOC-' + RIGHT('000000' + CAST(@codigo_documento AS VARCHAR(10)), 6);

        UPDATE dbo.Documentos_Clinicos SET numero_documento = @numero
        WHERE codigo_documento = @codigo_documento;

        INSERT INTO dbo.Documentos_Clinicos_Detalle
            (codigo_documento, orden, codigo_producto, descripcion, dosis, frecuencia, duracion, indicaciones)
        SELECT @codigo_documento, l.orden, l.codigo_producto, l.descripcion,
               l.dosis, l.frecuencia, l.duracion, l.indicaciones
        FROM @l l
        ORDER BY l.orden;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT codigo_documento, numero_documento, tipo
    FROM dbo.Documentos_Clinicos WHERE codigo_documento = @codigo_documento;
END;
GO


CREATE OR ALTER PROCEDURE dbo.AnularDocumentoClinico
    @UsuarioID        INT,
    @codigo_documento INT,
    @motivo           VARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Documentos_Clinicos
                   WHERE codigo_documento = @codigo_documento AND fecha_baja IS NULL)
        THROW 50001, N'El documento no existe o ya esta anulado.', 1;

    UPDATE dbo.Documentos_Clinicos
    SET fecha_baja       = GETDATE(),
        usuario_baja     = @UsuarioID,
        motivo_anulacion = NULLIF(LTRIM(RTRIM(@motivo)), '')
    WHERE codigo_documento = @codigo_documento;

    SELECT @codigo_documento AS codigo_documento;
END;
GO


/* =========================================================================
   5. LEER UN DOCUMENTO PARA IMPRIMIRLO

   Devuelve CUATRO conjuntos: datos de la clinica, cabecera, detalle, y las
   aplicaciones que la mascota tenia AL MOMENTO DE EMITIRLO.

   `ap.fecha <= d.fecha` es la linea que hace que reimprimir un certificado
   viejo muestre lo que decia entonces y no lo de hoy. Ver nota A.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_documento_clinico
    @numero_documento VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @cd INT = (SELECT TOP 1 codigo_documento FROM dbo.Documentos_Clinicos
                       WHERE numero_documento = @numero_documento ORDER BY codigo_documento);

    SELECT dbo.ObtenerConfiguracion('clinica_nombre',    'VETERINARIA') AS clinica_nombre,
           dbo.ObtenerConfiguracion('clinica_ruc',       '')            AS clinica_ruc,
           dbo.ObtenerConfiguracion('clinica_direccion', '')            AS clinica_direccion,
           dbo.ObtenerConfiguracion('clinica_telefono',  '')            AS clinica_telefono,
           dbo.ObtenerConfiguracion('clinica_ciudad',    '')            AS clinica_ciudad,
           dbo.ObtenerConfiguracion('clinica_pie',       '')            AS clinica_pie;

    SELECT d.codigo_documento, d.numero_documento, d.tipo, d.fecha,
           d.codmasc, m.nommasc, m.sexo, m.color, m.microchip, m.FechaNacimiento,
           m.peso_actual, m.castrado,
           ISNULL(e.nombre_especie, m.Especie) AS nombre_especie,
           ISNULL(r.nombre_raza,    m.Raza)    AS nombre_raza,
           CASE WHEN m.FechaNacimiento IS NULL THEN NULL
                ELSE DATEDIFF(MONTH, m.FechaNacimiento, d.fecha) END AS edad_meses,
           d.codclie, c.nomclie, c.documento, c.direclie, c.telclie,
           d.codigo_atencion, a.numero_atencion,
           d.codigo_veterinario, uv.nomusu AS veterinario, d.matricula,
           d.diagnostico, d.cuerpo, d.vigencia_hasta, d.observacion,
           d.fecha_alta, u.nomusu AS emitido_por,
           d.fecha_baja, d.motivo_anulacion,
           CASE WHEN d.fecha_baja IS NULL THEN 0 ELSE 1 END AS anulado
    FROM dbo.Documentos_Clinicos d
    LEFT JOIN dbo.Mascotas   m  ON m.codmasc = d.codmasc
    LEFT JOIN dbo.Especies   e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas      r  ON r.codigo_raza    = m.codigo_raza
    LEFT JOIN dbo.Clientes   c  ON c.codclie = d.codclie
    LEFT JOIN dbo.Atenciones a  ON a.codigo_atencion = d.codigo_atencion
    LEFT JOIN dbo.Usuarios   uv ON uv.codusu = d.codigo_veterinario
    LEFT JOIN dbo.Usuarios   u  ON u.codusu  = d.codusu
    WHERE d.codigo_documento = @cd;

    SELECT dd.codigo_detalle, dd.orden, dd.codigo_producto, dd.descripcion,
           dd.dosis, dd.frecuencia, dd.duracion, dd.indicaciones
    FROM dbo.Documentos_Clinicos_Detalle dd
    WHERE dd.codigo_documento = @cd
    ORDER BY dd.orden;

    /* Las vacunas que la mascota tenia AL MOMENTO de emitir el documento. */
    SELECT tv.nombre_tipo_vacuna,
           CASE WHEN tv.es_desparasitacion = 1 THEN 'DESPARASITACION' ELSE 'VACUNA' END AS clase,
           ap.fecha, ap.dosis_numero, ap.proxima_fecha, ap.numero_lote,
           uv.nomusu AS veterinario
    FROM dbo.Documentos_Clinicos d
    JOIN dbo.Aplicaciones ap ON ap.codmasc = d.codmasc
                            AND ap.fecha_baja IS NULL
                            AND ap.fecha <= d.fecha
    LEFT JOIN dbo.Tipos_Vacuna tv ON tv.codigo_tipo_vacuna = ap.codigo_tipo_vacuna
    LEFT JOIN dbo.Usuarios     uv ON uv.codusu = ap.codigo_veterinario
    WHERE d.codigo_documento = @cd
    ORDER BY ap.fecha DESC, tv.nombre_tipo_vacuna;
END;
GO


CREATE OR ALTER PROCEDURE dbo.buscar_documentos_clinicos
    @codmasc INT         = NULL,
    @tipo    VARCHAR(20) = NULL,
    @desde   DATE        = NULL,
    @hasta   DATE        = NULL,
    @texto   VARCHAR(80) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);
    DECLARE @t VARCHAR(82) = CASE WHEN NULLIF(LTRIM(RTRIM(ISNULL(@texto,''))), '') IS NULL
                                  THEN NULL ELSE '%' + LTRIM(RTRIM(@texto)) + '%' END;

    SELECT d.codigo_documento, d.numero_documento, d.tipo, d.fecha,
           d.codmasc, m.nommasc, ISNULL(e.nombre_especie, m.Especie) AS nombre_especie,
           d.codclie, c.nomclie, c.telclie,
           uv.nomusu AS veterinario, d.matricula,
           d.diagnostico, d.vigencia_hasta,
           (SELECT COUNT(*) FROM dbo.Documentos_Clinicos_Detalle dd
            WHERE dd.codigo_documento = d.codigo_documento) AS lineas,
           /* La palabra, no solo el color: la vigencia se lee, no se adivina. */
           CASE WHEN d.vigencia_hasta IS NULL                   THEN 'SIN VENCIMIENTO'
                WHEN d.vigencia_hasta <  @hoy                   THEN 'VENCIDO'
                WHEN d.vigencia_hasta <= DATEADD(DAY, 15, @hoy) THEN 'POR VENCER'
                ELSE 'VIGENTE' END AS vigencia,
           a.numero_atencion
    FROM dbo.Documentos_Clinicos d
    LEFT JOIN dbo.Mascotas   m  ON m.codmasc = d.codmasc
    LEFT JOIN dbo.Especies   e  ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Clientes   c  ON c.codclie = d.codclie
    LEFT JOIN dbo.Usuarios   uv ON uv.codusu = d.codigo_veterinario
    LEFT JOIN dbo.Atenciones a  ON a.codigo_atencion = d.codigo_atencion
    WHERE d.fecha_baja IS NULL
      AND (@codmasc IS NULL OR d.codmasc = @codmasc)
      AND (@tipo IS NULL OR @tipo = '' OR d.tipo = @tipo)
      AND (@desde IS NULL OR d.fecha >= @desde)
      AND (@hasta IS NULL OR d.fecha <= @hasta)
      AND (@t IS NULL OR d.numero_documento LIKE @t OR m.nommasc LIKE @t
                      OR c.nomclie LIKE @t OR d.diagnostico LIKE @t)
    ORDER BY d.fecha DESC, d.codigo_documento DESC;
END;
GO


/* Lo que hace falta para ARMAR un documento nuevo: los datos de la clinica
   para la vista previa, la ficha de la mascota, lo que tiene aplicado hoy
   (para el certificado de vacunacion) y sus ultimas atenciones. */
CREATE OR ALTER PROCEDURE dbo.datos_para_documento
    @codmasc INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(GETDATE() AS DATE);

    SELECT dbo.ObtenerConfiguracion('clinica_nombre',    'VETERINARIA') AS clinica_nombre,
           dbo.ObtenerConfiguracion('clinica_ruc',       '')            AS clinica_ruc,
           dbo.ObtenerConfiguracion('clinica_direccion', '')            AS clinica_direccion,
           dbo.ObtenerConfiguracion('clinica_telefono',  '')            AS clinica_telefono,
           dbo.ObtenerConfiguracion('clinica_ciudad',    '')            AS clinica_ciudad;

    SELECT m.codmasc, m.nommasc, m.sexo, m.color, m.microchip, m.peso_actual,
           m.castrado, m.FechaNacimiento,
           ISNULL(e.nombre_especie, m.Especie) AS nombre_especie,
           ISNULL(r.nombre_raza,    m.Raza)    AS nombre_raza,
           CASE WHEN m.FechaNacimiento IS NULL THEN NULL
                ELSE DATEDIFF(MONTH, m.FechaNacimiento, @hoy) END AS edad_meses,
           m.codclie, c.nomclie, c.documento, c.direclie, c.telclie
    FROM dbo.Mascotas m
    LEFT JOIN dbo.Especies e ON e.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas    r ON r.codigo_raza    = m.codigo_raza
    LEFT JOIN dbo.Clientes c ON c.codclie = m.codclie
    WHERE m.codmasc = @codmasc;

    SELECT tv.nombre_tipo_vacuna,
           CASE WHEN tv.es_desparasitacion = 1 THEN 'DESPARASITACION' ELSE 'VACUNA' END AS clase,
           ap.fecha, ap.dosis_numero, ap.proxima_fecha, ap.numero_lote,
           CASE WHEN ap.proxima_fecha IS NULL  THEN 'SIN REFUERZO'
                WHEN ap.proxima_fecha <  @hoy  THEN 'ATRASADA'
                WHEN ap.proxima_fecha =  @hoy  THEN 'LE TOCA HOY'
                ELSE 'AL DIA' END AS situacion
    FROM dbo.Aplicaciones ap
    LEFT JOIN dbo.Tipos_Vacuna tv ON tv.codigo_tipo_vacuna = ap.codigo_tipo_vacuna
    WHERE ap.codmasc = @codmasc AND ap.fecha_baja IS NULL
    ORDER BY ap.fecha DESC;

    SELECT TOP 20 a.codigo_atencion, a.numero_atencion, a.fecha, a.motivo, a.diagnostico
    FROM dbo.Atenciones a
    WHERE a.codmasc = @codmasc AND a.fecha_baja IS NULL
    ORDER BY a.fecha DESC;
END;
GO


/* =========================================================================
   6. EL MENU

   Modulo 8 = Clinica. No se carga nada en dbo.campos: como el resto del
   modulo de clinica, esta pantalla no usa el motor de grillas -no hay una
   sola tabla que listar, la busqueda arranca por mascota- sino su propia
   consulta.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 8 AND url_menu = '../documentos/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (8, 'Recetas y Certificados', 'El papel que se lleva el dueno', '../documentos/');
GO

;WITH sd(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 8 AND url_menu = '../documentos/'
),
roles_d(codrol) AS (
    SELECT 1
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Empleado'
),
permisos_d(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_d r CROSS JOIN sd s CROSS JOIN permisos_d p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulo y permisos de Documentos al dia.';
GO


/* =========================================================================
   7. COMPROBACION

   SSMS corre lote por lote y SIGUE despues de un error: sin esto, el
   script puede "terminar bien" con la mitad de los objetos sin crear.
   ========================================================================= */
DECLARE @faltan NVARCHAR(600) = N'';

SELECT @faltan = @faltan + CASE WHEN OBJECT_ID(n.nombre) IS NULL THEN n.nombre + N'  ' ELSE N'' END
FROM (VALUES ('dbo.Documentos_Clinicos'), ('dbo.Documentos_Clinicos_Detalle'),
             ('dbo.GuardarDocumentoClinico'), ('dbo.AnularDocumentoClinico'),
             ('dbo.buscar_documento_clinico'), ('dbo.buscar_documentos_clinicos'),
             ('dbo.datos_para_documento')) n(nombre);

IF LEN(@faltan) > 0
BEGIN
    SET @faltan = N'FALTAN OBJETOS: ' + @faltan + N'-- busca el error mas arriba en la pestana Messages.';
    THROW 50001, @faltan, 1;
END

IF COL_LENGTH('dbo.Usuarios', 'matricula') IS NULL
    THROW 50001, N'Falta dbo.Usuarios.matricula: el ALTER no entro.', 1;

IF NOT EXISTS (SELECT 1 FROM dbo.Configuracion WHERE clave = 'clinica_nombre')
    THROW 50001, N'No se sembro la configuracion de la clinica.', 1;

PRINT 'Documentos: 2 tablas, 1 ALTER, 6 claves de configuracion y 5 procedimientos al dia.';
GO

PRINT '--- completa estos datos antes de imprimir el primer papel ---';
SELECT clave, valor FROM dbo.Configuracion WHERE clave LIKE 'clinica_%' ORDER BY clave;
GO


/* =========================================================================
   8. PENDIENTES CONSCIENTES

   - COMPLETAR LOS DATOS DE LA CLINICA antes de imprimir:
       UPDATE dbo.Configuracion SET valor = 'Veterinaria X'  WHERE clave = 'clinica_nombre';
       UPDATE dbo.Configuracion SET valor = 'Avda. ... 123'  WHERE clave = 'clinica_direccion';
       ... y clinica_ruc, clinica_telefono, clinica_ciudad.
     Sin nombre y direccion el encabezado sale casi vacio.
   - LA MATRICULA del veterinario tambien:
       UPDATE dbo.Usuarios SET matricula = 'MV 1234' WHERE codusu = ...;
     Se copia al documento al emitirlo, asi que cambiarla despues no toca
     los papeles ya firmados.
   - LOGO en el encabezado: hoy no hay donde guardar una imagen. Se podria
     poner la ruta de un archivo en Configuracion.
   - QR de verificacion: hoy el papel se firma a mano, como el que
     reemplaza. Si algun dia hace falta, el numero_documento ya es unico.
   - Un documento NO se edita: se anula y se hace otro. Es a proposito.
   ========================================================================= */
