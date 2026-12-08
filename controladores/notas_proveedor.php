<?php
    /* =====================================================================
       CONTROLADOR DE NOTAS DE PROVEEDOR

       El numero y el timbrado los pone el proveedor: aca se carga lo que
       llego, igual que una factura de proveedor.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/NotasProveedor.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $np = new NotasProveedor();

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

    $MOTIVOS = array(
        'CREDITO' => array('DEVOLUCION','DESCUENTO','ERROR','ANULACION'),
        'DEBITO'  => array('INTERES','GASTO','AJUSTE_PRECIO','ERROR')
    );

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

        case "listar":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $clase = strtoupper(trim((string)(isset($_REQUEST["clase"]) ? $_REQUEST["clase"] : '')));
                if (!in_array($clase, array('CREDITO','DEBITO'), true)) { $clase = null; }

                $motivo = strtoupper(trim((string)(isset($_REQUEST["motivo"]) ? $_REQUEST["motivo"] : '')));
                $todos = array_merge($MOTIVOS['CREDITO'], $MOTIVOS['DEBITO']);
                if (!in_array($motivo, $todos, true)) { $motivo = null; }

                echo respuesta_json(array(
                    "success" => true,
                    "notas"   => $np->get_notas($clase, $motivo,
                        entero_o_null(isset($_REQUEST["codprov"]) ? $_REQUEST["codprov"] : ''),
                        fecha_o_null(isset($_REQUEST["desde"]) ? $_REQUEST["desde"] : ''),
                        fecha_o_null(isset($_REQUEST["hasta"]) ? $_REQUEST["hasta"] : ''),
                        texto_o_null(isset($_REQUEST["texto"]) ? $_REQUEST["texto"] : '', 80))
                ));
            } catch (Exception $e) {
                error_log('[notas_proveedor] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer el listado."));
            }
            break;

        case "ver":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $cn = entero_o_null(isset($_REQUEST["codigo_nota_prov"]) ? $_REQUEST["codigo_nota_prov"] : '');
                if ($cn === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Falta la nota."));
                    break;
                }
                $d = $np->get_nota($cn);
                if ($d["cabecera"] === null) {
                    http_response_code(404);
                    echo respuesta_json(array("success" => false, "error" => "Esa nota no existe."));
                    break;
                }
                echo respuesta_json(array_merge(array("success" => true), $d));
            } catch (Exception $e) {
                error_log('[notas_proveedor] ver: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la nota."));
            }
            break;

        case "buscar_proveedores":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $t = texto_o_null(isset($_REQUEST["q"]) ? $_REQUEST["q"] : '', 100);
                if ($t === null || strlen($t) < 2) {
                    echo respuesta_json(array("success" => true, "proveedores" => array()));
                    break;
                }
                echo respuesta_json(array("success" => true, "proveedores" => $np->buscar_proveedores($t)));
            } catch (Exception $e) {
                error_log('[notas_proveedor] buscar_proveedores: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo buscar."));
            }
            break;

        case "facturas":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $cp = entero_o_null(isset($_REQUEST["codprov"]) ? $_REQUEST["codprov"] : '');
                if ($cp === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Falta el proveedor."));
                    break;
                }
                echo respuesta_json(array("success" => true,
                    "facturas" => $np->get_facturas($cp,
                        texto_o_null(isset($_REQUEST["texto"]) ? $_REQUEST["texto"] : '', 80))));
            } catch (Exception $e) {
                error_log('[notas_proveedor] facturas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las facturas."));
            }
            break;

        /* Lo que se recibio por esa factura, con cuanto queda por devolver y
           de que lotes hay stock. */
        case "productos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $cf = entero_o_null(isset($_REQUEST["codigo_factura"]) ? $_REQUEST["codigo_factura"] : '');
                if ($cf === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Falta la factura."));
                    break;
                }
                echo respuesta_json(array_merge(array("success" => true),
                    $np->get_productos($cf,
                        entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : ''))));
            } catch (Exception $e) {
                error_log('[notas_proveedor] productos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer los productos."));
            }
            break;

        case "guardar":
            try {
                $clase = strtoupper(trim((string)(isset($_POST["clase"]) ? $_POST["clase"] : '')));
                if (!isset($MOTIVOS[$clase])) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Elegi si es de credito o de debito."));
                    break;
                }

                $motivo = strtoupper(trim((string)(isset($_POST["motivo"]) ? $_POST["motivo"] : '')));
                if (!in_array($motivo, $MOTIVOS[$clase], true)) {
                    http_response_code(400);
                    echo json_encode(array("success" => false,
                        "error" => "Ese motivo no corresponde a una nota de " . strtolower($clase) . "."));
                    break;
                }

                $numero = texto_o_null(isset($_POST["numero_nota"]) ? $_POST["numero_nota"] : '', 30);
                if ($numero === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false,
                        "error" => "Falta el numero de la nota que mandó el proveedor."));
                    break;
                }

                $crudas = json_decode(isset($_POST["lineas"]) ? (string)$_POST["lineas"] : '', true);
                if (!is_array($crudas) || count($crudas) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "La nota no tiene ninguna linea."));
                    break;
                }

                $limpias = array();

                if ($motivo === 'DEVOLUCION') {
                    foreach ($crudas as $l) {
                        $cp = entero_o_null(isset($l["codigo_producto"]) ? $l["codigo_producto"] : '');
                        $cn = decimal_o_null(isset($l["cantidad"]) ? $l["cantidad"] : '');
                        $pu = decimal_o_null(isset($l["precio_unitario"]) ? $l["precio_unitario"] : '');
                        $pi = decimal_o_null(isset($l["porcentaje_impuesto"]) ? $l["porcentaje_impuesto"] : '');
                        $lo = entero_o_null(isset($l["Codigo_lote"]) ? $l["Codigo_lote"] : '');
                        if ($cp !== null && $cn !== null && $cn > 0 && $pu !== null) {
                            $limpias[] = array(
                                "codigo_producto"     => $cp,
                                "cantidad"            => $cn,
                                "precio_unitario"     => $pu,
                                "porcentaje_impuesto" => $pi === null ? 0 : $pi,
                                "Codigo_lote"         => $lo
                            );
                        }
                    }
                } else {
                    foreach ($crudas as $l) {
                        $d = texto_o_null(isset($l["descripcion"]) ? $l["descripcion"] : '', 200);
                        $i = decimal_o_null(isset($l["importe"]) ? $l["importe"] : '');
                        $p = decimal_o_null(isset($l["porcentaje_impuesto"]) ? $l["porcentaje_impuesto"] : '');
                        if ($d !== null && $i !== null && $i > 0) {
                            $limpias[] = array("descripcion" => $d, "importe" => $i,
                                               "porcentaje_impuesto" => $p === null ? 0 : $p);
                        }
                    }
                }

                if (count($limpias) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false,
                        "error" => $motivo === 'DEVOLUCION'
                            ? "Ninguna linea tiene producto, cantidad y precio."
                            : "Ninguna linea tiene descripcion e importe."));
                    break;
                }

                $r = $np->guardar(
                    $codigo_usuario_sesion, $clase, $motivo,
                    entero_o_null(isset($_POST["codprov"]) ? $_POST["codprov"] : ''),
                    $numero,
                    texto_o_null(isset($_POST["timbrado"]) ? $_POST["timbrado"] : '', 20),
                    fecha_o_null(isset($_POST["fecha"]) ? $_POST["fecha"] : ''),
                    entero_o_null(isset($_POST["codigo_factura"]) ? $_POST["codigo_factura"] : ''),
                    entero_o_null(isset($_POST["codigo_moneda"]) ? $_POST["codigo_moneda"] : ''),
                    entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : ''),
                    texto_o_null(isset($_POST["observacion"]) ? $_POST["observacion"] : '', 255),
                    json_encode($limpias)
                );

                echo respuesta_json(array("success" => true, "nota" => $r));
            } catch (Exception $e) {
                error_log('[notas_proveedor] guardar: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo cargar la nota.")));
            }
            break;

        case "anular":
            try {
                $cn = entero_o_null(isset($_POST["codigo_nota_prov"]) ? $_POST["codigo_nota_prov"] : '');
                if ($cn === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta la nota."));
                    break;
                }
                $np->anular($codigo_usuario_sesion, $cn,
                            texto_o_null(isset($_POST["motivo"]) ? $_POST["motivo"] : '', 255));
                echo json_encode(array("success" => true));
            } catch (Exception $e) {
                error_log('[notas_proveedor] anular: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular la nota.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
