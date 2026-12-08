/* =========================================================================
   LEGAJO DEL EMPLEADO  -  2026-12-07

   QUE ARREGLA
   -----------
   conexion/rrhh.sql le agrego siete columnas a dbo.Empleados:

       fecha_ingreso, fecha_egreso, tipo_contrato, matricula_profesional,
       email, emergencia_nombre, emergencia_telefono

   pero NADIE las escribe. GuardarActualizarEmpleado quedo con sus nueve
   parametros de siempre y el formulario sin los campos, asi que las siete
   columnas estan en NULL para los cuatro empleados.

   La consecuencia visible es la pantalla de Licencias: sin fecha_ingreso,
   dbo.DiasVacacionesPorAntiguedad devuelve NULL y el saldo de vacaciones
   dice "no se puede calcular" para todo el mundo. No es un bug de
   Licencias: es que el dato nunca se pudo cargar.

   Este script toca DOS procedimientos:

     1. dbo.buscar_empleado           -> que DEVUELVA las siete columnas,
                                         mas la antiguedad y los dias de
                                         vacaciones ya calculados.
     2. dbo.GuardarActualizarEmpleado -> que las GUARDE, con sus controles.

   LO QUE NO TOCA: la tabla. Las columnas ya estan. Los guardas de abajo son
   por si alguien corre esto en una base donde rrhh.sql no se ejecuto; si ya
   existen, no hacen nada.

   COMO CORRERLO: entero, en SSMS, sobre la base de Veterinaria2. Los GO
   estan puestos a proposito -SQL Server resuelve los nombres de columna al
   COMPILAR el lote, asi que un procedimiento que nombre una columna recien
   agregada tiene que ir en un lote posterior-.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   0. RED DE SEGURIDAD: las columnas, por si rrhh.sql no corrio.
   ------------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Empleados', 'fecha_ingreso') IS NULL
    ALTER TABLE dbo.Empleados ADD fecha_ingreso DATE NULL;
GO
IF COL_LENGTH('dbo.Empleados', 'fecha_egreso') IS NULL
    ALTER TABLE dbo.Empleados ADD fecha_egreso DATE NULL;
GO
IF COL_LENGTH('dbo.Empleados', 'tipo_contrato') IS NULL
    ALTER TABLE dbo.Empleados ADD tipo_contrato VARCHAR(30) NULL;
GO
IF COL_LENGTH('dbo.Empleados', 'matricula_profesional') IS NULL
    ALTER TABLE dbo.Empleados ADD matricula_profesional VARCHAR(30) NULL;
GO
IF COL_LENGTH('dbo.Empleados', 'email') IS NULL
    ALTER TABLE dbo.Empleados ADD email VARCHAR(120) NULL;
GO
IF COL_LENGTH('dbo.Empleados', 'emergencia_nombre') IS NULL
    ALTER TABLE dbo.Empleados ADD emergencia_nombre VARCHAR(100) NULL;
GO
IF COL_LENGTH('dbo.Empleados', 'emergencia_telefono') IS NULL
    ALTER TABLE dbo.Empleados ADD emergencia_telefono VARCHAR(30) NULL;
GO

PRINT '0. Columnas del legajo: listas.';
GO


/* -------------------------------------------------------------------------
   1. LOS TIPOS DE CONTRATO VALIDOS, en un solo lugar.

   Una funcion y no una tabla nueva: son seis valores que no cambian y no
   los referencia nadie con clave foranea. Si algun dia hay que
   administrarlos desde una pantalla, esto se cambia por una tabla y el
   unico que la nombra es el procedimiento de guardar.

   El <select> del formulario tiene esta MISMA lista. Vive duplicada a
   proposito: el formulario es comodidad, esto es la regla. Un POST armado
   a mano no puede meter un tipo inventado.
   ------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.EsTipoContratoValido (@tipo VARCHAR(30))
RETURNS BIT
AS
BEGIN
    IF @tipo IS NULL RETURN 1;          /* vacio se permite: es opcional */

    IF @tipo IN ('Indefinido',
                 'Plazo determinado',
                 'Periodo de prueba',
                 'Aprendizaje',
                 'Pasantia',
                 'Honorarios')
        RETURN 1;

    RETURN 0;
END;
GO

PRINT '1. dbo.EsTipoContratoValido: lista.';
GO


/* -------------------------------------------------------------------------
   2. buscar_empleado: ahora devuelve el legajo.

   Se agregan al final las siete columnas mas dos CALCULADAS:

     antiguedad_anios -> anios cumplidos desde el ingreso. Se corta en
                         fecha_egreso si el empleado ya se fue, porque un
                         empleado que salio en 2024 no sigue acumulando
                         antiguedad hasta hoy.

     dias_vacaciones  -> lo que dbo.DiasVacacionesPorAntiguedad dice que le
                         corresponde. Devuelve NULL si no hay fecha_ingreso,
                         y ese NULL es el que la pantalla muestra como "no se
                         puede calcular". Viene de aca y no se calcula en el
                         PHP para que la escala de dias viva en un solo
                         lugar: la que usa Licencias.

   DATEDIFF(YEAR, ...) a secas cuenta CAMBIOS DE ANIO, no anios cumplidos:
   del 31/12/2025 al 01/01/2026 da 1. De ahi el CASE que resta uno cuando
   todavia no llego el aniversario.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.buscar_empleado
    @codemp INT
AS
BEGIN
    SET NOCOUNT ON;

    /* La fecha hasta la que se cuenta la antiguedad. */
    DECLARE @corte DATE = (SELECT CASE WHEN fecha_egreso IS NOT NULL
                                            AND fecha_egreso <= CAST(GETDATE() AS DATE)
                                       THEN fecha_egreso
                                       ELSE CAST(GETDATE() AS DATE) END
                           FROM dbo.Empleados WHERE codemp = @codemp);

    SELECT e.codemp, e.nomemp, e.apeemp, e.cedulaemp, e.telemp,
           e.codciu, e.codcar, e.estadoemp, e.fecha_baja, e.fecha_alta,
           c.nomciu,
           g.nomcar,
           (SELECT COUNT(*) FROM dbo.Usuarios u
            WHERE u.codemp = e.codemp AND u.fecha_baja IS NULL) AS usuarios_activos,

           /* --- legajo --- */
           e.fecha_ingreso,
           e.fecha_egreso,
           e.tipo_contrato,
           e.matricula_profesional,
           e.email,
           e.emergencia_nombre,
           e.emergencia_telefono,

           /* --- calculados --- */
           CASE WHEN e.fecha_ingreso IS NULL THEN NULL
                ELSE DATEDIFF(YEAR, e.fecha_ingreso, @corte)
                     - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, e.fecha_ingreso, @corte),
                                         e.fecha_ingreso) > @corte
                            THEN 1 ELSE 0 END
           END AS antiguedad_anios,

           dbo.DiasVacacionesPorAntiguedad(e.codemp, @corte) AS dias_vacaciones

    FROM dbo.Empleados e
    LEFT JOIN dbo.ciudad c ON c.codciu = e.codciu
    LEFT JOIN dbo.cargo  g ON g.codcar = e.codcar
    WHERE e.codemp = @codemp;
END;
GO

PRINT '2. dbo.buscar_empleado: devuelve el legajo.';
GO


/* -------------------------------------------------------------------------
   3. GuardarActualizarEmpleado: ahora guarda el legajo.

   Los siete parametros nuevos van AL FINAL y todos con DEFAULT NULL. Eso es
   lo unico que hace que este cambio no rompa a nadie: cualquier llamador
   viejo que mande los nueve de antes sigue funcionando igual.

   Aun asi, modelos/Empleados.php pasa a llamarlo con parametros CON NOMBRE
   (@nomemp = ?, @apeemp = ?...). Por lo que ya nos paso en Clinica: con
   parametros por posicion, agregar uno en el medio corre todos los demas en
   silencio hasta que alguno cae en un tipo distinto, y recien ahi el motor
   dice "Error al convertir nvarchar a int" sin decir donde.

   NULL = vacio, no "no lo mandes". El formulario manda SIEMPRE los siete
   campos, asi que borrar el email en la pantalla y guardar deja el email en
   NULL, que es lo que el que borro espera que pase.
   ------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.GuardarActualizarEmpleado
    @UsuarioID             INT,
    @codemp                INT          = NULL,
    @nomemp                VARCHAR(100),
    @apeemp                VARCHAR(100),
    @cedulaemp             INT          = NULL,
    @codciu                INT          = NULL,
    @codcar                INT          = NULL,
    @telemp                VARCHAR(20)  = NULL,
    @activo                BIT          = 1,
    /* --- legajo, todos opcionales --- */
    @fecha_ingreso         DATE         = NULL,
    @fecha_egreso          DATE         = NULL,
    @tipo_contrato         VARCHAR(30)  = NULL,
    @matricula_profesional VARCHAR(30)  = NULL,
    @email                 VARCHAR(120) = NULL,
    @emergencia_nombre     VARCHAR(100) = NULL,
    @emergencia_telefono   VARCHAR(30)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @alta BIT = CASE WHEN @codemp IS NULL OR @codemp = 0 THEN 1 ELSE 0 END;

    IF @alta = 1 AND dbo.PuedeEnPantalla(@UsuarioID, '../empleados/', 'Guardar') = 0
        THROW 50001, N'No tenes permiso para crear empleados.', 1;

    IF @alta = 0 AND dbo.PuedeEnPantalla(@UsuarioID, '../empleados/', 'Actualizar') = 0
        THROW 50001, N'No tenes permiso para modificar empleados.', 1;

    SET @nomemp = LTRIM(RTRIM(ISNULL(@nomemp, '')));
    SET @apeemp = LTRIM(RTRIM(ISNULL(@apeemp, '')));
    SET @telemp = NULLIF(LTRIM(RTRIM(ISNULL(@telemp, ''))), '');

    /* Los del legajo, con el mismo criterio: texto en blanco = NULL. Sin
       esto, un campo que el usuario vacio y volvio a vaciar guarda '' y la
       columna queda con una cadena vacia que no es NULL, asi que
       "email IS NULL" deja de encontrarlo. */
    SET @tipo_contrato         = NULLIF(LTRIM(RTRIM(ISNULL(@tipo_contrato, ''))), '');
    SET @matricula_profesional = NULLIF(LTRIM(RTRIM(ISNULL(@matricula_profesional, ''))), '');
    SET @email                 = NULLIF(LTRIM(RTRIM(ISNULL(@email, ''))), '');
    SET @emergencia_nombre     = NULLIF(LTRIM(RTRIM(ISNULL(@emergencia_nombre, ''))), '');
    SET @emergencia_telefono   = NULLIF(LTRIM(RTRIM(ISNULL(@emergencia_telefono, ''))), '');

    IF @nomemp = ''
        THROW 50001, N'El empleado necesita un nombre.', 1;

    IF @apeemp = ''
        THROW 50001, N'El empleado necesita un apellido.', 1;

    IF @cedulaemp IS NOT NULL AND @cedulaemp <= 0
        THROW 50001, N'La cedula no parece valida.', 1;

    IF @cedulaemp IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.Empleados
                   WHERE cedulaemp = @cedulaemp
                     AND fecha_baja IS NULL
                     AND (@alta = 1 OR codemp <> @codemp))
        THROW 50001, N'Ya hay otro empleado con esa cedula.', 1;

    IF @codciu IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ciudad WHERE codciu = @codciu)
        THROW 50001, N'La ciudad elegida no existe.', 1;

    IF @codcar IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.cargo WHERE codcar = @codcar)
        THROW 50001, N'El cargo elegido no existe.', 1;

    /* ---------------- controles del legajo ---------------- */

    /* Una fecha de ingreso futura no es un dato, es un error de tipeo: el
       ano escrito mal es lo mas comun. Y con ella la antiguedad sale
       negativa y los dias de vacaciones, cero. */
    IF @fecha_ingreso IS NOT NULL AND @fecha_ingreso > CAST(GETDATE() AS DATE)
        THROW 50001, N'La fecha de ingreso no puede ser futura.', 1;

    /* Un egreso anterior al ingreso haria negativa la antiguedad y rompe
       cualquier cuenta que se apoye en el par. */
    IF @fecha_egreso IS NOT NULL AND @fecha_ingreso IS NOT NULL
       AND @fecha_egreso < @fecha_ingreso
        THROW 50001, N'La fecha de salida no puede ser anterior a la de ingreso.', 1;

    /* Un egreso sin ingreso deja un legajo que no se puede leer: no se sabe
       cuanto duro, ni que vacaciones le corresponden. */
    IF @fecha_egreso IS NOT NULL AND @fecha_ingreso IS NULL
        THROW 50001, N'Para cargar una fecha de salida primero hay que cargar la de ingreso.', 1;

    IF dbo.EsTipoContratoValido(@tipo_contrato) = 0
        THROW 50001, N'Ese tipo de contrato no esta en la lista.', 1;

    /* Un control de forma, no de existencia: que tenga un arroba con algo de
       cada lado y un punto despues. No valida que la casilla exista -eso no
       se puede saber sin mandarle un mail- pero ataja el dedo pegado. */
    IF @email IS NOT NULL AND @email NOT LIKE '%_@_%._%'
        THROW 50001, N'Ese correo no parece un correo.', 1;

    /* La matricula del veterinario identifica a una persona ante el SENACSA:
       dos empleados vivos con la misma es un dato que no puede ser cierto.
       Se compara sin mayusculas ni espacios porque "VP-1234" y "vp 1234"
       son la misma matricula escrita distinto. */
    IF @matricula_profesional IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.Empleados
                   WHERE fecha_baja IS NULL
                     AND matricula_profesional IS NOT NULL
                     AND REPLACE(UPPER(matricula_profesional), ' ', '')
                       = REPLACE(UPPER(@matricula_profesional), ' ', '')
                     AND (@alta = 1 OR codemp <> @codemp))
        THROW 50001, N'Ya hay otro empleado con esa matricula profesional.', 1;

    /* ---------------- estado ----------------

       El estado SALE de la fecha de salida cuando esa fecha ya paso: un
       empleado con fecha de egreso del mes pasado y el tilde de "trabaja
       aca" puesto es una contradiccion que la pantalla no deberia poder
       guardar. Se deriva en vez de rechazarse para no hacerle pelear al
       usuario con un checkbox: el formulario ademas lo destilda solo
       apenas escribe la fecha, asi que lo ve antes de guardar.

       Una fecha de egreso FUTURA -un preaviso ya firmado- no cambia nada:
       la persona sigue trabajando hasta ese dia. */
    DECLARE @estado VARCHAR(2) = CASE WHEN @activo = 1 THEN 'SI' ELSE 'NO' END;

    IF @fecha_egreso IS NOT NULL AND @fecha_egreso <= CAST(GETDATE() AS DATE)
        SET @estado = 'NO';

    IF @alta = 1
    BEGIN
        INSERT INTO dbo.Empleados
            (nomemp, apeemp, cedulaemp, codciu, codcar, telemp, estadoemp, codusu, fecha_alta,
             fecha_ingreso, fecha_egreso, tipo_contrato, matricula_profesional,
             email, emergencia_nombre, emergencia_telefono)
        VALUES
            (@nomemp, @apeemp, @cedulaemp, @codciu, @codcar, @telemp, @estado, @UsuarioID, GETDATE(),
             @fecha_ingreso, @fecha_egreso, @tipo_contrato, @matricula_profesional,
             @email, @emergencia_nombre, @emergencia_telefono);

        /* SCOPE_IDENTITY y no MAX(codemp): MAX devuelve el codigo mas alto de
           la tabla, que con dos altas a la vez puede ser el del otro. */
        SET @codemp = CAST(SCOPE_IDENTITY() AS INT);
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Empleados WHERE codemp = @codemp AND fecha_baja IS NULL)
            THROW 50001, N'Ese empleado no existe o ya fue dado de baja.', 1;

        UPDATE dbo.Empleados
        SET nomemp                = @nomemp,
            apeemp                = @apeemp,
            cedulaemp             = @cedulaemp,
            codciu                = @codciu,
            codcar                = @codcar,
            telemp                = @telemp,
            estadoemp             = @estado,
            fecha_ingreso         = @fecha_ingreso,
            fecha_egreso          = @fecha_egreso,
            tipo_contrato         = @tipo_contrato,
            matricula_profesional = @matricula_profesional,
            email                 = @email,
            emergencia_nombre     = @emergencia_nombre,
            emergencia_telefono   = @emergencia_telefono,
            usuario_modificacion  = @UsuarioID,
            fecha_modificacion    = GETDATE()
        WHERE codemp = @codemp;
    END

    SELECT @codemp AS codemp,
           @nomemp AS nomemp,
           @apeemp AS apeemp,
           @alta   AS era_alta;
END;
GO

PRINT '3. dbo.GuardarActualizarEmpleado: guarda el legajo.';
GO


/* -------------------------------------------------------------------------
   4. CONTROL: que quedo.
   ------------------------------------------------------------------------- */
PRINT '';
PRINT '--- Empleados y su legajo ---';
GO

SELECT codemp,
       nomemp + ' ' + apeemp        AS empleado,
       estadoemp,
       fecha_ingreso,
       fecha_egreso,
       tipo_contrato,
       dbo.DiasVacacionesPorAntiguedad(codemp, CAST(GETDATE() AS DATE)) AS dias_vacaciones
FROM dbo.Empleados
WHERE fecha_baja IS NULL
ORDER BY codemp;
GO

PRINT '';
PRINT 'Listo. Los que tengan fecha_ingreso en NULL siguen sin saldo de';
PRINT 'vacaciones -no es un error: es que todavia no se les cargo-.';
PRINT 'Se carga abriendo cada empleado en la pantalla y completando la';
PRINT 'solapa Legajo.';
GO
