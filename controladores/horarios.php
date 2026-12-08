<?php
    /* =====================================================================
       CONTROLADOR DE HORARIOS

       Mismos controles que cargos.php y empleados.php: el usuario sale de la
       SESION, las escrituras exigen POST y token CSRF, y todo endpoint
       responde SIEMPRE un JSON con "success" explicito.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Horarios.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $hor = new Horarios();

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

    /* Los errores de negocio del procedimiento pasan tal cual; cualquier otro
       se cambia por uno generico, porque el texto crudo del motor le cuenta
       al que lo lea como esta hecha la base. Se decide por el NUMERO de error
       y no buscando palabras, que salen en el idioma de la instancia. */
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
                foreach ($hor->get_horarios() as $row) {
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
                error_log('[horarios] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de horarios."));
                break;
            }

            /* El MISMO draw que mando el cliente: DataTables descarta en
               silencio una respuesta con draw menor al que espera. */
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

        /* Los empleados para el combo. Se piden una vez por sesion desde el
           navegador, no una vez por apertura del formulario. */
        case "combos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "empleados" => $hor->get_empleados()));
            } catch (Exception $e) {
                error_log('[horarios] combos: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer la lista de empleados."));
            }
            break;

        case "mostrar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codigo_horario"]) ? trim($_REQUEST["codigo_horario"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar el horario."));
                break;
            }
            try {
                $h = $hor->get_horario_x_id((int)$codigo);
                if ($h === null) {
                    echo respuesta_json(array("error" => "No se encontro el horario."));
                    break;
                }
                echo respuesta_json($h);
            } catch (Exception $e) {
                error_log('[horarios] mostrar: ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudo abrir el horario."));
            }
            break;

        case "guardar":
            $cod_txt = isset($_POST["codigo_horario"]) ? trim($_POST["codigo_horario"]) : '';
            $codigo  = ($cod_txt !== '' && ctype_digit($cod_txt)) ? (int)$cod_txt : null;

            $codemp = isset($_POST["codemp"]) ? trim($_POST["codemp"]) : '';
            $dia    = isset($_POST["dia_semana"]) ? trim($_POST["dia_semana"]) : '';
            $desde  = isset($_POST["hora_desde"]) ? trim($_POST["hora_desde"]) : '';
            $hasta  = isset($_POST["hora_hasta"]) ? trim($_POST["hora_hasta"]) : '';

            if (!ctype_digit($codemp)) {
                echo respuesta_json(array("success" => false, "error" => "Elegi un empleado."));
                break;
            }
            if (!ctype_digit($dia) || (int)$dia < 1 || (int)$dia > 7) {
                echo respuesta_json(array("success" => false, "error" => "Elegi un dia de la semana."));
                break;
            }
            if (!hora_valida($desde) || !hora_valida($hasta)) {
                echo respuesta_json(array("success" => false,
                    "error" => "Las horas tienen que estar en formato HH:MM."));
                break;
            }

            try {
                $r = $hor->guardar($codigo_usuario_sesion, $codigo, (int)$codemp, (int)$dia, $desde, $hasta);
                echo respuesta_json(array("success" => true, "horario" => $r));
            } catch (PDOException $e) {
                error_log('[horarios] guardar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el horario.")));
            }
            break;

        case "eliminar":
            $codigo = isset($_POST["codigo_horario"]) ? trim($_POST["codigo_horario"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar el horario."));
                break;
            }
            try {
                $hor->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (PDOException $e) {
                error_log('[horarios] eliminar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo borrar el horario.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
