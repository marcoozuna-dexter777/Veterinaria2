<?php
    /* =====================================================================
       CONTROLADOR DE TIMBRADOS

       Solo carga y da de baja timbrados. El numero de cada comprobante lo
       entrega la base dentro de la misma transaccion que emite la nota o la
       remision: pedirlo desde aca dejaria numeros quemados cada vez que el
       guardado falle.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Timbrados.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $tb = new Timbrados();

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

    function texto_o_null($v, $max) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        return function_exists('mb_substr') ? mb_substr($v, 0, $max) : substr($v, 0, $max);
    }

    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        return $v;
    }

    /* Tres digitos, con los ceros adelante: '1' escrito a mano se convierte
       en '001', que es lo que el usuario quiso decir. */
    function tres_digitos($v, $pordefecto) {
        $v = trim((string)$v);
        if ($v === '' || !ctype_digit($v) || strlen($v) > 3) { return $pordefecto; }
        return str_pad($v, 3, '0', STR_PAD_LEFT);
    }

    $TIPOS = array('FACTURA','NOTA_CREDITO','NOTA_DEBITO','NOTA_REMISION');

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "baja");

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
            try {
                $tipo = texto_o_null(isset($_REQUEST["tipo"]) ? $_REQUEST["tipo"] : '', 20);
                if ($tipo !== null && !in_array(strtoupper($tipo), $TIPOS, true)) { $tipo = null; }

                echo respuesta_json(array(
                    "success"   => true,
                    "timbrados" => $tb->get_timbrados($tipo === null ? null : strtoupper($tipo),
                        isset($_REQUEST["solo_activos"]) && $_REQUEST["solo_activos"] === '1')
                ));
            } catch (Exception $e) {
                error_log('[timbrados] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer los timbrados."));
            }
            break;

        /* Los activos de un tipo, para el combo de las pantallas de emision. */
        case "activos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $tipo = strtoupper(trim((string)(isset($_REQUEST["tipo"]) ? $_REQUEST["tipo"] : '')));
                if (!in_array($tipo, $TIPOS, true)) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Tipo de comprobante desconocido."));
                    break;
                }
                echo respuesta_json(array("success" => true, "timbrados" => $tb->get_activos($tipo)));
            } catch (Exception $e) {
                error_log('[timbrados] activos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer los timbrados."));
            }
            break;

        case "guardar":
            try {
                $tipo = strtoupper(trim((string)(isset($_POST["tipo_comprobante"]) ? $_POST["tipo_comprobante"] : '')));
                if (!in_array($tipo, $TIPOS, true)) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Elegi el tipo de comprobante."));
                    break;
                }

                $numero = texto_o_null(isset($_POST["numero_timbrado"]) ? $_POST["numero_timbrado"] : '', 20);
                if ($numero === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta el numero de timbrado."));
                    break;
                }

                $desde = entero_o_null(isset($_POST["desde_numero"]) ? $_POST["desde_numero"] : '');

                $r = $tb->guardar(
                    $codigo_usuario_sesion,
                    entero_o_null(isset($_POST["codigo_timbrado"]) ? $_POST["codigo_timbrado"] : ''),
                    $tipo,
                    $numero,
                    tres_digitos(isset($_POST["establecimiento"]) ? $_POST["establecimiento"] : '', '001'),
                    tres_digitos(isset($_POST["punto_expedicion"]) ? $_POST["punto_expedicion"] : '', '001'),
                    $desde === null ? 1 : $desde,
                    entero_o_null(isset($_POST["hasta_numero"]) ? $_POST["hasta_numero"] : ''),
                    entero_o_null(isset($_POST["proximo_numero"]) ? $_POST["proximo_numero"] : ''),
                    fecha_o_null(isset($_POST["vigencia_desde"]) ? $_POST["vigencia_desde"] : ''),
                    fecha_o_null(isset($_POST["vigencia_hasta"]) ? $_POST["vigencia_hasta"] : ''),
                    !(isset($_POST["activo"]) && $_POST["activo"] === '0'),
                    texto_o_null(isset($_POST["observacion"]) ? $_POST["observacion"] : '', 255)
                );

                echo respuesta_json(array("success" => true, "timbrado" => $r));
            } catch (Exception $e) {
                error_log('[timbrados] guardar: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el timbrado.")));
            }
            break;

        case "baja":
            try {
                $ct = entero_o_null(isset($_POST["codigo_timbrado"]) ? $_POST["codigo_timbrado"] : '');
                if ($ct === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta el timbrado."));
                    break;
                }
                $tb->dar_de_baja($codigo_usuario_sesion, $ct);
                echo json_encode(array("success" => true));
            } catch (Exception $e) {
                error_log('[timbrados] baja: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo dar de baja el timbrado.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
