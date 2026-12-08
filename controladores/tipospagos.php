<?php
    /* =====================================================================
       CONTROLADOR DE TIPOS DE PAGO

       Este archivo tenia DOS problemas, uno arriba del otro.

       1. Igual que el de tipos de pago, era una copia del controlador de
          Ciudad: "guardar" llamaba a GuardarActualizarCiudad y "eliminar" a
          EliminarCiudad, con la variable todavia llamada $ciu. Guardar un
          tipo de pago creaba una CIUDAD.

       2. El caso "listar" llamaba a $ciu->get_tpa(), un metodo que no
          existe: el del modelo se llamaba get_tpag(). O sea que la pantalla
          moria con un fatal error de PHP antes de listar nada.

       Nada de eso daba la cara porque no habia ninguna vista ni entrada de
       menu que llevara hasta aca. conexion/mantenimiento.sql agrega la
       entrada de menu, y vistas/tipospagos/ es la pantalla.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Tipospagos.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $tipos = new Tipospagos();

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
                foreach ($tipos->get_tpa() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* Ya no se agregan columnas de Editar ni Eliminar: el
                       registro se abre con clic en el nombre y la baja esta
                       adentro del modal, como en Clientes. Las celdas que
                       salen de aca tienen que ser exactamente tantas como
                       <th> imprime el index.php de la pantalla. */
                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[tipospagos] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de tipos de pago."));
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

            $codigo = isset($_REQUEST["codigo_tipo_pago"]) ? trim($_REQUEST["codigo_tipo_pago"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar el tipo de pago."));
                break;
            }

            try {
                $r = $tipos->get_x_id((int)$codigo);
                if ($r === null) {
                    echo respuesta_json(array("error" => "No se encontro el tipo de pago."));
                    break;
                }
                $r["dado_de_baja"] = !empty($r["fecha_baja"]);
                echo respuesta_json($r);
            } catch (Exception $e) {
                error_log('[tipospagos] buscar ' . $codigo . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos del tipo de pago."));
            }
            break;

        case "guardar":

            $codigo = isset($_POST["codigo_tipo_pago"]) ? trim($_POST["codigo_tipo_pago"]) : '';
            $nombre = isset($_POST["nombre"]) ? trim($_POST["nombre"]) : '';
            $es_alta = !(ctype_digit($codigo) && (int)$codigo > 0);

            if ($nombre === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El tipo de pago necesita un nombre."));
                break;
            }
            $nombre = substr($nombre, 0, 50);

            try {
                $r = $tipos->guardar($codigo_usuario_sesion,
                                     $es_alta ? null : (int)$codigo,
                                     $nombre,
                                     entero_o_null(isset($_POST["codesta"]) ? $_POST["codesta"] : ''));

                echo respuesta_json(array(
                    "success"  => true,
                    "codigo"   => is_array($r) && isset($r["codigo_tipo_pago"]) ? (int)$r["codigo_tipo_pago"] : null,
                    "nombre"   => is_array($r) && isset($r["nombre"]) ? $r["nombre"] : null,
                    "era_alta" => $es_alta
                ));
            } catch (Exception $e) {
                error_log('[tipospagos] guardar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el tipo de pago. No se guardó nada.")));
            }
            break;

        case "eliminar":
            $codigo = isset($_POST["codigo_tipo_pago"]) ? trim($_POST["codigo_tipo_pago"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Tipo de pago invalido."));
                break;
            }

            try {
                $tipos->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[tipospagos] eliminar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo dar de baja el tipo de pago.")));
            }
            break;

        case "combos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "estados" => $tipos->get_estados()));
            } catch (Exception $e) {
                error_log('[tipospagos] combos: ' . $e->getMessage());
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
