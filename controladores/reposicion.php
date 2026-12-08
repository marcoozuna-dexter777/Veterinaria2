<?php
    /* =====================================================================
       CONTROLADOR DE REPOSICION

       Lee el listado de lo que hay que comprar y, si se pide, genera una
       Solicitud de Compra en BORRADOR. No compra: pide. La OC la arma
       Compras, despues de las aprobaciones.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Reposicion.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $rp = new Reposicion();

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

        /* 50001 es el THROW propio del sistema. El 50000 es el de RAISERROR
           con mensaje: los SP viejos de Solicitud de Compra avisan asi los
           problemas de permiso, y ese texto tambien hay que mostrarlo. */
        if ($nativo === 50001 || $nativo === 50000) {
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

    function decimal_o_null($v) {
        $v = trim(str_replace(' ', '', (string)$v));
        if ($v === '') { return null; }
        if (substr_count($v, ',') === 1 && strpos($v, '.') !== false) { $v = str_replace('.', '', $v); }
        $v = str_replace(',', '.', $v);
        return is_numeric($v) ? (float)$v : null;
    }

    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        return $v;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("generar_solicitud");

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
           QUE HAY QUE COMPRAR
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $alm  = entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : '');
                $dias = entero_o_null(isset($_REQUEST["dias"]) ? $_REQUEST["dias"] : '');
                /* Por defecto, solo lo que falta: es la pregunta de la
                   pantalla. Ver todo el catalogo es la excepcion. */
                $solo = !(isset($_REQUEST["todos"]) && $_REQUEST["todos"] === '1');

                echo respuesta_json(array(
                    "success"   => true,
                    "resumen"   => $rp->get_resumen($alm),
                    "productos" => $rp->get_listado($alm, $dias, $solo,
                        texto_o_null(isset($_REQUEST["texto"]) ? $_REQUEST["texto"] : '', 80))
                ));
            } catch (Exception $e) {
                error_log('[reposicion] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo armar el listado de reposicion."));
            }
            break;

        /* ---------------------------------------------------------------
           GENERAR LA SOLICITUD DE COMPRA
           --------------------------------------------------------------- */
        case "generar_solicitud":
            try {
                $alm = entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : '');
                if ($alm === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Elegi el deposito del pedido."));
                    break;
                }

                /* Las lineas vienen de la pantalla ya elegidas y con la
                   cantidad que puede haber cambiado a mano. Se normalizan
                   aca -coma decimal, cantidades vacias- para que el JSON que
                   llega al SP tenga numeros de verdad. */
                $crudas = isset($_POST["lineas"]) ? (string)$_POST["lineas"] : '';
                $arr = json_decode($crudas, true);
                if (!is_array($arr) || count($arr) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false,
                        "error" => "Elegi al menos un producto para pedir."));
                    break;
                }

                $limpias = array();
                foreach ($arr as $l) {
                    $cp = entero_o_null(isset($l["codigo_producto"]) ? $l["codigo_producto"] : '');
                    $cn = decimal_o_null(isset($l["cantidad"]) ? $l["cantidad"] : '');
                    if ($cp !== null && $cn !== null && $cn > 0) {
                        $limpias[] = array("codigo_producto" => $cp, "cantidad" => $cn);
                    }
                }
                if (count($limpias) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false,
                        "error" => "Ninguna linea tiene una cantidad valida."));
                    break;
                }

                $prioridad = strtoupper(trim((string)(isset($_POST["prioridad"]) ? $_POST["prioridad"] : '')));
                if (!in_array($prioridad, array('BAJA','NORMAL','ALTA','URGENTE'), true)) {
                    $prioridad = 'NORMAL';
                }

                $r = $rp->generar_solicitud(
                    $codigo_usuario_sesion,
                    $alm,
                    json_encode($limpias),
                    fecha_o_null(isset($_POST["fecha_requerida"]) ? $_POST["fecha_requerida"] : ''),
                    $prioridad,
                    texto_o_null(isset($_POST["motivo"]) ? $_POST["motivo"] : '', 255)
                );

                echo respuesta_json(array("success" => true, "solicitud" => $r));
            } catch (Exception $e) {
                error_log('[reposicion] generar_solicitud: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo generar la solicitud de compra.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
