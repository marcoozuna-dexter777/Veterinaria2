/* =========================================================================
   AUDITORIA EN LOS 11 MODULOS RESTANTES
   -------------------------------------------------------------------------
   Ejecutar entero en SSMS sobre la base Veterinaria.

   Agrega a cada tabla los mismos cinco sellos que ya tienen Compras y
   Productos, con los mismos nombres:

       fecha_alta            cuando se creo      (con DEFAULT GETDATE())
       codusu                quien la creo
       fecha_modificacion    cuando se modifico
       usuario_modificacion  quien la modifico
       fecha_baja            cuando se dio de baja

   =========================================================================
   COMO ESTA HECHO, Y POR QUE ASI
   =========================================================================
   Un solo bloque que recorre una lista de tablas, en vez de 55 ALTER
   escritos a mano. Motivos:

     - Se puede correr las veces que haga falta. Cada columna se agrega solo
       si no esta; volver a ejecutarlo no rompe nada ni duplica.
     - Si un nombre de tabla no existe, LO DICE y sigue con las demas, en vez
       de cortar a la mitad y dejar seis tablas con sellos y cinco sin.
     - Agregar un modulo mas manana es agregar una linea a la lista.

   IMPORTANTE - LOS NOMBRES DE TABLA:
   Los saque de los "exec listar '...'" de cada modelo. Ese nombre es el que
   usa dbo.tabla, y en este proyecto coincide con el de la tabla fisica en
   todos los casos que pude verificar contra otras consultas (almacenes,
   tipo_de_monedas, Proveedores, estados). Los demas los doy por buenos con
   el mismo criterio, PERO el paso 0 los comprueba antes de tocar nada y te
   avisa si alguno no existe. Si aparece alguno en la lista de faltantes,
   pasame el nombre real y lo corrijo.

   =========================================================================
   NO HAY NINGUN DEPOSITO QUE SACAR
   =========================================================================
   Revise los 11 modulos: NINGUNO usa la tabla deposito. La unica pantalla
   que la usaba era Compras.

   OJO CON ESTO, porque es facil equivocarse: departamentos y distritos SI
   tienen una columna coddep, pero es OTRA COSA. Es el departamento
   geografico -los 33 de Paraguay-, no el deposito. Se ve en
   vistas/distritos/formulario_distritos.php, que llena su combo con:

       select coddep, nomdep from departamentos

   Las dos tablas usan los mismos nombres de columna, coddep y nomdep, y ahi
   esta la trampa. Borrar coddep de departamentos o de distritos destruiria
   la division geografica del pais. NO SE TOCA.
   ========================================================================= */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO


/* =========================================================================
   PASO 0 - COMPROBAR QUE LAS TABLAS EXISTEN, ANTES DE TOCAR NADA
   ========================================================================= */
DECLARE @tablas TABLE (nombre SYSNAME, modulo VARCHAR(40));

INSERT INTO @tablas (nombre, modulo) VALUES
    ('almacenes',        'Almacenes'),
    ('CIUDAD',           'Ciudad'),
    ('DEPARTAMENTOS',    'Departamentos'),
    ('DISTRITOS',        'Distritos'),
    ('tipo_impuesto',    'Impuestos'),
    ('lote_productos',   'Lotes'),
    ('marca',            'Marcas'),
    ('tipo_de_monedas',  'Monedas'),
    ('PROVEEDORES',      'Proveedor'),
    ('unidad_medida',    'Unidades'),
    ('TIPODEPRODUCTO',   'Tipo de producto');

/* Las que no existen se listan y NO se tocan. */
IF EXISTS (SELECT 1 FROM @tablas WHERE OBJECT_ID('dbo.' + nombre, 'U') IS NULL)
BEGIN
    PRINT '=== ATENCION: estas tablas no existen y se van a saltear ===';
    SELECT 'no existe' AS control, modulo, nombre AS tabla_buscada
    FROM   @tablas WHERE OBJECT_ID('dbo.' + nombre, 'U') IS NULL;
    PRINT '=== Pasame el nombre real de esas y te lo corrijo ===';
END

PRINT '';
PRINT '=== Agregando columnas de auditoria ===';


/* =========================================================================
   PASO 1 - LAS COLUMNAS, TABLA POR TABLA

   Se arma el ALTER con el nombre entre QUOTENAME() y no concatenando el
   texto suelto: es la forma correcta de meter un identificador en SQL
   dinamico. Aca los nombres salen de una lista escrita mas arriba, no de
   afuera, pero la costumbre vale igual.
   ========================================================================= */
DECLARE @t SYSNAME, @m VARCHAR(40), @sql NVARCHAR(MAX), @agregadas INT;

DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
    SELECT nombre, modulo FROM @tablas WHERE OBJECT_ID('dbo.' + nombre, 'U') IS NOT NULL;

OPEN cur;
FETCH NEXT FROM cur INTO @t, @m;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @agregadas = 0;

    /* fecha_alta: la unica que la base puede llenar sola. El DEFAULT hace
       que toda fila nueva quede sellada sin tocar ningun procedimiento.
       El nombre de la restriccion lleva el de la tabla para que no choquen
       entre si, y para poder encontrarla despues: las restricciones sin
       nombre propio son las que nos hicieron perder tiempo con coddep. */
    IF COL_LENGTH('dbo.' + @t, 'fecha_alta') IS NULL
    BEGIN
        SET @sql = N'ALTER TABLE dbo.' + QUOTENAME(@t) +
                   N' ADD fecha_alta DATETIME NULL CONSTRAINT ' +
                   QUOTENAME('DF_' + @t + '_fecha_alta') + N' DEFAULT (GETDATE())';
        EXEC sp_executesql @sql;
        SET @agregadas += 1;
    END

    /* codusu: puede que ya exista en alguna tabla. Si esta, se respeta. */
    IF COL_LENGTH('dbo.' + @t, 'codusu') IS NULL
    BEGIN
        SET @sql = N'ALTER TABLE dbo.' + QUOTENAME(@t) + N' ADD codusu INT NULL';
        EXEC sp_executesql @sql;
        SET @agregadas += 1;
    END

    /* Los de modificacion van SIN default: un registro recien creado no esta
       modificado. Con GETDATE() aca, fecha_alta y fecha_modificacion
       saldrian siempre iguales y "ultima modificacion" no distinguiria un
       registro intacto de uno editado diez veces. */
    IF COL_LENGTH('dbo.' + @t, 'fecha_modificacion') IS NULL
    BEGIN
        SET @sql = N'ALTER TABLE dbo.' + QUOTENAME(@t) + N' ADD fecha_modificacion DATETIME NULL';
        EXEC sp_executesql @sql;
        SET @agregadas += 1;
    END

    IF COL_LENGTH('dbo.' + @t, 'usuario_modificacion') IS NULL
    BEGIN
        SET @sql = N'ALTER TABLE dbo.' + QUOTENAME(@t) + N' ADD usuario_modificacion INT NULL';
        EXEC sp_executesql @sql;
        SET @agregadas += 1;
    END

    /* fecha_baja: se llena el dia que exista la baja logica. Hoy el sistema
       borra de verdad. La columna queda lista. */
    IF COL_LENGTH('dbo.' + @t, 'fecha_baja') IS NULL
    BEGIN
        SET @sql = N'ALTER TABLE dbo.' + QUOTENAME(@t) + N' ADD fecha_baja DATETIME NULL';
        EXEC sp_executesql @sql;
        SET @agregadas += 1;
    END

    PRINT '  ' + @m + ' (' + @t + '): ' + CAST(@agregadas AS VARCHAR(2)) + ' columnas agregadas';

    FETCH NEXT FROM cur INTO @t, @m;
END

CLOSE cur;
DEALLOCATE cur;
GO


/* =========================================================================
   VERIFICACION - las 5 columnas en cada tabla
   ========================================================================= */
SELECT  t.TABLE_NAME AS tabla,
        SUM(CASE WHEN c.COLUMN_NAME = 'fecha_alta'           THEN 1 ELSE 0 END) AS fecha_alta,
        SUM(CASE WHEN c.COLUMN_NAME = 'codusu'               THEN 1 ELSE 0 END) AS codusu,
        SUM(CASE WHEN c.COLUMN_NAME = 'fecha_modificacion'   THEN 1 ELSE 0 END) AS fecha_mod,
        SUM(CASE WHEN c.COLUMN_NAME = 'usuario_modificacion' THEN 1 ELSE 0 END) AS usuario_mod,
        SUM(CASE WHEN c.COLUMN_NAME = 'fecha_baja'           THEN 1 ELSE 0 END) AS fecha_baja
FROM    INFORMATION_SCHEMA.TABLES t
LEFT JOIN INFORMATION_SCHEMA.COLUMNS c ON c.TABLE_NAME = t.TABLE_NAME
WHERE   t.TABLE_NAME IN ('almacenes','CIUDAD','DEPARTAMENTOS','DISTRITOS','tipo_impuesto',
                         'lote_productos','marca','tipo_de_monedas','PROVEEDORES',
                         'unidad_medida','TIPODEPRODUCTO','Compras')
GROUP BY t.TABLE_NAME
ORDER BY t.TABLE_NAME;

/* Un 1 en cada columna = listo. Un 0 = esa columna falta en esa tabla. */


/* =========================================================================
   LO QUE FALTA DESPUES DE ESTO

   Las columnas quedan creadas y fecha_alta se llena sola. Pero QUIEN crea y
   QUIEN modifica no lo puede saber la base: para SQL Server todas las
   conexiones son 'veterinaria_app'. Ese sellado va en cada
   GuardarActualizar..., que ya reciben @UsuarioID como primer parametro.

   Son cuatro lineas por procedimiento. En la rama de INSERT:

       codusu, fecha_alta          ...      @UsuarioID, GETDATE()

   Y en la de UPDATE:

       usuario_modificacion = @UsuarioID,
       fecha_modificacion   = GETDATE()

   CON UNA ADVERTENCIA que ya nos mordio en Compras: el UPDATE NO tiene que
   tocar codusu ni fecha_alta. El procedimiento de Compras hacia
   "codusu = @UsuarioID" en el UPDATE, o sea que cada edicion sobrescribia
   quien habia creado el registro. Revisa eso en cada uno: si alguno tiene
   codusu en el SET del UPDATE, sacalo.

   Pasame los 11 GuardarActualizar... y te los devuelvo modificados, o
   corregilos con esa receta.
   ========================================================================= */


/* =========================================================================
   VUELTA ATRAS
   =========================================================================
   Mismo recorrido al reves. Ojo: borra las cinco columnas en las 11 tablas.

DECLARE @tablas TABLE (nombre SYSNAME);
INSERT INTO @tablas VALUES
 ('almacenes'),('CIUDAD'),('DEPARTAMENTOS'),('DISTRITOS'),('tipo_impuesto'),
 ('lote_productos'),('marca'),('tipo_de_monedas'),('PROVEEDORES'),
 ('unidad_medida'),('TIPODEPRODUCTO');

DECLARE @t SYSNAME, @sql NVARCHAR(MAX);
DECLARE c CURSOR LOCAL FOR SELECT nombre FROM @tablas;
OPEN c; FETCH NEXT FROM c INTO @t;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF EXISTS (SELECT 1 FROM sys.default_constraints WHERE name = 'DF_' + @t + '_fecha_alta')
    BEGIN
        SET @sql = N'ALTER TABLE dbo.' + QUOTENAME(@t) + N' DROP CONSTRAINT ' + QUOTENAME('DF_' + @t + '_fecha_alta');
        EXEC sp_executesql @sql;
    END
    SET @sql = N'ALTER TABLE dbo.' + QUOTENAME(@t) +
               N' DROP COLUMN fecha_alta, fecha_modificacion, usuario_modificacion, fecha_baja';
    EXEC sp_executesql @sql;
    FETCH NEXT FROM c INTO @t;
END
CLOSE c; DEALLOCATE c;

-- codusu NO se borra: si ya existia antes, es un dato en uso.
   ========================================================================= */
