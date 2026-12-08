/* =========================================================================
   clientes_mascotas.sql   -   2026-09-24

   CLIENTES y MASCOTAS: los dos modulos ya tenian tabla y procedimientos en
   la base, pero no tenian pantalla, ni menu, ni auditoria, y las grillas
   estaban muertas. Este script deja las dos cosas completas.

   LO QUE HABIA (relevado el 2026-09-24 con diag_clientes_v1..v4.php)
     - dbo.Clientes:  codclie, nomclie, direclie, telclie, mailclie. Nada mas.
     - dbo.Mascotas:  codmasc, codclie (NULL), nommasc, Especie, Raza,
                      FechaNacimiento. Especie y Raza, texto libre.
     - 9 procedimientos viejos. NADIE los llamaba: se reviso todo el arbol
       del proyecto (diag_clientes_v3.php) y solo aparecen nombrados en
       campos_faltantes_v1.php y en Claude outputs/limpiar_procedimientos.sql,
       que justamente los daba por muertos.
     - Ni Clientes ni Mascotas estaban en dbo.Submodulos: no habia menu.

   LOS TRES PROBLEMAS QUE HABIA QUE ARREGLAR SI O SI

   1. guardar_mascotas IDENTIFICABA LA MASCOTA POR SU NOMBRE:
          set @codmasc = (select codmasc from mascotas where nommasc=@nommasc)
      Dos clientes con un perro llamado "Firulais" y el segundo PISA al
      primero. Y si ya hay dos, el subquery revienta. Lo mismo con el dueno,
      que lo buscaba por nomclie. Es perdida de datos garantizada.

   2. eliminar_clientes / eliminar_mascotas hacian DELETE fisico. Con la FK
      FK__Citas__codmasc en NO_ACTION, borrar una mascota con citas tira un
      error crudo de SQL Server en la cara del usuario. Y se pierde la
      historia clinica, que es justo lo que una veterinaria no puede perder.

   3. LAS GRILLAS NO CARGABAN. dbo.listar arma la consulta asi:
          @orden  = nomcamp de la fila con orden = 1     -> era NULL
          @tablas = camposjoin donde camposjoin <> 'null' -> era NULL
      Con cualquiera de los dos en NULL, @sql entero queda NULL y no se
      ejecuta nada ("The active result for the query contains no fields").
      Las 11 filas de campos de CLIENTES y MASCOTAS tenian orden NULL y el
      texto 'null' en camposjoin. Es el mismo bug que tuvo Compras.
      (PROVEEDORES sigue igual: ver la nota del final.)

   LO QUE DECIDIO MARCO (2026-09-24)
     - Especie y Raza pasan a ser CATALOGOS, con la raza colgando de la
       especie: se elige "Canino" y el combo de razas muestra solo razas
       caninas. Lo que ya estaba cargado como texto se migra.
     - Clientes suma: documento (CI/RUC) con unico, ciudad, estado,
       telefono alternativo y observaciones.
     - Mascotas suma: sexo, castrado, color, peso actual, microchip con
       unico, y fallecida + fecha.

   DECISIONES DE DISENO
     - Baja LOGICA en las dos tablas, como el resto del sistema. No se borra
       un cliente que tiene mascotas activas, ni una mascota que tiene citas:
       el procedimiento lo explica en castellano en vez de dejar salir el
       error del motor.
     - Las columnas viejas Mascotas.Especie y Mascotas.Raza NO se borran.
       Quedan con los datos que tenian, por si hay que mirar atras, pero ya
       no las usa nadie. El DROP queda escrito y comentado al final.
     - El unico de documento y el de microchip son INDICES FILTRADOS: solo
       aplican a filas vivas y con valor. Asi dos clientes sin documento
       cargado no chocan entre si.

   Es idempotente. Va por SSMS: el usuario de la aplicacion no tiene DDL.

   Regla del proyecto: un lote se COMPILA ENTERO antes de ejecutarse. Cada
   tabla, cada columna nueva y cada procedimiento van separados por GO: un
   procedimiento que nombra una columna creada en el MISMO lote no compila.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* =========================================================================
   1. CATALOGO DE ESPECIES
   ========================================================================= */
IF OBJECT_ID('dbo.Especies', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Especies (
        codigo_especie       INT IDENTITY(1,1) NOT NULL,
        nombre_especie       VARCHAR(50)  NOT NULL,
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_Especies_alta DEFAULT (GETDATE()),
        codusu               INT          NULL,
        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,
        fecha_baja           DATETIME     NULL,

        CONSTRAINT PK_Especies PRIMARY KEY (codigo_especie),
        CONSTRAINT UQ_Especies_nombre UNIQUE (nombre_especie)
    );
    PRINT 'dbo.Especies creada.';
END
GO

/* =========================================================================
   2. CATALOGO DE RAZAS - cuelga de la especie

   El unico es (especie, nombre): "Mestizo" puede existir en Canino y en
   Felino sin chocar, que es justo lo que se quiere.
   ========================================================================= */
IF OBJECT_ID('dbo.Razas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Razas (
        codigo_raza          INT IDENTITY(1,1) NOT NULL,
        codigo_especie       INT          NOT NULL,
        nombre_raza          VARCHAR(60)  NOT NULL,
        fecha_alta           DATETIME     NOT NULL CONSTRAINT DF_Razas_alta DEFAULT (GETDATE()),
        codusu               INT          NULL,
        fecha_modificacion   DATETIME     NULL,
        usuario_modificacion INT          NULL,
        fecha_baja           DATETIME     NULL,

        CONSTRAINT PK_Razas PRIMARY KEY (codigo_raza),
        CONSTRAINT FK_Razas_Especie FOREIGN KEY (codigo_especie) REFERENCES dbo.Especies (codigo_especie),
        CONSTRAINT UQ_Razas_especie_nombre UNIQUE (codigo_especie, nombre_raza)
    );
    PRINT 'dbo.Razas creada.';
END
GO

/* Especies de arranque. Solo si la tabla esta vacia: correr el script de
   nuevo no pisa lo que la veterinaria haya cargado despues. */
IF NOT EXISTS (SELECT 1 FROM dbo.Especies)
BEGIN
    INSERT INTO dbo.Especies (nombre_especie) VALUES
    ('CANINO'), ('FELINO'), ('AVE'), ('CONEJO'), ('ROEDOR'),
    ('REPTIL'), ('PEZ'), ('EQUINO'), ('BOVINO'), ('PORCINO'), ('OTRO');
    PRINT 'Especies de arranque cargadas.';
END
GO

/* Razas de arranque para las dos especies que mas se ven. MESTIZO va en
   todas: es la respuesta mas frecuente en un mostrador. */
IF NOT EXISTS (SELECT 1 FROM dbo.Razas)
BEGIN
    DECLARE @can INT = (SELECT codigo_especie FROM dbo.Especies WHERE nombre_especie = 'CANINO');
    DECLARE @fel INT = (SELECT codigo_especie FROM dbo.Especies WHERE nombre_especie = 'FELINO');

    INSERT INTO dbo.Razas (codigo_especie, nombre_raza)
    SELECT @can, r FROM (VALUES ('MESTIZO'),('LABRADOR'),('GOLDEN RETRIEVER'),('CANICHE'),
                                ('PASTOR ALEMAN'),('BULLDOG'),('CHIHUAHUA'),('PITBULL'),
                                ('BOXER'),('COCKER SPANIEL'),('DACHSHUND'),('SCHNAUZER'),
                                ('SHIH TZU'),('YORKSHIRE'),('ROTTWEILER'),('BEAGLE')) v(r)
    WHERE @can IS NOT NULL;

    INSERT INTO dbo.Razas (codigo_especie, nombre_raza)
    SELECT @fel, r FROM (VALUES ('MESTIZO'),('SIAMES'),('PERSA'),('ANGORA'),
                                ('MAINE COON'),('BENGALI'),('ESFINGE')) v(r)
    WHERE @fel IS NOT NULL;

    /* Las demas especies arrancan al menos con SIN DEFINIR, para que el
       combo de razas nunca quede vacio y bloquee la carga. */
    INSERT INTO dbo.Razas (codigo_especie, nombre_raza)
    SELECT e.codigo_especie, 'SIN DEFINIR'
    FROM dbo.Especies e
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Razas r WHERE r.codigo_especie = e.codigo_especie);

    PRINT 'Razas de arranque cargadas.';
END
GO

/* =========================================================================
   3. CLIENTES: columnas nuevas

   Una por una y con IF: asi el script se puede correr de nuevo sin error, y
   si alguna ya existia no se toca.
   ========================================================================= */
IF COL_LENGTH('dbo.Clientes', 'documento') IS NULL
    ALTER TABLE dbo.Clientes ADD documento VARCHAR(20) NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'telclie2') IS NULL
    ALTER TABLE dbo.Clientes ADD telclie2 VARCHAR(25) NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'observacion') IS NULL
    ALTER TABLE dbo.Clientes ADD observacion VARCHAR(500) NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'codciu') IS NULL
    ALTER TABLE dbo.Clientes ADD codciu INT NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'codesta') IS NULL
    ALTER TABLE dbo.Clientes ADD codesta INT NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'fecha_alta') IS NULL
    ALTER TABLE dbo.Clientes ADD fecha_alta DATETIME NULL CONSTRAINT DF_Clientes_alta DEFAULT (GETDATE());
GO
IF COL_LENGTH('dbo.Clientes', 'codusu') IS NULL
    ALTER TABLE dbo.Clientes ADD codusu INT NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'fecha_modificacion') IS NULL
    ALTER TABLE dbo.Clientes ADD fecha_modificacion DATETIME NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'usuario_modificacion') IS NULL
    ALTER TABLE dbo.Clientes ADD usuario_modificacion INT NULL;
GO
IF COL_LENGTH('dbo.Clientes', 'fecha_baja') IS NULL
    ALTER TABLE dbo.Clientes ADD fecha_baja DATETIME NULL;
GO

/* Las filas que ya estaban no tienen fecha_alta: se les pone una para que
   la columna sirva para ordenar. Y las deja en "Activo", para que la
   columna ESTADO de la grilla no salga vacia para los que ya existian. */
UPDATE dbo.Clientes SET fecha_alta = GETDATE() WHERE fecha_alta IS NULL;
UPDATE dbo.Clientes
SET codesta = (SELECT MIN(codesta) FROM dbo.estados WHERE nomesta = 'Activo')
WHERE codesta IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Clientes_Ciudad')
    ALTER TABLE dbo.Clientes ADD CONSTRAINT FK_Clientes_Ciudad
        FOREIGN KEY (codciu) REFERENCES dbo.ciudad (codciu);
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Clientes_Estado')
    ALTER TABLE dbo.Clientes ADD CONSTRAINT FK_Clientes_Estado
        FOREIGN KEY (codesta) REFERENCES dbo.estados (codesta);
GO

/* Un documento no se repite ENTRE CLIENTES VIVOS Y CON DOCUMENTO CARGADO.
   El indice filtrado es lo que permite que muchos clientes sin documento
   convivan: sin el WHERE, todos los NULL chocarian entre si. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Clientes_documento' AND object_id = OBJECT_ID('dbo.Clientes'))
    CREATE UNIQUE INDEX UX_Clientes_documento ON dbo.Clientes (documento)
        WHERE documento IS NOT NULL AND fecha_baja IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Clientes_nombre' AND object_id = OBJECT_ID('dbo.Clientes'))
    CREATE INDEX IX_Clientes_nombre ON dbo.Clientes (nomclie) INCLUDE (telclie, fecha_baja);
GO

/* =========================================================================
   4. MASCOTAS: columnas nuevas
   ========================================================================= */
IF COL_LENGTH('dbo.Mascotas', 'codigo_especie') IS NULL
    ALTER TABLE dbo.Mascotas ADD codigo_especie INT NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'codigo_raza') IS NULL
    ALTER TABLE dbo.Mascotas ADD codigo_raza INT NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'sexo') IS NULL
    ALTER TABLE dbo.Mascotas ADD sexo CHAR(1) NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'castrado') IS NULL
    ALTER TABLE dbo.Mascotas ADD castrado BIT NOT NULL CONSTRAINT DF_Mascotas_castrado DEFAULT (0);
GO
IF COL_LENGTH('dbo.Mascotas', 'color') IS NULL
    ALTER TABLE dbo.Mascotas ADD color VARCHAR(50) NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'peso_actual') IS NULL
    ALTER TABLE dbo.Mascotas ADD peso_actual DECIMAL(9,3) NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'microchip') IS NULL
    ALTER TABLE dbo.Mascotas ADD microchip VARCHAR(30) NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'fallecida') IS NULL
    ALTER TABLE dbo.Mascotas ADD fallecida BIT NOT NULL CONSTRAINT DF_Mascotas_fallecida DEFAULT (0);
GO
IF COL_LENGTH('dbo.Mascotas', 'fecha_fallecimiento') IS NULL
    ALTER TABLE dbo.Mascotas ADD fecha_fallecimiento DATE NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'observacion') IS NULL
    ALTER TABLE dbo.Mascotas ADD observacion VARCHAR(500) NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'fecha_alta') IS NULL
    ALTER TABLE dbo.Mascotas ADD fecha_alta DATETIME NULL CONSTRAINT DF_Mascotas_alta DEFAULT (GETDATE());
GO
IF COL_LENGTH('dbo.Mascotas', 'codusu') IS NULL
    ALTER TABLE dbo.Mascotas ADD codusu INT NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'fecha_modificacion') IS NULL
    ALTER TABLE dbo.Mascotas ADD fecha_modificacion DATETIME NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'usuario_modificacion') IS NULL
    ALTER TABLE dbo.Mascotas ADD usuario_modificacion INT NULL;
GO
IF COL_LENGTH('dbo.Mascotas', 'fecha_baja') IS NULL
    ALTER TABLE dbo.Mascotas ADD fecha_baja DATETIME NULL;
GO

UPDATE dbo.Mascotas SET fecha_alta = GETDATE() WHERE fecha_alta IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Mascotas_sexo')
    ALTER TABLE dbo.Mascotas ADD CONSTRAINT CK_Mascotas_sexo
        CHECK (sexo IS NULL OR sexo IN ('M','H'));
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Mascotas_peso')
    ALTER TABLE dbo.Mascotas ADD CONSTRAINT CK_Mascotas_peso
        CHECK (peso_actual IS NULL OR peso_actual > 0);
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Mascotas_Especie')
    ALTER TABLE dbo.Mascotas ADD CONSTRAINT FK_Mascotas_Especie
        FOREIGN KEY (codigo_especie) REFERENCES dbo.Especies (codigo_especie);
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Mascotas_Raza')
    ALTER TABLE dbo.Mascotas ADD CONSTRAINT FK_Mascotas_Raza
        FOREIGN KEY (codigo_raza) REFERENCES dbo.Razas (codigo_raza);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Mascotas_microchip' AND object_id = OBJECT_ID('dbo.Mascotas'))
    CREATE UNIQUE INDEX UX_Mascotas_microchip ON dbo.Mascotas (microchip)
        WHERE microchip IS NOT NULL AND fecha_baja IS NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Mascotas_cliente' AND object_id = OBJECT_ID('dbo.Mascotas'))
    CREATE INDEX IX_Mascotas_cliente ON dbo.Mascotas (codclie) INCLUDE (nommasc, fecha_baja);
GO

/* =========================================================================
   5. MIGRACION del texto libre a los catalogos

   Lo que ya estaba cargado ("CARACOL" / "AFRICANA") pasa a ser una especie y
   una raza de verdad. Se hace en dos pasos y en mayusculas sin espacios de
   los costados, que es como el mostrador viene escribiendo.

   Idempotente: la segunda corrida no encuentra nada que migrar.
   ========================================================================= */
IF COL_LENGTH('dbo.Mascotas', 'Especie') IS NOT NULL
BEGIN
    /* 5.1 las especies que aparecen en Mascotas y no estan en el catalogo */
    INSERT INTO dbo.Especies (nombre_especie)
    SELECT DISTINCT UPPER(LTRIM(RTRIM(m.Especie)))
    FROM dbo.Mascotas m
    WHERE m.Especie IS NOT NULL AND LTRIM(RTRIM(m.Especie)) <> ''
      AND m.codigo_especie IS NULL
      AND NOT EXISTS (SELECT 1 FROM dbo.Especies e
                      WHERE e.nombre_especie = UPPER(LTRIM(RTRIM(m.Especie))));

    /* 5.2 atar cada mascota a su especie */
    UPDATE m
    SET codigo_especie = e.codigo_especie
    FROM dbo.Mascotas m
    JOIN dbo.Especies e ON e.nombre_especie = UPPER(LTRIM(RTRIM(m.Especie)))
    WHERE m.codigo_especie IS NULL;

    /* 5.3 las razas, ya colgadas de la especie que le toco a cada mascota */
    INSERT INTO dbo.Razas (codigo_especie, nombre_raza)
    SELECT DISTINCT m.codigo_especie, UPPER(LTRIM(RTRIM(m.Raza)))
    FROM dbo.Mascotas m
    WHERE m.Raza IS NOT NULL AND LTRIM(RTRIM(m.Raza)) <> ''
      AND m.codigo_especie IS NOT NULL
      AND m.codigo_raza IS NULL
      AND NOT EXISTS (SELECT 1 FROM dbo.Razas r
                      WHERE r.codigo_especie = m.codigo_especie
                        AND r.nombre_raza    = UPPER(LTRIM(RTRIM(m.Raza))));

    /* 5.4 atar cada mascota a su raza */
    UPDATE m
    SET codigo_raza = r.codigo_raza
    FROM dbo.Mascotas m
    JOIN dbo.Razas r ON r.codigo_especie = m.codigo_especie
                    AND r.nombre_raza    = UPPER(LTRIM(RTRIM(m.Raza)))
    WHERE m.codigo_raza IS NULL;

    PRINT 'Especies y razas migradas desde el texto libre.';
END
GO

/* =========================================================================
   6. FUERA LOS PROCEDIMIENTOS VIEJOS

   Se comprobo que NADIE los llama (diag_clientes_v3.php recorrio todo el
   arbol). Se van porque guardar_mascotas pisa una mascota por tener el
   mismo nombre que otra, y porque los eliminar_* borran de verdad.

   Los reemplazan GuardarCliente / GuardarMascota / EliminarCliente /
   EliminarMascota / buscar_cliente / buscar_mascota, mas abajo.
   ========================================================================= */
IF OBJECT_ID('dbo.guardar_clientes',  'P') IS NOT NULL DROP PROCEDURE dbo.guardar_clientes;
IF OBJECT_ID('dbo.eliminar_clientes', 'P') IS NOT NULL DROP PROCEDURE dbo.eliminar_clientes;
IF OBJECT_ID('dbo.buscar_clientes',   'P') IS NOT NULL DROP PROCEDURE dbo.buscar_clientes;
IF OBJECT_ID('dbo.guardar_mascotas',  'P') IS NOT NULL DROP PROCEDURE dbo.guardar_mascotas;
IF OBJECT_ID('dbo.eliminar_mascotas', 'P') IS NOT NULL DROP PROCEDURE dbo.eliminar_mascotas;
IF OBJECT_ID('dbo.buscar_mascotas',   'P') IS NOT NULL DROP PROCEDURE dbo.buscar_mascotas;
IF OBJECT_ID('dbo.buscar_mascotas1',  'P') IS NOT NULL DROP PROCEDURE dbo.buscar_mascotas1;
PRINT 'Procedimientos viejos de clientes y mascotas dados de baja.';
GO

/* =========================================================================
   7. GuardarCliente

   @codclie NULL o 0 = alta. Con valor = edicion.
   Devuelve el codigo, que es lo que el alta necesita para seguir.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarCliente
    @UsuarioID   INT,
    @codclie     INT          = NULL,
    @nomclie     VARCHAR(100),
    @documento   VARCHAR(20)  = NULL,
    @direclie    VARCHAR(200) = NULL,
    @telclie     VARCHAR(25)  = NULL,
    @telclie2    VARCHAR(25)  = NULL,
    @mailclie    VARCHAR(100) = NULL,
    @codciu      INT          = NULL,
    @codesta     INT          = NULL,
    @observacion VARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);

    SET @nomclie   = LTRIM(RTRIM(@nomclie));
    SET @documento = NULLIF(LTRIM(RTRIM(@documento)), '');

    IF @nomclie IS NULL OR @nomclie = ''
        THROW 50001, N'El nombre del cliente no puede quedar vacio.', 1;

    IF @codciu IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ciudad WHERE codciu = @codciu)
        THROW 50001, N'La ciudad elegida no existe.', 1;

    IF @codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados WHERE codesta = @codesta)
        THROW 50001, N'El estado elegido no existe.', 1;

    /* dbo.estados es un catalogo generico de 40 filas, compartido con
       productos, compras y todo lo demas, y tiene repetidos ("Inactivo"
       aparece dos veces). Si no vino ninguno, el cliente nuevo cae en
       "Activo": dejarlo en NULL haria que la columna ESTADO de la grilla
       saliera vacia para todos los clientes nuevos. */
    IF @codesta IS NULL
        SET @codesta = (SELECT MIN(codesta) FROM dbo.estados WHERE nomesta = 'Activo');

    /* El documento repetido se avisa ACA con el nombre del otro cliente. Si
       se dejara saltar el indice unico, el usuario veria el texto crudo del
       motor y no sabria con quien choca. */
    IF @documento IS NOT NULL
    BEGIN
        SELECT TOP 1 @msg = N'El documento ' + @documento + N' ya esta cargado en el cliente '
                          + nomclie + N' (codigo ' + CAST(codclie AS NVARCHAR(20)) + N').'
        FROM dbo.Clientes
        WHERE documento = @documento AND fecha_baja IS NULL
          AND (@codclie IS NULL OR codclie <> @codclie);
        IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;
    END

    IF ISNULL(@codclie, 0) = 0
    BEGIN
        INSERT INTO dbo.Clientes
            (nomclie, documento, direclie, telclie, telclie2, mailclie, codciu, codesta,
             observacion, fecha_alta, codusu)
        VALUES
            (@nomclie, @documento,
             NULLIF(LTRIM(RTRIM(@direclie)), ''), NULLIF(LTRIM(RTRIM(@telclie)), ''),
             NULLIF(LTRIM(RTRIM(@telclie2)), ''), NULLIF(LTRIM(RTRIM(@mailclie)), ''),
             @codciu, @codesta, NULLIF(LTRIM(RTRIM(@observacion)), ''),
             GETDATE(), @UsuarioID);

        SET @codclie = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Clientes WHERE codclie = @codclie AND fecha_baja IS NULL)
            THROW 50001, N'El cliente no existe o esta dado de baja.', 1;

        UPDATE dbo.Clientes
        SET nomclie              = @nomclie,
            documento            = @documento,
            direclie             = NULLIF(LTRIM(RTRIM(@direclie)), ''),
            telclie              = NULLIF(LTRIM(RTRIM(@telclie)), ''),
            telclie2             = NULLIF(LTRIM(RTRIM(@telclie2)), ''),
            mailclie             = NULLIF(LTRIM(RTRIM(@mailclie)), ''),
            codciu               = @codciu,
            codesta              = @codesta,
            observacion          = NULLIF(LTRIM(RTRIM(@observacion)), ''),
            fecha_modificacion   = GETDATE(),
            usuario_modificacion = @UsuarioID
        WHERE codclie = @codclie;
    END

    SELECT @codclie AS codclie,
           (SELECT nomclie FROM dbo.Clientes WHERE codclie = @codclie) AS nomclie;
END;
GO

/* =========================================================================
   8. EliminarCliente - baja LOGICA

   No se borra un cliente que todavia tiene mascotas activas: la mascota
   quedaria sin dueno y la historia se rompe. Se dice cuantas son y como
   seguir, en vez de dejar salir el error de la FK.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.EliminarCliente
    @UsuarioID INT,
    @codclie   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500), @nombre VARCHAR(100), @baja DATETIME;

    SELECT @nombre = nomclie, @baja = fecha_baja FROM dbo.Clientes WHERE codclie = @codclie;

    IF @nombre IS NULL
        THROW 50001, N'El cliente no existe.', 1;

    IF @baja IS NOT NULL
        THROW 50001, N'El cliente ya estaba dado de baja.', 1;

    DECLARE @mascotas INT = (SELECT COUNT(*) FROM dbo.Mascotas
                             WHERE codclie = @codclie AND fecha_baja IS NULL);

    IF @mascotas > 0
    BEGIN
        SET @msg = @nombre + N' tiene ' + CAST(@mascotas AS NVARCHAR(10))
                 + CASE WHEN @mascotas = 1 THEN N' mascota activa' ELSE N' mascotas activas' END
                 + N'. Pasalas a otro dueno o dalas de baja primero.';
        THROW 50001, @msg, 1;
    END

    UPDATE dbo.Clientes
    SET fecha_baja = GETDATE(), usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
    WHERE codclie = @codclie;

    SELECT @codclie AS codclie;
END;
GO

/* =========================================================================
   9. buscar_cliente - la cabecera + sus mascotas en un solo viaje
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_cliente @codclie INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.codclie, c.nomclie, c.documento, c.direclie, c.telclie, c.telclie2, c.mailclie,
           c.codciu, ci.nomciu, c.codesta, e.nomesta, c.observacion,
           c.fecha_alta, u1.nomusu AS creado_por,
           c.fecha_modificacion, u2.nomusu AS modificado_por,
           c.fecha_baja
    FROM dbo.Clientes c
    LEFT JOIN dbo.ciudad   ci ON ci.codciu  = c.codciu
    LEFT JOIN dbo.estados  e  ON e.codesta  = c.codesta
    LEFT JOIN dbo.Usuarios u1 ON u1.codusu  = c.codusu
    LEFT JOIN dbo.Usuarios u2 ON u2.codusu  = c.usuario_modificacion
    WHERE c.codclie = @codclie;

    /* Las mascotas del cliente: el modal las muestra abajo. */
    SELECT m.codmasc, m.nommasc, esp.nombre_especie, r.nombre_raza,
           m.sexo, m.castrado, m.FechaNacimiento, m.fallecida, m.fecha_baja
    FROM dbo.Mascotas m
    LEFT JOIN dbo.Especies esp ON esp.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas    r   ON r.codigo_raza      = m.codigo_raza
    WHERE m.codclie = @codclie AND m.fecha_baja IS NULL
    ORDER BY m.nommasc;
END;
GO

/* =========================================================================
   10. GuardarMascota

   A diferencia del procedimiento viejo, la mascota se identifica por su
   CODIGO y el dueno por SU CODIGO. Nunca por el nombre.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarMascota
    @UsuarioID           INT,
    @codmasc             INT          = NULL,
    @codclie             INT,
    @nommasc             VARCHAR(100),
    @codigo_especie      INT,
    @codigo_raza         INT          = NULL,
    @sexo                CHAR(1)      = NULL,
    @castrado            BIT          = 0,
    @color               VARCHAR(50)  = NULL,
    @peso_actual         DECIMAL(9,3) = NULL,
    @microchip           VARCHAR(30)  = NULL,
    @FechaNacimiento     DATE         = NULL,
    @fallecida           BIT          = 0,
    @fecha_fallecimiento DATE         = NULL,
    @observacion         VARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);

    SET @nommasc   = LTRIM(RTRIM(@nommasc));
    SET @microchip = NULLIF(LTRIM(RTRIM(@microchip)), '');
    SET @sexo      = NULLIF(LTRIM(RTRIM(@sexo)), '');

    IF @nommasc IS NULL OR @nommasc = ''
        THROW 50001, N'El nombre de la mascota no puede quedar vacio.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Clientes WHERE codclie = @codclie AND fecha_baja IS NULL)
        THROW 50001, N'El dueno elegido no existe o esta dado de baja.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Especies WHERE codigo_especie = @codigo_especie AND fecha_baja IS NULL)
        THROW 50001, N'La especie elegida no existe.', 1;

    /* La raza tiene que ser DE ESA especie. Sin este control se puede
       guardar un gato Labrador y el dato deja de servir para informar. */
    IF @codigo_raza IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Razas WHERE codigo_raza = @codigo_raza AND fecha_baja IS NULL)
            THROW 50001, N'La raza elegida no existe.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.Razas
                       WHERE codigo_raza = @codigo_raza AND codigo_especie = @codigo_especie)
        BEGIN
            SET @msg = N'La raza elegida no es de la especie '
                     + ISNULL((SELECT nombre_especie FROM dbo.Especies WHERE codigo_especie = @codigo_especie), N'elegida')
                     + N'.';
            THROW 50001, @msg, 1;
        END
    END

    IF @sexo IS NOT NULL AND @sexo NOT IN ('M','H')
        THROW 50001, N'El sexo tiene que ser M (macho) o H (hembra).', 1;

    IF @peso_actual IS NOT NULL AND @peso_actual <= 0
        THROW 50001, N'El peso tiene que ser mayor que cero.', 1;

    IF @FechaNacimiento IS NOT NULL AND @FechaNacimiento > CAST(GETDATE() AS DATE)
        THROW 50001, N'La fecha de nacimiento no puede ser futura.', 1;

    IF @fecha_fallecimiento IS NOT NULL AND @fecha_fallecimiento > CAST(GETDATE() AS DATE)
        THROW 50001, N'La fecha de fallecimiento no puede ser futura.', 1;

    IF @FechaNacimiento IS NOT NULL AND @fecha_fallecimiento IS NOT NULL
       AND @fecha_fallecimiento < @FechaNacimiento
        THROW 50001, N'La fecha de fallecimiento no puede ser anterior a la de nacimiento.', 1;

    /* Marcada como fallecida sin fecha: se toma hoy, que es lo que el
       mostrador quiere decir. Al reves -fecha sin marca- se marca sola. */
    IF @fallecida = 1 AND @fecha_fallecimiento IS NULL SET @fecha_fallecimiento = CAST(GETDATE() AS DATE);
    IF @fecha_fallecimiento IS NOT NULL SET @fallecida = 1;

    IF @microchip IS NOT NULL
    BEGIN
        SELECT TOP 1 @msg = N'El microchip ' + @microchip + N' ya esta cargado en '
                          + nommasc + N' (codigo ' + CAST(codmasc AS NVARCHAR(20)) + N').'
        FROM dbo.Mascotas
        WHERE microchip = @microchip AND fecha_baja IS NULL
          AND (@codmasc IS NULL OR codmasc <> @codmasc);
        IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;
    END

    IF ISNULL(@codmasc, 0) = 0
    BEGIN
        INSERT INTO dbo.Mascotas
            (codclie, nommasc, codigo_especie, codigo_raza, sexo, castrado, color, peso_actual,
             microchip, FechaNacimiento, fallecida, fecha_fallecimiento, observacion,
             fecha_alta, codusu)
        VALUES
            (@codclie, @nommasc, @codigo_especie, @codigo_raza, @sexo, ISNULL(@castrado, 0),
             NULLIF(LTRIM(RTRIM(@color)), ''), @peso_actual, @microchip, @FechaNacimiento,
             ISNULL(@fallecida, 0), @fecha_fallecimiento, NULLIF(LTRIM(RTRIM(@observacion)), ''),
             GETDATE(), @UsuarioID);

        SET @codmasc = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Mascotas WHERE codmasc = @codmasc AND fecha_baja IS NULL)
            THROW 50001, N'La mascota no existe o esta dada de baja.', 1;

        UPDATE dbo.Mascotas
        SET codclie              = @codclie,
            nommasc              = @nommasc,
            codigo_especie       = @codigo_especie,
            codigo_raza          = @codigo_raza,
            sexo                 = @sexo,
            castrado             = ISNULL(@castrado, 0),
            color                = NULLIF(LTRIM(RTRIM(@color)), ''),
            peso_actual          = @peso_actual,
            microchip            = @microchip,
            FechaNacimiento      = @FechaNacimiento,
            fallecida            = ISNULL(@fallecida, 0),
            fecha_fallecimiento  = @fecha_fallecimiento,
            observacion          = NULLIF(LTRIM(RTRIM(@observacion)), ''),
            fecha_modificacion   = GETDATE(),
            usuario_modificacion = @UsuarioID
        WHERE codmasc = @codmasc;
    END

    SELECT @codmasc AS codmasc,
           (SELECT nommasc FROM dbo.Mascotas WHERE codmasc = @codmasc) AS nommasc;
END;
GO

/* =========================================================================
   11. EliminarMascota - baja LOGICA

   Una mascota con citas NO se borra: ahi esta su historia. Ojo con la
   diferencia: dar de baja no es lo mismo que marcarla fallecida. Fallecida
   es un hecho de la mascota y se sigue viendo; la baja es para una carga
   equivocada.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.EliminarMascota
    @UsuarioID INT,
    @codmasc   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500), @nombre VARCHAR(100), @baja DATETIME;

    SELECT @nombre = nommasc, @baja = fecha_baja FROM dbo.Mascotas WHERE codmasc = @codmasc;

    IF @nombre IS NULL
        THROW 50001, N'La mascota no existe.', 1;

    IF @baja IS NOT NULL
        THROW 50001, N'La mascota ya estaba dada de baja.', 1;

    /* Citas existe desde antes y apunta a Mascotas. Se mira solo si la
       tabla esta: asi el script no depende de ella. */
    IF OBJECT_ID('dbo.Citas', 'U') IS NOT NULL
    BEGIN
        DECLARE @citas INT = (SELECT COUNT(*) FROM dbo.Citas WHERE codmasc = @codmasc);
        IF @citas > 0
        BEGIN
            SET @msg = @nombre + N' tiene ' + CAST(@citas AS NVARCHAR(10))
                     + CASE WHEN @citas = 1 THEN N' cita registrada' ELSE N' citas registradas' END
                     + N': no se puede dar de baja sin perder esa historia. '
                     + N'Si el animal fallecio, marcalo como fallecido en vez de darlo de baja.';
            THROW 50001, @msg, 1;
        END
    END

    UPDATE dbo.Mascotas
    SET fecha_baja = GETDATE(), usuario_modificacion = @UsuarioID, fecha_modificacion = GETDATE()
    WHERE codmasc = @codmasc;

    SELECT @codmasc AS codmasc;
END;
GO

/* =========================================================================
   12. buscar_mascota

   LEFT JOIN a Clientes a proposito: el procedimiento viejo usaba INNER y
   una mascota sin dueno cargado no aparecia NUNCA, ni para arreglarla.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_mascota @codmasc INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT m.codmasc, m.nommasc, m.codclie, c.nomclie, c.telclie AS telefono_dueno, c.documento AS documento_dueno,
           m.codigo_especie, esp.nombre_especie, m.codigo_raza, r.nombre_raza,
           m.sexo, m.castrado, m.color, m.peso_actual, m.microchip,
           m.FechaNacimiento, m.fallecida, m.fecha_fallecimiento, m.observacion,
           /* La edad se calcula aca y no en el navegador: asi la pantalla y
              cualquier informe futuro dicen lo mismo. */
           CASE WHEN m.FechaNacimiento IS NULL THEN NULL
                ELSE DATEDIFF(MONTH, m.FechaNacimiento,
                              ISNULL(m.fecha_fallecimiento, CAST(GETDATE() AS DATE)))
                     - CASE WHEN DAY(ISNULL(m.fecha_fallecimiento, GETDATE())) < DAY(m.FechaNacimiento)
                            THEN 1 ELSE 0 END
           END AS edad_meses,
           m.fecha_alta, u1.nomusu AS creado_por,
           m.fecha_modificacion, u2.nomusu AS modificado_por,
           m.fecha_baja
    FROM dbo.Mascotas m
    LEFT JOIN dbo.Clientes c   ON c.codclie         = m.codclie
    LEFT JOIN dbo.Especies esp ON esp.codigo_especie = m.codigo_especie
    LEFT JOIN dbo.Razas    r   ON r.codigo_raza      = m.codigo_raza
    LEFT JOIN dbo.Usuarios u1  ON u1.codusu          = m.codusu
    LEFT JOIN dbo.Usuarios u2  ON u2.codusu          = m.usuario_modificacion
    WHERE m.codmasc = @codmasc;
END;
GO

/* =========================================================================
   13. Catalogos que consultan las pantallas
   ========================================================================= */

/* Las razas de UNA especie: llena el segundo combo cuando se elige la
   primera. NULL = todas, con el nombre de la especie al lado. */
CREATE OR ALTER PROCEDURE dbo.buscar_razas @codigo_especie INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT r.codigo_raza, r.nombre_raza, r.codigo_especie, e.nombre_especie
    FROM dbo.Razas r
    JOIN dbo.Especies e ON e.codigo_especie = r.codigo_especie
    WHERE r.fecha_baja IS NULL
      AND (@codigo_especie IS NULL OR r.codigo_especie = @codigo_especie)
    ORDER BY e.nombre_especie, r.nombre_raza;
END;
GO

/* Buscador de clientes para el combo de dueno del formulario de mascotas.
   Busca por nombre, documento o telefono: en el mostrador se pregunta por
   cualquiera de los tres. */
CREATE OR ALTER PROCEDURE dbo.buscar_clientes_texto @texto VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @like VARCHAR(102) = '%' + LTRIM(RTRIM(@texto)) + '%';

    SELECT TOP 20 c.codclie, c.nomclie, c.documento, c.telclie,
           (SELECT COUNT(*) FROM dbo.Mascotas m
            WHERE m.codclie = c.codclie AND m.fecha_baja IS NULL) AS mascotas
    FROM dbo.Clientes c
    WHERE c.fecha_baja IS NULL
      AND (c.nomclie LIKE @like OR c.documento LIKE @like OR c.telclie LIKE @like
           OR CAST(c.codclie AS VARCHAR(20)) = LTRIM(RTRIM(@texto)))
    ORDER BY c.nomclie;
END;
GO

/* =========================================================================
   14. LAS GRILLAS (dbo.campos)

   Las 11 filas que habia estaban mal cargadas y dejaban las dos grillas
   muertas. Se rehacen enteras. Lo que tiene que cumplirse:

     - EXACTAMENTE UNA fila con orden = 1: es la columna del ORDER BY que
       busca `listar`. Sin ella, @orden queda NULL y no sale ninguna consulta.
     - camposjoin con el FROM COMPLETO en UNA SOLA fila -la de codcamp mas
       bajo- y el texto 'null' en las demas. `listar` hace
       WHERE camposjoin <> 'null' y espera UN solo valor.
     - nomcamp con el prefijo dbo.Tabla.columna: sin el, cualquier columna
       que exista en dos tablas del JOIN deja la consulta ambigua.
     - nomcamp1 con el nombre pelado: es lo que usa el filtro.
     - TODAS las filas con orden numerado. Si se mezcla numero con NULL, los
       NULL se van primero -ordenan antes en ASC- y las celdas salen en otro
       orden que los titulos.
     - Ningun nombre de columna repetido en la misma grilla
       (ver grilla_columnas_duplicadas).

   `listar` ademas agrega solo `where dbo.[TABLA].fecha_baja is null` cuando
   la tabla tiene esa columna: como recien se la agregamos, las dos grillas
   pasan a ocultar lo dado de baja sin tocar nada mas.
   ========================================================================= */
DECLARE @ct_cli INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'CLIENTES' ORDER BY codtab);

IF @ct_cli IS NULL
BEGIN
    INSERT INTO dbo.tabla (nomtab) VALUES ('CLIENTES');
    SET @ct_cli = SCOPE_IDENTITY();
END

DELETE FROM dbo.campos WHERE codtab = @ct_cli;

INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
VALUES
('dbo.Clientes.codclie',    'codclie',    'CÓDIGO CLIENTE', 'SI', 'NO', 'SI', 1, @ct_cli,
 'dbo.Clientes
    LEFT JOIN dbo.ciudad  ON dbo.ciudad.codciu   = dbo.Clientes.codciu
    LEFT JOIN dbo.estados ON dbo.estados.codesta = dbo.Clientes.codesta'),

('dbo.Clientes.nomclie',    'nomclie',    'NOMBRE',     'SI', 'SI', 'SI', 2, @ct_cli, 'null'),
('dbo.Clientes.documento',  'documento',  'DOCUMENTO',  'SI', 'SI', 'SI', 3, @ct_cli, 'null'),
('dbo.Clientes.telclie',    'telclie',    'TELÉFONO',   'SI', 'SI', 'SI', 4, @ct_cli, 'null'),
('dbo.Clientes.mailclie',   'mailclie',   'EMAIL',      'SI', 'SI', 'SI', 5, @ct_cli, 'null'),
('dbo.Clientes.direclie',   'direclie',   'DIRECCIÓN',  'SI', 'SI', 'SI', 6, @ct_cli, 'null'),
('dbo.ciudad.nomciu',       'codciu',     'CIUDAD',     'SI', 'SI', 'SI', 7, @ct_cli, 'null'),
('dbo.estados.nomesta',     'codesta',    'ESTADO',     'SI', 'SI', 'SI', 8, @ct_cli, 'null'),
('dbo.Clientes.fecha_alta', 'fecha_alta', 'FECHA ALTA', 'SI', 'SI', 'NO', 9, @ct_cli, 'null');

PRINT 'Grilla de CLIENTES rehecha en dbo.campos.';
GO

DECLARE @ct_mas INT = (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = 'MASCOTAS' ORDER BY codtab);

IF @ct_mas IS NULL
BEGIN
    INSERT INTO dbo.tabla (nomtab) VALUES ('MASCOTAS');
    SET @ct_mas = SCOPE_IDENTITY();
END

DELETE FROM dbo.campos WHERE codtab = @ct_mas;

/* LEFT JOIN a Clientes, no INNER: una mascota a la que le falta el dueno
   tiene que poder verse para poder arreglarse. */
INSERT INTO dbo.campos (nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, codtab, camposjoin)
VALUES
('dbo.Mascotas.codmasc',    'codmasc',    'CÓDIGO MASCOTA', 'SI', 'NO', 'SI', 1, @ct_mas,
 'dbo.Mascotas
    LEFT JOIN dbo.Clientes ON dbo.Clientes.codclie       = dbo.Mascotas.codclie
    LEFT JOIN dbo.Especies ON dbo.Especies.codigo_especie = dbo.Mascotas.codigo_especie
    LEFT JOIN dbo.Razas    ON dbo.Razas.codigo_raza       = dbo.Mascotas.codigo_raza'),

('dbo.Mascotas.nommasc',         'nommasc',         'NOMBRE',      'SI', 'SI', 'SI', 2,  @ct_mas, 'null'),
('dbo.Especies.nombre_especie',  'codigo_especie',  'ESPECIE',     'SI', 'SI', 'SI', 3,  @ct_mas, 'null'),
('dbo.Razas.nombre_raza',        'codigo_raza',     'RAZA',        'SI', 'SI', 'SI', 4,  @ct_mas, 'null'),
('dbo.Mascotas.sexo',            'sexo',            'SEXO',        'SI', 'SI', 'SI', 5,  @ct_mas, 'null'),
('dbo.Clientes.nomclie',         'codclie',         'DUEÑO',       'SI', 'SI', 'SI', 6,  @ct_mas, 'null'),
('dbo.Clientes.telclie',         'telclie',         'TELÉFONO',    'SI', 'SI', 'SI', 7,  @ct_mas, 'null'),
('dbo.Mascotas.FechaNacimiento', 'FechaNacimiento', 'NACIMIENTO',  'SI', 'SI', 'NO', 8,  @ct_mas, 'null'),
('dbo.Mascotas.microchip',       'microchip',       'MICROCHIP',   'SI', 'SI', 'SI', 9,  @ct_mas, 'null'),
('dbo.Mascotas.fecha_alta',      'fecha_alta',      'FECHA ALTA',  'SI', 'SI', 'NO', 10, @ct_mas, 'null');

PRINT 'Grilla de MASCOTAS rehecha en dbo.campos.';
GO

/* =========================================================================
   15. EL MENU: Clientes y Mascotas dentro de Ventas (codmod 3)

   Ahi vive Cobros, que es lo mas cercano: el cliente es de quien se cobra.
   Los cuatro permisos, porque estos dos si se editan (a diferencia de una
   recepcion, que se anula).
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 3 AND nomsubmod = 'Clientes')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (3, 'Clientes', 'Duenos de las mascotas', '../clientes/');
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE codmod = 3 AND nomsubmod = 'Mascotas')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu)
    VALUES (3, 'Mascotas', 'Pacientes de la veterinaria', '../mascotas/');
GO

;WITH submods(codsubmod) AS (
    SELECT codsubmod FROM dbo.Submodulos WHERE codmod = 3 AND nomsubmod IN ('Clientes','Mascotas')
),
roles_con_acceso(codrol) AS (
    SELECT 1                                                    -- Administrador
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Empleado'
    UNION SELECT codrol FROM dbo.Roles WHERE nomrol = 'Cajero'
),
permisos(codper) AS (
    SELECT codper FROM dbo.Permisos WHERE nomper IN ('Ver','Guardar','Actualizar','Eliminar')
)
INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT r.codrol, s.codsubmod, p.codper, 'SI'
FROM roles_con_acceso r CROSS JOIN submods s CROSS JOIN permisos p
WHERE NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = r.codrol AND pr.codsubmod = s.codsubmod AND pr.codper = p.codper);

PRINT 'Submodulos Clientes y Mascotas, y permisos, al dia.';
GO

/* =========================================================================
   16. COMPROBACION
   ========================================================================= */
PRINT '--- especies y cuantas razas tiene cada una ---';
SELECT e.codigo_especie, e.nombre_especie, COUNT(r.codigo_raza) AS razas
FROM dbo.Especies e
LEFT JOIN dbo.Razas r ON r.codigo_especie = e.codigo_especie AND r.fecha_baja IS NULL
WHERE e.fecha_baja IS NULL
GROUP BY e.codigo_especie, e.nombre_especie
ORDER BY e.nombre_especie;
GO

PRINT '--- quedo alguna mascota sin migrar? (tiene que dar 0 filas) ---';
SELECT codmasc, nommasc, Especie, Raza, codigo_especie, codigo_raza
FROM dbo.Mascotas
WHERE fecha_baja IS NULL
  AND (codigo_especie IS NULL AND Especie IS NOT NULL AND LTRIM(RTRIM(Especie)) <> '');
GO

PRINT '--- LA GRILLA DE CLIENTES (antes moria) ---';
EXEC dbo.listar 'CLIENTES';
GO

PRINT '--- LA GRILLA DE MASCOTAS (antes moria) ---';
EXEC dbo.listar 'MASCOTAS';
GO

/* =========================================================================
   17. PENDIENTES Y NOTAS

   PROVEEDORES TIENE EL MISMO BUG Y SIGUE ROTO.
   `exec listar 'PROVEEDORES'` falla hoy por lo mismo: ninguna de sus filas
   de dbo.campos tiene orden = 1. El camposjoin si lo tiene bien (codcamp
   2025). Se arregla con UNA linea, pero no se toca desde aca porque no es
   lo que se pidio y conviene mirar el orden completo de esa grilla:

       UPDATE dbo.campos SET orden = 1 WHERE codcamp = 2025;   -- codprov

   Despues de eso hay que numerar el resto de las filas de PROVEEDORES, por
   lo que dice el punto 14: mezclar orden numerado con NULL descoloca las
   celdas respecto de los titulos.

   LAS COLUMNAS VIEJAS DE TEXTO. Mascotas.Especie y Mascotas.Raza quedaron
   con sus datos y ya no las usa nadie. Cuando estes seguro de que la
   migracion quedo bien -el segundo chequeo del punto 16 tiene que dar cero
   filas-, se van con:

       ALTER TABLE dbo.Mascotas DROP COLUMN Especie;
       ALTER TABLE dbo.Mascotas DROP COLUMN Raza;

   MASCOTAS.codclie SIGUE PERMITIENDO NULL. No se paso a NOT NULL para no
   fallar si alguna fila vieja quedo sin dueno. GuardarMascota ya exige el
   dueno, asi que no entran nuevas. Cuando no quede ninguna:

       ALTER TABLE dbo.Mascotas ALTER COLUMN codclie INT NOT NULL;

   CITAS. La tabla existe (codcita, codmasc, FechaCita, Descripcion) y esta
   vacia. No se toco: es el proximo modulo natural, y ahi conviene decidir
   si la historia clinica va sobre Citas o sobre una tabla nueva.

   HISTORICO DE PESO. peso_actual es UN solo numero, el ultimo. Para ver la
   curva de peso de un animal hace falta una tabla aparte, y conviene
   hacerla junto con las consultas: cada pesada es parte de una atencion.
   ========================================================================= */
