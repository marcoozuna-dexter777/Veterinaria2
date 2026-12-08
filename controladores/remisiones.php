<?php
    /* =====================================================================
       CONTROLADOR DE NOTAS DE REMISION

       Dos clases de remision, y mueven el stock distinto: la de una venta no
       mueve nada -ya salio con la venta-, la independiente descuenta al
       emitirse. Facturar una independiente llama a GuardarVenta con
       @sin_movimiento_stock = 1, para no descontar dos veces.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Remisiones.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $rm = new Remisiones();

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

    /* Para un parametro DATETIME: el driver manda los strings como NVARCHAR y
       convertir NVARCHAR a DATETIME depende del idioma de la conexion. La
       forma ISO 8601 CON LA T y con segundos es la unica que se interpreta
       igual en cualquier idioma. Ver claude/fechas-datetime-sqlserver.md. */
    function fecha_hora_o_null($v) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})([T ](\d{2}):(\d{2}))?$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        $hora = isset($m[5]) && $m[5] !== '' ? $m[5] . ':' . $m[6] . ':00' : '00:00:00';
        return $m[1] . '-' . $m[2] . '-' . $m[3] . 'T' . $hora;
    }

    $MOTIVOS = array('VENTA','TRASLADO','CONSIGNACION','DEVOLUCION','REPARACION','EXPOSICION');

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "estado", "anular", "facturar");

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
                $estado = strtoupper(trim((string)(isset($_REQUEST["estado"]) ? $_REQUEST["estado"] : '')));
                if (!in_array($estado, array('EMITIDA','ENTREGADA','FACTURADA','ANULADA','TODOS'), true)) {
                    $estado = null;
                }

                $origen = strtoupper(trim((string)(isset($_REQUEST["origen"]) ? $_REQUEST["origen"] : '')));
                if (!in_array($origen, array('DE_VENTA','INDEPENDIENTE'), true)) { $origen = null; }

                echo respuesta_json(array(
                    "success"    => true,
                    "remisiones" => $rm->get_remisiones($estado, $origen,
                        entero_o_null(isset($_REQUEST["codclie"]) ? $_REQUEST["codclie"] : ''),
                        fecha_o_null(isset($_REQUEST["desde"]) ? $_REQUEST["desde"] : ''),
                        fecha_o_null(isset($_REQUEST["hasta"]) ? $_REQUEST["hasta"] : ''),
                        texto_o_null(isset($_REQUEST["texto"]) ? $_REQUEST["texto"] : '', 80))
                ));
            } catch (Exception $e) {
                error_log('[remisiones] listar: ' . $e->getMessage());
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
                    echo respuesta_json(array("success" => false, "error" => "Falta el numero de la remision."));
                    break;
                }
                $d = $rm->get_remision($numero);
                if ($d["cabecera"] === null) {
                    http_response_code(404);
                    echo respuesta_json(array("success" => false, "error" => "Esa remision no existe."));
                    break;
                }
                echo respuesta_json(array_merge(array("success" => true), $d));
            } catch (Exception $e) {
                error_log('[remisiones] ver: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la remision."));
            }
            break;

        case "datos_venta":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $nvta = texto_o_null(isset($_REQUEST["numero_venta"]) ? $_REQUEST["numero_venta"] : '', 20);
                if ($nvta === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Falta la venta."));
                    break;
                }
                $d = $rm->get_datos_venta($nvta);
                if ($d["venta"] === null) {
                    http_response_code(404);
                    echo respuesta_json(array("success" => false, "error" => "Esa venta no existe."));
                    break;
                }
                echo respuesta_json(array_merge(array("success" => true), $d));
            } catch (Exception $e) {
                error_log('[remisiones] datos_venta: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la venta."));
            }
            break;

        case "buscar_ventas":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true,
                    "ventas" => $rm->buscar_ventas(
                        texto_o_null(isset($_REQUEST["q"]) ? $_REQUEST["q"] : '', 80),
                        entero_o_null(isset($_REQUEST["dias"]) ? $_REQUEST["dias"] : ''))));
            } catch (Exception $e) {
                error_log('[remisiones] buscar_ventas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo buscar."));
            }
            break;

        case "buscar_productos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $t = texto_o_null(isset($_REQUEST["q"]) ? $_REQUEST["q"] : '', 100);
                if ($t === null || strlen($t) < 2) {
                    echo respuesta_json(array("success" => true, "productos" => array()));
                    break;
                }
                echo respuesta_json(array("success" => true, "productos" => $rm->buscar_productos($t,
                    entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : ''))));
            } catch (Exception $e) {
                error_log('[remisiones] buscar_productos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo buscar."));
            }
            break;

        case "formas":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "formas" => $rm->get_formas_cobro()));
            } catch (Exception $e) {
                error_log('[remisiones] formas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las formas de cobro."));
            }
            break;

        case "sin_facturar":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true,
                    "remisiones" => $rm->sin_facturar(
                        entero_o_null(isset($_REQUEST["codclie"]) ? $_REQUEST["codclie"] : ''),
                        texto_o_null(isset($_REQUEST["texto"]) ? $_REQUEST["texto"] : '', 80))));
            } catch (Exception $e) {
                error_log('[remisiones] sin_facturar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las remisiones."));
            }
            break;

        /* Las lineas juntas de varias remisiones, para armarles la venta. */
        case "lineas":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $crudas = json_decode(isset($_REQUEST["remisiones"]) ? (string)$_REQUEST["remisiones"] : '', true);
                $ids = array();
                if (is_array($crudas)) {
                    foreach ($crudas as $x) {
                        $i = entero_o_null($x);
                        if ($i !== null) { $ids[] = $i; }
                    }
                }
                if (count($ids) === 0) {
                    echo respuesta_json(array("success" => true, "lineas" => array()));
                    break;
                }
                echo respuesta_json(array("success" => true,
                    "lineas" => $rm->lineas_de(json_encode(array_values(array_unique($ids))))));
            } catch (Exception $e) {
                error_log('[remisiones] lineas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las lineas."));
            }
            break;

        case "guardar":
            try {
                $origen = strtoupper(trim((string)(isset($_POST["origen"]) ? $_POST["origen"] : '')));
                if (!in_array($origen, array('DE_VENTA','INDEPENDIENTE'), true)) {
                    http_response_code(400);
                    echo json_encode(array("success" => false,
                        "error" => "Elegi si la remision sale de una venta o es independiente."));
                    break;
                }

                $motivo = strtoupper(trim((string)(isset($_POST["motivo_traslado"]) ? $_POST["motivo_traslado"] : '')));
                if (!in_array($motivo, $MOTIVOS, true)) { $motivo = null; }

                $crudas = json_decode(isset($_POST["lineas"]) ? (string)$_POST["lineas"] : '', true);
                if (!is_array($crudas) || count($crudas) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "La remision no tiene ninguna linea."));
                    break;
                }

                $limpias = array();

                if ($origen === 'DE_VENTA') {
                    foreach ($crudas as $l) {
                        $cd = entero_o_null(isset($l["codigo_detalle_venta"]) ? $l["codigo_detalle_venta"] : '');
                        $cn = decimal_o_null(isset($l["cantidad"]) ? $l["cantidad"] : '');
                        if ($cd !== null && $cn !== null && $cn > 0) {
                            $limpias[] = array("codigo_detalle_venta" => $cd, "cantidad" => $cn);
                        }
                    }
                } else {
                    foreach ($crudas as $l) {
                        $cp = entero_o_null(isset($l["codigo_producto"]) ? $l["codigo_producto"] : '');
                        $cn = decimal_o_null(isset($l["cantidad"]) ? $l["cantidad"] : '');
                        $pu = decimal_o_null(isset($l["precio_unitario"]) ? $l["precio_unitario"] : '');
                        if ($cp !== null && $cn !== null && $cn > 0) {
                            $limpias[] = array("codigo_producto" => $cp, "cantidad" => $cn,
                                               "precio_unitario" => $pu);
                        }
                    }
                }

                if (count($limpias) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Ninguna linea tiene una cantidad valida."));
                    break;
                }

                $r = $rm->guardar(
                    $codigo_usuario_sesion, $origen, $motivo,
                    entero_o_null(isset($_POST["codigo_venta"]) ? $_POST["codigo_venta"] : ''),
                    entero_o_null(isset($_POST["codclie"]) ? $_POST["codclie"] : ''),
                    entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : ''),
                    entero_o_null(isset($_POST["codigo_timbrado"]) ? $_POST["codigo_timbrado"] : ''),
                    fecha_o_null(isset($_POST["fecha"]) ? $_POST["fecha"] : ''),
                    fecha_o_null(isset($_POST["fecha_traslado"]) ? $_POST["fecha_traslado"] : ''),
                    texto_o_null(isset($_POST["direccion_partida"]) ? $_POST["direccion_partida"] : '', 200),
                    texto_o_null(isset($_POST["direccion_llegada"]) ? $_POST["direccion_llegada"] : '', 200),
                    texto_o_null(isset($_POST["transportista"]) ? $_POST["transportista"] : '', 120),
                    texto_o_null(isset($_POST["ruc_transportista"]) ? $_POST["ruc_transportista"] : '', 20),
                    texto_o_null(isset($_POST["chapa_vehiculo"]) ? $_POST["chapa_vehiculo"] : '', 20),
                    texto_o_null(isset($_POST["conductor"]) ? $_POST["conductor"] : '', 120),
                    texto_o_null(isset($_POST["documento_conductor"]) ? $_POST["documento_conductor"] : '', 20),
                    texto_o_null(isset($_POST["observacion"]) ? $_POST["observacion"] : '', 255),
                    json_encode($limpias)
                );

                echo respuesta_json(array("success" => true, "remision" => $r));
            } catch (Exception $e) {
                error_log('[remisiones] guardar: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo emitir la remision.")));
            }
            break;

        case "estado":
            try {
                $cr = entero_o_null(isset($_POST["codigo_remision"]) ? $_POST["codigo_remision"] : '');
                $estado = strtoupper(trim((string)(isset($_POST["estado"]) ? $_POST["estado"] : '')));

                if ($cr === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta la remision."));
                    break;
                }
                /* FACTURADA no se pone a mano: la pone la facturacion. */
                if (!in_array($estado, array('EMITIDA','ENTREGADA'), true)) {
                    http_response_code(400);
                    echo json_encode(array("success" => false,
                        "error" => "Desde aca solo se puede marcar EMITIDA o ENTREGADA."));
                    break;
                }

                $rm->cambiar_estado($codigo_usuario_sesion, $cr, $estado);
                echo json_encode(array("success" => true));
            } catch (Exception $e) {
                error_log('[remisiones] estado: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo cambiar el estado.")));
            }
            break;

        case "anular":
            try {
                $cr = entero_o_null(isset($_POST["codigo_remision"]) ? $_POST["codigo_remision"] : '');
                if ($cr === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta la remision."));
                    break;
                }
                $rm->anular($codigo_usuario_sesion, $cr,
                            texto_o_null(isset($_POST["motivo"]) ? $_POST["motivo"] : '', 255));
                echo json_encode(array("success" => true));
            } catch (Exception $e) {
                error_log('[remisiones] anular: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular la remision.")));
            }
            break;

        /* -----------------------------------------------------------------
           FACTURAR REMISIONES INDEPENDIENTES

           La mercaderia ya salio con la remision, asi que la venta se
           registra SIN mover stock. Eso lo decide el modelo pasando
           @sin_movimiento_stock = 1, no la pantalla: si fuera un campo del
           formulario, alguien podria mandar una venta comun sin descontar.
           ----------------------------------------------------------------- */
        case "facturar":
            try {
                $codclie = entero_o_null(isset($_POST["codclie"]) ? $_POST["codclie"] : '');
                $alm     = entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : '');

                if ($codclie === null || $alm === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta el cliente o el deposito."));
                    break;
                }

                $ids = array();
                $cr = json_decode(isset($_POST["remisiones"]) ? (string)$_POST["remisiones"] : '', true);
                if (is_array($cr)) {
                    foreach ($cr as $x) { $i = entero_o_null($x); if ($i !== null) { $ids[] = $i; } }
                }
                if (count($ids) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Elegi al menos una remision."));
                    break;
                }

                $lineas = array();
                $cl = json_decode(isset($_POST["lineas"]) ? (string)$_POST["lineas"] : '', true);
                if (is_array($cl)) {
                    foreach ($cl as $l) {
                        $cp = entero_o_null(isset($l["codigo_producto"]) ? $l["codigo_producto"] : '');
                        $cn = decimal_o_null(isset($l["cantidad"]) ? $l["cantidad"] : '');
                        $pu = decimal_o_null(isset($l["precio_unitario"]) ? $l["precio_unitario"] : '');
                        $de = decimal_o_null(isset($l["descuento"]) ? $l["descuento"] : '');
                        if ($cp !== null && $cn !== null && $cn > 0 && $pu !== null) {
                            $lineas[] = array("codigo_producto" => $cp, "cantidad" => $cn,
                                              "precio_unitario" => $pu,
                                              "descuento" => $de === null ? 0 : $de);
                        }
                    }
                }
                if (count($lineas) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "La factura no tiene ninguna linea."));
                    break;
                }

                $pagos = array();
                $cpg = json_decode(isset($_POST["pagos"]) ? (string)$_POST["pagos"] : '', true);
                if (is_array($cpg)) {
                    foreach ($cpg as $p) {
                        $tc = entero_o_null(isset($p["codigo_tipo_cobro"]) ? $p["codigo_tipo_cobro"] : '');
                        $im = decimal_o_null(isset($p["importe"]) ? $p["importe"] : '');
                        if ($tc !== null && $im !== null && $im > 0) {
                            $pagos[] = array("codigo_tipo_cobro" => $tc, "importe" => $im,
                                             "referencia" => texto_o_null(
                                                 isset($p["referencia"]) ? $p["referencia"] : '', 60));
                        }
                    }
                }
                if (count($pagos) === 0) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta indicar como se cobra."));
                    break;
                }

                $r = $rm->facturar(
                    $codigo_usuario_sesion, $codclie,
                    entero_o_null(isset($_POST["codmasc"]) ? $_POST["codmasc"] : ''),
                    $alm,
                    fecha_hora_o_null(isset($_POST["fecha"]) ? $_POST["fecha"] : ''),
                    texto_o_null(isset($_POST["observacion"]) ? $_POST["observacion"] : '', 255),
                    json_encode($lineas),
                    json_encode($pagos),
                    json_encode(array_values(array_unique($ids)))
                );

                echo respuesta_json(array("success" => true, "venta" => $r));
            } catch (Exception $e) {
                error_log('[remisiones] facturar: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo facturar la remision.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
