<?php
    /* =====================================================================
       CONTROLADOR DE VENCIMIENTOS

       Solo lee. No tiene ninguna operacion que escriba, asi que tampoco
       necesita token CSRF: dar de baja lo vencido se hace desde
       Inventarios, con un ajuste, para que esa salida tenga el mismo
       camino y el mismo motivo que cualquier otra.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Vencimientos.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $vc = new Vencimientos();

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

    $operacionesQueEscriben = array();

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
           LOS LOTES QUE VENCEN
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $dias = entero_o_null(isset($_REQUEST["dias"]) ? $_REQUEST["dias"] : '');
                $alm  = entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : '');
                /* Sin el parametro vienen tambien los vencidos: siguen
                   ocupando lugar en la gondola y hay que sacarlos. */
                $venc = !(isset($_REQUEST["incluir_vencidos"]) && $_REQUEST["incluir_vencidos"] === '0');

                echo respuesta_json(array(
                    "success" => true,
                    "resumen" => $vc->get_resumen($dias, $alm),
                    "lotes"   => $vc->get_lotes($dias, $alm, $venc)
                ));
            } catch (Exception $e) {
                error_log('[vencimientos] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer los vencimientos."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
