/* =========================================================================
   empleados.sql

   EL MODULO DE EMPLEADOS.

   COMO ESTABA

   La tabla dbo.Empleados existia con ocho columnas y dos filas, y nada mas:
   no estaba registrada en dbo.tabla -asi que `listar 'EMPLEADOS'` moria con
   "La tabla EMPLEADOS no esta configurada"-, no tenia una sola entrada en
   dbo.campos, no habia ningun procedimiento suyo, no estaba en el menu y no
   existia ni carpeta de vistas ni controlador.

   Pero SI se usa: dbo.Usuarios.codemp apunta a ella, y hoy hay 17 usuarios
   colgados de los dos empleados que existen. O sea que se cargaron a mano,
   entrando a la base.

   LO QUE AGREGA ESTE SCRIPT

   1. Las cinco columnas de auditoria que tienen todas las demas tablas del
      sistema (fecha_alta, codusu, fecha_modificacion, usuario_modificacion,
      fecha_baja). Empleados no tenia ninguna.
   2. El registro en dbo.tabla y dbo.campos, que es lo que hace que la grilla
      exista.
   3. Los cuatro procedimientos, con el control de permisos POR PANTALLA
      -dbo.PuedeEnPantalla- y no el viejo, que preguntaba si el usuario tenia
      el permiso en CUALQUIER pantalla.
   4. La entrada de menu y los permisos del Administrador sobre ella.

   BAJA LOGICA Y NO FISICA. dbo.Usuarios.codemp apunta a Empleados con
   NO_ACTION: un DELETE sobre un empleado que tenga usuarios falla, y ademas
   borrarlo dejaria a esos usuarios sin nombre real. Se da de baja con fecha.

   SE PUEDE CORRER VARIAS VECES.

   OJO: SSMS sigue ejecutando despues de un error. Si algun lote falla, el
   script "termina bien" igual. Por eso el final hace THROW.

   ORDEN: va DESPUES de conexion/mantenimiento.sql, que es el que crea
   dbo.PuedeEnPantalla.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO


/* =========================================================================
   LOTE 1. LAS COLUMNAS QUE LE FALTABAN

   Las mismas cinco que tiene dbo.ciudad y el resto de los catalogos. Sin
   fecha_baja no hay baja logica posible, y sin ella la unica forma de sacar
   a alguien seria el DELETE, que falla en cuanto tenga un usuario.

   estadoemp, que ya existia, NO significa lo mismo que fecha_baja:

       estadoemp = 'NO'   inactivo: sigue en la lista, no trabaja mas aca.
       fecha_baja         dado de baja: no aparece mas.

   Es la misma distincion que hay en Usuarios entre `activo` y `fecha_baja`.
   ========================================================================= */
IF COL_LENGTH('dbo.Empleados', 'fecha_alta') IS NULL
    ALTER TABLE dbo.Empleados ADD fecha_alta DATETIME NULL;
GO

IF COL_LENGTH('dbo.Empleados', 'codusu') IS NULL
    ALTER TABLE dbo.Empleados ADD codusu INT NULL;
GO

IF COL_LENGTH('dbo.Empleados', 'fecha_modificacion') IS NULL
    ALTER TABLE dbo.Empleados ADD fecha_modificacion DATETIME NULL;
GO

IF COL_LENGTH('dbo.Empleados', 'usuario_modificacion') IS NULL
    ALTER TABLE dbo.Empleados ADD usuario_modificacion INT NULL;
GO

IF COL_LENGTH('dbo.Empleados', 'fecha_baja') IS NULL
    ALTER TABLE dbo.Empleados ADD fecha_baja DATETIME NULL;
GO

/* Los dos que ya estaban cargados no tienen fecha de alta y no hay forma de
   saber cual fue. Se les pone la de hoy para que la columna no quede en NULL
   y la grilla no muestre un hueco. */
UPDATE dbo.Empleados SET fecha_alta = GETDATE() WHERE fecha_alta IS NULL;
GO

/* estadoemp venia sin valor por defecto y es varchar(2). Los que hay dicen
   'SI'. Se normaliza lo que pueda venir en NULL. */
UPDATE dbo.Empleados SET estadoemp = 'SI' WHERE estadoemp IS NULL;
GO


/* =========================================================================
   LOTE 2. QUE NO HAYA DOS EMPLEADOS CON LA MISMA CEDULA

   Filtrado por dos razones, y las dos importan:

     - WHERE fecha_baja IS NULL: dar de baja a alguien libera su cedula, por
       si se cargo mal y hay que volver a darlo de alta.
     - AND cedulaemp IS NOT NULL: en SQL Server un UNIQUE comun considera que
       dos NULL son IGUALES, asi que sin esta parte no se podria tener mas de
       un empleado sin cedula cargada.

   Hoy no hay cedulas repetidas, asi que entra limpio.

   OJO, DEUDA CONOCIDA: cedulaemp es INT. Eso pierde los ceros de adelante
   -una cedula que empieza con 0 se guarda sin el- y no admite documentos con
   letras, que es lo que tiene cualquier extranjero. Lo correcto seria
   varchar. No se cambia aca porque cambiar el tipo de una columna que ya
   tiene datos y una clave foranea encima es una decision tuya, no una
   consecuencia de agregar el modulo.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Empleados_cedula')
    CREATE UNIQUE INDEX UX_Empleados_cedula
        ON dbo.Empleados (cedulaemp)
        WHERE fecha_baja IS NULL AND cedulaemp IS NOT NULL;
GO


/* =========================================================================
   LOTE 3. CARGOS

   dbo.cargo tiene UN solo cargo cargado: 'TI'. Con eso, el combo del
   formulario de empleados no sirve para nada: no hay veterinario, no hay
   recepcion, no hay caja.

   Se agregan los que tiene cualquier veterinaria. SI NO TE SIRVEN, BORRA
   ESTE LOTE ENTERO antes de correr el script, o cambiales el nombre despues
   desde la base: son seis filas en una tabla de dos columnas y no las
   referencia nadie todavia.

   IF NOT EXISTS por nombre, asi correr el script dos veces no los duplica.
   ========================================================================= */
INSERT INTO dbo.cargo (nomcar)
SELECT v.nomcar
FROM (VALUES
        ('VETERINARIO'),
        ('ASISTENTE VETERINARIO'),
        ('RECEPCION'),
        ('CAJA'),
        ('PELUQUERIA CANINA'),
        ('ADMINISTRACION')
     ) AS v(nomcar)
WHERE NOT EXISTS (SELECT 1 FROM dbo.cargo c WHERE c.nomcar = v.nomcar);

PRINT 'Cargos agregados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO


/* =========================================================================
   LOTE 4. LA GRILLA

   Sin esto no hay pantalla: `listar` busca la tabla en dbo.tabla y arma el
   SELECT con las filas de dbo.campos. Si no esta registrada, tira
   "La tabla EMPLEADOS no esta configurada en dbo.tabla".

   codtab es IDENTITY, asi que se inserta y se lee con SCOPE_IDENTITY().
   Escribir un numero a mano seria pisar el de otra tabla.

   EL camposjoin VA EN LA PRIMERA FILA y lleva el FROM entero, que es como
   estan armadas todas las demas. Los dos JOIN son LEFT a proposito: un
   empleado sin ciudad o sin cargo cargado tiene que seguir apareciendo en la
   lista. Con INNER desaparece sin decir nada, que es exactamente lo que le
   pasaba a los roles sin estado.

   El FROM tiene que nombrar a dbo.Empleados porque `listar` agrega el filtro
   de baja como "dbo.[EMPLEADOS].fecha_baja is null", con el nombre que vino
   en el parametro.

   El estado se muestra con la PALABRA y no con un color: el color no se lee
   en blanco y negro, no lo lee un lector de pantalla y no se puede buscar.
   ========================================================================= */
DECLARE @codtab_emp INT = (SELECT codtab FROM dbo.tabla WHERE nomtab = 'EMPLEADOS');

IF @codtab_emp IS NULL
BEGIN
    INSERT INTO dbo.tabla (nomtab) VALUES ('EMPLEADOS');
    SET @codtab_emp = CAST(SCOPE_IDENTITY() AS INT);
    PRINT 'dbo.tabla: EMPLEADOS registrada con codtab = ' + CAST(@codtab_emp AS VARCHAR(10));
END

DELETE FROM dbo.campos WHERE codtab = @codtab_emp;

INSERT INTO dbo.campos (codtab, nomcamp, nomcamp1, nomcampver, estado, visible, filtro, orden, camposjoin)
VALUES
 (@codtab_emp, 'dbo.Empleados.codemp', 'codemp', 'CODIGO', 'SI', 'NO', 'SI', 1,
  'dbo.Empleados LEFT JOIN dbo.ciudad ON dbo.ciudad.codciu = dbo.Empleados.codciu'
  + ' LEFT JOIN dbo.cargo ON dbo.cargo.codcar = dbo.Empleados.codcar'),

 (@codtab_emp, 'dbo.Empleados.nomemp',    'nomemp',    'NOMBRE',   'SI', 'SI', 'SI', 2, 'null'),
 (@codtab_emp, 'dbo.Empleados.apeemp',    'apeemp',    'APELLIDO', 'SI', 'SI', 'SI', 3, 'null'),
 (@codtab_emp, 'dbo.Empleados.cedulaemp', 'cedulaemp', 'CEDULA',   'SI', 'SI', 'SI', 4, 'null'),
 (@codtab_emp, 'dbo.cargo.nomcar',        'nomcar',    'CARGO',    'SI', 'SI', 'SI', 5, 'null'),
 (@codtab_emp, 'dbo.ciudad.nomciu',       'nomciu',    'CIUDAD',   'SI', 'SI', 'SI', 6, 'null'),
 (@codtab_emp, 'dbo.Empleados.telemp',    'telemp',    'TELEFONO', 'SI', 'SI', 'NO', 7, 'null'),

 (@codtab_emp,
  'CASE WHEN ISNULL(dbo.Empleados.estadoemp, ''SI'') = ''SI'' THEN ''Activo'' ELSE ''Inactivo'' END',
  'estado_emp', 'ESTADO', 'SI', 'SI', 'NO', 8, 'null'),

 /* estado='NO' = viaja pero no se pinta. Estan para los informes y para que
    el dia que alguien las quiera ver esten declaradas. */
 (@codtab_emp, 'dbo.Empleados.codciu',               'codciu',               'CODIGO CIUDAD',      'NO', 'NO', 'NO',  9, 'null'),
 (@codtab_emp, 'dbo.Empleados.codcar',               'codcar',               'CODIGO CARGO',       'NO', 'NO', 'NO', 10, 'null'),
 (@codtab_emp, 'dbo.Empleados.fecha_alta',           'fecha_alta',           'FECHA ALTA',         'NO', 'NO', 'NO', 11, 'null'),
 (@codtab_emp, 'dbo.Empleados.codusu',               'codusu',               'CODIGO USUARIO',     'NO', 'NO', 'NO', 12, 'null'),
 (@codtab_emp, 'dbo.Empleados.fecha_modificacion',   'fecha_modificacion',   'FECHA MODIFICACION', 'NO', 'NO', 'NO', 13, 'null'),
 (@codtab_emp, 'dbo.Empleados.usuario_modificacion', 'usuario_modificacion', 'MODIFICADO POR',     'NO', 'NO', 'NO', 14, 'null'),
 (@codtab_emp, 'dbo.Empleados.fecha_baja',           'fecha_baja',           'FECHA BAJA',         'NO', 'NO', 'NO', 15, 'null');

PRINT 'Grilla de EMPLEADOS configurada.';
GO


/* =========================================================================
   LOTE 5. LA ENTRADA DE MENU

   Modulo 1, que en dbo.Modulos es "Usuarios". Es donde corresponde: el
   empleado es la persona y el usuario es su forma de entrar al sistema. Hoy
   ese modulo tiene "Listado de Usuarios", "Roles de Usuarios" y una tercera
   entrada rota -"Eliminar Usuario", con url_menu en NULL- que no se toca
   aca.
   ========================================================================= */
IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../empleados/')
    INSERT INTO dbo.Submodulos (codmod, nomsubmod, descripcion, url_menu, icono_menu)
    VALUES (1, N'Empleados',
            N'Las personas que trabajan en la veterinaria. Cada usuario del sistema se engancha a un empleado.',
            '../empleados/', 'ri-team-line');
GO


/* =========================================================================
   LOTE 6. LOS PERMISOS DEL ADMINISTRADOR SOBRE LA PANTALLA NUEVA

   Esto NO es cosmetico. dbo.PuedeEnPantalla pregunta por la pantalla
   concreta; una pantalla recien creada no tiene ninguna fila en
   PermisosRoles, asi que sin este lote NADIE -ni el administrador- podria
   crear un empleado, y el mensaje seria "No tenes permiso", que manda a
   buscar el problema al lugar equivocado.
   ========================================================================= */
DECLARE @rol_admin INT = (SELECT TOP 1 codrol FROM dbo.Roles
                          WHERE nomrol = 'Administrador' AND fecha_baja IS NULL
                          ORDER BY codrol);

IF @rol_admin IS NULL
    THROW 50001, N'No existe el rol Administrador: sin el no hay a quien darle permiso sobre esta pantalla.', 1;

INSERT INTO dbo.PermisosRoles (codrol, codsubmod, codper, estado)
SELECT @rol_admin, s.codsubmod, p.codper, 'SI'
FROM dbo.Submodulos s
CROSS JOIN dbo.Permisos p
WHERE s.url_menu = '../empleados/'
  AND p.nomper IN ('Ver', 'Guardar', 'Actualizar', 'Eliminar')
  AND NOT EXISTS (SELECT 1 FROM dbo.PermisosRoles pr
                  WHERE pr.codrol = @rol_admin
                    AND pr.codsubmod = s.codsubmod
                    AND pr.codper = p.codper);

PRINT 'Permisos del Administrador sobre Empleados = ' + CAST(@@ROWCOUNT AS VARCHAR(10));
GO


/* =========================================================================
   LOTE 7. ABRIR UN EMPLEADO

   Devuelve tambien cuantos usuarios tiene enganchados y si ya esta dado de
   baja: las dos cosas las necesita la pantalla para avisar ANTES de que el
   procedimiento rechace la baja, en vez de dejar que falle.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.buscar_empleado
    @codemp INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT e.codemp, e.nomemp, e.apeemp, e.cedulaemp, e.telemp,
           e.codciu, e.codcar, e.estadoemp, e.fecha_baja, e.fecha_alta,
           c.nomciu,
           g.nomcar,
           (SELECT COUNT(*) FROM dbo.Usuarios u
            WHERE u.codemp = e.codemp AND u.fecha_baja IS NULL) AS usuarios_activos
    FROM dbo.Empleados e
    LEFT JOIN dbo.ciudad c ON c.codciu = e.codciu
    LEFT JOIN dbo.cargo  g ON g.codcar = e.codcar
    WHERE e.codemp = @codemp;
END;
GO


/* =========================================================================
   LOTE 8. GUARDAR UN EMPLEADO

   El nombre y el apellido son obligatorios: un empleado sin nombre no se
   puede elegir despues en el combo del formulario de usuarios, que es para
   lo que existe esta tabla.

   La cedula es opcional, pero si viene no se puede repetir entre los vivos.
   El control esta aca ademas del indice unico del lote 2 porque el indice da
   un error del motor -"Cannot insert duplicate key row..."- y este da un
   mensaje que se entiende.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.GuardarActualizarEmpleado
    @UsuarioID  INT,
    @codemp     INT          = NULL,
    @nomemp     VARCHAR(100),
    @apeemp     VARCHAR(100),
    @cedulaemp  INT          = NULL,
    @codciu     INT          = NULL,
    @codcar     INT          = NULL,
    @telemp     VARCHAR(20)  = NULL,
    @activo     BIT          = 1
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

    DECLARE @estado VARCHAR(2) = CASE WHEN @activo = 1 THEN 'SI' ELSE 'NO' END;

    IF @alta = 1
    BEGIN
        INSERT INTO dbo.Empleados
            (nomemp, apeemp, cedulaemp, codciu, codcar, telemp, estadoemp, codusu, fecha_alta)
        VALUES
            (@nomemp, @apeemp, @cedulaemp, @codciu, @codcar, @telemp, @estado, @UsuarioID, GETDATE());

        /* SCOPE_IDENTITY y no MAX(codemp): MAX devuelve el codigo mas alto de
           la tabla, que con dos altas a la vez puede ser el del otro. */
        SET @codemp = CAST(SCOPE_IDENTITY() AS INT);
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Empleados WHERE codemp = @codemp AND fecha_baja IS NULL)
            THROW 50001, N'Ese empleado no existe o ya fue dado de baja.', 1;

        UPDATE dbo.Empleados
        SET nomemp               = @nomemp,
            apeemp               = @apeemp,
            cedulaemp            = @cedulaemp,
            codciu               = @codciu,
            codcar               = @codcar,
            telemp               = @telemp,
            estadoemp            = @estado,
            usuario_modificacion = @UsuarioID,
            fecha_modificacion   = GETDATE()
        WHERE codemp = @codemp;
    END

    SELECT @codemp AS codemp,
           @nomemp AS nomemp,
           @apeemp AS apeemp,
           @alta   AS era_alta;
END;
GO


/* =========================================================================
   LOTE 9. DAR DE BAJA UN EMPLEADO

   Logica, no fisica: dbo.Usuarios.codemp apunta aca con NO_ACTION, asi que
   un DELETE sobre un empleado con usuarios falla; y aunque no los tuviera,
   borrarlo dejaria sin nombre real a cualquier registro viejo que lo
   nombrara.

   No se deja dar de baja a alguien que todavia tiene usuarios activos. Es
   mejor decir "sacale el usuario primero" que dejar a un usuario que puede
   entrar al sistema colgado de un empleado que ya no esta.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.EliminarEmpleado
    @UsuarioID INT,
    @codemp    INT
AS
BEGIN
    SET NOCOUNT ON;

    IF dbo.PuedeEnPantalla(@UsuarioID, '../empleados/', 'Eliminar') = 0
        THROW 50001, N'No tenes permiso para dar de baja empleados.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Empleados WHERE codemp = @codemp AND fecha_baja IS NULL)
        THROW 50001, N'Ese empleado no existe o ya estaba dado de baja.', 1;

    DECLARE @cuantos INT =
        (SELECT COUNT(*) FROM dbo.Usuarios
         WHERE codemp = @codemp AND fecha_baja IS NULL);

    IF @cuantos > 0
    BEGIN
        DECLARE @msg NVARCHAR(300) =
            N'Ese empleado todavia tiene ' + CAST(@cuantos AS NVARCHAR(10))
            + N' usuario(s) activo(s) enganchado(s). Dalos de baja o pasalos a otro empleado primero.';
        THROW 50001, @msg, 1;
    END

    UPDATE dbo.Empleados
    SET fecha_baja           = GETDATE(),
        estadoemp            = 'NO',
        usuario_modificacion = @UsuarioID,
        fecha_modificacion   = GETDATE()
    WHERE codemp = @codemp;

    SELECT @codemp AS codemp;
END;
GO


/* =========================================================================
   LOTE 10. REACTIVAR

   Si la baja es logica tiene que haber vuelta atras; si no, la unica forma
   de recuperar a alguien dado de baja por error es entrar a la base a mano.

   Se controla la cedula otra vez: mientras estuvo de baja, su cedula quedo
   libre y alguien pudo haberla usado.
   ========================================================================= */
CREATE OR ALTER PROCEDURE dbo.ReactivarEmpleado
    @UsuarioID INT,
    @codemp    INT
AS
BEGIN
    SET NOCOUNT ON;

    IF dbo.PuedeEnPantalla(@UsuarioID, '../empleados/', 'Actualizar') = 0
        THROW 50001, N'No tenes permiso para reactivar empleados.', 1;

    DECLARE @cedula INT =
        (SELECT cedulaemp FROM dbo.Empleados WHERE codemp = @codemp AND fecha_baja IS NOT NULL);

    IF NOT EXISTS (SELECT 1 FROM dbo.Empleados WHERE codemp = @codemp AND fecha_baja IS NOT NULL)
        THROW 50001, N'Ese empleado no existe o no estaba dado de baja.', 1;

    IF @cedula IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.Empleados
                   WHERE cedulaemp = @cedula AND fecha_baja IS NULL)
        THROW 50001, N'Mientras estuvo de baja se cargo otro empleado con esa cedula. Arreglá una de las dos antes de reactivarlo.', 1;

    UPDATE dbo.Empleados
    SET fecha_baja           = NULL,
        estadoemp            = 'SI',
        usuario_modificacion = @UsuarioID,
        fecha_modificacion   = GETDATE()
    WHERE codemp = @codemp;

    SELECT @codemp AS codemp;
END;
GO


/* =========================================================================
   LOTE 11. COMPROBACION

   SSMS sigue ejecutando despues de un error: sin esto, un script al que le
   falto la mitad "termina bien".
   ========================================================================= */
DECLARE @faltan NVARCHAR(MAX) = N'';

IF COL_LENGTH('dbo.Empleados', 'fecha_baja')           IS NULL SET @faltan += N'Empleados.fecha_baja, ';
IF COL_LENGTH('dbo.Empleados', 'fecha_alta')           IS NULL SET @faltan += N'Empleados.fecha_alta, ';
IF COL_LENGTH('dbo.Empleados', 'codusu')               IS NULL SET @faltan += N'Empleados.codusu, ';
IF COL_LENGTH('dbo.Empleados', 'fecha_modificacion')   IS NULL SET @faltan += N'Empleados.fecha_modificacion, ';
IF COL_LENGTH('dbo.Empleados', 'usuario_modificacion') IS NULL SET @faltan += N'Empleados.usuario_modificacion, ';

IF OBJECT_ID('dbo.buscar_empleado')            IS NULL SET @faltan += N'buscar_empleado, ';
IF OBJECT_ID('dbo.GuardarActualizarEmpleado')  IS NULL SET @faltan += N'GuardarActualizarEmpleado, ';
IF OBJECT_ID('dbo.EliminarEmpleado')           IS NULL SET @faltan += N'EliminarEmpleado, ';
IF OBJECT_ID('dbo.ReactivarEmpleado')          IS NULL SET @faltan += N'ReactivarEmpleado, ';

IF NOT EXISTS (SELECT 1 FROM dbo.tabla WHERE nomtab = 'EMPLEADOS')
    SET @faltan += N'EMPLEADOS en dbo.tabla, ';

IF NOT EXISTS (SELECT 1 FROM dbo.campos c
               JOIN dbo.tabla t ON t.codtab = c.codtab
               WHERE t.nomtab = 'EMPLEADOS')
    SET @faltan += N'los campos de la grilla, ';

IF NOT EXISTS (SELECT 1 FROM dbo.Submodulos WHERE url_menu = '../empleados/')
    SET @faltan += N'la entrada de menu, ';

/* dbo.PuedeEnPantalla tiene que existir: los cuatro procedimientos la usan y
   si falta, CREATE los acepta igual -SQL Server resuelve los nombres recien
   al ejecutar- y el error aparece la primera vez que alguien guarde. */
IF OBJECT_ID('dbo.PuedeEnPantalla') IS NULL
    SET @faltan += N'dbo.PuedeEnPantalla (corre antes conexion/mantenimiento.sql), ';

IF @faltan <> N''
BEGIN
    DECLARE @m NVARCHAR(MAX) = N'FALTAN: ' + LEFT(@faltan, LEN(@faltan) - 1)
        + N'. Busca el error mas arriba en la pestana Messages.';
    THROW 50001, @m, 1;
END

PRINT '';
PRINT 'empleados.sql: todo creado.';
GO


/* =========================================================================
   LOTE 12. COMO QUEDO
   ========================================================================= */
PRINT '';
PRINT '--- la grilla de empleados (antes ni existia) ---';
EXEC dbo.listar 'EMPLEADOS';
GO

PRINT '--- los cargos disponibles para el combo ---';
SELECT codcar, nomcar FROM dbo.cargo ORDER BY nomcar;
GO

PRINT '--- usuarios enganchados a cada empleado ---';
SELECT e.codemp, e.nomemp, e.apeemp,
       COUNT(u.codusu) AS usuarios_activos
FROM dbo.Empleados e
LEFT JOIN dbo.Usuarios u ON u.codemp = e.codemp AND u.fecha_baja IS NULL
WHERE e.fecha_baja IS NULL
GROUP BY e.codemp, e.nomemp, e.apeemp
ORDER BY e.codemp;
GO
