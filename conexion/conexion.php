<?php
    /* =====================================================================
       Atributos de la cookie de sesion. Va ANTES de session_start(): despues
       ya no tiene efecto sobre la cookie de esta sesion.

       samesite Strict: el navegador NO manda la cookie en pedidos que vengan
       de otro sitio. Es lo que corta el CSRF, o sea que una pagina ajena haga
       que tu navegador ejecute una accion aca con tu sesion pegada. Chrome ya
       aplicaba 'Lax' por defecto a las cookies sin este atributo, pero eso era
       una decision del navegador y no del sistema: con esto deja de depender
       de la version ni de la configuracion de quien entre.

       httponly: JavaScript no puede leer la cookie. Se verifico que ningun JS
       del proyecto lee document.cookie, asi que no rompe nada.

       OJO: este archivo lo usan los 20 controladores y las 17 vistas. El
       cambio es aditivo (solo agrega atributos), pero las sesiones ya abiertas
       conservan la cookie vieja hasta cerrar sesion y volver a entrar.
       ===================================================================== */
    session_set_cookie_params(array(
        'path'     => '/',
        'httponly' => true,
        'samesite' => 'Strict'
    ));

    /* TODO: Inicio de Session */
session_start();
    class Conectar{
        protected $dbh;

        /* Credenciales ya leidas, para no abrir el archivo en cada llamada.
           Es static: se comparte entre todas las instancias del request. */
        private static $cfg = null;

        /* Lee conexion/credenciales.php, que devuelve un array.

           Why: la contrasena estaba escrita aca adentro, en el codigo fuente.
           Un secreto dentro del codigo viaja en cada copia del proyecto, en
           cada backup y en cada commit; se filtra por descuido, no por
           ataque. Separado en un archivo propio se excluye de git con una
           linea y se cambia sin tocar codigo.

           credenciales.php NO se versiona. La plantilla que si se comparte
           es credenciales.ejemplo.php, que va con un valor de relleno. */
        /* Publica porque tambien la usa conexion_sqlsrv(), la funcion de abajo.
           Sigue siendo el unico lugar del sistema que abre credenciales.php. */
        public static function credenciales(){
            if (self::$cfg !== null) {
                return self::$cfg;
            }

            $ruta = __DIR__ . "/credenciales.php";

            if (!file_exists($ruta)) {
                die("Falta el archivo conexion/credenciales.php. "
                  . "Copiá conexion/credenciales.ejemplo.php con ese nombre "
                  . "y poné adentro la contraseña de la base.");
            }

            $cfg = require($ruta);

            /* Mensaje claro en vez del error crudo de PDO: si el archivo esta
               a medio completar, lo que llega es "Login failed for user", que
               manda a buscar el problema a SQL Server cuando en realidad
               falta llenar una linea. */
            if (!is_array($cfg)
                || !isset($cfg["servidor"], $cfg["base"], $cfg["usuario"], $cfg["password"])
                || $cfg["password"] === "PONE_ACA_LA_CONTRASENA") {
                die("Hay que completar la contraseña en conexion/credenciales.php.");
            }

            self::$cfg = $cfg;
            return $cfg;
        }

        protected function Conexion(){
            /* Why: antes cada llamada a Conexion() hacia un new PDO. Una
               instancia que pide varias listas (Catalogos, con 6 combos en
               el formulario de compras) abria 6 conexiones para el mismo
               request. Reusando la que ya esta abierta queda una sola por
               instancia. Si no hay ninguna todavia, sigue el camino de
               siempre. */
            if ($this->dbh !== null) {
                return $this->dbh;
            }

            $cfg = self::credenciales();

            try{
                /* Cadena de conexion. El usuario ya no es 'sa'.

                   'sa' es sysadmin de TODA la instancia: podia borrar
                   cualquier base del servidor, leer las demas, crear logins y
                   habilitar xp_cmdshell. Con el usuario de la aplicacion el
                   techo del dano baja a los datos de la base Veterinaria, que
                   es lo unico que el sistema necesita tocar.

                   Ojo: esto cambia la conexion de TODO lo que herede de
                   Conectar, no solo Compras. Los archivos que arman su propio
                   new PDO con 'sa' adentro siguen como estaban; hay que
                   migrarlos uno por uno. */
                $conectar = $this->dbh = new PDO(
                    "sqlsrv:Server=" . $cfg["servidor"] . ";Database=" . $cfg["base"],
                    $cfg["usuario"],
                    $cfg["password"]
                );

                return $conectar;
            }catch (Exception $e){
                /* getMessage() de PDO incluye servidor y usuario. En este
                   equipo de desarrollo sirve para diagnosticar; el dia que
                   esto salga a un servidor de verdad hay que registrarlo en
                   un log y mostrarle al usuario solo "Error de conexion". */
                print "Error Conexion BD". $e->getMessage() ."<br/>";
                die();
            }
        }

public static function ruta(){
            /* TODO: Ruta de acceso del Proyecto (Validar su puerto y nombre de carpeta por el suyo) */
            return "http://localhost:80/Veterinaria2/";
            /* return "https://compraventaandercode.azurewebsites.net/"; */
        }
    }

    /* =====================================================================
       CONEXION POR sqlsrv_* PARA EL CODIGO QUE TODAVIA NO USA LA CLASE

       Los 19 modulos que no son Compras abren su propia conexion con
       sqlsrv_connect() y la contrasena escrita al lado. Eran 47 bloques
       iguales repartidos en 33 archivos, o sea 47 copias de la credencial
       viajando en cada backup y en cada copia del proyecto.

       Esta funcion los reemplaza sin cambiarles nada mas: sigue devolviendo
       un recurso de sqlsrv_connect(), asi que todo el codigo que viene
       despues -sqlsrv_query, sqlsrv_fetch_array, sqlsrv_close- funciona
       igual. Lo unico que cambia es de donde salen usuario y contrasena.

       NO cachea la conexion a proposito. Cada uno de esos 47 bloques termina
       con su sqlsrv_close($conn); si se devolviera siempre la misma, el
       primer close dejaria sin conexion a los que vienen despues. Se abre y
       se cierra una por bloque, exactamente como hasta ahora.

       Eso deja una mejora pendiente: formulario_produ.php y
       formulario_productos.php abren 6 conexiones cada uno para llenar sus
       combos. Es el mismo problema que se arreglo en Compras con la clase
       Catalogos, pero migrarlos es reescribir esos formularios, no cambiar
       una linea. Queda para cuando le toque el turno a esos modulos.
       ===================================================================== */
    function conexion_sqlsrv(){
        $cfg = Conectar::credenciales();

        $conn = sqlsrv_connect($cfg["servidor"], array(
            "Database" => $cfg["base"],
            "Uid"      => $cfg["usuario"],
            "PWD"      => $cfg["password"]
        ));

        if ($conn === false) {
            /* Sin print_r(sqlsrv_errors()): ese volcado incluye servidor,
               usuario y estado del driver, y con la base caida se lo comia
               en pantalla cualquiera que abriera la pagina. El detalle va al
               log del servidor. */
            error_log('[conexion_sqlsrv] ' . print_r(sqlsrv_errors(), true));
            die('No se pudo conectar con la base de datos.');
        }

        return $conn;
    }

    /* Catalogos extiende Conectar, asi que va DESPUES de la clase.
       Se carga desde aca porque los 17 index.php ya arrancan con
       require_once("../../conexion/conexion.php"): de este modo Catalogos
       y opciones() quedan disponibles en todo el sistema sin tocar esos
       17 archivos. __DIR__ para que funcione tanto desde vistas como
       desde controladores, que lo incluyen con rutas relativas distintas. */
    require_once(__DIR__ . "/../modelos/Catalogos.php");
?>