/* =========================================================================
   configuracion_inicial.sql

   LO ULTIMO QUE FALTA PARA PONER EL SISTEMA EN MARCHA.

   No crea nada: carga los datos que el sistema no puede inventar. Todos los
   scripts de conexion/ ya estan ejecutados; esto es lo que queda.

   COMO USARLO
     1. Reemplaza todos los PONER_AQUI de la seccion 1 por los datos reales.
     2. Corre el script entero.
     3. Si quedo algun PONER_AQUI sin reemplazar, el final avisa y no te deja
        creer que quedo configurado.

   Se puede correr las veces que haga falta: los UPDATE pisan el valor
   anterior, y los timbrados se saltean si ya estan cargados.
   ========================================================================= */

USE Veterinaria;
GO

SET NOCOUNT ON;
GO

/* =========================================================================
   1. LOS DATOS QUE HAY QUE COMPLETAR

   Todo lo que hay que tocar en este script esta en este lote. De aca para
   abajo no hace falta cambiar nada.
   ========================================================================= */
DECLARE
    /* ---- datos de la veterinaria: van impresos en recetas, certificados,
            notas de credito y remisiones ---- */
    @clinica_nombre    VARCHAR(200) = 'PONER_AQUI',          -- p.ej. 'Veterinaria San Roque'
    @clinica_ruc       VARCHAR(200) = 'PONER_AQUI',          -- p.ej. '80012345-6'
    @clinica_direccion VARCHAR(200) = 'PONER_AQUI',          -- p.ej. 'Avda. Mcal. Lopez 1234'
    @clinica_telefono  VARCHAR(200) = 'PONER_AQUI',          -- p.ej. '021 123 456'
    @clinica_ciudad    VARCHAR(200) = 'PONER_AQUI',          -- p.ej. 'Asuncion'
    @clinica_pie       VARCHAR(200) = '',                     -- texto al pie, opcional

    /* ---- timbrados. Uno por tipo de comprobante.
            Si todavia no tenes alguno, deja su numero en PONER_AQUI: ese se
            saltea y los otros se cargan igual. ---- */
    @timbrado_nc       VARCHAR(20)  = 'PONER_AQUI',          -- nota de credito
    @timbrado_nd       VARCHAR(20)  = 'PONER_AQUI',          -- nota de debito
    @timbrado_nr       VARCHAR(20)  = 'PONER_AQUI',          -- nota de remision

    @establecimiento   CHAR(3)      = '001',
    @punto_expedicion  CHAR(3)      = '001',
    @desde_numero      INT          = 1,
    @hasta_numero      INT          = 1000,                  -- NULL si no tenes tope
    @vigencia_desde    DATE         = '2026-01-01',
    @vigencia_hasta    DATE         = '2026-12-31',

    /* ---- el veterinario. Si son varios, se copia el bloque 4. ---- */
    @codusu_veterinario INT         = NULL,                  -- p.ej. 1
    @matricula          VARCHAR(30) = 'PONER_AQUI';          -- p.ej. 'MV 1234'


/* =========================================================================
   2. LOS DATOS DE LA VETERINARIA
   ========================================================================= */
UPDATE dbo.Configuracion SET valor = @clinica_nombre    WHERE clave = 'clinica_nombre';
UPDATE dbo.Configuracion SET valor = @clinica_ruc       WHERE clave = 'clinica_ruc';
UPDATE dbo.Configuracion SET valor = @clinica_direccion WHERE clave = 'clinica_direccion';
UPDATE dbo.Configuracion SET valor = @clinica_telefono  WHERE clave = 'clinica_telefono';
UPDATE dbo.Configuracion SET valor = @clinica_ciudad    WHERE clave = 'clinica_ciudad';
UPDATE dbo.Configuracion SET valor = @clinica_pie       WHERE clave = 'clinica_pie';

PRINT 'Datos de la veterinaria cargados.';


/* =========================================================================
   3. LOS TIMBRADOS

   Se cargan con dbo.GuardarTimbrado y no a mano, para que pasen por sus
   controles: tres digitos en el establecimiento, rango coherente, vigencia
   coherente, y un solo timbrado activo por punto de expedicion.

   @UsuarioID sale del primer usuario activo: es un script de puesta en
   marcha, no una operacion de todos los dias.
   ========================================================================= */
DECLARE @UsuarioID INT = (SELECT TOP 1 codusu FROM dbo.Usuarios
                          WHERE activo = 1 ORDER BY codusu);

IF @UsuarioID IS NULL
    THROW 50001, N'No hay ningun usuario activo: no se puede cargar el timbrado a nombre de nadie.', 1;

/* NOTA DE CREDITO */
IF @timbrado_nc <> 'PONER_AQUI'
   AND NOT EXISTS (SELECT 1 FROM dbo.Timbrados
                   WHERE tipo_comprobante = 'NOTA_CREDITO'
                     AND activo = 1 AND fecha_baja IS NULL)
BEGIN
    EXEC dbo.GuardarTimbrado
         @UsuarioID        = @UsuarioID,
         @tipo_comprobante = 'NOTA_CREDITO',
         @numero_timbrado  = @timbrado_nc,
         @establecimiento  = @establecimiento,
         @punto_expedicion = @punto_expedicion,
         @desde_numero     = @desde_numero,
         @hasta_numero     = @hasta_numero,
         @vigencia_desde   = @vigencia_desde,
         @vigencia_hasta   = @vigencia_hasta;
    PRINT 'Timbrado de NOTA DE CREDITO cargado.';
END

/* NOTA DE DEBITO */
IF @timbrado_nd <> 'PONER_AQUI'
   AND NOT EXISTS (SELECT 1 FROM dbo.Timbrados
                   WHERE tipo_comprobante = 'NOTA_DEBITO'
                     AND activo = 1 AND fecha_baja IS NULL)
BEGIN
    EXEC dbo.GuardarTimbrado
         @UsuarioID        = @UsuarioID,
         @tipo_comprobante = 'NOTA_DEBITO',
         @numero_timbrado  = @timbrado_nd,
         @establecimiento  = @establecimiento,
         @punto_expedicion = @punto_expedicion,
         @desde_numero     = @desde_numero,
         @hasta_numero     = @hasta_numero,
         @vigencia_desde   = @vigencia_desde,
         @vigencia_hasta   = @vigencia_hasta;
    PRINT 'Timbrado de NOTA DE DEBITO cargado.';
END

/* NOTA DE REMISION */
IF @timbrado_nr <> 'PONER_AQUI'
   AND NOT EXISTS (SELECT 1 FROM dbo.Timbrados
                   WHERE tipo_comprobante = 'NOTA_REMISION'
                     AND activo = 1 AND fecha_baja IS NULL)
BEGIN
    EXEC dbo.GuardarTimbrado
         @UsuarioID        = @UsuarioID,
         @tipo_comprobante = 'NOTA_REMISION',
         @numero_timbrado  = @timbrado_nr,
         @establecimiento  = @establecimiento,
         @punto_expedicion = @punto_expedicion,
         @desde_numero     = @desde_numero,
         @hasta_numero     = @hasta_numero,
         @vigencia_desde   = @vigencia_desde,
         @vigencia_hasta   = @vigencia_hasta;
    PRINT 'Timbrado de NOTA DE REMISION cargado.';
END


/* =========================================================================
   4. EL VETERINARIO

   La matricula va impresa en las recetas y los certificados, y se COPIA al
   documento al emitirlo: cambiarla despues no toca los papeles ya firmados.

   Si hay mas de un veterinario, se repite este bloque con el otro codusu.
   ========================================================================= */
IF @codusu_veterinario IS NOT NULL
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE codusu = @codusu_veterinario)
        THROW 50001, N'Ese codusu no existe: mira la lista de usuarios que sale al final.', 1;

    UPDATE dbo.Usuarios
    SET es_veterinario = 1,
        matricula      = CASE WHEN @matricula <> 'PONER_AQUI' THEN @matricula ELSE matricula END
    WHERE codusu = @codusu_veterinario;

    PRINT 'Veterinario marcado.';
END
GO


/* =========================================================================
   5. COMPROBACION

   Avisa de lo que quedo sin completar. No hace THROW por cada cosa: se
   pueden cargar en tandas -por ejemplo, el timbrado de remision recien
   cuando llegue-, y lo que importa es ver la lista entera de una.
   ========================================================================= */
PRINT '';
PRINT '================ LO QUE QUEDO SIN COMPLETAR ================';

DECLARE @faltan INT = 0;

IF EXISTS (SELECT 1 FROM dbo.Configuracion
           WHERE clave LIKE 'clinica_%' AND valor = 'PONER_AQUI')
BEGIN
    SET @faltan = @faltan + 1;
    PRINT 'Datos de la veterinaria sin completar:';
    SELECT clave, valor FROM dbo.Configuracion
    WHERE clave LIKE 'clinica_%' AND valor = 'PONER_AQUI';
END

IF NOT EXISTS (SELECT 1 FROM dbo.Timbrados
               WHERE tipo_comprobante = 'NOTA_CREDITO' AND activo = 1 AND fecha_baja IS NULL)
BEGIN SET @faltan = @faltan + 1; PRINT 'FALTA el timbrado de NOTA DE CREDITO.'; END

IF NOT EXISTS (SELECT 1 FROM dbo.Timbrados
               WHERE tipo_comprobante = 'NOTA_DEBITO' AND activo = 1 AND fecha_baja IS NULL)
BEGIN SET @faltan = @faltan + 1; PRINT 'FALTA el timbrado de NOTA DE DEBITO.'; END

IF NOT EXISTS (SELECT 1 FROM dbo.Timbrados
               WHERE tipo_comprobante = 'NOTA_REMISION' AND activo = 1 AND fecha_baja IS NULL)
BEGIN SET @faltan = @faltan + 1; PRINT 'FALTA el timbrado de NOTA DE REMISION.'; END

IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE es_veterinario = 1)
BEGIN SET @faltan = @faltan + 1; PRINT 'FALTA marcar al menos un veterinario.'; END

IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios
               WHERE matricula IS NOT NULL AND LTRIM(RTRIM(matricula)) <> '')
BEGIN SET @faltan = @faltan + 1; PRINT 'FALTA cargar al menos una matricula: las recetas salen sin firma valida.'; END

IF @faltan = 0
    PRINT 'Nada: el sistema esta configurado.';
GO


/* =========================================================================
   6. PARA MIRAR

   Los usuarios, para saber que codusu poner arriba, y como quedo todo.
   ========================================================================= */
PRINT '';
PRINT '--- usuarios ---';
SELECT codusu, nomusu, activo, es_veterinario, matricula
FROM dbo.Usuarios ORDER BY codusu;

PRINT '--- datos de la veterinaria ---';
SELECT clave, valor FROM dbo.Configuracion WHERE clave LIKE 'clinica_%' ORDER BY clave;

PRINT '--- timbrados ---';
SELECT tipo_comprobante,
       establecimiento + '-' + punto_expedicion AS punto,
       numero_timbrado, desde_numero, hasta_numero, proximo_numero,
       vigencia_desde, vigencia_hasta, activo
FROM dbo.Timbrados WHERE fecha_baja IS NULL
ORDER BY tipo_comprobante;
GO


/* =========================================================================
   7. LO QUE NO HAY QUE CORRER

   El diagnostico marca dos scripts como pendientes. Los dos tienen que
   quedar asi:

   - aprobaciones.sql   quedo reemplazado por aprobaciones2.sql, que si esta
                        completo. Correrlo crearia una tabla que nadie usa.

   - restaurar_coddep.sql  devuelve la columna Compras.coddep, que
                        quitar_deposito.sql saco a proposito. Correrlo seria
                        deshacer esa decision.
   ========================================================================= */
