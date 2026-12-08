<?php
    /* =====================================================================
       CONTROLADOR DE NOTIFICACIONES

       Dos lecturas (la lista y el contador) y una escritura (marcar leida).
       El destinatario NUNCA viaja en el pedido: sale de la sesion. Si viniera
       por POST, cualquiera podria leer las notificaciones de otro cambiando
       un numero.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Notificaciones.php");

    header('Content-Type: application/json; charset=utf-8');

    if (!isset($_SESSION["codusu"])) {
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $noti = new Notificaciones();

    function utf8_profundo($valor) {
        if (is_array($valor)) {
            $salida = array();
            foreach ($valor as $clave => $item) { $salida[$clave] = utf8_profundo($item); }
            return $salida;
        }
        if (is_string($valor) && $valor !== '') {
            if (function_exists('mb_check_encoding') && !mb_check_encoding($valor, 'UTF-8')) {
                return mb_convert_encoding($valor, 'UTF-8', 'Windows-1252, ISO-8859-1');
            }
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

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    switch ($op) {

        /* La campana: el contador y las ultimas, en una sola consulta de ida. */
        case "listar":
            try {
                echo respuesta_json(array(
                    "sin_leer"       => $noti->contar_sin_leer($codigo_usuario_sesion),
                    "notificaciones" => $noti->get_notificaciones($codigo_usuario_sesion, 0)
                ));
            } catch (Exception $e) {
                error_log('[notificaciones] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudieron leer las notificaciones."));
            }
            break;

        /* Solo el numerito. Es lo que se pide cada tanto en segundo plano. */
        case "contar":
            try {
                echo respuesta_json(array("sin_leer" => $noti->contar_sin_leer($codigo_usuario_sesion)));
            } catch (Exception $e) {
                error_log('[notificaciones] contar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el contador."));
            }
            break;

        /* Marcar una, o todas si no viene codigo.

           Es una escritura, pero de las inofensivas: solo cambia un bit de
           las notificaciones del propio usuario. Por eso no pide token CSRF,
           igual que las lecturas. */
        case "leer":
            if ($_SERVER["REQUEST_METHOD"] !== 'POST') {
                http_response_code(405);
                echo respuesta_json(array("error" => "Metodo no permitido."));
                break;
            }

            $codigo = isset($_POST["codigo_notificacion"]) ? trim($_POST["codigo_notificacion"]) : '';
            $codigo = ($codigo === '' || !is_numeric($codigo)) ? null : (int)$codigo;

            try {
                $marcadas = $noti->marcar_leida($codigo_usuario_sesion, $codigo);
                echo respuesta_json(array(
                    "success"  => true,
                    "marcadas" => $marcadas,
                    "sin_leer" => $noti->contar_sin_leer($codigo_usuario_sesion)
                ));
            } catch (Exception $e) {
                error_log('[notificaciones] leer: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo marcar como leida."));
            }
            break;

        default:
            http_response_code(400);
            echo respuesta_json(array("error" => "Operacion desconocida."));
    }
?>
