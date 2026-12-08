<?php
    /* =====================================================================
       CONTROLADOR DE VACUNAS Y DESPARASITACIONES

       Mismos controles que el resto: usuario desde la SESION, POST + token
       CSRF para lo que escribe, JSON siempre con "success" explicito.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Vacunas.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $va = new Vacunas();

    function utf8_profundo($valor) {
        if (is_array($valor)) {
            $salida = array();
            foreach ($valor as $clave => $item) { $salida[$clave] = utf8_profundo($item); }
            return $salida;
        }
        if (is_string($valor) && $valor !== '' && function_exists('mb_check_encoding')
            && !mb_check_encoding($valor, 'UTF-8')) {
            return mb_convert_encoding($valor, 'UTF-8', 'Windows-1252, ISO-8859-1');
        }
        return $valor;
    }

    function respuesta_json($valor) {
        $json = json_encode(utf8_profundo($valor));
        if ($json === false) {
            $json = json_encode(array("error" => "json_encode fallo: " . json_last_error_msg()));
        }
        return $json;
    }

    /* Decide por el NUMERO de error, no por el texto: los mensajes del
       motor vienen en el idioma de la instancia. */
    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;

        if ($nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    function entero_o_null($v) {
        $v = trim((string)$v);
        return ($v !== '' && ctype_digit($v) && (int)$v > 0) ? (int)$v : null;
    }

    /* Numero escrito por una persona: puede venir con coma decimal. Lo que
       no es numero NO se arregla en silencio: devuelve null. */
    function decimal_o_null($v) {
        $v = trim(str_replace(' ', '', (string)$v));
        if ($v === '') { return null; }
        if (substr_count($v, ',') === 1 && strpos($v, '.') !== false) { $v = str_replace('.', '', $v); }
        $v = str_replace(',', '.', $v);
        return is_numeric($v) ? (float)$v : null;
    }

    /* Para un parametro DATE: 'aaaa-mm-dd' es el formato ANSI y no depende
       del idioma de la conexion. */
    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        return $v;
    }

    /* Para un parametro DATETIME: el driver manda los strings como
       NVARCHAR, y convertir NVARCHAR a DATETIME depende del idioma de la
       conexion. La forma ISO 8601 CON LA T y con segundos es la unica que
       se interpreta igual en cualquier idioma.
       Ver claude/fechas-datetime-sqlserver.md. */
    function fecha_hora_o_null($v) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})([T ](\d{2}):(\d{2}))?$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }

        $hora = isset($m[5]) && $m[5] !== '' ? $m[5] . ':' . $m[6] . ':00' : '00:00:00';
        return $m[1] . '-' . $m[2] . '-' . $m[3] . 'T' . $hora;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "anular");

    if (in_array($op, $operacionesQueEscriben, true)) {

        header('Content-Type: application/json; charset=utf-8');

        if ($_SERVER["REQUEST_METHOD"] !== 'POST') {
            http_response_code(405);
            echo json_encode(array("success" => false, "error" => "Metodo no permitido."));
            exit;
        }

        if (!isset($_SESSION["csrf"]) || !isset($_POST["csrf"])
            || !hash_equals($_SESSION["csrf"], $_POST["csrf"])) {
            http_response_code(403);
            echo json_encode(array("success" => false,
                "error" => "Tu sesion no es valida. Recarga la pagina y volve a intentar."));
            exit;
        }
    }

    switch($op){

        /* ---------------------------------------------------------------
           LO QUE TOCA

           El recordatorio mira solo la ULTIMA aplicacion de cada par
           (mascota, tipo): si a Firulais le dieron la antirrabica en 2025
           y en 2026, la que manda es la de 2026.
           --------------------------------------------------------------- */
        case "pendientes":
            header('Content-Type: application/json; charset=utf-8');

            $dias = entero_o_null(isset($_REQUEST["dias"]) ? $_REQUEST["dias"] : '');
            if ($dias === null) { $dias = 30; }
            if ($dias > 730)    { $dias = 730; }

            try {
                echo respuesta_json(array(
                    "success"     => true,
                    "dias"        => $dias,
                    "pendientes"  => $va->get_pendientes($dias,
                        entero_o_null(isset($_REQUEST["codmasc"]) ? $_REQUEST["codmasc"] : ''))
                ));
            } catch (Exception $e) {
                error_log('[vacunas] pendientes: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer lo que toca."));
            }
            break;

        case "arranque":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success"      => true,
                    "tipos"        => $va->get_tipos(),
                    "veterinarios" => $va->get_veterinarios()
                ));
            } catch (Exception $e) {
                error_log('[vacunas] arranque: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer los datos iniciales."));
            }
            break;

        case "mascotas":
            header('Content-Type: application/json; charset=utf-8');
            $texto = isset($_REQUEST["q"]) ? trim($_REQUEST["q"]) : '';
            if (strlen($texto) < 2) {
                echo respuesta_json(array("success" => true, "mascotas" => array()));
                break;
            }
            try {
                echo respuesta_json(array("success" => true,
                    "mascotas" => $va->buscar_mascotas(substr($texto, 0, 100))));
            } catch (Exception $e) {
                error_log('[vacunas] mascotas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron buscar las mascotas."));
            }
            break;

        /* ---------------------------------------------------------------
           APLICAR

           La proxima fecha se calcula al aplicar y queda congelada: si
           manana cambia el intervalo del catalogo, lo ya aplicado conserva
           la fecha con la que se le dijo al dueno que volviera.
           --------------------------------------------------------------- */
        case "guardar":

            $codmasc = entero_o_null(isset($_POST["codmasc"]) ? $_POST["codmasc"] : '');
            $tipo    = entero_o_null(isset($_POST["codigo_tipo_aplicacion"]) ? $_POST["codigo_tipo_aplicacion"] : '');

            $faltan = array();
            if ($codmasc === null) { $faltan[] = "Mascota"; }
            if ($tipo === null)    { $faltan[] = "Qué se aplica"; }

            if (count($faltan) > 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Faltan datos obligatorios: " . implode(", ", $faltan)));
                break;
            }

            try {
                $r = $va->guardar($codigo_usuario_sesion, $codmasc, $tipo,
                        isset($_POST["fecha"]) ? fecha_o_null($_POST["fecha"]) : null,
                        isset($_POST["proxima_fecha"]) ? fecha_o_null($_POST["proxima_fecha"]) : null,
                        entero_o_null(isset($_POST["codusu_veterinario"]) ? $_POST["codusu_veterinario"] : ''),
                        entero_o_null(isset($_POST["codigo_producto"]) ? $_POST["codigo_producto"] : ''),
                        isset($_POST["numero_lote"]) ? substr(trim($_POST["numero_lote"]), 0, 50) : '',
                        isset($_POST["observacion"]) ? substr(trim($_POST["observacion"]), 0, 255) : '');

                echo respuesta_json(array(
                    "success"       => true,
                    "nombre"        => is_array($r) && isset($r["nombre_tipo_aplicacion"]) ? $r["nombre_tipo_aplicacion"] : null,
                    "proxima_fecha" => is_array($r) && isset($r["proxima_fecha"]) ? $r["proxima_fecha"] : null
                ));
            } catch (Exception $e) {
                error_log('[vacunas] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo registrar la aplicacion.")));
            }
            break;

        /* ---------------------------------------------------------------
           EL HISTORIAL DE UNA MASCOTA

           Lo que ya se le aplico, lo anulado tambien: es de donde se elige
           una aplicacion cargada por error para darla de baja. El
           recordatorio no sirve para eso, porque muestra una fila por par
           (mascota, tipo) y la aplicacion equivocada es justamente la que
           tapa a la verdadera.
           --------------------------------------------------------------- */
        case "aplicaciones":
            header('Content-Type: application/json; charset=utf-8');

            $cm = entero_o_null(isset($_REQUEST["codmasc"]) ? $_REQUEST["codmasc"] : '');
            if ($cm === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Falta la mascota."));
                break;
            }

            try {
                echo respuesta_json(array(
                    "success"      => true,
                    "aplicaciones" => $va->get_aplicaciones($cm)
                ));
            } catch (Exception $e) {
                error_log('[vacunas] aplicaciones ' . $cm . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer lo que se le aplico."));
            }
            break;

        case "anular":
            $ca = entero_o_null(isset($_POST["codigo_aplicacion"]) ? $_POST["codigo_aplicacion"] : '');
            if ($ca === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Aplicacion invalida."));
                break;
            }

            try {
                $va->anular($codigo_usuario_sesion, $ca,
                    isset($_POST["motivo"]) ? substr(trim($_POST["motivo"]), 0, 255) : '');
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[vacunas] anular ' . $ca . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular la aplicacion.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
