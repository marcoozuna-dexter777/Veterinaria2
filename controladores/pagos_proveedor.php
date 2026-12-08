<?php
    /* =====================================================================
       CONTROLADOR DE PAGOS A PROVEEDORES

       Mismos controles que el resto: usuario desde la SESION, POST + token
       CSRF para lo que escribe, JSON siempre con "success" explicito.

       EL IMPORTE DEL PAGO NO SE MANDA: lo calcula el procedimiento como la
       suma de las aplicaciones. Aca solo viajan a que factura y cuanto.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/PagosProveedor.php");
    require_once("../modelos/FacturasProveedor.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $pp = new PagosProveedor();
    $fp = new FacturasProveedor();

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

    function decimal_o_null($v) {
        $v = trim(str_replace(' ', '', (string)$v));
        if ($v === '') { return null; }
        if (substr_count($v, ',') === 1 && strpos($v, '.') !== false) { $v = str_replace('.', '', $v); }
        $v = str_replace(',', '.', $v);
        return is_numeric($v) ? (float)$v : null;
    }

    /* Pagos_Proveedor.fecha es DATETIME.

       El driver manda los strings como NVARCHAR, y convertir NVARCHAR a
       DATETIME depende del idioma de la conexion: con la instancia en
       espanol, 'aaaa-mm-dd' se rechaza. La forma ISO 8601 CON LA T y con
       segundos es la unica que se interpreta igual en cualquier idioma.
       Ver claude/fechas-datetime-sqlserver.md. */
    function fecha_hora_o_null($v) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})([T ](\d{2}):(\d{2}))?$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }

        $hora = isset($m[5]) && $m[5] !== '' ? $m[5] . ':' . $m[6] . ':00' : '00:00:00';
        return $m[1] . '-' . $m[2] . '-' . $m[3] . 'T' . $hora;
    }

    /* Si la fecha del pago es HOY se manda null: el procedimiento hace
       ISNULL(@fecha, GETDATE()) y el pago queda con la hora real. Mandar el
       dia pelado dejaria todos los pagos del dia a las 00:00. */
    function fecha_de_pago($v) {
        $v = trim((string)$v);
        if ($v === '' || $v === date('Y-m-d')) { return null; }
        return fecha_hora_o_null($v);
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "anular");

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
           LISTADO para DataTables
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');

            $data = array();
            try {
                foreach ($pp->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    $sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[pagos_proveedor] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de pagos."));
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

        /* ---------------------------------------------------------------
           UN PAGO
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $numero = isset($_REQUEST["numero_pago"]) ? trim($_REQUEST["numero_pago"]) : '';
            if ($numero === '' || strlen($numero) > 20) {
                echo respuesta_json(array("error" => "No se pudo identificar el pago."));
                break;
            }

            try {
                $r = $pp->get_x_numero($numero);
                if ($r["pago"] === null) {
                    echo respuesta_json(array("error" => "No se encontro el pago " . $numero . "."));
                    break;
                }
                $p = $r["pago"];
                $p["detalle"] = $r["detalle"];
                $p["anulado"] = !empty($p["fecha_baja"]);
                echo respuesta_json($p);
            } catch (Exception $e) {
                error_log('[pagos_proveedor] buscar ' . $numero . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos del pago."));
            }
            break;

        /* ---------------------------------------------------------------
           DATOS DE ARRANQUE
           --------------------------------------------------------------- */
        case "arranque":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "formas_pago" => $pp->get_formas_pago()));
            } catch (Exception $e) {
                error_log('[pagos_proveedor] arranque: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer las formas de pago."));
            }
            break;

        /* ---------------------------------------------------------------
           BUSCADOR DE PROVEEDORES (con la deuda de cada uno)
           --------------------------------------------------------------- */
        case "proveedores":
            header('Content-Type: application/json; charset=utf-8');

            $texto = isset($_REQUEST["q"]) ? trim($_REQUEST["q"]) : '';
            if (strlen($texto) < 2) {
                echo respuesta_json(array("success" => true, "proveedores" => array()));
                break;
            }
            try {
                echo respuesta_json(array("success" => true,
                    "proveedores" => $fp->buscar_proveedores(substr($texto, 0, 100))));
            } catch (Exception $e) {
                error_log('[pagos_proveedor] proveedores: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron buscar los proveedores."));
            }
            break;

        /* ---------------------------------------------------------------
           LO QUE LE QUEDA POR PAGAR A UN PROVEEDOR
           --------------------------------------------------------------- */
        case "pendientes":
            header('Content-Type: application/json; charset=utf-8');

            $codprov = entero_o_null(isset($_REQUEST["codprov"]) ? $_REQUEST["codprov"] : '');
            if ($codprov === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Proveedor invalido."));
                break;
            }

            try {
                echo respuesta_json(array("success" => true, "facturas" => $pp->get_pendientes($codprov)));
            } catch (Exception $e) {
                error_log('[pagos_proveedor] pendientes ' . $codprov . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer las facturas pendientes."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR EL PAGO
           --------------------------------------------------------------- */
        case "guardar":

            $codprov = entero_o_null(isset($_POST["codprov"]) ? $_POST["codprov"] : '');
            $tipo    = entero_o_null(isset($_POST["codigo_tipo_pago"]) ? $_POST["codigo_tipo_pago"] : '');

            $faltan = array();
            if ($codprov === null) { $faltan[] = "Proveedor"; }
            if ($tipo === null)    { $faltan[] = "Forma de pago"; }

            if (count($faltan) > 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Faltan datos obligatorios: " . implode(", ", $faltan)));
                break;
            }

            /* Solo viajan las facturas con importe. El importe del pago lo
               calcula el procedimiento sumando estas lineas. */
            $aplicaciones = array();
            if (!empty($_POST["aplicaciones"]) && is_array($_POST["aplicaciones"])) {
                foreach ($_POST["aplicaciones"] as $a) {
                    $cf = entero_o_null(isset($a["codigo_factura"]) ? $a["codigo_factura"] : '');
                    if ($cf === null) { continue; }

                    $imp = decimal_o_null(isset($a["importe_aplicado"]) ? $a["importe_aplicado"] : '');

                    if (isset($a["importe_aplicado"]) && trim((string)$a["importe_aplicado"]) !== ''
                        && $imp === null) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Hay un importe que no es un número."));
                        break 2;
                    }
                    if ($imp === null || $imp == 0) { continue; }
                    if ($imp < 0) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Un importe aplicado no puede ser negativo."));
                        break 2;
                    }

                    $aplicaciones[] = array("codigo_factura" => $cf, "importe_aplicado" => $imp);
                }
            }

            if (count($aplicaciones) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El pago no tiene ninguna factura imputada."));
                break;
            }

            try {
                $r = $pp->guardar($codigo_usuario_sesion, $codprov, $tipo,
                        fecha_de_pago(isset($_POST["fecha"]) ? $_POST["fecha"] : ''),
                        isset($_POST["referencia"]) ? substr(trim($_POST["referencia"]), 0, 60) : '',
                        isset($_POST["observacion"]) ? substr(trim($_POST["observacion"]), 0, 255) : '',
                        $aplicaciones);

                echo respuesta_json(array(
                    "success"     => true,
                    "codigo_pago" => is_array($r) && isset($r["codigo_pago"]) ? (int)$r["codigo_pago"] : null,
                    "numero_pago" => is_array($r) && isset($r["numero_pago"]) ? $r["numero_pago"] : null,
                    "importe"     => is_array($r) && isset($r["importe"]) ? $r["importe"] : null
                ));
            } catch (Exception $e) {
                error_log('[pagos_proveedor] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo registrar el pago. No se guardo nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           ANULAR EL PAGO

           El saldo de las facturas vuelve solo: se calcula, y la funcion
           ignora los pagos anulados.
           --------------------------------------------------------------- */
        case "anular":
            $cp = entero_o_null(isset($_POST["codigo_pago"]) ? $_POST["codigo_pago"] : '');
            if ($cp === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Pago invalido."));
                break;
            }

            try {
                $r = $pp->anular($codigo_usuario_sesion, $cp,
                    isset($_POST["motivo"]) ? substr(trim($_POST["motivo"]), 0, 255) : '');

                echo respuesta_json(array(
                    "success"   => true,
                    "liberadas" => is_array($r) && isset($r["facturas_liberadas"])
                                   ? (int)$r["facturas_liberadas"] : null
                ));
            } catch (Exception $e) {
                error_log('[pagos_proveedor] anular ' . $cp . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular el pago.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
