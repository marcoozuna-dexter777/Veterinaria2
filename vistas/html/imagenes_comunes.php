<?php
/* =========================================================================
   LO QUE NECESITAN LA BARRA DE ARRIBA Y EL MENU PARA DIBUJAR LAS IMAGENES

   Lo incluyen header.php y menu.php, que estan en las 51 pantallas. Por eso
   todo lo de aca esta pensado para costar poco:

     - UNA consulta por pedido, no una por cada lugar que pregunte. La
       primera llamada la hace y guarda el resultado en una variable
       estatica; las siguientes lo leen de ahi.

     - Si la consulta falla, no se rompe la pantalla: se devuelven las
       imagenes por omision. Que no se vea una foto no es motivo para que
       alguien no pueda trabajar.

   Hay un function_exists() alrededor de todo porque header.php y menu.php
   lo incluyen los dos, y el segundo require_once no vuelve a ejecutar el
   archivo pero si alguien algun dia usa include a secas, esto evita el
   "Cannot redeclare function".
   ========================================================================= */

if (!function_exists('imagenes_de_pantalla')) {

    /* La consulta, una sola vez por carga de pagina. */
    function imagenes_de_pantalla() {
        static $cache = null;
        if ($cache !== null) { return $cache; }

        $cache = array("foto" => null, "logo" => null);

        if (!isset($_SESSION["codusu"])) { return $cache; }

        try {
            require_once(dirname(__DIR__, 2) . '/modelos/Imagenes.php');
            $img   = new Imagenes();
            $cache = $img->get_imagenes_de_pantalla((int)$_SESSION["codusu"]);
        } catch (Exception $e) {
            error_log('[imagenes_comunes] ' . $e->getMessage());
            /* $cache queda en los nulos de arriba: iniciales y logo de la
               plantilla. */
        }

        return $cache;
    }

    /* ---------------------------------------------------------------------
       LA FOTO DEL USUARIO

       Devuelve la URL de la foto, o null si hay que dibujar las iniciales.

       Se comprueba que el archivo EXISTA de verdad antes de devolverlo. La
       base y la carpeta pueden desincronizarse -alguien borra un archivo a
       mano, se restaura una copia vieja- y sin esto se veria el cuadrito
       roto del navegador, que es peor que una inicial.
       --------------------------------------------------------------------- */
    function url_foto_usuario() {
        $datos = imagenes_de_pantalla();
        if (empty($datos["foto"])) { return null; }

        $nombre = basename($datos["foto"]);
        $ruta   = dirname(__DIR__, 2) . '/archivos/perfiles/' . $nombre;

        if (!is_file($ruta)) { return null; }

        /* La fecha del archivo pegada a la URL, como ya hace el resto del
           sistema con los .js: al cambiar la foto cambia el numero y el
           navegador la pide de nuevo. Sin esto, el usuario cambia su foto y
           sigue viendo la anterior hasta que vacie el cache. */
        return '../../archivos/perfiles/' . rawurlencode($nombre) . '?v=' . @filemtime($ruta);
    }

    /* ---------------------------------------------------------------------
       EL LOGO DE LA VETERINARIA

       null = no cargaron ninguno, y el que llama usa el de la plantilla.
       --------------------------------------------------------------------- */
    function url_logo_empresa() {
        $datos = imagenes_de_pantalla();
        if (empty($datos["logo"])) { return null; }

        $nombre = basename($datos["logo"]);
        $ruta   = dirname(__DIR__, 2) . '/archivos/logo/' . $nombre;

        if (!is_file($ruta)) { return null; }

        return '../../archivos/logo/' . rawurlencode($nombre) . '?v=' . @filemtime($ruta);
    }

    /* ---------------------------------------------------------------------
       LAS INICIALES

       Del nombre y apellido del EMPLEADO, que es lo que la barra ya muestra
       debajo. Si no hay empleado -pasa con los usuarios que apuntan al
       registro "A COMPLETAR"- cae al nombre de usuario, y si tampoco, a una
       interrogacion. Nunca devuelve vacio: un circulo en blanco se ve como
       un error.

       mb_substr y no substr: con substr, un nombre que empieza con tilde
       -Ángela- se corta por la mitad del caracter y sale un simbolo raro.
       --------------------------------------------------------------------- */
    function iniciales_usuario() {
        $partes = array();

        foreach (array("nomemp", "apeemp") as $clave) {
            if (!empty($_SESSION[$clave])) {
                $partes[] = trim($_SESSION[$clave]);
            }
        }

        if (!$partes && !empty($_SESSION["usuario"])) {
            $partes = preg_split('/[\s._-]+/', trim($_SESSION["usuario"]));
        }

        $iniciales = '';
        foreach ($partes as $p) {
            if ($p === '') { continue; }
            $iniciales .= function_exists('mb_substr')
                        ? mb_strtoupper(mb_substr($p, 0, 1, 'UTF-8'), 'UTF-8')
                        : strtoupper(substr($p, 0, 1));
            if (strlen($iniciales) >= 2 || count($partes) === 1) { break; }
        }

        return $iniciales !== '' ? $iniciales : '?';
    }

    /* ---------------------------------------------------------------------
       EL COLOR DEL CIRCULO

       Sale del codigo de usuario, no al azar: tiene que ser EL MISMO en cada
       pantalla y en cada sesion. Un color que cambia en cada carga es ruido
       y no deja reconocer a nadie de un vistazo.

       Son seis colores oscuros elegidos para que el texto blanco encima se
       lea bien. Nada de generar el color con una formula sobre el nombre:
       sale cualquier cosa, incluidos amarillos donde el blanco no se ve.
       --------------------------------------------------------------------- */
    function color_inicial_usuario() {
        $colores = array('#405189', '#0ab39c', '#f06548', '#299cdb', '#6559cc', '#f7b84b');
        $codigo  = isset($_SESSION["codusu"]) ? (int)$_SESSION["codusu"] : 0;
        return $colores[$codigo % count($colores)];
    }
}
?>
