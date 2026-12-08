<?php
    /* =====================================================================
       CONTROLADOR DE LICENCIAS

       Mismos controles que cargos.php y asistencia.php: el usuario sale de
       la SESION, las escrituras exigen POST y token CSRF, y todo endpoint
       responde SIEMPRE un JSON con "success" explicito.

       "responder" -aprobar o rechazar- es una escritura mas, con las mismas
       exigencias. Quien responde NO viaja en el POST: si viajara, cualquiera
       podria firmar en nombre de otro desde el navegador, y la regla de que
       nadie aprueba lo suyo no valdria nada.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Licencias.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $lic = new Licencias();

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

    function fecha_valida($v) {
        $v = trim((string)$v);
        if (preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m) !== 1) { return false; }
        return checkdate((int)$m[2], (int)$m[3], (int)$m[1]);
    }

    /* La lista cerrada de tipos. Se valida aca y no solo en el formulario:
       el <select> lo puede cambiar cualquiera desde el navegador, y un tipo
       inventado haria que el saldo de vacaciones no cuadre nunca. */
    $TIPOS = array('VACACIONES', 'PERMISO', 'LICENCIA SIN GOCE', 'DUELO', 'ESTUDIO', 'MATERNIDAD/PATERNIDAD');

    $op = isset($_GET["op"]) ? $_GET["op"] : '';
    $operacionesQueEscriben = array("guardar", "eliminar", "responder");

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
                foreach ($lic->get_licencias() as $row) {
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
                error_log('[licencias] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de licencias."));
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
                echo respuesta_json(array("success" => true,
                    "empleados" => $lic->get_empleados(),
                    "tipos"     => $TIPOS));
            } catch (Exception $e) {
                error_log('[licencias] combos: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer la lista de empleados."));
            }
            break;

        /* El saldo de vacaciones del ano, para el panel de arriba. */
        case "saldos":
            header('Content-Type: application/json; charset=utf-8');
            $anio_txt = isset($_REQUEST["anio"]) ? trim($_REQUEST["anio"]) : '';
            $anio = ($anio_txt !== '' && ctype_digit($anio_txt)) ? (int)$anio_txt : null;
            try {
                echo respuesta_json(array("success" => true, "saldos" => $lic->get_saldos($anio)));
            } catch (Exception $e) {
                error_log('[licencias] saldos: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo calcular el saldo de vacaciones."));
            }
            break;

        case "mostrar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codigo_licencia"]) ? trim($_REQUEST["codigo_licencia"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar la licencia."));
                break;
            }
            try {
                $l = $lic->get_licencia_x_id((int)$codigo);
                if ($l === null) {
                    echo respuesta_json(array("error" => "No se encontro la licencia."));
                    break;
                }
                echo respuesta_json($l);
            } catch (Exception $e) {
                error_log('[licencias] mostrar: ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudo abrir la licencia."));
            }
            break;

        case "guardar":
            $cod_txt = isset($_POST["codigo_licencia"]) ? trim($_POST["codigo_licencia"]) : '';
            $codigo  = ($cod_txt !== '' && ctype_digit($cod_txt)) ? (int)$cod_txt : null;

            $codemp = isset($_POST["codemp"]) ? trim($_POST["codemp"]) : '';
            $tipo   = isset($_POST["tipo"]) ? trim($_POST["tipo"]) : '';
            $desde  = isset($_POST["fecha_desde"]) ? trim($_POST["fecha_desde"]) : '';
            $hasta  = isset($_POST["fecha_hasta"]) ? trim($_POST["fecha_hasta"]) : '';
            $dias_t = isset($_POST["dias_habiles"]) ? trim($_POST["dias_habiles"]) : '';
            $motivo = isset($_POST["motivo"]) ? trim($_POST["motivo"]) : '';

            if (!ctype_digit($codemp)) {
                echo respuesta_json(array("success" => false, "error" => "Elegi un empleado."));
                break;
            }
            if (!in_array($tipo, $TIPOS, true)) {
                echo respuesta_json(array("success" => false, "error" => "Elegi un tipo de licencia."));
                break;
            }
            if (!fecha_valida($desde) || !fecha_valida($hasta)) {
                echo respuesta_json(array("success" => false, "error" => "Las fechas no son validas."));
                break;
            }
            if ($hasta < $desde) {
                echo respuesta_json(array("success" => false,
                    "error" => "La fecha de vuelta no puede ser anterior a la de salida."));
                break;
            }

            /* Vacio = que lo calcule la base con dbo.DiasHabiles. */
            $dias = ($dias_t !== '' && ctype_digit($dias_t) && (int)$dias_t > 0) ? (int)$dias_t : null;

            try {
                $r = $lic->guardar($codigo_usuario_sesion, $codigo, (int)$codemp, $tipo,
                                   $desde, $hasta, $dias, $motivo === '' ? null : $motivo);
                echo respuesta_json(array("success" => true, "licencia" => $r));
            } catch (PDOException $e) {
                error_log('[licencias] guardar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar la licencia.")));
            }
            break;

        /* ---------------------------------------------------------------
           APROBAR O RECHAZAR

           El procedimiento comprueba que quien responde no sea el duenio de
           la licencia. Eso NO se comprueba aca: una validacion que vive solo
           en el controlador se saltea llamando al endpoint de otra forma.
           --------------------------------------------------------------- */
        case "responder":
            $codigo = isset($_POST["codigo_licencia"]) ? trim($_POST["codigo_licencia"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar la licencia."));
                break;
            }

            $aprobar_txt = isset($_POST["aprobar"]) ? trim($_POST["aprobar"]) : '';
            if ($aprobar_txt !== '1' && $aprobar_txt !== '0') {
                echo respuesta_json(array("success" => false,
                    "error" => "No se entendio si era aprobar o rechazar."));
                break;
            }
            $comentario = isset($_POST["comentario"]) ? trim($_POST["comentario"]) : '';

            try {
                $r = $lic->responder($codigo_usuario_sesion, (int)$codigo,
                                     $aprobar_txt === '1', $comentario === '' ? null : $comentario);
                echo respuesta_json(array("success" => true, "licencia" => $r));
            } catch (PDOException $e) {
                error_log('[licencias] responder: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo responder la licencia.")));
            }
            break;

        case "eliminar":
            $codigo = isset($_POST["codigo_licencia"]) ? trim($_POST["codigo_licencia"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar la licencia."));
                break;
            }
            try {
                $lic->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (PDOException $e) {
                error_log('[licencias] eliminar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular la licencia.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
