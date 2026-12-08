<?php
    /* =====================================================================
       CONTROLADOR DE COTIZACIONES

       Mismos controles que el resto: usuario de la SESION, las operaciones
       que escriben exigen POST y token CSRF, respuesta siempre JSON, y los
       errores de negocio (THROW 50001) pasan tal cual.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Cotizaciones.php");

    header('Content-Type: application/json; charset=utf-8');

    if (!isset($_SESSION["codusu"])) {
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $cot = new Cotizaciones();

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

    /* Los procedimientos de recepcion levantan sus errores de negocio con
       THROW 50001 y un texto escrito para leerse ("De Purina faltan recibir 3
       y se cargaron 5..."). Esos pasan tal cual.

       Cualquier otro error -un timeout, una FK, un nombre de columna- se
       cambia por uno generico: el texto crudo del motor le cuenta al que lo
       lea como esta hecha la base. El detalle va al log. Se decide por el
       NUMERO de error y no buscando palabras en el mensaje, que sale en el
       idioma de la instancia. */
    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;

        if ($nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    if (in_array($op, array("guardar", "eliminar"), true)) {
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

        case "listar":
            try {
                $r = $cot->get_listado();
                $r["success"] = true;
                echo respuesta_json($r);
            } catch (Exception $e) {
                error_log('[cotizaciones] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las cotizaciones."));
            }
            break;

        case "guardar":
            $moneda = isset($_POST["codigo_tipo_de_monedas"]) ? (int)$_POST["codigo_tipo_de_monedas"] : 0;
            $fecha  = isset($_POST["fecha"]) ? trim($_POST["fecha"]) : '';
            /* Acepta coma o punto decimal y saca separadores de miles: "7.350,50" o "7350.50". */
            $valor  = isset($_POST["valor"]) ? trim($_POST["valor"]) : '';
            if (strpos($valor, ',') !== false) { $valor = str_replace(',', '.', str_replace('.', '', $valor)); }
            $obs    = isset($_POST["observacion"]) ? trim($_POST["observacion"]) : '';

            if ($moneda <= 0 || !preg_match('/^\d{4}-\d{2}-\d{2}$/', $fecha) || !is_numeric($valor) || (float)$valor <= 0) {
                echo respuesta_json(array("success" => false, "error" => "Completa moneda, fecha y un valor mayor que cero."));
                break;
            }

            try {
                $r = $cot->guardar($codigo_usuario_sesion, $moneda, $fecha, $valor, $obs);
                echo respuesta_json(array("success" => true, "codigo_cotizacion" => $r ? $r["codigo_cotizacion"] : null));
            } catch (Exception $e) {
                error_log('[cotizaciones] guardar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar la cotizacion.")));
            }
            break;

        case "eliminar":
            $codigo = isset($_POST["codigo_cotizacion"]) ? (int)$_POST["codigo_cotizacion"] : 0;
            try {
                $cot->eliminar($codigo_usuario_sesion, $codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[cotizaciones] eliminar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo eliminar la cotizacion.")));
            }
            break;

        default:
            http_response_code(400);
            echo json_encode(array("success" => false, "error" => "Operacion desconocida."));
    }
?>
