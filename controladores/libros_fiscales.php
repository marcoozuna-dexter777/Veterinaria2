<?php
    /* =====================================================================
       CONTROLADOR DE LOS LIBROS FISCALES

       Solo lectura: no hay operacion que escriba, asi que no hay token CSRF
       ni control de metodo. Lo que si hay es control de sesion, que de los
       41 controladores faltaba en uno solo y ya se arreglo.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/LibrosFiscales.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }

    $lf = new LibrosFiscales();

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

    /* Decide por el NUMERO de error y no por el texto: los mensajes del motor
       vienen en el idioma de la instancia. 50001 es el THROW propio. */
    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;
        if ($nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    /* 'aaaa-mm-dd' es el formato ANSI y no depende del idioma de la conexion.
       Ver claude/fechas-datetime-sqlserver.md. */
    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        return $v;
    }

    /* El periodo. Si no vino nada se usa el MES EN CURSO, que es el periodo
       que se mira el 99% de las veces. Devolver vacio obligaria a elegir
       fechas antes de ver nada. */
    function periodo_pedido() {
        $desde = fecha_o_null(isset($_REQUEST["desde"]) ? $_REQUEST["desde"] : '');
        $hasta = fecha_o_null(isset($_REQUEST["hasta"]) ? $_REQUEST["hasta"] : '');

        if ($desde === null) { $desde = date('Y-m-01'); }
        if ($hasta === null) { $hasta = date('Y-m-t'); }

        /* Si vienen al revés se dan vuelta en vez de fallar: es claramente lo
           que el usuario quiso, y el procedimiento rechazaria el pedido. */
        if ($hasta < $desde) { $tmp = $desde; $desde = $hasta; $hasta = $tmp; }

        return array($desde, $hasta);
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    header('Content-Type: application/json; charset=utf-8');

    switch($op){

        case "ventas":
            list($desde, $hasta) = periodo_pedido();
            try {
                $r = $lf->libro_ventas($desde, $hasta);
                echo respuesta_json(array_merge(
                    array("success" => true, "desde" => $desde, "hasta" => $hasta), $r));
            } catch (Exception $e) {
                error_log('[libros_fiscales] ventas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo armar el libro de ventas.")));
            }
            break;

        case "compras":
            list($desde, $hasta) = periodo_pedido();
            try {
                $r = $lf->libro_compras($desde, $hasta);
                echo respuesta_json(array_merge(
                    array("success" => true, "desde" => $desde, "hasta" => $hasta), $r));
            } catch (Exception $e) {
                error_log('[libros_fiscales] compras: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo armar el libro de compras.")));
            }
            break;

        case "liquidacion":
            list($desde, $hasta) = periodo_pedido();
            try {
                echo respuesta_json(array("success" => true, "desde" => $desde, "hasta" => $hasta,
                                          "liquidacion" => $lf->liquidacion($desde, $hasta)));
            } catch (Exception $e) {
                error_log('[libros_fiscales] liquidacion: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo armar la liquidacion.")));
            }
            break;

        default:
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
