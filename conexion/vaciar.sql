/* ===========================================================================
   VACIAR LOS DATOS DE PRUEBA Y VOLVER LOS CONTADORES A CERO

   ###########################################################################
   #                                                                         #
   #   ESTO BORRA DATOS Y NO SE PUEDE DESHACER.                              #
   #                                                                         #
   #   HACE UNA COPIA DE SEGURIDAD ANTES. En SSMS: boton derecho sobre la    #
   #   base Veterinaria -> Tasks -> Back Up... -> OK. O con esta linea:      #
   #                                                                         #
   #     BACKUP DATABASE [Veterinaria]                                       #
   #       TO DISK = 'C:\copias\Veterinaria_antes_de_vaciar.bak'             #
   #       WITH INIT, STATS = 10;                                            #
   #                                                                         #
   #   (la carpeta C:\copias tiene que existir)                              #
   #                                                                         #
   ###########################################################################

   COMO SE USA. Este archivo crea un PROCEDIMIENTO y despues lo ejecuta. Se
   hace asi, y no como un script suelto, porque un script suelto se puede
   correr a medias: si en SSMS queda texto seleccionado, F5 ejecuta solo esa
   parte, y como la confirmacion se declara al principio, el resto no hace
   nada y tampoco avisa. Con un procedimiento eso no puede pasar.

   Para volver a vaciar en otro momento, sin abrir este archivo:

       EXEC dbo.VaciarDatos;                             -- solo muestra la lista
       EXEC dbo.VaciarDatos @confirmar = 'BORRAR TODO';  -- borra

   QUE HACE
   - Vacia las tablas de la lista A (movimientos, documentos y maestros).
   - Deja intactas las de la lista B (configuracion, permisos, plan de
     cuentas, geografia y la clasificacion de productos).
   - Pone los contadores en cero, asi lo proximo que cargues vuelve a ser 1.
   - Cualquier tabla que NO este en ninguna de las dos listas la DEJA COMO
     ESTA y la reporta al final. Es la red de seguridad: si manana aparece
     una tabla nueva, no se borra sola.

   QUE PASA CON LA CONTABILIDAD. No se borra ni se apaga nada de
   contabilidad, con una sola excepcion: LOS ASIENTOS, porque los que hay
   se generaron de las ventas y compras de prueba que si se borran, y un
   asiento de una venta que ya no existe no tiene ningun sentido. Quedan
   intactos el plan de cuentas, las correspondencias, el ejercicio, los
   timbrados, las cotizaciones, los impuestos, las monedas y los tipos de
   cobro y de pago. Del ejercicio solo se pone su contador en cero.

   POR QUE DELETE Y NO TRUNCATE. TRUNCATE es mas rapido y resetea el
   contador solo, pero SQL Server lo rechaza en cualquier tabla a la que
   apunte una clave foranea, aunque la otra tabla este vacia. Serian 30
   tablas que fallan. Con DELETE anda en todas y el contador se pone a mano.
   =========================================================================== */

USE [Veterinaria];
GO
SET NOCOUNT ON;
GO
select * from deposito
select * from almacenes
CREATE OR ALTER PROCEDURE dbo.VaciarDatos
    @confirmar VARCHAR(20) = 'NO'
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @A TABLE (tabla SYSNAME PRIMARY KEY);   -- se vacian
    DECLARE @B TABLE (tabla SYSNAME PRIMARY KEY);   -- se conservan

    /* ---------------------------------------------------------------------------
       LISTA A - SE VACIAN
       --------------------------------------------------------------------------- */
    INSERT INTO @A (tabla) VALUES
        -- ventas y sus documentos
        ('Ventas'), ('Ventas_Detalle'), ('Ventas_Pagos'),
        ('Notas_Venta'), ('Notas_Venta_Detalle'),
        ('Notas_Remision'), ('Notas_Remision_Detalle'),
        -- compras y proveedores
        ('Compras'), ('Detalles_Compras'), ('Compras_coddep_respaldo'),
        ('Solicitudes_Compra'), ('Detalles_Solicitud_Compra'),
        ('Recepciones_Mercaderia'), ('Detalles_Recepcion'),
        ('Facturas_Proveedor'), ('Facturas_Proveedor_Compra'), ('Facturas_Proveedor_Recepcion'),
        ('Pagos_Proveedor'), ('Pagos_Proveedor_Detalle'),
        ('Notas_Proveedor'), ('Notas_Proveedor_Detalle'),
        -- stock
        ('Movimientos_Stock'), ('Stock'), ('lote_productos'), ('Costos_Promedio'),
        ('Inventarios'), ('Inventarios_Detalle'),
        -- clinica
        ('Atenciones'), ('Atenciones_Consumos'), ('Aplicaciones'),
        ('Internaciones'), ('Internaciones_Evolucion'), ('Internaciones_Tratamiento'),
        ('Documentos_Clinicos'), ('Documentos_Clinicos_Detalle'),
        ('Turnos'), ('Citas'),
        -- contabilidad: los asientos si, el plan no
        ('Asientos'), ('Asientos_Detalle'), ('Retenciones_Sufridas'),
        -- circuito y avisos
        ('Aprobaciones'), ('Notificaciones'), ('TablaTemporalFiltros'),
        -- maestros
        ('Clientes'), ('Mascotas'), ('productos'), ('Proveedores'), ('empleados'),
        -- catalogos que se vacian
        ('marca'), ('medida'), ('unidad_medida'),
        ('almacenes'), ('deposito'), ('centro_costo'),
        ('tipodeproducto'),
        ('Listas_Precio'), ('Listas_Precio_Detalle');

    /* ---------------------------------------------------------------------------
       LISTA B - SE CONSERVAN
       --------------------------------------------------------------------------- */
    INSERT INTO @B (tabla) VALUES
        -- configuracion de las grillas: lo que pediste que no se toque
        ('campos'), ('tabla'), ('filtro'), ('configuracion'), ('estados'), ('fechas'),
        -- menu, permisos y usuarios: sin esto no se puede ni entrar
        ('Modulos'), ('Submodulos'), ('Permisos'), ('PermisosRoles'), ('PermisosUsuarios'),
        ('Usuarios'), ('Roles'), ('UsuariosRoles'), ('Niveles_Aprobacion'), ('cargo'),
        -- contabilidad
        ('Plan_Cuentas'), ('Config_Contable'), ('Cuentas_Catalogo'), ('Ejercicios'),
        -- geografia
        ('ciudad'), ('departamentos'), ('distritos'),
        -- clasificacion de productos: los cinco que pediste conservar
        ('familia'), ('categoria'), ('grupo'), ('sub'), ('conjunto'),
        -- catalogos clinicos y fiscales
        ('Especies'), ('Razas'), ('Tipos_Atencion'), ('Tipos_Vacuna'),
        ('Motivos_Ajuste'), ('tipo_impuesto'), ('tipo_de_monedas'),
        ('tipo_cobros'), ('tipo_pagos'),
        /* Timbrados y Cotizaciones son fiscales y viven en el modulo
           Contabilidad, asi que no se tocan. Los tres timbrados de prueba se
           dan de baja desde la pantalla de Timbrados, que es reversible;
           borrarlos aca no lo seria. */
        ('Timbrados'), ('Cotizaciones'),
        -- tablas sueltas sin uso
        ('prueba'), ('prueba1');


    /* ===========================================================================
       LO QUE SIGUE NO HACE FALTA LEERLO PARA USARLO
       =========================================================================== */

    /* --- Las que no estan en ninguna lista: no se tocan y se avisan --- */
    DECLARE @huerfanas TABLE (tabla SYSNAME, filas BIGINT);

    INSERT INTO @huerfanas (tabla, filas)
    SELECT t.name,
           ISNULL((SELECT SUM(p.rows) FROM sys.partitions p
                    WHERE p.object_id = t.object_id AND p.index_id IN (0,1)), 0)
    FROM   sys.tables t
    WHERE  t.is_ms_shipped = 0
      AND  t.name NOT IN (SELECT tabla FROM @A)
      AND  t.name NOT IN (SELECT tabla FROM @B);

    /* --- Y al reves: una lista que nombre una tabla que no existe --- */
    DECLARE @inexistentes TABLE (tabla SYSNAME, lista CHAR(1));

    INSERT INTO @inexistentes
    SELECT tabla, 'A' FROM @A WHERE OBJECT_ID('dbo.' + tabla) IS NULL
    UNION ALL
    SELECT tabla, 'B' FROM @B WHERE OBJECT_ID('dbo.' + tabla) IS NULL;


    /* ===========================================================================
       EL INFORME: QUE PASARIA (o que paso)
       =========================================================================== */
    SELECT  que_pasa = CASE WHEN @confirmar = 'BORRAR TODO' THEN 'SE VACIA' ELSE 'se vaciaria' END,
            a.tabla,
            filas_ahora = ISNULL((SELECT SUM(p.rows) FROM sys.partitions p
                                   WHERE p.object_id = OBJECT_ID('dbo.' + a.tabla)
                                     AND p.index_id IN (0,1)), 0)
    FROM    @A a
    WHERE   OBJECT_ID('dbo.' + a.tabla) IS NOT NULL
    ORDER   BY filas_ahora DESC, a.tabla;

    SELECT  que_pasa = 'se conserva', b.tabla,
            filas = ISNULL((SELECT SUM(p.rows) FROM sys.partitions p
                             WHERE p.object_id = OBJECT_ID('dbo.' + b.tabla)
                               AND p.index_id IN (0,1)), 0)
    FROM    @B b
    WHERE   OBJECT_ID('dbo.' + b.tabla) IS NOT NULL
    ORDER   BY b.tabla;

    IF EXISTS (SELECT 1 FROM @huerfanas)
    BEGIN
        PRINT '';
        PRINT '*** TABLAS QUE NO ESTAN EN NINGUNA LISTA. NO SE TOCAN. Decime si ***';
        PRINT '*** alguna tendria que vaciarse y la agrego:                     ***';
        SELECT * FROM @huerfanas ORDER BY filas DESC, tabla;
    END

    IF EXISTS (SELECT 1 FROM @inexistentes)
    BEGIN
        PRINT '';
        PRINT '*** LA LISTA NOMBRA TABLAS QUE NO EXISTEN. Mandame esto: ***';
        SELECT * FROM @inexistentes;
    END


    /* ===========================================================================
       Y ACA RECIEN SE BORRA
       =========================================================================== */
    IF @confirmar <> 'BORRAR TODO'
    BEGIN
        PRINT '';
        PRINT '=====================================================================';
        PRINT ' NO SE BORRO NADA. Esto fue solo la lista de lo que pasaria.';
        PRINT '';
        PRINT ' Para que borre de verdad:';
        PRINT '   EXEC dbo.VaciarDatos @confirmar = ''BORRAR TODO'';';
        PRINT '=====================================================================';
        RETURN;
    END

    PRINT '';
    PRINT '--- VACIANDO ---';

    DECLARE @t SYSNAME, @sql NVARCHAR(500), @n INT, @tot INT = 0, @tablas INT = 0;
    DECLARE @resultado TABLE (tabla SYSNAME, borradas INT, contador VARCHAR(20));

    /* Las claves foraneas se apagan durante el borrado. Sin esto habria que
       borrar en el orden exacto de las dependencias -y con referencias
       circulares no habria ningun orden que funcione.

       SOLO LAS FORANEAS, no "CONSTRAINT ALL". Ese apaga tambien los CHECK, y
       entre ellos esta el que obliga a que un asiento cuadre: si despues
       alguno no se pudiera volver a prender, la base quedaria aceptando
       asientos descuadrados sin que nadie se entere. */
    DECLARE @fk TABLE (orden INT IDENTITY(1,1), apagar NVARCHAR(500), prender NVARCHAR(500),
                       quien NVARCHAR(300));

    INSERT INTO @fk (apagar, prender, quien)
    SELECT N'ALTER TABLE ' + QUOTENAME(SCHEMA_NAME(t.schema_id)) + N'.' + QUOTENAME(t.name)
         + N' NOCHECK CONSTRAINT ' + QUOTENAME(f.name) + N';',
           N'ALTER TABLE ' + QUOTENAME(SCHEMA_NAME(t.schema_id)) + N'.' + QUOTENAME(t.name)
         + N' WITH CHECK CHECK CONSTRAINT ' + QUOTENAME(f.name) + N';',
           t.name + N'.' + f.name
    FROM   sys.foreign_keys f
    JOIN   sys.tables t ON t.object_id = f.parent_object_id
    WHERE  t.is_ms_shipped = 0;

    DECLARE @i INT = 1, @cuantas INT = (SELECT COUNT(*) FROM @fk), @cmd NVARCHAR(500);

    WHILE @i <= @cuantas
    BEGIN
        SELECT @cmd = apagar FROM @fk WHERE orden = @i;
        EXEC sp_executesql @cmd;
        SET @i = @i + 1;
    END
    PRINT 'Claves foraneas apagadas = ' + CAST(@cuantas AS VARCHAR(10));

    /* LOS DISPARADORES TAMBIEN.

       El kardex (Movimientos_Stock) tiene un INSTEAD OF que rechaza todo
       DELETE: "el kardex no se modifica ni se borra, un error se corrige
       con otro movimiento". Es correcto en el dia a dia y es justamente lo
       que hizo que la primera corrida dejara sus 155 filas intactas.

       Se apagan SOLO los de las tablas que se vacian, y se vuelven a
       prender al final. Un disparador de estos apagado no da ningun error:
       simplemente deja de proteger, que es peor.  */
    DECLARE @tg TABLE (orden INT IDENTITY(1,1), nombre SYSNAME, tabla SYSNAME);

    INSERT INTO @tg (nombre, tabla)
    SELECT tr.name, OBJECT_NAME(tr.parent_id)
    FROM   sys.triggers tr
    JOIN   @A a ON a.tabla = OBJECT_NAME(tr.parent_id)
    WHERE  tr.is_disabled = 0 AND tr.parent_class = 1;

    DECLARE @j INT = 1, @tgs INT = (SELECT COUNT(*) FROM @tg);
    WHILE @j <= @tgs
    BEGIN
        SELECT @cmd = N'DISABLE TRIGGER ' + QUOTENAME(nombre)
                    + N' ON dbo.' + QUOTENAME(tabla) + N';'
          FROM @tg WHERE orden = @j;
        EXEC sp_executesql @cmd;
        SET @j = @j + 1;
    END
    PRINT 'Disparadores apagados = ' + CAST(@tgs AS VARCHAR(10));

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT tabla FROM @A WHERE OBJECT_ID('dbo.' + tabla) IS NOT NULL ORDER BY tabla;

    OPEN cur;
    FETCH NEXT FROM cur INTO @t;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        BEGIN TRY
            /* QUOTENAME evita que un nombre raro se interprete como codigo. */
            SET @sql = N'DELETE FROM dbo.' + QUOTENAME(@t) + N';';
            EXEC sp_executesql @sql;
            SET @n = @@ROWCOUNT;
            SET @tot = @tot + @n;
            SET @tablas = @tablas + 1;

            /* El contador a cero: lo proximo que se cargue vuelve a ser 1.
               Solo tiene sentido si la tabla tiene columna IDENTITY. */
            IF EXISTS (SELECT 1 FROM sys.identity_columns
                        WHERE object_id = OBJECT_ID('dbo.' + @t))
            BEGIN
                /* Armado como texto y no "DBCC CHECKIDENT (@t, ...)": asi no
                   depende de que DBCC acepte una variable, cosa que cambia
                   entre versiones. Fallar aca, despues de haber borrado, seria
                   el peor momento. */
                SET @sql = N'DBCC CHECKIDENT (''' + REPLACE(@t, '''', '''''')
                         + N''', RESEED, 0) WITH NO_INFOMSGS;';
                EXEC sp_executesql @sql;
                INSERT INTO @resultado VALUES (@t, @n, 'vuelve a 1');
            END
            ELSE INSERT INTO @resultado VALUES (@t, @n, 'sin contador');
        END TRY
        BEGIN CATCH
            INSERT INTO @resultado VALUES (@t, -1, LEFT(ERROR_MESSAGE(), 20));
        END CATCH

        FETCH NEXT FROM cur INTO @t;
    END

    CLOSE cur;
    DEALLOCATE cur;

    /* Se vuelven a prender, y WITH CHECK ademas las revalida: si algo quedo
       apuntando a una fila que ya no existe, salta aca y no dentro de seis
       meses. La que no se pueda prender se reporta: una foranea apagada no da
       ningun error, simplemente deja de proteger. */
    DECLARE @sueltas TABLE (clave NVARCHAR(300), motivo NVARCHAR(400));

    SET @i = 1;
    WHILE @i <= @cuantas
    BEGIN
        DECLARE @quien NVARCHAR(300);
        SELECT @cmd = prender, @quien = quien FROM @fk WHERE orden = @i;
        BEGIN TRY
            EXEC sp_executesql @cmd;
        END TRY
        BEGIN CATCH
            INSERT INTO @sueltas VALUES (@quien, LEFT(ERROR_MESSAGE(), 400));
        END CATCH
        SET @i = @i + 1;
    END

    IF EXISTS (SELECT 1 FROM @sueltas)
    BEGIN
        PRINT '';
        PRINT '*** OJO: estas claves foraneas QUEDARON APAGADAS. Mandame la lista: ***';
        SELECT * FROM @sueltas;
    END
    ELSE PRINT 'Claves foraneas prendidas de nuevo: todas.';

    /* Y los disparadores */
    DECLARE @tg_sueltos TABLE (disparador NVARCHAR(300), motivo NVARCHAR(400));
    SET @j = 1;
    WHILE @j <= @tgs
    BEGIN
        DECLARE @tgn SYSNAME, @tgt SYSNAME;
        SELECT @tgn = nombre, @tgt = tabla FROM @tg WHERE orden = @j;
        BEGIN TRY
            SET @cmd = N'ENABLE TRIGGER ' + QUOTENAME(@tgn)
                     + N' ON dbo.' + QUOTENAME(@tgt) + N';';
            EXEC sp_executesql @cmd;
        END TRY
        BEGIN CATCH
            INSERT INTO @tg_sueltos VALUES (@tgt + N'.' + @tgn, LEFT(ERROR_MESSAGE(), 400));
        END CATCH
        SET @j = @j + 1;
    END

    IF EXISTS (SELECT 1 FROM @tg_sueltos)
    BEGIN
        PRINT '';
        PRINT '*** OJO: estos disparadores QUEDARON APAGADOS. Mandame la lista: ***';
        SELECT * FROM @tg_sueltos;
    END
    ELSE PRINT 'Disparadores prendidos de nuevo: todos.';

    /* --- Los contadores de las tablas que SE CONSERVAN --- */

    /* EL EJERCICIO SE CONSERVA. Lo unico que se cambia es su CONTADOR.

       No se borra la fila ni se pierde nada: los asientos se borraron, asi que
       si el contador quedara en 10 el proximo asiento seria el 11 y el Libro
       Diario arrancaria en un numero que no existio nunca. Vuelve a 0 para que
       el proximo sea el 1, que es justamente lo que pediste.

       El estado vuelve a ABIERTO por si el ejercicio se habia cerrado: su
       asiento de cierre tambien se borro, asi que un ejercicio marcado como
       cerrado sin el asiento que lo cierra seria una contradiccion. */
    UPDATE dbo.Ejercicios
       SET ultimo_numero = 0,
           estado = 'ABIERTO', bloqueado_hasta = NULL, fecha_cierre = NULL;
    PRINT 'Ejercicios: contador de asientos a 0, ejercicio ABIERTO. La fila queda.';

    /* LAS CORRESPONDENCIAS NO SE TOCAN.

       Quedan 69 filas de TIPO_PRODUCTO apuntando a tipos que ya no existen.
       Eso es inofensivo PORQUE LAS 69 ESTAN SIN MAPEAR (codigo_cuenta nulo):
       aunque un tipo nuevo reciba el mismo codigo que uno viejo, lo que
       heredaria es un mapeo vacio, no una cuenta equivocada.

       Si alguna estuviera mapeada seria otra cosa y habria que limpiarla; por
       eso se comprueba y se avisa en vez de darlo por sentado. */
    DECLARE @mapeadas INT =
        (SELECT COUNT(*) FROM dbo.Cuentas_Catalogo
          WHERE catalogo = 'TIPO_PRODUCTO' AND codigo_cuenta IS NOT NULL);

    IF @mapeadas > 0
    BEGIN
        PRINT '';
        PRINT '*** OJO: hay ' + CAST(@mapeadas AS VARCHAR(10)) + ' correspondencia(s) de';
        PRINT '*** TIPO_PRODUCTO con cuenta asignada, apuntando a tipos que se borraron.';
        PRINT '*** No las toque. Revisalas en Correspondencias antes de cargar los tipos';
        PRINT '*** nuevos, o un tipo nuevo puede heredar la cuenta de uno viejo.';
    END
    ELSE PRINT 'Correspondencias: intactas (las de TIPO_PRODUCTO estan todas sin mapear).';

    PRINT '';
    PRINT '--- RESULTADO ---';
    SELECT * FROM @resultado ORDER BY borradas DESC, tabla;

    SELECT tablas_vaciadas = @tablas, filas_borradas = @tot,
           fallas = (SELECT COUNT(*) FROM @resultado WHERE borradas = -1);


    /* La prueba de que paso: las filas que quedaron. */
    PRINT '';
    PRINT '--- COMO QUEDARON LAS TABLAS QUE SE VACIARON ---';

    SELECT  a.tabla,
            filas_ahora = ISNULL((SELECT SUM(p.rows) FROM sys.partitions p
                                   WHERE p.object_id = OBJECT_ID('dbo.' + a.tabla)
                                     AND p.index_id IN (0,1)), 0)
    FROM    @A a
    WHERE   OBJECT_ID('dbo.' + a.tabla) IS NOT NULL
    ORDER   BY filas_ahora DESC, a.tabla;

    PRINT '';
    PRINT 'Listo. Lo proximo que cargues en cada tabla vaciada va a tener codigo 1.';
END;
GO


/* ===========================================================================
   Y ACA SE EJECUTA. Es la unica linea que hay que correr otra vez si
   alguna vez queres repetirlo.
   =========================================================================== */
EXEC dbo.VaciarDatos @confirmar = 'BORRAR TODO';
GO
