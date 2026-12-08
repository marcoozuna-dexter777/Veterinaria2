<?php
    /* =====================================================================
       CONTROLADOR DE LA AGENDA DE TURNOS

       Mismos controles que el resto: usuario desde la SESION, POST + token
       CSRF para lo que escribe, JSON siempre con "success" explicito.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Turnos.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $tu = new Turnos();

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

    $operacionesQueEscriben = array("guardar", "estado", "eliminar");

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
           LA AGENDA
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success" => true,
                    "turnos"  => $tu->get_turnos(
                        isset($_REQUEST["desde"]) ? fecha_o_null($_REQUEST["desde"]) : null,
                        isset($_REQUEST["hasta"]) ? fecha_o_null($_REQUEST["hasta"]) : null,
                        entero_o_null(isset($_REQUEST["codusu_veterinario"]) ? $_REQUEST["codusu_veterinario"] : ''),
                        isset($_REQUEST["estado"]) ? strtoupper(trim($_REQUEST["estado"])) : '')
                ));
            } catch (Exception $e) {
                error_log('[turnos] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la agenda."));
            }
            break;

        case "arranque":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "veterinarios" => $tu->get_veterinarios()));
            } catch (Exception $e) {
                error_log('[turnos] arranque: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer los veterinarios."));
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
                    "mascotas" => $tu->buscar_mascotas(substr($texto, 0, 100))));
            } catch (Exception $e) {
                error_log('[turnos] mascotas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron buscar las mascotas."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR

           La fecha y la hora viajan juntas: Turnos.fecha_hora es DATETIME.
           --------------------------------------------------------------- */
        case "guardar":

            $fecha = isset($_POST["fecha"]) ? trim($_POST["fecha"]) : '';
            $hora  = isset($_POST["hora"])  ? trim($_POST["hora"])  : '';

            if (!preg_match('/^\d{2}:\d{2}$/', $hora)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "La hora no es valida."));
                break;
            }

            $fecha_hora = fecha_hora_o_null($fecha . 'T' . $hora);
            if ($fecha_hora === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "La fecha del turno no es valida."));
                break;
            }

            $dur = entero_o_null(isset($_POST["duracion_minutos"]) ? $_POST["duracion_minutos"] : '');
            if ($dur === null) { $dur = 30; }

            $codmasc = entero_o_null(isset($_POST["codmasc"]) ? $_POST["codmasc"] : '');
            $codclie = entero_o_null(isset($_POST["codclie"]) ? $_POST["codclie"] : '');

            if ($codmasc === null && $codclie === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El turno necesita al menos la mascota o el cliente."));
                break;
            }

            $estado = isset($_POST["estado"]) ? strtoupper(trim($_POST["estado"])) : '';
            if (!in_array($estado, array('PENDIENTE','CONFIRMADO','AUSENTE','CANCELADO'), true)) {
                $estado = '';
            }

            try {
                $r = $tu->guardar($codigo_usuario_sesion,
                        entero_o_null(isset($_POST["codigo_turno"]) ? $_POST["codigo_turno"] : ''),
                        $fecha_hora, $dur, $codclie, $codmasc,
                        entero_o_null(isset($_POST["codusu_veterinario"]) ? $_POST["codusu_veterinario"] : ''),
                        isset($_POST["motivo"]) ? substr(trim($_POST["motivo"]), 0, 255) : '',
                        $estado,
                        isset($_POST["observacion"]) ? substr(trim($_POST["observacion"]), 0, 255) : '');

                echo respuesta_json(array(
                    "success"      => true,
                    "codigo_turno" => is_array($r) && isset($r["codigo_turno"]) ? (int)$r["codigo_turno"] : null
                ));
            } catch (Exception $e) {
                error_log('[turnos] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el turno.")));
            }
            break;

        /* ---------------------------------------------------------------
           CAMBIAR EL ESTADO

           'ATENDIDO' no se acepta aca: lo pone la atencion cuando se
           guarda desde el turno. Asi el estado de la agenda no puede
           mentir sobre si hubo consulta.
           --------------------------------------------------------------- */
        case "estado":
            $ct = entero_o_null(isset($_POST["codigo_turno"]) ? $_POST["codigo_turno"] : '');
            $es = isset($_POST["estado"]) ? strtoupper(trim($_POST["estado"])) : '';

            if ($ct === null || !in_array($es, array('PENDIENTE','CONFIRMADO','AUSENTE','CANCELADO'), true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Turno o estado invalido."));
                break;
            }

            try {
                $tu->cambiar_estado($codigo_usuario_sesion, $ct, $es);
                echo respuesta_json(array("success" => true, "estado" => $es));
            } catch (Exception $e) {
                error_log('[turnos] estado ' . $ct . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo cambiar el estado.")));
            }
            break;

        case "eliminar":
            $ct = entero_o_null(isset($_POST["codigo_turno"]) ? $_POST["codigo_turno"] : '');
            if ($ct === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Turno invalido."));
                break;
            }

            try {
                $tu->eliminar($codigo_usuario_sesion, $ct);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[turnos] eliminar ' . $ct . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo borrar el turno.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
