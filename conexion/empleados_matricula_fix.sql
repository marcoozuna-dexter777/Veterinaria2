/* =========================================================================
   MATRICULA PROFESIONAL: LA COMPARACION ESTABA INCOMPLETA  -  2026-12-07

   QUE PASO
   --------
   empleados_legajo.sql comparaba las matriculas asi:

       REPLACE(UPPER(matricula_profesional), ' ', '')

   o sea, sin mayusculas y sin espacios. La idea era que "VP-1234" y
   "vp 1234" se vieran como la misma. Pero saca los ESPACIOS y no el GUION,
   asi que:

       'VP-4821'  ->  'VP-4821'
       'vp 4821'  ->  'VP4821'

   que son distintas, y el control dejo pasar la repetida. Se vio probandolo:
   Laura Gimenez tenia 'VP-4821' y Diego Benitez pudo guardar 'vp 4821'.

   La misma persona escribiendo su matricula de dos maneras era exactamente
   el caso que el control tenia que atajar.

   COMO SE ARREGLA
   ---------------
   Una funcion que diga que es "la misma matricula", en un solo lugar, y que
   saque TODO lo que no sea letra o numero: espacios, guiones, puntos,
   barras. Si algun dia aparece otro separador, se agrega aca y no en los
   tres lugares que comparan.

   Ademas limpia el dato malo que quedo de la prueba.

   COMO CORRERLO: entero, en SSMS, despues de empleados_legajo.sql.
   ========================================================================= */

SET NOCOUNT ON;
GO

/* -------------------------------------------------------------------------
   1. QUE ES "LA MISMA MATRICULA"

   Se queda solo con letras y numeros, en mayusculas. 'VP-4821', 'vp 4821',
   'V.P. 4821' y 'vp4821' dan todas 'VP4821'.

   El WHILE recorre caracter por caracter. Es poco elegante, pero SQL Server
   no tiene una expresion regular y el PATINDEX con rangos se complica con
   los acentos segun la intercalacion de la base. Son matriculas de menos de
   treinta caracteres y se llama una vez por guardado: no hay problema de
   velocidad.

   WITH SCHEMABINDING para que el motor la sepa deterministica; sin eso no
   se puede indexar una columna calculada que la use, si algun dia hace
   falta. */
CREATE OR ALTER FUNCTION dbo.MatriculaNormalizada (@m VARCHAR(30))
RETURNS VARCHAR(30)
WITH SCHEMABINDING
AS
BEGIN
    IF @m IS NULL RETURN NULL;

    DECLARE @salida VARCHAR(30) = '';
    DECLARE @i INT = 1;
    DECLARE @c CHAR(1);

    SET @m = UPPER(LTRIM(RTRIM(@m)));

    WHILE @i <= LEN(@m)
    BEGIN
        SET @c = SUBSTRING(@m, @i, 1);
        IF (@c >= 'A' AND @c <= 'Z') OR (@c >= '0' AND @c <= '9')
            SET @salida = @salida + @c;
        SET @i = @i + 1;
    END

    RETURN NULLIF(@salida, '');
END;
GO

PRINT '1. dbo.MatriculaNormalizada: lista.';
GO


/* -------------------------------------------------------------------------
   2. LIMPIAR LA PRUEBA

   Diego Benitez quedo con la matricula de Laura por el agujero de arriba.
   Se borra ANTES de poner el control nuevo: si no, el proximo que guarde a
   Diego por cualquier otra cosa -un cambio de telefono- se va a encontrar
   con "ya hay otro empleado con esa matricula" sin entender por que.

   Se borra por el valor exacto y no por el empleado, para no tocar a nadie
   mas si esto se corre dos veces. */
UPDATE dbo.Empleados
SET matricula_profesional = NULL
WHERE codemp <> 2
  AND matricula_profesional IS NOT NULL
  AND dbo.MatriculaNormalizada(matricula_profesional) = 'VP4821';

PRINT '2. Matriculas repetidas de la prueba: ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' limpiada(s).';
GO


/* -------------------------------------------------------------------------
   3. AVISO: si ya habia repetidas de antes, se listan.

   No se tocan solas. Borrar una matricula cargada por alguien es perder un
   dato que no esta en ningun otro lado; se muestran para que las mire una
   persona.
   ------------------------------------------------------------------------- */
IF EXISTS (
    SELECT 1 FROM dbo.Empleados
    WHERE fecha_baja IS NULL AND matricula_profesional IS NOT NULL
    GROUP BY dbo.MatriculaNormalizada(matricula_profesional)
    HAVING COUNT(*) > 1)
BEGIN
    PRINT '';
    PRINT '*** OJO: hay matriculas repetidas cargadas de antes. ***';
    PRINT 'El control nuevo NO las borra, pero va a impedir guardar esos';
    PRINT 'empleados hasta que se arreglen a mano. Son estas:';

    SELECT e.codemp,
           e.nomemp + ' ' + e.apeemp AS empleado,
           e.matricula_profesional,
           dbo.MatriculaNormalizada(e.matricula_profesional) AS se_lee_como
    FROM dbo.Empleados e
    WHERE e.fecha_baja IS NULL
      AND e.matricula_profesional IS NOT NULL
      AND dbo.MatriculaNormalizada(e.matricula_profesional) IN (
            SELECT dbo.MatriculaNormalizada(matricula_profesional)
            FROM dbo.Empleados
            WHERE fecha_baja IS NULL AND matricula_profesional IS NOT NULL
            GROUP BY dbo.MatriculaNormalizada(matricula_profesional)
            HAVING COUNT(*) > 1)
    ORDER BY se_lee_como, e.codemp;
END
ELSE
    PRINT '3. No hay matriculas repetidas.';
GO


/* -------------------------------------------------------------------------
   4. EL CONTROL, ahora con la funcion.

   Solo cambia el bloque de la matricula. Todo lo demas del procedimiento
   queda igual que en empleados_legajo.sql, y se reescribe entero porque
   CREATE OR ALTER no sabe parchear un pedazo.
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

    IF @fecha_ingreso IS NOT NULL AND @fecha_ingreso > CAST(GETDATE() AS DATE)
        THROW 50001, N'La fecha de ingreso no puede ser futura.', 1;

    IF @fecha_egreso IS NOT NULL AND @fecha_ingreso IS NOT NULL
       AND @fecha_egreso < @fecha_ingreso
        THROW 50001, N'La fecha de salida no puede ser anterior a la de ingreso.', 1;

    IF @fecha_egreso IS NOT NULL AND @fecha_ingreso IS NULL
        THROW 50001, N'Para cargar una fecha de salida primero hay que cargar la de ingreso.', 1;

    IF dbo.EsTipoContratoValido(@tipo_contrato) = 0
        THROW 50001, N'Ese tipo de contrato no esta en la lista.', 1;

    IF @email IS NOT NULL AND @email NOT LIKE '%_@_%._%'
        THROW 50001, N'Ese correo no parece un correo.', 1;

    /* LO QUE CAMBIA.

       Antes esta comparacion sacaba los espacios y no el guion, asi que
       'VP-4821' y 'vp 4821' pasaban como distintas y la repetida entraba.
       Ahora las dos pasan por dbo.MatriculaNormalizada, que deja solo
       letras y numeros. */
    IF @matricula_profesional IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.Empleados
                   WHERE fecha_baja IS NULL
                     AND matricula_profesional IS NOT NULL
                     AND dbo.MatriculaNormalizada(matricula_profesional)
                       = dbo.MatriculaNormalizada(@matricula_profesional)
                     AND (@alta = 1 OR codemp <> @codemp))
        THROW 50001, N'Ya hay otro empleado con esa matricula profesional.', 1;

    /* ---------------- estado ---------------- */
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

PRINT '4. dbo.GuardarActualizarEmpleado: matricula comparada bien.';
GO


/* -------------------------------------------------------------------------
   5. CONTROL
   ------------------------------------------------------------------------- */
PRINT '';
PRINT '--- Como se leen las matriculas cargadas ---';
GO

SELECT codemp,
       nomemp + ' ' + apeemp                             AS empleado,
       matricula_profesional                             AS como_se_escribio,
       dbo.MatriculaNormalizada(matricula_profesional)   AS como_se_compara,
       fecha_ingreso,
       dbo.DiasVacacionesPorAntiguedad(codemp, CAST(GETDATE() AS DATE)) AS dias_vacaciones
FROM dbo.Empleados
WHERE fecha_baja IS NULL
ORDER BY codemp;
GO
