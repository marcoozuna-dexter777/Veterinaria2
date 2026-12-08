/* ===========================================================================
   LA PARTE 2 DE LA BASE FISCAL: LO QUE LAS PANTALLAS NECESITAN

   Va despues de conexion/base_fiscal_tres_puntos.sql, que ya corriste. Ese
   creo las columnas; este hace que se puedan GUARDAR y LEER desde las
   pantallas.

   Verificado antes de escribir esto (2026-11-03):
     - las vistas vw_libro_ventas y vw_libro_compras existen
     - dbo.DigitoVerificadorRUC existe y calcula bien
     - la vista del libro de ventas cuadra con las 12 cabeceras: cero
       diferencias
     - los clientes quedaron 3 'CI' y 5 'SIN', ninguno sin clasificar
     - tipo_impuesto quedo con IVA 10%, IVA 5% y EXENTA 0%, nada mas

   Orden: lote por lote. Los que dicen MIRAR no cambian nada.
   =========================================================================== */


/* ###########################################################################
   LOTE 1  -  GuardarCliente CON LOS CAMPOS FISCALES

   Los cinco parametros nuevos van AL FINAL y con DEFAULT NULL. Es
   obligatorio que vayan al final: modelos/Clientes.php llama al
   procedimiento POR POSICION con once signos de pregunta, asi que meter uno
   en medio correria todos los de atras y el telefono terminaria en el mail.
   Con los nuevos al final y con default, la llamada de once sigue andando
   igual mientras actualizo el PHP.

   DECISION IMPORTANTE: 'documento' PASA A SER DERIVADO.

   La columna documento ya existia y tiene dos usos vivos: el control de
   repetidos de este mismo procedimiento, y el buscador buscar_texto que usa
   el formulario de Mascotas para encontrar al dueno. Si la pantalla empezara
   a escribir solo 'ruc', esos dos se quedarian mirando una columna que ya no
   se actualiza.

   Entonces: cuando viene @ruc, el procedimiento ARMA documento con el (mas
   el guion y el DV si lo hay). Un solo dato de verdad -los campos
   estructurados- y documento queda como su forma legible. Y si alguien llama
   al procedimiento a la vieja usanza, mandando @documento y sin @ruc, sigue
   funcionando como antes.
   ########################################################################### */
CREATE OR ALTER PROCEDURE dbo.GuardarCliente
    @UsuarioID      INT,
    @codclie        INT          = NULL,
    @nomclie        VARCHAR(100),
    @documento      VARCHAR(20)  = NULL,
    @direclie       VARCHAR(200) = NULL,
    @telclie        VARCHAR(25)  = NULL,
    @telclie2       VARCHAR(25)  = NULL,
    @mailclie       VARCHAR(100) = NULL,
    @codciu         INT          = NULL,
    @codesta        INT          = NULL,
    @observacion    VARCHAR(500) = NULL,
    /* --- los cinco nuevos, al final --- */
    @tipo_documento VARCHAR(10)  = NULL,
    @ruc            VARCHAR(20)  = NULL,
    @dv             TINYINT      = NULL,
    @razon_social   VARCHAR(200) = NULL,
    @condicion_iva  VARCHAR(20)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(500);

    SET @nomclie        = LTRIM(RTRIM(@nomclie));
    SET @documento      = NULLIF(LTRIM(RTRIM(@documento)), '');
    SET @tipo_documento = NULLIF(UPPER(LTRIM(RTRIM(@tipo_documento))), '');
    SET @condicion_iva  = NULLIF(UPPER(LTRIM(RTRIM(@condicion_iva))), '');
    SET @razon_social   = NULLIF(LTRIM(RTRIM(@razon_social)), '');

    /* El RUC se guarda SIN puntos ni guiones. Lo que el usuario escriba con
       formato se limpia aca: asi dos personas que cargan "80012345-0" y
       "80.012.345-0" no terminan como dos clientes distintos. */
    SET @ruc = NULLIF(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(@ruc)), '.', ''), '-', ''), ' ', ''), '');

    IF @nomclie IS NULL OR @nomclie = ''
        THROW 50001, N'El nombre del cliente no puede quedar vacio.', 1;

    IF @codciu IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ciudad WHERE codciu = @codciu)
        THROW 50001, N'La ciudad elegida no existe.', 1;

    IF @codesta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.estados WHERE codesta = @codesta)
        THROW 50001, N'El estado elegido no existe.', 1;

    IF @codesta IS NULL
        SET @codesta = (SELECT MIN(codesta) FROM dbo.estados WHERE nomesta = 'Activo');

    /* ---------------- los controles fiscales ---------------- */

    IF @tipo_documento IS NOT NULL
       AND @tipo_documento NOT IN ('RUC', 'CI', 'PAS', 'SIN')
        THROW 50001, N'El tipo de documento tiene que ser RUC, CI, PAS o SIN.', 1;

    IF @condicion_iva IS NOT NULL
       AND @condicion_iva NOT IN ('CONTRIBUYENTE', 'NO_CONTRIBUYENTE', 'EXTERIOR')
        THROW 50001, N'La condicion frente al IVA tiene que ser CONTRIBUYENTE, NO_CONTRIBUYENTE o EXTERIOR.', 1;

    IF @tipo_documento IN ('RUC', 'CI', 'PAS') AND @ruc IS NULL
    BEGIN
        SET @msg = N'Elegiste tipo de documento ' + @tipo_documento + N' y no cargaste el numero.';
        THROW 50001, @msg, 1;
    END

    IF @tipo_documento = 'SIN' AND @ruc IS NOT NULL
        THROW 50001, N'Marcaste "sin documento" pero cargaste un numero. Elegi una de las dos cosas.', 1;

    /* Una cedula paraguaya NO tiene digito verificador. Si viene uno, es que
       el tipo esta mal elegido, y guardarlo haria que el libro muestre un
       documento que no existe. */
    IF @tipo_documento IN ('CI', 'PAS') AND @dv IS NOT NULL
        THROW 50001, N'Una cedula o pasaporte no lleva digito verificador. Si es un RUC, cambia el tipo de documento.', 1;

    IF @tipo_documento = 'RUC'
    BEGIN
        IF @dv IS NULL
            THROW 50001, N'Un RUC necesita su digito verificador.', 1;

        /* ===== EL CONTROL DEL DIGITO VERIFICADOR =====

           Modulo 11 de la DNIT. El mensaje dice el digito que corresponde,
           para que se vea de una si lo que esta mal es el numero o el digito.

           NO PUDE PROBAR ESTO CONTRA UN RUC REAL TUYO: los ocho RUC cargados
           en dbo.Proveedores son de prueba ('2', '4515', 'adfgadgf', 'q'...)
           y ninguno trae digito. Lo que si verifique es que la funcion
           implementa la regla, calculando a mano: 80012345 da 0, 1 da 9,
           2 da 7, 80000000 da 5.

           SI ALGUN RUC TUYO DE VERDAD NO PASA, comenta las cuatro lineas del
           THROW de abajo y avisame: antes que una validacion que rechaza
           clientes buenos, preferible ninguna. */
        DECLARE @dv_ok TINYINT = dbo.DigitoVerificadorRUC(@ruc);

        IF @dv_ok IS NOT NULL AND @dv <> @dv_ok
        BEGIN
            SET @msg = N'El digito verificador no corresponde al RUC ' + @ruc
                     + N'. Para ese numero el digito es ' + CAST(@dv_ok AS NVARCHAR(3)) + N'.';
            THROW 50001, @msg, 1;
        END
    END

    /* 'documento' derivado de los campos estructurados: un solo dato de
       verdad. Solo se arma si vino @ruc; si no, queda lo que haya mandado el
       llamador a la vieja usanza. */
    IF @ruc IS NOT NULL
        SET @documento = LEFT(@ruc + CASE WHEN @dv IS NOT NULL
                                          THEN '-' + CAST(@dv AS VARCHAR(3)) ELSE '' END, 20);

    /* La razon social: si no vino, se usa el nombre. Para una persona fisica
       es correcto, y deja el campo util en vez de vacio. */
    IF @razon_social IS NULL SET @razon_social = @nomclie;

    /* ---------------- repetidos ---------------- */

    /* Sigue controlandose sobre 'documento', que ahora es derivado: con eso
       el RUC queda unico sin escribir un segundo control que podria decir
       algo distinto. */
    IF @documento IS NOT NULL
    BEGIN
        SELECT TOP 1 @msg = N'El documento ' + @documento + N' ya esta cargado en el cliente '
                          + nomclie + N' (codigo ' + CAST(codclie AS NVARCHAR(20)) + N').'
        FROM dbo.Clientes
        WHERE documento = @documento AND fecha_baja IS NULL
          AND (@codclie IS NULL OR codclie <> @codclie);
        IF @@ROWCOUNT > 0 THROW 50001, @msg, 1;
    END

    /* ---------------- grabar ---------------- */

    IF ISNULL(@codclie, 0) = 0
    BEGIN
        INSERT INTO dbo.Clientes
            (nomclie, documento, direclie, telclie, telclie2, mailclie, codciu, codesta,
             observacion, fecha_alta, codusu,
             tipo_documento, ruc, dv, razon_social, condicion_iva)
        VALUES
            (@nomclie, @documento,
             NULLIF(LTRIM(RTRIM(@direclie)), ''), NULLIF(LTRIM(RTRIM(@telclie)), ''),
             NULLIF(LTRIM(RTRIM(@telclie2)), ''), NULLIF(LTRIM(RTRIM(@mailclie)), ''),
             @codciu, @codesta, NULLIF(LTRIM(RTRIM(@observacion)), ''),
             GETDATE(), @UsuarioID,
             @tipo_documento, @ruc, @dv, @razon_social, @condicion_iva);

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
            tipo_documento       = @tipo_documento,
            ruc                  = @ruc,
            dv                   = @dv,
            razon_social         = @razon_social,
            condicion_iva        = @condicion_iva,
            fecha_modificacion   = GETDATE(),
            usuario_modificacion = @UsuarioID
        WHERE codclie = @codclie;
    END

    SELECT @codclie AS codclie,
           (SELECT nomclie FROM dbo.Clientes WHERE codclie = @codclie) AS nomclie;
END;
GO


/* ###########################################################################
   LOTE 2  -  buscar_cliente DEVOLVIENDO LOS CAMPOS NUEVOS

   Sin esto el formulario guarda los datos fiscales y al volver a abrir el
   cliente los muestra vacios: parece que no se guardaron.

   Se agregan al final del SELECT y no en medio: la pantalla los lee por
   nombre, pero cualquier otro consumidor que los lea por posicion no se
   entera.
   ########################################################################### */
CREATE OR ALTER PROCEDURE dbo.buscar_cliente @codclie INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.codclie, c.nomclie, c.documento, c.direclie, c.telclie, c.telclie2, c.mailclie,
           c.codciu, ci.nomciu, c.codesta, e.nomesta, c.observacion,
           c.fecha_alta, u1.nomusu AS creado_por,
           c.fecha_modificacion, u2.nomusu AS modificado_por,
           c.fecha_baja,
           c.tipo_documento, c.ruc, c.dv, c.razon_social, c.condicion_iva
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


/* ###########################################################################
   LOTE 3  -  EL DESGLOSE DE LAS FACTURAS DE PROVEEDOR

   POR QUE UN PROCEDIMIENTO APARTE Y NO CUATRO PARAMETROS MAS EN
   GuardarFacturaProveedor:

   Ese procedimiento es largo y tiene la logica de @recepciones y @compras
   -enganchar la factura a ordenes de compra y a recepciones, con sus
   validaciones-. T-SQL no deja agregarle un parametro: hay que reescribirlo
   entero. Reescribir 200 lineas a partir de un volcado que lei solo en parte
   es exactamente como se pierde una funcion en silencio, y ya me paso en
   este proyecto.

   Asi que el desglose se graba con esto, que el PHP llama justo despues de
   guardar la factura. No es atomico: si la factura se guarda y esto falla,
   la factura queda SIN desglosar, que es el estado que vw_libro_compras ya
   marca con desglosado = 0. Es recuperable -se abre la factura y se
   completa- y es mucho menos riesgoso que lo otro.
   ########################################################################### */
CREATE OR ALTER PROCEDURE dbo.GuardarDesgloseFacturaProveedor
    @UsuarioID      INT,
    @codigo_factura INT,
    @gravado_10     DECIMAL(18,4) = NULL,
    @iva_10         DECIMAL(18,4) = NULL,
    @gravado_5      DECIMAL(18,4) = NULL,
    @iva_5          DECIMAL(18,4) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(600);
    DECLARE @total DECIMAL(18,2), @total_iva DECIMAL(18,2), @total_exento DECIMAL(18,2);

    SELECT @total = total, @total_iva = total_iva, @total_exento = total_exento
      FROM dbo.Facturas_Proveedor
     WHERE codigo_factura = @codigo_factura AND fecha_baja IS NULL;

    IF @total IS NULL
        THROW 50001, N'La factura no existe o esta anulada.', 1;

    /* Todo NULL = borrar el desglose. Sirve para corregir una factura que se
       desgloso mal: se vacia y se vuelve a cargar. */
    IF @gravado_10 IS NULL AND @iva_10 IS NULL AND @gravado_5 IS NULL AND @iva_5 IS NULL
    BEGIN
        UPDATE dbo.Facturas_Proveedor
           SET gravado_10 = NULL, iva_10 = NULL, gravado_5 = NULL, iva_5 = NULL,
               fecha_modificacion = GETDATE(), usuario_modificacion = @UsuarioID
         WHERE codigo_factura = @codigo_factura;
        RETURN;
    END

    SET @gravado_10 = ISNULL(@gravado_10, 0);
    SET @iva_10     = ISNULL(@iva_10, 0);
    SET @gravado_5  = ISNULL(@gravado_5, 0);
    SET @iva_5      = ISNULL(@iva_5, 0);

    IF @gravado_10 < 0 OR @iva_10 < 0 OR @gravado_5 < 0 OR @iva_5 < 0
        THROW 50001, N'El desglose no puede tener importes negativos.', 1;

    /* EL DESGLOSE TIENE QUE SUMAR EL IVA QUE DECLARA LA FACTURA.

       Si no cuadra, el Formulario 120 no va a cuadrar, y conviene enterarse
       ahora y no cuando lo arme el contador. Se tolera 1 guarani de
       diferencia por el redondeo de cada tasa. */
    IF ABS((@iva_10 + @iva_5) - @total_iva) > 1
    BEGIN
        SET @msg = N'El desglose no cuadra. IVA 10% mas IVA 5% da '
                 + CAST(CAST(@iva_10 + @iva_5 AS DECIMAL(18,2)) AS NVARCHAR(30))
                 + N' y la factura declara ' + CAST(@total_iva AS NVARCHAR(30)) + N'.';
        THROW 50001, @msg, 1;
    END

    /* Y las bases mas el IVA mas el exento tienen que dar el total. Misma
       razon: el libro de compras sale de estos numeros. */
    IF ABS((@gravado_10 + @iva_10 + @gravado_5 + @iva_5 + ISNULL(@total_exento,0)) - @total) > 1
    BEGIN
        SET @msg = N'El desglose no llega al total. Las bases mas el IVA mas el exento dan '
                 + CAST(CAST(@gravado_10 + @iva_10 + @gravado_5 + @iva_5 + ISNULL(@total_exento,0) AS DECIMAL(18,2)) AS NVARCHAR(30))
                 + N' y el total de la factura es ' + CAST(@total AS NVARCHAR(30)) + N'.';
        THROW 50001, @msg, 1;
    END

    /* Coherencia de cada tasa: el IVA del 10% tiene que ser el 10% de su
       base, y el del 5% el 5% de la suya. Dos guaranies de tolerancia. */
    IF @gravado_10 > 0 AND ABS(@iva_10 - (@gravado_10 * 0.10)) > 2
    BEGIN
        SET @msg = N'El IVA del 10% no es el 10% de su base: para '
                 + CAST(CAST(@gravado_10 AS DECIMAL(18,2)) AS NVARCHAR(30))
                 + N' deberia ser ' + CAST(CAST(@gravado_10 * 0.10 AS DECIMAL(18,2)) AS NVARCHAR(30)) + N'.';
        THROW 50001, @msg, 1;
    END

    IF @gravado_5 > 0 AND ABS(@iva_5 - (@gravado_5 * 0.05)) > 2
    BEGIN
        SET @msg = N'El IVA del 5% no es el 5% de su base: para '
                 + CAST(CAST(@gravado_5 AS DECIMAL(18,2)) AS NVARCHAR(30))
                 + N' deberia ser ' + CAST(CAST(@gravado_5 * 0.05 AS DECIMAL(18,2)) AS NVARCHAR(30)) + N'.';
        THROW 50001, @msg, 1;
    END

    UPDATE dbo.Facturas_Proveedor
       SET gravado_10 = @gravado_10, iva_10 = @iva_10,
           gravado_5  = @gravado_5,  iva_5  = @iva_5,
           fecha_modificacion = GETDATE(), usuario_modificacion = @UsuarioID
     WHERE codigo_factura = @codigo_factura;
END;
GO


/* ###########################################################################
   LOTE 4  -  MIRAR: que todo quedo creado
   ########################################################################### */
SELECT  GuardarCliente_params = (SELECT COUNT(*) FROM sys.parameters
                                  WHERE object_id = OBJECT_ID('dbo.GuardarCliente')),
        buscar_cliente_trae_ruc = CASE WHEN EXISTS (
                SELECT 1 FROM sys.sql_modules m
                 WHERE m.object_id = OBJECT_ID('dbo.buscar_cliente')
                   AND m.definition LIKE '%c.ruc%') THEN 'ok' ELSE 'FALTA' END,
        sp_desglose = CASE WHEN OBJECT_ID('dbo.GuardarDesgloseFacturaProveedor') IS NULL
                           THEN 'FALTA' ELSE 'ok' END;
/* GuardarCliente_params tiene que dar 16: el UsuarioID y los 15 campos. */
GO
