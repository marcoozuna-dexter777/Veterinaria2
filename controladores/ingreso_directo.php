<?php
    /* =====================================================================
       CONTROLADOR DEL INGRESO DE MERCADERIA SIN OC

       Mismos controles que el resto: usuario desde la SESION, POST + token
       CSRF para lo que escribe, JSON siempre con "success" explicito.

       Este modulo MUEVE STOCK. Todo el trabajo lo hace
       dbo.GuardarIngresoDirecto en una sola transaccion: si una linea no
       puede entrar, no entra ninguna.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/IngresosDirectos.php");
    require_once("../modelos/FacturasProveedor.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $ing = new IngresosDirectos();
    $fp  = new FacturasProveedor();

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

    /* Todas las fechas de este modulo son DATE, no DATETIME: para DATE el
       formato 'aaaa-mm-dd' es el ANSI y no depende del idioma de la
       conexion. Ver claude/fechas-datetime-sqlserver.md. */
    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        return $v;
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
           LISTADO

           Consulta propia, no `listar`: la grilla generica no sabe de la
           columna origen y mostraria tambien las recepciones con OC.
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success"  => true,
                    "ingresos" => $ing->get_ingresos(
                        entero_o_null(isset($_REQUEST["codprov"]) ? $_REQUEST["codprov"] : ''),
                        isset($_REQUEST["desde"]) ? fecha_o_null($_REQUEST["desde"]) : null,
                        isset($_REQUEST["hasta"]) ? fecha_o_null($_REQUEST["hasta"]) : null)
                ));
            } catch (Exception $e) {
                error_log('[ingreso_directo] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer el listado."));
            }
            break;

        /* ---------------------------------------------------------------
           UN INGRESO
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $numero = isset($_REQUEST["numero_rm"]) ? trim($_REQUEST["numero_rm"]) : '';
            if ($numero === '' || strlen($numero) > 20) {
                echo respuesta_json(array("error" => "No se pudo identificar el ingreso."));
                break;
            }

            try {
                $r = $ing->get_x_numero($numero);
                if ($r["ingreso"] === null) {
                    echo respuesta_json(array("error" => "No se encontro el ingreso " . $numero . "."));
                    break;
                }
                $i = $r["ingreso"];
                $i["detalle"] = $r["detalle"];
                echo respuesta_json($i);
            } catch (Exception $e) {
                error_log('[ingreso_directo] buscar ' . $numero . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos del ingreso."));
            }
            break;

        /* ---------------------------------------------------------------
           DATOS DE ARRANQUE
           --------------------------------------------------------------- */
        case "arranque":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "monedas" => $fp->get_monedas()));
            } catch (Exception $e) {
                error_log('[ingreso_directo] arranque: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las monedas."));
            }
            break;

        /* ---------------------------------------------------------------
           BUSCADORES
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
                error_log('[ingreso_directo] proveedores: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron buscar los proveedores."));
            }
            break;

        case "productos":
            header('Content-Type: application/json; charset=utf-8');

            $texto = isset($_REQUEST["q"]) ? trim($_REQUEST["q"]) : '';
            if (strlen($texto) < 2) {
                echo respuesta_json(array("success" => true, "productos" => array()));
                break;
            }
            try {
                echo respuesta_json(array("success" => true,
                    "productos" => $ing->buscar_productos(substr($texto, 0, 100),
                        entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : ''))));
            } catch (Exception $e) {
                error_log('[ingreso_directo] productos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron buscar los productos."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR

           Esto MUEVE STOCK. Las cantidades son enteras porque
           Detalles_Recepcion.cantidad es INT, igual que en toda la cadena
           de compras.
           --------------------------------------------------------------- */
        case "guardar":

            $codprov = entero_o_null(isset($_POST["codprov"]) ? $_POST["codprov"] : '');
            $alm     = entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : '');

            $faltan = array();
            if ($codprov === null) { $faltan[] = "Proveedor"; }
            if ($alm     === null) { $faltan[] = "Depósito"; }

            if (count($faltan) > 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Faltan datos obligatorios: " . implode(", ", $faltan)));
                break;
            }

            $lineas = array();
            if (!empty($_POST["lineas"]) && is_array($_POST["lineas"])) {
                foreach ($_POST["lineas"] as $l) {
                    $prod = entero_o_null(isset($l["codigo_producto"]) ? $l["codigo_producto"] : '');
                    if ($prod === null) { continue; }

                    $cant   = decimal_o_null(isset($l["cantidad"]) ? $l["cantidad"] : '');
                    $precio = decimal_o_null(isset($l["precio"]) ? $l["precio"] : '');

                    if ($cant === null || $cant <= 0) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Hay una cantidad que no es un número mayor que cero."));
                        break 2;
                    }
                    /* La columna es INT: un 2,5 se guardaria como 2 sin
                       avisar, y el stock quedaria mal. Se rechaza. */
                    if (floor($cant) != $cant) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Las cantidades tienen que ser números enteros: "
                                     . "toda la cadena de compras trabaja por unidades."));
                        break 2;
                    }
                    if ($precio === null || $precio < 0) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Hay una línea sin precio. Sin precio no se puede costear el stock."));
                        break 2;
                    }

                    $venc = isset($l["fecha_vencimiento"]) ? fecha_o_null($l["fecha_vencimiento"]) : null;

                    $lineas[] = array(
                        "codigo_producto"   => $prod,
                        "cantidad"          => (int)$cant,
                        "precio"            => $precio,
                        "numero_lote"       => isset($l["numero_lote"])
                                               ? substr(trim($l["numero_lote"]), 0, 50) : '',
                        "fecha_vencimiento" => $venc
                    );
                }
            }

            if (count($lineas) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "El ingreso no tiene ninguna línea."));
                break;
            }

            try {
                $r = $ing->guardar($codigo_usuario_sesion, $codprov, $alm,
                        fecha_o_null(isset($_POST["fecha"]) ? $_POST["fecha"] : ''),
                        isset($_POST["numero_remito"]) ? substr(trim($_POST["numero_remito"]), 0, 30) : '',
                        entero_o_null(isset($_POST["codigo_moneda"]) ? $_POST["codigo_moneda"] : ''),
                        isset($_POST["observacion"]) ? substr(trim($_POST["observacion"]), 0, 255) : '',
                        $lineas);

                echo respuesta_json(array(
                    "success"          => true,
                    "codigo_recepcion" => is_array($r) && isset($r["codigo_recepcion"])
                                          ? (int)$r["codigo_recepcion"] : null,
                    "numero_rm"        => is_array($r) && isset($r["numero_rm"]) ? $r["numero_rm"] : null,
                    "valor"            => is_array($r) && isset($r["valor"]) ? $r["valor"] : null
                ));
            } catch (Exception $e) {
                error_log('[ingreso_directo] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo registrar el ingreso. No entro nada al stock.")));
            }
            break;

        /* ---------------------------------------------------------------
           ANULAR

           Es el MISMO procedimiento que anula una recepcion con OC: el
           stock vuelve leyendo los movimientos originales.
           --------------------------------------------------------------- */
        case "anular":
            $cr = entero_o_null(isset($_POST["codigo_recepcion"]) ? $_POST["codigo_recepcion"] : '');
            if ($cr === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Ingreso invalido."));
                break;
            }

            try {
                $ing->anular($codigo_usuario_sesion, $cr);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[ingreso_directo] anular ' . $cr . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular el ingreso.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
