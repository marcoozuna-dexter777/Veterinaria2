<?php
    /* =====================================================================
       CONTROLADOR DE ASISTENCIA

       Mismos controles que cargos.php y horarios.php: el usuario sale de la
       SESION, las escrituras exigen POST y token CSRF, y todo endpoint
       responde SIEMPRE un JSON con "success" explicito.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Asistencias.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $asi = new Asistencias();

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

    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;
        if ($nativo === 50000 || $nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    /* 'HH:MM' o 'HH:MM:SS'. Se valida aca ademas de en la base para que el
       mensaje hable del campo y no de una conversion fallida. */
    function hora_valida($v) {
        return preg_match('/^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/', trim((string)$v)) === 1;
    }

    /* La fecha llega del <input type="date"> en AAAA-MM-DD. checkdate ademas
       descarta un 31 de febrero, que el formato por si solo acepta. */
    function fecha_valida($v) {
        $v = trim((string)$v);
        if (preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m) !== 1) { return false; }
        return checkdate((int)$m[2], (int)$m[3], (int)$m[1]);
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';
    $operacionesQueEscriben = array("guardar", "eliminar");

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

        case "listar":
            header('Content-Type: application/json; charset=utf-8');

            $data = array();
            try {
                foreach ($asi->get_asistencias() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* La celda del checkbox la manda el SERVIDOR. Listar.js le
                       pone la clase y el ancho a esa columna, pero la celda va
                       en los datos: DataTables mapea aaData POR POSICION, y si
                       falta avisa "Requested unknown parameter" y aun asi
                       dibuja las filas, asi que parece que anda. */
                    $cod_sel = isset($sub_array[0])
                             ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[asistencia] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de asistencia."));
                break;
            }

            $draw = 1;
            if (isset($_POST["draw"]))      { $draw = intval($_POST["draw"]); }
            elseif (isset($_GET["draw"]))   { $draw = intval($_GET["draw"]); }
            elseif (isset($_POST["sEcho"])) { $draw = intval($_POST["sEcho"]); }
            elseif (isset($_GET["sEcho"]))  { $draw = intval($_GET["sEcho"]); }

            $total = count($data);
            echo respuesta_json(array(
                "draw" => $draw, "sEcho" => $draw,
                "recordsTotal" => $total, "recordsFiltered" => $total,
                "iTotalRecords" => $total, "iTotalDisplayRecords" => $total,
                "aaData" => $data));
            break;

        case "combos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "empleados" => $asi->get_empleados()));
            } catch (Exception $e) {
                error_log('[asistencia] combos: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer la lista de empleados."));
            }
            break;

        case "mostrar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codigo_asistencia"]) ? trim($_REQUEST["codigo_asistencia"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar la marcacion."));
                break;
            }
            try {
                $a = $asi->get_asistencia_x_id((int)$codigo);
                if ($a === null) {
                    echo respuesta_json(array("error" => "No se encontro la marcacion."));
                    break;
                }
                echo respuesta_json($a);
            } catch (Exception $e) {
                error_log('[asistencia] mostrar: ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudo abrir la marcacion."));
            }
            break;

        case "guardar":
            $cod_txt = isset($_POST["codigo_asistencia"]) ? trim($_POST["codigo_asistencia"]) : '';
            $codigo  = ($cod_txt !== '' && ctype_digit($cod_txt)) ? (int)$cod_txt : null;

            $codemp  = isset($_POST["codemp"]) ? trim($_POST["codemp"]) : '';
            $fecha   = isset($_POST["fecha"]) ? trim($_POST["fecha"]) : '';
            $entrada = isset($_POST["hora_entrada"]) ? trim($_POST["hora_entrada"]) : '';
            $salida  = isset($_POST["hora_salida"]) ? trim($_POST["hora_salida"]) : '';
            $obs     = isset($_POST["observacion"]) ? trim($_POST["observacion"]) : '';

            if (!ctype_digit($codemp)) {
                echo respuesta_json(array("success" => false, "error" => "Elegi un empleado."));
                break;
            }
            if (!fecha_valida($fecha)) {
                echo respuesta_json(array("success" => false, "error" => "La fecha no es valida."));
                break;
            }
            if ($entrada !== '' && !hora_valida($entrada)) {
                echo respuesta_json(array("success" => false,
                    "error" => "La hora de entrada tiene que estar en formato HH:MM."));
                break;
            }
            if ($salida !== '' && !hora_valida($salida)) {
                echo respuesta_json(array("success" => false,
                    "error" => "La hora de salida tiene que estar en formato HH:MM."));
                break;
            }

            try {
                $r = $asi->guardar($codigo_usuario_sesion, $codigo, (int)$codemp, $fecha,
                                   $entrada === '' ? null : $entrada,
                                   $salida  === '' ? null : $salida,
                                   $obs     === '' ? null : $obs);
                echo respuesta_json(array("success" => true, "asistencia" => $r));
            } catch (PDOException $e) {
                error_log('[asistencia] guardar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar la marcacion.")));
            }
            break;

        case "eliminar":
            $codigo = isset($_POST["codigo_asistencia"]) ? trim($_POST["codigo_asistencia"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar la marcacion."));
                break;
            }
            try {
                $asi->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (PDOException $e) {
                error_log('[asistencia] eliminar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo borrar la marcacion.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
