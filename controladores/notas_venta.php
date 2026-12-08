<?php
    /* =====================================================================
       CONTROLADOR DE NOTAS DE CREDITO Y DEBITO A CLIENTES

       No hay operacion de editar: una nota emitida se anula y se hace otra.
       Lleva numero fiscal y ya se le entrego al cliente.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/NotasVenta.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $nv = new NotasVenta();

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

    /* Numero escrito por una persona: puede venir con coma decimal. Lo que no
       es numero NO se arregla en silencio: devuelve null. */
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
                    "notas"   => $nv->get_notas($clase, $motivo,
                        entero_o_null(isset($_REQUEST["codclie"]) ? $_REQUEST["codclie"] : ''),
                        fecha_o_null(isset($_REQUEST["desde"]) ? $_REQUEST["desde"] : ''),
                        fecha_o_null(isset($_REQUEST["hasta"]) ? $_REQUEST["hasta"] : ''),
                        texto_o_null(isset($_REQUEST["texto"]) ? $_REQUEST["texto"] : '', 80))
                ));
            } catch (Exception $e) {
                error_log('[notas_venta] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer el listado."));
            }
            break;

        case "ver":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $numero = texto_o_null(isset($_REQUEST["numero"]) ? $_REQUEST["numero"] : '', 20);
                if ($numero === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Falta el numero de la nota."));
                    break;
                }
                $d = $nv->get_nota($numero);
                if ($d["cabecera"] === null) {
                    http_response_code(404);
                    echo respuesta_json(array("success" => false, "error" => "Esa nota no existe."));
                    break;
                }
                echo respuesta_json(array_merge(array("success" => true), $d));
            } catch (Exception $e) {
                error_log('[notas_venta] ver: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la nota."));
            }
            break;

        /* La venta sobre la que se arma la nota, con cuanto queda por
           devolver de cada linea. */
        case "datos_venta":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $nvta = texto_o_null(isset($_REQUEST["numero_venta"]) ? $_REQUEST["numero_venta"] : '', 20);
                if ($nvta === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Falta la venta."));
                    break;
                }
                $d = $nv->get_datos_venta($nvta);
                if ($d["venta"] === null) {
                    http_response_code(404);
                    echo respuesta_json(array("success" => false, "error" => "Esa venta no existe."));
                    break;
                }
                echo respuesta_json(array_merge(array("success" => true), $d));
            } catch (Exception $e) {
                error_log('[notas_venta] datos_venta: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la venta."));
            }
            break;

        case "buscar_ventas":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true,
                    "ventas" => $nv->buscar_ventas(
                        texto_o_null(isset($_REQUEST["q"]) ? $_REQUEST["q"] : '', 80),
                        entero_o_null(isset($_REQUEST["dias"]) ? $_REQUEST["dias"] : ''))));
            } catch (Exception $e) {
                error_log('[notas_venta] buscar_ventas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo buscar."));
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

                /* Las lineas llegan armadas por la pantalla y con forma
                   distinta segun el motivo. Se normalizan aca -coma decimal,
                   importes vacios- para que el JSON que llega al SP tenga
                   numeros de verdad. */
                $crudas = json_decode(isset($_POST["lineas"]) ? (string)$_POST["lineas"] : '', true);
                if (!is_array($crudas) || count($crudas) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "La nota no tiene ninguna linea."));
                    break;
                }

                $limpias = array();

                if ($motivo === 'DEVOLUCION') {
                    foreach ($crudas as $l) {
                        $cd = entero_o_null(isset($l["codigo_detalle_venta"]) ? $l["codigo_detalle_venta"] : '');
                        $cn = decimal_o_null(isset($l["cantidad"]) ? $l["cantidad"] : '');
                        if ($cd !== null && $cn !== null && $cn > 0) {
                            $limpias[] = array("codigo_detalle_venta" => $cd, "cantidad" => $cn);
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
                            ? "Ninguna linea tiene una cantidad valida."
                            : "Ninguna linea tiene descripcion e importe."));
                    break;
                }

                $r = $nv->guardar(
                    $codigo_usuario_sesion, $clase, $motivo,
                    entero_o_null(isset($_POST["codclie"]) ? $_POST["codclie"] : ''),
                    entero_o_null(isset($_POST["codigo_venta"]) ? $_POST["codigo_venta"] : ''),
                    entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : ''),
                    entero_o_null(isset($_POST["codigo_timbrado"]) ? $_POST["codigo_timbrado"] : ''),
                    fecha_o_null(isset($_POST["fecha"]) ? $_POST["fecha"] : ''),
                    texto_o_null(isset($_POST["observacion"]) ? $_POST["observacion"] : '', 255),
                    json_encode($limpias)
                );

                echo respuesta_json(array("success" => true, "nota" => $r));
            } catch (Exception $e) {
                error_log('[notas_venta] guardar: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo emitir la nota.")));
            }
            break;

        case "anular":
            try {
                $cn = entero_o_null(isset($_POST["codigo_nota"]) ? $_POST["codigo_nota"] : '');
                if ($cn === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta la nota."));
                    break;
                }
                $nv->anular($codigo_usuario_sesion, $cn,
                            texto_o_null(isset($_POST["motivo"]) ? $_POST["motivo"] : '', 255));
                echo json_encode(array("success" => true));
            } catch (Exception $e) {
                error_log('[notas_venta] anular: ' . $e->getMessage());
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
