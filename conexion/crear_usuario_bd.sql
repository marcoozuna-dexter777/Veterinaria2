/* =========================================================================
   PUNTO 2 - SACAR LA CUENTA 'sa' DE LA CADENA DE CONEXION

   Este script lo tenes que ejecutar vos en SQL Server Management Studio.
   Yo no puedo crear cuentas con contrasena, asi que te lo dejo escrito.

   ---------------------------------------------------------------------
   QUE PROBLEMA RESUELVE
   ---------------------------------------------------------------------
   Hoy conexion/conexion.php se conecta asi:

       new PDO("sqlsrv:Server=localhost;Database=Veterinaria","sa","16993845")

   'sa' es sysadmin: la cuenta mas alta de TODO el motor, no de la base
   Veterinaria. Con ella la aplicacion puede, aunque nunca lo haga a
   proposito:

     - borrar o soltar cualquier base del servidor, no solo Veterinaria;
     - leer las demas bases que tengas en esa instancia;
     - crear y borrar logins, incluido el tuyo;
     - habilitar xp_cmdshell y ejecutar comandos de Windows como el
       servicio de SQL Server.

   O sea: si alguna vez se cuela una inyeccion SQL en cualquiera de los 20
   modulos, el techo del dano no es "la tabla Compras", es la maquina.

   Con un usuario propio el techo baja a "los datos de la base Veterinaria",
   que es exactamente lo que la aplicacion necesita tocar y nada mas.

   ---------------------------------------------------------------------
   COMO LO EJECUTO
   ---------------------------------------------------------------------
   1. Abri SSMS conectado como sa (o como Windows Authentication).
   2. Cambia la contrasena de la linea marcada CAMBIAR. Que sea larga:
      12 caracteres o mas, con mayusculas, minusculas y numeros. SQL Server
      la va a rechazar si no cumple la politica de Windows.
   3. Ejecuta el script entero (F5).
   4. Corre el bloque de VERIFICACION del final.
   5. Recien despues avisame y cambio conexion.php. El cambio es de una
      linea, pero afecta a los 20 modulos a la vez: si a algun modulo le
      falta un permiso, deja de funcionar. Por eso primero probamos.

   Si algo sale mal, el bloque de VUELTA ATRAS del final borra todo y
   volves a como estabas.
   ========================================================================= */

USE [master];
GO

/* ---------------------------------------------------------------------
   1. El login: la identidad a nivel del SERVIDOR.
      Sin sysadmin ni ningun rol de servidor: por defecto queda en
      'public', que no puede hacer practicamente nada.
   --------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'veterinaria_app')
BEGIN
    CREATE LOGIN [veterinaria_app]
        WITH PASSWORD      = N'CAMBIAR_ESTA_CONTRASENA_2026',   -- << CAMBIAR
             DEFAULT_DATABASE = [Veterinaria],
             CHECK_POLICY    = ON;
END
GO

USE [Veterinaria];
GO

/* ---------------------------------------------------------------------
   2. El usuario: la identidad DENTRO de la base Veterinaria.
      Login y usuario son dos cosas distintas: el login entra al servidor,
      el usuario existe en una base. Este usuario solo existe aca, asi que
      las otras bases de la instancia le quedan invisibles.
   --------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'veterinaria_app')
BEGIN
    CREATE USER [veterinaria_app] FOR LOGIN [veterinaria_app];
END
GO

/* ---------------------------------------------------------------------
   3. Los permisos, y nada mas que estos.

      db_datareader / db_datawriter: leer y escribir filas en las tablas
      de esta base. Es lo que hacen los modelos cuando consultan directo
      (por ejemplo el SELECT del detalle o el DELETE de una linea).

      GRANT EXECUTE ON SCHEMA::dbo: ejecutar los procedimientos
      almacenados. Todas las altas y modificaciones del sistema pasan por
      ahi (GuardarActualizarCompra, GuardarActualizarCompraDetalle,
      buscar_comp, listar, y los equivalentes de los otros 19 modulos).
      Se otorga sobre el esquema completo en vez de uno por uno a
      proposito: asi un procedimiento nuevo funciona sin volver a tocar
      permisos, que es donde suelen aparecer los "anda en mi maquina".

      Lo que NO se otorga, y es el punto de todo esto:
        db_owner, db_ddladmin  -> no puede crear ni borrar tablas,
                                  procedimientos, indices ni la base.
        db_securityadmin       -> no puede darse permisos a si mismo.
        roles de servidor      -> no ve las demas bases, no crea logins,
                                  no toca la configuracion del motor.
   --------------------------------------------------------------------- */
ALTER ROLE [db_datareader] ADD MEMBER [veterinaria_app];
ALTER ROLE [db_datawriter] ADD MEMBER [veterinaria_app];
GO

GRANT EXECUTE ON SCHEMA::[dbo] TO [veterinaria_app];
GO


/* =========================================================================
   VERIFICACION - ejecutar despues, deberia devolver las tres filas
   ========================================================================= */
SELECT 'login creado'  AS control,
       name, type_desc, is_disabled
FROM   sys.server_principals
WHERE  name = N'veterinaria_app';

SELECT 'roles en Veterinaria' AS control,
       r.name AS rol
FROM   sys.database_role_members m
JOIN   sys.database_principals r ON r.principal_id = m.role_principal_id
JOIN   sys.database_principals u ON u.principal_id = m.member_principal_id
WHERE  u.name = N'veterinaria_app';

SELECT 'permiso de ejecucion' AS control,
       p.permission_name, p.state_desc
FROM   sys.database_permissions p
JOIN   sys.database_principals u ON u.principal_id = p.grantee_principal_id
WHERE  u.name = N'veterinaria_app'
  AND  p.permission_name = 'EXECUTE';

/* Control de que NO quedo con permisos de sysadmin.
   Tiene que devolver 0. */
SELECT IS_SRVROLEMEMBER('sysadmin', 'veterinaria_app') AS es_sysadmin_debe_ser_0;


/* =========================================================================
   PRUEBA RAPIDA (opcional, antes de tocar el PHP)

   En SSMS: Archivo > Nueva conexion, entra como veterinaria_app con la
   contrasena nueva, y sobre la base Veterinaria corre:

       EXEC listar 'Compras';
       EXEC buscar_comp 20;

   Si las dos devuelven filas, el usuario sirve y podemos cambiar
   conexion.php. Si alguna tira "The EXECUTE permission was denied",
   avisame con el nombre del objeto y agregamos ese permiso.
   ========================================================================= */


/* =========================================================================
   VUELTA ATRAS - solo si algo salio mal
   =========================================================================
USE [Veterinaria];
DROP USER  [veterinaria_app];
USE [master];
DROP LOGIN [veterinaria_app];
   ========================================================================= */
