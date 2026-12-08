/* =========================================================================
   VISTAS GUARDADAS DE FILTROS  -  2026-12-08

   QUE RESUELVE
   ------------
   Hoy cada usuario tiene UN solo juego de filtros por pantalla, en
   dbo.TablaTemporalFiltros: una fila por (codusu, codigotabla, nombretabla).
   Ya es por usuario y ya sobrevive al cierre de sesion -eso estaba hecho-,
   pero no se puede tener mas de uno ni ponerle nombre. Si armaste un filtro
   util y despues mirás otra cosa, el primero se perdio.

   Esto agrega juegos CON NOMBRE: "Guardar como...", elegir cual aplicar, y
   marcar uno como predeterminado para que sea el que aparece al entrar.

   COMO FUNCIONA
   -------------
   Las dos tablas nuevas le sacan una FOTO a lo que hay en
   TablaTemporalFiltros:

       Guardar  =  TablaTemporalFiltros  ->  VistasGrillaDetalle
       Aplicar  =  VistasGrillaDetalle   ->  TablaTemporalFiltros

   TablaTemporalFiltros sigue siendo la unica verdad sobre "que filtro esta
   puesto AHORA". Nada mas la lee ni la escribe distinto, asi que
   filtrar_todo, borrar_todo y mostrar_filtro_usuario no se tocan. Esa es la
   razon de hacerlo asi y no, por ejemplo, agregarle una columna de "vista"
   a la tabla existente: cualquier cosa que cambie esa tabla cambia los
   filtros de las 50 pantallas a la vez.

   LO QUE NO CAMBIA PARA QUIEN NO LO USE
   -------------------------------------
   Sin ninguna vista guardada, todo se comporta exactamente como hoy. La
   aplicacion automatica al entrar solo ocurre si existe una vista marcada
   como predeterminada para ese usuario y esa pantalla.

   ALCANCE
   -------
   Solo FILTROS: que filas se ven y como se ordenan. Que columnas se ven es
   otra cosa, que hoy vive en dbo.campos y es global para todos los
   usuarios; cambiar eso es una capa aparte y no entra aca.

   COMO CORRERLO: entero, en SSMS.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   0. CHEQUEO PREVIO

   Si no existe la tabla de filtros, no hay de que sacar una foto. Mejor
   cortar con un mensaje que crear tablas que no van a servir.
   ------------------------------------------------------------------------- */
IF OBJECT_ID('dbo.TablaTemporalFiltros', 'U') IS NULL
BEGIN
    RAISERROR('No existe dbo.TablaTemporalFiltros. Hay que correr conexion/filtros_v2_1.sql primero.', 16, 1);
    SET NOEXEC ON;
END
GO


/* -------------------------------------------------------------------------
   1. LA CABECERA DE CADA VISTA
   ------------------------------------------------------------------------- */
IF OBJECT_ID('dbo.VistasGrilla', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.VistasGrilla (
        codvista           INT IDENTITY(1,1) NOT NULL,
        codusu             INT           NOT NULL,
        codigotabla        INT           NOT NULL,
        nombre             VARCHAR(60)   NOT NULL,
        predeterminada     BIT           NOT NULL CONSTRAINT DF_VistasGrilla_pred DEFAULT (0),
        fecha_alta         DATETIME      NOT NULL CONSTRAINT DF_VistasGrilla_alta DEFAULT (GETDATE()),
        fecha_modificacion DATETIME      NULL,
        CONSTRAINT PK_VistasGrilla PRIMARY KEY (codvista)
    );

    /* Dos vistas con el mismo nombre en la misma pantalla serian
       indistinguibles en el menu. Se impide en la base y no solo en la
       pantalla: el procedimiento de guardar lo usa para decidir entre
       crear una nueva y pisar la que ya estaba. */
    CREATE UNIQUE INDEX UX_VistasGrilla_nombre
        ON dbo.VistasGrilla (codusu, codigotabla, nombre);

    /* UNA sola predeterminada por usuario y pantalla. Es un indice unico
       CON FILTRO: la unicidad se exige solo entre las filas que tienen
       predeterminada = 1, y las demas no estorban. Sin el filtro, un
       indice unico sobre (codusu, codigotabla, predeterminada) tambien
       impediria tener dos vistas NO predeterminadas, que es justo lo que
       queremos permitir.

       Es la base la que lo garantiza y no el procedimiento: si algun dia
       otra cosa escribe en esta tabla, la regla sigue valiendo. */
    CREATE UNIQUE INDEX UX_VistasGrilla_una_predeterminada
        ON dbo.VistasGrilla (codusu, codigotabla)
        WHERE predeterminada = 1;

    PRINT '1. dbo.VistasGrilla: creada.';
END
ELSE
    PRINT '1. dbo.VistasGrilla: ya estaba.';
GO


/* -------------------------------------------------------------------------
   2. EL DETALLE: una fila por columna filtrada

   Las columnas se copian de dbo.TablaTemporalFiltros con SELECT TOP 0 ...
   INTO, en vez de escribirlas a mano.

   El motivo es concreto: si aca declarara valor VARCHAR(100) y en la tabla
   original fuera VARCHAR(MAX), guardar una vista con un filtro largo lo
   cortaria. Y no avisaria: SQL Server trunca en silencio en muchos casos.
   Copiando la definicion, los tipos son identicos por construccion y
   siguen siendolo aunque alguien cambie la tabla original.
   ------------------------------------------------------------------------- */
IF OBJECT_ID('dbo.VistasGrillaDetalle', 'U') IS NULL
BEGIN
    SELECT TOP 0
           codvista = CAST(0 AS INT),
           nombretabla, filtro, valor, valor2, orden, tipo
    INTO   dbo.VistasGrillaDetalle
    FROM   dbo.TablaTemporalFiltros;

    ALTER TABLE dbo.VistasGrillaDetalle ALTER COLUMN codvista INT NOT NULL;

    /* Con DELETE CASCADE: borrar una vista se lleva su detalle. Sin esto,
       cada vista borrada dejaria sus filas huerfanas para siempre. */
    ALTER TABLE dbo.VistasGrillaDetalle
        ADD CONSTRAINT FK_VistasGrillaDetalle_vista
        FOREIGN KEY (codvista) REFERENCES dbo.VistasGrilla (codvista)
        ON DELETE CASCADE;

    /* Indice agrupado por codvista y no una clave primaria sobre
       (codvista, nombretabla): nombretabla puede ser mas ancha de lo que
       una clave admite, segun como este declarada en la tabla original.
       La unicidad la garantizan los procedimientos, que siempre borran
       antes de insertar. */
    CREATE CLUSTERED INDEX IX_VistasGrillaDetalle_vista
        ON dbo.VistasGrillaDetalle (codvista);

    PRINT '2. dbo.VistasGrillaDetalle: creada, con los tipos de TablaTemporalFiltros.';
END
ELSE
    PRINT '2. dbo.VistasGrillaDetalle: ya estaba.';
GO


/* -------------------------------------------------------------------------
   3. DE NOMBRE DE TABLA A CODIGO

   La pantalla conoce el NOMBRE ('EMPLEADOS'), que es lo que sale en el
   atributo name de la grilla. El codigo lo resuelve la base.

   TOP 1 a proposito: dbo.tabla llego a tener nombres repetidos porque
   RegistrarTablaYCampos no era idempotente, y un subquery que devuelve dos
   filas revienta la consulta entera. Esta documentado en
   campos-configuracion-grillas.
   ------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.CodigoDeTabla (@nomtab VARCHAR(200))
RETURNS INT
AS
BEGIN
    RETURN (SELECT TOP 1 codtab FROM dbo.tabla WHERE nomtab = @nomtab ORDER BY codtab);
END;
GO

PRINT '3. dbo.CodigoDeTabla: lista.';
GO


/* -------------------------------------------------------------------------
   4. LISTAR LAS VISTAS DE UN USUARIO EN UNA PANTALLA

   Devuelve tambien cuantas columnas filtra cada una: en el menu, "Cobros
   del mes (3 filtros)" dice bastante mas que el nombre solo.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.ListarVistasGrilla
    @codusu INT,
    @nomtab VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @codigotabla INT = dbo.CodigoDeTabla(@nomtab);

    SELECT v.codvista,
           v.nombre,
           v.predeterminada,
           cuantos_filtros = (SELECT COUNT(*) FROM dbo.VistasGrillaDetalle d
                              WHERE d.codvista = v.codvista)
    FROM dbo.VistasGrilla v
    WHERE v.codusu = @codusu
      AND v.codigotabla = @codigotabla
    ORDER BY v.predeterminada DESC, v.nombre;
END;
GO

PRINT '4. dbo.ListarVistasGrilla: lista.';
GO


/* -------------------------------------------------------------------------
   5. GUARDAR LA VISTA: foto de lo que hay puesto ahora

   Si ya existe una vista con ese nombre en esa pantalla, se PISA. Es lo que
   espera cualquiera que escribe el mismo nombre otra vez; la pantalla
   igual avisa antes.

   Solo se guardan las columnas que tienen algo puesto. Una fila de
   TablaTemporalFiltros con filtro vacio no es un filtro: es el rastro de
   uno que se borro, y guardarla haria que la vista "aplique" condiciones
   que no existen.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.GuardarVistaGrilla
    @codusu         INT,
    @nomtab         VARCHAR(200),
    @nombre         VARCHAR(60),
    @predeterminada BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nombre = LTRIM(RTRIM(ISNULL(@nombre, '')));

    IF @nombre = ''
        THROW 50001, N'La vista necesita un nombre.', 1;

    DECLARE @codigotabla INT = dbo.CodigoDeTabla(@nomtab);

    IF @codigotabla IS NULL
        THROW 50001, N'Esa pantalla no tiene configuracion de grilla.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.TablaTemporalFiltros
                   WHERE codusu = @codusu AND codigotabla = @codigotabla
                     AND ISNULL(valor, '') <> '')
        THROW 50001, N'No hay ningun filtro puesto para guardar.', 1;

    BEGIN TRANSACTION;

        DECLARE @codvista INT = (SELECT codvista FROM dbo.VistasGrilla
                                 WHERE codusu = @codusu
                                   AND codigotabla = @codigotabla
                                   AND nombre = @nombre);

        IF @codvista IS NULL
        BEGIN
            INSERT INTO dbo.VistasGrilla (codusu, codigotabla, nombre, predeterminada)
            VALUES (@codusu, @codigotabla, @nombre, 0);
            SET @codvista = CAST(SCOPE_IDENTITY() AS INT);
        END
        ELSE
        BEGIN
            UPDATE dbo.VistasGrilla
            SET fecha_modificacion = GETDATE()
            WHERE codvista = @codvista;

            DELETE FROM dbo.VistasGrillaDetalle WHERE codvista = @codvista;
        END

        INSERT INTO dbo.VistasGrillaDetalle
               (codvista, nombretabla, filtro, valor, valor2, orden, tipo)
        SELECT @codvista, nombretabla, filtro, valor, valor2, orden, tipo
        FROM   dbo.TablaTemporalFiltros
        WHERE  codusu = @codusu
          AND  codigotabla = @codigotabla
          AND  ISNULL(valor, '') <> '';

        /* La predeterminada se apaga en las demas ANTES de encenderla en
           esta. Al reves, el indice unico con filtro rechaza el UPDATE:
           durante un instante habria dos. */
        IF @predeterminada = 1
        BEGIN
            UPDATE dbo.VistasGrilla
            SET predeterminada = 0
            WHERE codusu = @codusu AND codigotabla = @codigotabla
              AND codvista <> @codvista AND predeterminada = 1;

            UPDATE dbo.VistasGrilla SET predeterminada = 1 WHERE codvista = @codvista;
        END

    COMMIT TRANSACTION;

    SELECT @codvista AS codvista, @nombre AS nombre;
END;
GO

PRINT '5. dbo.GuardarVistaGrilla: lista.';
GO


/* -------------------------------------------------------------------------
   6. APLICAR UNA VISTA

   Reemplaza los filtros puestos por los de la vista. Lo que habia y no
   estaba guardado se pierde: es lo que significa aplicar otra vista, y la
   pantalla lo avisa.

   El @codusu NO es decorativo. Sin el, mandando un codvista cualquiera se
   podria aplicar -y de paso leer- la vista de otro usuario. El codigo de
   usuario sale de la sesion en el controlador, nunca del navegador.

   @devolver_cambio dice si algo cambio de verdad. Lo usa la aplicacion
   automatica al entrar, para no recargar la grilla al pedo cuando los
   filtros ya eran los de la vista -que es el caso normal-.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.AplicarVistaGrilla
    @codusu   INT,
    @codvista INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @codigotabla INT;

    SELECT @codigotabla = codigotabla
    FROM   dbo.VistasGrilla
    WHERE  codvista = @codvista AND codusu = @codusu;

    IF @codigotabla IS NULL
        THROW 50001, N'Esa vista no existe o no es tuya.', 1;

    /* Hubo cambio? Se compara en los dos sentidos: EXCEPT solo encuentra
       lo que sobra de un lado. Con una sola direccion, quitar un filtro no
       se notaria. */
    DECLARE @cambio BIT = 0;

    IF EXISTS (
        SELECT nombretabla, filtro, valor, valor2, orden, tipo
        FROM   dbo.TablaTemporalFiltros
        WHERE  codusu = @codusu AND codigotabla = @codigotabla AND ISNULL(valor,'') <> ''
        EXCEPT
        SELECT nombretabla, filtro, valor, valor2, orden, tipo
        FROM   dbo.VistasGrillaDetalle WHERE codvista = @codvista
    ) OR EXISTS (
        SELECT nombretabla, filtro, valor, valor2, orden, tipo
        FROM   dbo.VistasGrillaDetalle WHERE codvista = @codvista
        EXCEPT
        SELECT nombretabla, filtro, valor, valor2, orden, tipo
        FROM   dbo.TablaTemporalFiltros
        WHERE  codusu = @codusu AND codigotabla = @codigotabla AND ISNULL(valor,'') <> ''
    )
        SET @cambio = 1;

    IF @cambio = 1
    BEGIN
        BEGIN TRANSACTION;

            DELETE FROM dbo.TablaTemporalFiltros
            WHERE codusu = @codusu AND codigotabla = @codigotabla;

            INSERT INTO dbo.TablaTemporalFiltros
                   (codusu, codigotabla, nombretabla, filtro, valor, valor2, orden, tipo, fijado)
            SELECT @codusu, @codigotabla, nombretabla, filtro, valor, valor2, orden, tipo, 0
            FROM   dbo.VistasGrillaDetalle
            WHERE  codvista = @codvista;

        COMMIT TRANSACTION;
    END

    SELECT @cambio AS cambio, @codvista AS codvista;
END;
GO

PRINT '6. dbo.AplicarVistaGrilla: lista.';
GO


/* -------------------------------------------------------------------------
   7. APLICAR LA PREDETERMINADA AL ENTRAR

   Esto es lo que hace que, si cambiaste filtros y no los guardaste, al
   volver a entrar vuelvas a lo de siempre.

   Si el usuario NO tiene predeterminada en esa pantalla, no hace nada y
   devuelve cambio = 0. Por eso esto no altera el comportamiento de nadie
   que todavia no haya guardado una vista: es opcional por construccion.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.AplicarVistaPredeterminada
    @codusu INT,
    @nomtab VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @codigotabla INT = dbo.CodigoDeTabla(@nomtab);

    DECLARE @codvista INT = (SELECT codvista FROM dbo.VistasGrilla
                             WHERE codusu = @codusu
                               AND codigotabla = @codigotabla
                               AND predeterminada = 1);

    IF @codvista IS NULL
    BEGIN
        SELECT CAST(0 AS BIT) AS cambio, NULL AS codvista;
        RETURN;
    END

    EXEC dbo.AplicarVistaGrilla @codusu = @codusu, @codvista = @codvista;
END;
GO

PRINT '7. dbo.AplicarVistaPredeterminada: lista.';
GO


/* -------------------------------------------------------------------------
   8. MARCAR O DESMARCAR LA PREDETERMINADA
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.MarcarVistaPredeterminada
    @codusu   INT,
    @codvista INT,
    @valor    BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @codigotabla INT;

    SELECT @codigotabla = codigotabla
    FROM   dbo.VistasGrilla
    WHERE  codvista = @codvista AND codusu = @codusu;

    IF @codigotabla IS NULL
        THROW 50001, N'Esa vista no existe o no es tuya.', 1;

    BEGIN TRANSACTION;

        /* Primero apagar, despues encender: el indice unico con filtro no
           admite dos encendidas ni por un instante. */
        UPDATE dbo.VistasGrilla
        SET predeterminada = 0
        WHERE codusu = @codusu AND codigotabla = @codigotabla AND predeterminada = 1;

        IF @valor = 1
            UPDATE dbo.VistasGrilla SET predeterminada = 1 WHERE codvista = @codvista;

    COMMIT TRANSACTION;

    SELECT @codvista AS codvista, @valor AS predeterminada;
END;
GO

PRINT '8. dbo.MarcarVistaPredeterminada: lista.';
GO


/* -------------------------------------------------------------------------
   9. BORRAR UNA VISTA

   El detalle se va solo, por el ON DELETE CASCADE. Los filtros que estan
   puestos AHORA no se tocan: borrar la receta no deshace el plato.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.BorrarVistaGrilla
    @codusu   INT,
    @codvista INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.VistasGrilla
                   WHERE codvista = @codvista AND codusu = @codusu)
        THROW 50001, N'Esa vista no existe o no es tuya.', 1;

    DELETE FROM dbo.VistasGrilla WHERE codvista = @codvista AND codusu = @codusu;

    SELECT @codvista AS codvista;
END;
GO

PRINT '9. dbo.BorrarVistaGrilla: lista.';
GO

SET NOEXEC OFF;
GO


/* -------------------------------------------------------------------------
   10. CONTROL
   ------------------------------------------------------------------------- */
PRINT '';
PRINT '--- Lo que quedo creado ---';
GO

SELECT objeto = name,
       tipo   = CASE type WHEN 'U' THEN 'tabla' WHEN 'P' THEN 'procedimiento'
                          WHEN 'FN' THEN 'funcion' ELSE type END
FROM sys.objects
WHERE name IN ('VistasGrilla','VistasGrillaDetalle','CodigoDeTabla',
               'ListarVistasGrilla','GuardarVistaGrilla','AplicarVistaGrilla',
               'AplicarVistaPredeterminada','MarcarVistaPredeterminada','BorrarVistaGrilla')
ORDER BY tipo, name;
GO

PRINT '';
PRINT 'Listo. Todavia no hay ninguna vista guardada: se crean desde';
PRINT 'Opciones -> Mis vistas, en cualquier pantalla con grilla.';
GO
