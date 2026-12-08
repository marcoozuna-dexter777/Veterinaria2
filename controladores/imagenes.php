<?php
    /* =====================================================================
       SUBIDA DE IMAGENES: FOTO DE PERFIL Y LOGO DE LA EMPRESA

       Es el PRIMER lugar del sistema que recibe archivos de afuera, asi que
       vale la pena escribir por que esta hecho asi.

       EL RIESGO
       ---------
       Si alguien sube un .php y despues lo abre con el navegador, el
       servidor lo CORRE. Desde ahi se lee la base entera, incluida la
       contrasena de SQL Server que esta en conexion/credenciales.php. Un
       formulario de foto de perfil mal hecho es la puerta de entrada mas
       comun que hay.

       LAS CUATRO DEFENSAS, de afuera hacia adentro
       --------------------------------------------
       1. La EXTENSION tiene que ser una de cuatro. Es el filtro mas debil
          -se cambia escribiendo- pero descarta lo obvio sin esfuerzo.

       2. El CONTENIDO tiene que ser una imagen: getimagesize() lee los
          primeros bytes y dice que es. Un .php renombrado a .jpg no pasa
          de aca, porque no tiene cabecera de imagen.

       3. Se VUELVE A GENERAR con GD. Esta es la defensa que de verdad
          cierra el tema. Un archivo puede ser una imagen valida Y tener
          codigo PHP pegado adentro -en un comentario EXIF, por ejemplo-:
          pasa el punto 2 sin problema. Al abrirla con GD y volver a
          escribirla, lo unico que sobrevive son los pixeles. Todo lo demas
          -metadatos, comentarios, lo que hubiera- se pierde en el camino.
          De paso se achica, que es lo que queriamos igual.

       4. El .htaccess de la carpeta apaga PHP. Si las tres anteriores
          fallan, Apache manda el archivo como texto en vez de correrlo.

       EL NOMBRE DEL ARCHIVO LO PONEMOS NOSOTROS
       -----------------------------------------
       Nunca el que venia. Un nombre de afuera puede ser '../../algo.php' y
       escribir fuera de la carpeta, y ademas suele traer el nombre y
       apellido de la persona pegado. Se arma con el codigo de usuario y 32
       caracteres al azar.

       QUIEN PUEDE QUE
       ---------------
       - La foto: cada uno la suya. El codigo de usuario sale de la SESION,
         nunca del POST. Si viniera del formulario, cualquiera podria
         cambiarle la foto a otro escribiendo otro numero.
       - El logo: el que tenga permiso de Actualizar en la pantalla de
         Configuracion, que es la misma regla que para el resto de esa
         pantalla.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Imagenes.php");

    header('Content-Type: application/json; charset=utf-8');

    if (!isset($_SESSION["codusu"])) {
        http_response_code(401);
        echo json_encode(array("success" => false, "error" => "Sesion expirada"));
        exit;
    }
    $codusu_sesion = (int)$_SESSION["codusu"];

    $img = new Imagenes();

    /* ---------------------------------------------------------------------
       DONDE VAN LOS ARCHIVOS

       __DIR__ es controladores/, asi que se sube uno. Se arma con rutas
       absolutas y no relativas: una ruta relativa depende de desde donde se
       llamo al script, y eso cambia.
       --------------------------------------------------------------------- */
    define('RAIZ_ARCHIVOS', dirname(__DIR__) . DIRECTORY_SEPARATOR . 'archivos');
    define('DIR_PERFILES',  RAIZ_ARCHIVOS . DIRECTORY_SEPARATOR . 'perfiles');
    define('DIR_LOGO',      RAIZ_ARCHIVOS . DIRECTORY_SEPARATOR . 'logo');

    /* 4 MB. Una foto de celular ronda los 3; mas que eso es alguien subiendo
       algo que no es una foto de perfil. El limite real igual lo pone PHP con
       upload_max_filesize, y por eso mas abajo se mira $_FILES['error']. */
    define('MAX_BYTES', 4 * 1024 * 1024);

    /* Lado maximo de la imagen guardada. 512 alcanza de sobra para un
       circulito de 36 pixeles en la barra y para el logo del menu, y hace que
       cualquier foto termine pesando pocas decenas de KB. */
    define('LADO_MAX', 512);


    function responder($arr, $codigo = 200) {
        http_response_code($codigo);
        echo json_encode($arr);
        exit;
    }

    function error($texto, $codigo = 400) {
        responder(array("success" => false, "error" => $texto), $codigo);
    }

    /* Un mensaje para cada motivo por el que PHP puede rechazar la subida
       antes de que la veamos. Sin esto, "no se pudo subir" es lo unico que
       recibe el usuario cuando en realidad el archivo era demasiado grande o
       falta la carpeta temporal del servidor. */
    function revisar_error_de_php($e) {
        switch ($e) {
            case UPLOAD_ERR_OK:         return null;
            case UPLOAD_ERR_INI_SIZE:
            case UPLOAD_ERR_FORM_SIZE:  return "La imagen es más grande de lo que el servidor acepta.";
            case UPLOAD_ERR_PARTIAL:    return "La imagen llegó cortada. Probá de nuevo.";
            case UPLOAD_ERR_NO_FILE:    return "No se eligió ninguna imagen.";
            case UPLOAD_ERR_NO_TMP_DIR: return "El servidor no tiene carpeta temporal. Es un problema de configuración de PHP.";
            case UPLOAD_ERR_CANT_WRITE: return "El servidor no pudo escribir la imagen en el disco.";
            case UPLOAD_ERR_EXTENSION:  return "Una extensión de PHP bloqueó la subida.";
            default:                    return "No se pudo subir la imagen.";
        }
    }

    /* ---------------------------------------------------------------------
       EL CORAZON: recibir una imagen y dejarla guardada y limpia.

       Devuelve el nombre del archivo nuevo, o corta con error() y un mensaje
       para el usuario.
       --------------------------------------------------------------------- */
    function recibir_imagen($campo, $destino, $prefijo) {

        if (!isset($_FILES[$campo])) {
            error("No llegó ninguna imagen.");
        }

        $f = $_FILES[$campo];

        $problema = revisar_error_de_php($f["error"]);
        if ($problema !== null) { error($problema); }

        /* is_uploaded_file y no solo file_exists: confirma que el archivo
           venga de esta subida y no sea una ruta del servidor que alguien
           metio en el formulario. */
        if (!is_uploaded_file($f["tmp_name"])) {
            error("El archivo no es una subida válida.");
        }

        if ($f["size"] <= 0) {
            error("La imagen está vacía.");
        }

        if ($f["size"] > MAX_BYTES) {
            error("La imagen no puede pasar de " . (MAX_BYTES / 1024 / 1024) . " MB.");
        }

        /* --- DEFENSA 1: la extension --- */
        $ext_original = strtolower(pathinfo($f["name"], PATHINFO_EXTENSION));
        if (!in_array($ext_original, array('jpg', 'jpeg', 'png', 'webp'), true)) {
            error("Solo se aceptan imágenes JPG, PNG o WEBP.");
        }

        /* --- DEFENSA 2: el contenido ---
           getimagesize() mira los bytes del archivo, no el nombre. Devuelve
           false si lo que hay adentro no es una imagen. */
        $info = @getimagesize($f["tmp_name"]);
        if ($info === false) {
            error("Ese archivo no es una imagen.");
        }

        $tipo = $info[2];   /* una constante IMAGETYPE_* */
        if (!in_array($tipo, array(IMAGETYPE_JPEG, IMAGETYPE_PNG, IMAGETYPE_WEBP), true)) {
            error("Solo se aceptan imágenes JPG, PNG o WEBP.");
        }

        /* Una imagen enorme en pixeles puede ser chica en bytes y hacer que
           GD se coma toda la memoria al abrirla. Se corta antes. */
        if ($info[0] > 6000 || $info[1] > 6000) {
            error("La imagen es demasiado grande. Achicala antes de subirla.");
        }

        if (!function_exists('imagecreatefromjpeg')) {
            error("El servidor no tiene la extensión GD de PHP activada, que es la que procesa las imágenes. "
                . "Se activa descomentando 'extension=gd' en php.ini y reiniciando Apache.", 500);
        }

        /* --- DEFENSA 3: volver a generarla --- */
        switch ($tipo) {
            case IMAGETYPE_JPEG: $origen = @imagecreatefromjpeg($f["tmp_name"]); break;
            case IMAGETYPE_PNG:  $origen = @imagecreatefrompng($f["tmp_name"]);  break;
            case IMAGETYPE_WEBP: $origen = function_exists('imagecreatefromwebp')
                                         ? @imagecreatefromwebp($f["tmp_name"]) : false; break;
            default:             $origen = false;
        }

        if ($origen === false || $origen === null) {
            error("No se pudo leer la imagen. Puede estar dañada.");
        }

        $ancho = imagesx($origen);
        $alto  = imagesy($origen);

        /* Se achica solo si hace falta. Agrandar una foto chica no mejora
           nada y solo ocupa lugar. */
        $escala = min(1, LADO_MAX / max($ancho, $alto));
        $ancho_nuevo = max(1, (int)round($ancho * $escala));
        $alto_nuevo  = max(1, (int)round($alto  * $escala));

        $nueva = imagecreatetruecolor($ancho_nuevo, $alto_nuevo);

        /* Un PNG o un WEBP pueden tener fondo transparente. Sin estas dos
           lineas, lo transparente sale NEGRO, que en un logo se nota mucho.
           Se guarda como PNG para no perder esa transparencia. */
        $con_transparencia = in_array($tipo, array(IMAGETYPE_PNG, IMAGETYPE_WEBP), true);

        if ($con_transparencia) {
            imagealphablending($nueva, false);
            imagesavealpha($nueva, true);
            $transparente = imagecolorallocatealpha($nueva, 0, 0, 0, 127);
            imagefilledrectangle($nueva, 0, 0, $ancho_nuevo, $alto_nuevo, $transparente);
        }

        imagecopyresampled($nueva, $origen, 0, 0, 0, 0,
                           $ancho_nuevo, $alto_nuevo, $ancho, $alto);
        imagedestroy($origen);

        /* --- EL NOMBRE, inventado por nosotros --- */
        $ext_final = $con_transparencia ? 'png' : 'jpg';
        $nombre    = $prefijo . '_' . bin2hex(random_bytes(16)) . '.' . $ext_final;
        $ruta      = $destino . DIRECTORY_SEPARATOR . $nombre;

        if (!is_dir($destino) && !@mkdir($destino, 0775, true)) {
            imagedestroy($nueva);
            error("No existe la carpeta donde guardar la imagen y no se pudo crear: " . $destino, 500);
        }

        if (!is_writable($destino)) {
            imagedestroy($nueva);
            error("La carpeta de imágenes no tiene permiso de escritura: " . $destino, 500);
        }

        $ok = $con_transparencia
            ? imagepng($nueva, $ruta, 6)
            : imagejpeg($nueva, $ruta, 82);

        imagedestroy($nueva);

        if (!$ok) {
            error("No se pudo guardar la imagen en el disco.", 500);
        }

        return $nombre;
    }

    /* Borra una imagen vieja. Falla en silencio a proposito: que no se pueda
       borrar la anterior no es motivo para que el usuario no pueda cambiar su
       foto. Queda un archivo de mas, nada mas.

       basename() antes de armar la ruta: aunque el nombre venga de la base,
       si alguna vez se guardara algo raro ahi, esto impide que el unlink
       salga de la carpeta. */
    function borrar_si_existe($carpeta, $nombre) {
        if (!$nombre) { return; }
        $ruta = $carpeta . DIRECTORY_SEPARATOR . basename($nombre);
        if (is_file($ruta)) { @unlink($ruta); }
    }


    /* =====================================================================
       LAS OPERACIONES
       ===================================================================== */
    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    /* Todas escriben, asi que todas exigen POST y token. */
    if ($_SERVER["REQUEST_METHOD"] !== 'POST') {
        error("Metodo no permitido.", 405);
    }

    if (!isset($_SESSION["csrf"]) || !isset($_POST["csrf"])
        || !hash_equals($_SESSION["csrf"], $_POST["csrf"])) {
        error("Tu sesión no es válida. Recargá la página y volvé a intentar.", 403);
    }

    switch ($op) {

        /* -----------------------------------------------------------------
           LA FOTO DE PERFIL: SIEMPRE la del que esta logueado.

           No hay ningun parametro de usuario, y es a proposito: no existe la
           forma de pedir "cambiale la foto a otro". La regla que pidio Marco
           -cada uno la suya- no se controla, directamente no se puede
           expresar.
           ----------------------------------------------------------------- */
        case "subir_foto":
            try {
                $nombre = recibir_imagen('imagen', DIR_PERFILES, 'u' . $codusu_sesion);
                $r = $img->guardar_foto($codusu_sesion, $nombre);

                /* La anterior se borra DESPUES de que la base confirmo la
                   nueva. Al reves, un fallo al guardar dejaria al usuario sin
                   foto vieja y sin foto nueva. */
                if (is_array($r) && !empty($r["foto_anterior"])) {
                    borrar_si_existe(DIR_PERFILES, $r["foto_anterior"]);
                }

                /* La sesion tambien, para que la barra de arriba cambie en la
                   proxima pantalla sin tener que volver a entrar. */
                $_SESSION["foto"] = $nombre;

                responder(array("success" => true, "foto" => $nombre));

            } catch (Exception $e) {
                error_log('[imagenes] subir_foto ' . $codusu_sesion . ': ' . $e->getMessage());
                error("No se pudo guardar la foto.");
            }
            break;

        case "quitar_foto":
            try {
                $r = $img->guardar_foto($codusu_sesion, null);
                if (is_array($r) && !empty($r["foto_anterior"])) {
                    borrar_si_existe(DIR_PERFILES, $r["foto_anterior"]);
                }
                $_SESSION["foto"] = null;
                responder(array("success" => true, "foto" => null));

            } catch (Exception $e) {
                error_log('[imagenes] quitar_foto ' . $codusu_sesion . ': ' . $e->getMessage());
                error("No se pudo quitar la foto.");
            }
            break;

        /* -----------------------------------------------------------------
           EL LOGO: con el permiso de la pantalla de Configuracion.
           ----------------------------------------------------------------- */
        case "subir_logo":
        case "quitar_logo":
            try {
                if (!$img->puede_configurar($codusu_sesion)) {
                    error("No tenés permiso para cambiar el logo.", 403);
                }

                $anterior = $img->get_logo();

                if ($op === "subir_logo") {
                    $nombre = recibir_imagen('imagen', DIR_LOGO, 'logo');
                } else {
                    $nombre = '';
                }

                $img->guardar_logo($nombre);
                borrar_si_existe(DIR_LOGO, $anterior);

                responder(array("success" => true, "logo" => $nombre));

            } catch (Exception $e) {
                error_log('[imagenes] ' . $op . ': ' . $e->getMessage());
                error("No se pudo guardar el logo.");
            }
            break;

        default:
            error("Operacion desconocida.");
    }
?>
