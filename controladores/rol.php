<?php
    /* =====================================================================
       CONTROLADOR DE ROLES

       Mismos controles que controladores/usuario.php y clientes.php: el
       usuario sale de la sesion, las escrituras exigen POST y token CSRF, y
       todo endpoint responde un JSON con "success" explicito.

       Antes "guardar" y "eliminar" no respondian nada y el JS asumia que
       habia salido bien. Como ademas EliminarRol hacia DELETE fisico sobre
       una tabla con cinco claves foraneas apuntandola, el caso normal era:
       el borrado falla, la pantalla dice "eliminado", y el rol sigue ahi.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Rol.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $rol = new Rol();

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

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    if (in_array($op, array("guardar", "eliminar"), true)) {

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
                foreach ($rol->get_roles() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    $cod = isset($sub_array[0]) ? (int)$sub_array[0] : 0;

                    /* Solo queda Configurar. Editar y Eliminar se sacaron:
                       el rol se abre con clic en el nombre y la baja esta
                       adentro del modal. Los permisos no: son otra pantalla,
                       no un campo del rol, y por eso siguen en su columna. */
                    $sub_array[] = '<button type="button" onClick="permiso(' . $cod . ')" '
                        . 'class="btn btn-primary btn-icon waves-effect waves-light" '
                        . 'title="Permisos" aria-label="Permisos del rol"><i class="ri-settings-2-line"></i></button>';

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[rol] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de roles."));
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

        case "buscar":
        case "mostrar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codrol"]) ? trim($_REQUEST["codrol"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar el rol."));
                break;
            }

            try {
                $r = $rol->get_rol_x_id((int)$codigo);
                if ($r === null) {
                    echo respuesta_json(array("error" => "No se encontro el rol."));
                    break;
                }
                $r["dado_de_baja"] = !empty($r["fecha_baja"]);
                echo respuesta_json($r);
            } catch (Exception $e) {
                error_log('[rol] buscar ' . $codigo . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos del rol."));
            }
            break;

        case "guardar":

            $codrol = isset($_POST["codrol"]) ? trim($_POST["codrol"]) : '';
            $nomrol = isset($_POST["nomrol"]) ? trim($_POST["nomrol"]) : '';
            $es_alta = !(ctype_digit($codrol) && (int)$codrol > 0);

            if ($nomrol === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El rol necesita un nombre."));
                break;
            }

            /* Se recorta a lo que entra en la columna. La alternativa -dejar
               que SQL Server trunque- guarda el texto a medias sin avisar. */
            $nomrol      = substr($nomrol, 0, 100);
            $descripcion = isset($_POST["descripcion"]) ? substr(trim($_POST["descripcion"]), 0, 255) : '';

            try {
                $r = $rol->guardar($codigo_usuario_sesion,
                                   $es_alta ? null : (int)$codrol,
                                   $nomrol, $descripcion,
                                   entero_o_null(isset($_POST["codesta"]) ? $_POST["codesta"] : ''));

                echo respuesta_json(array(
                    "success"  => true,
                    "codrol"   => is_array($r) && isset($r["codrol"]) ? (int)$r["codrol"] : null,
                    "nomrol"   => is_array($r) && isset($r["nomrol"]) ? $r["nomrol"] : null,
                    "era_alta" => $es_alta
                ));
            } catch (Exception $e) {
                error_log('[rol] guardar ' . $codrol . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el rol. No se guardó nada.")));
            }
            break;

        case "eliminar":
            $codigo = isset($_POST["codrol"]) ? trim($_POST["codrol"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Rol invalido."));
                break;
            }

            try {
                $rol->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[rol] eliminar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo dar de baja el rol.")));
            }
            break;

        case "combos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "estados" => $rol->get_estados()));
            } catch (Exception $e) {
                error_log('[rol] combos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer los estados."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
