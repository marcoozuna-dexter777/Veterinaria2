<?php
    /* =====================================================================
       CONTROLADOR DE LISTAS DE PRECIO

       Mismos controles que el resto: usuario desde la SESION, POST + token
       CSRF para lo que escribe, JSON siempre con "success" explicito.

       OJO: esta pantalla decide LO QUE SE COBRA. Por eso el SQL le da
       permiso solo al Administrador.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/ListasPrecio.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $lp = new ListasPrecio();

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

    /* Numero escrito por una persona: puede venir con coma decimal. */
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

    $operacionesQueEscriben = array("guardar", "guardar_detalle", "copiar", "eliminar");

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
                foreach ($lp->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[listasprecio] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de listas de precio."));
                break;
            }

            /* El MISMO draw que mando el cliente: DataTables descarta en
               silencio una respuesta con draw menor al que espera. */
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
           LAS LISTAS (para el panel de la izquierda y los combos)
           --------------------------------------------------------------- */
        case "listas":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "listas" => $lp->get_listas()));
            } catch (Exception $e) {
                error_log('[listasprecio] listas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las listas."));
            }
            break;

        /* ---------------------------------------------------------------
           EL DETALLE DE UNA LISTA
           --------------------------------------------------------------- */
        case "detalle":
            header('Content-Type: application/json; charset=utf-8');

            $cl = entero_o_null(isset($_REQUEST["codigo_lista"]) ? $_REQUEST["codigo_lista"] : '');
            if ($cl === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Lista invalida."));
                break;
            }

            $solo = (isset($_REQUEST["solo_con_precio"]) && $_REQUEST["solo_con_precio"] === '1');

            try {
                echo respuesta_json(array(
                    "success"  => true,
                    "detalle"  => $lp->get_detalle($cl, $solo)
                ));
            } catch (Exception $e) {
                error_log('[listasprecio] detalle ' . $cl . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo leer el detalle.")));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR la cabecera de una lista
           --------------------------------------------------------------- */
        case "guardar":

            $nombre = isset($_POST["nombre_lista"]) ? substr(trim($_POST["nombre_lista"]), 0, 60) : '';
            if ($nombre === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "La lista necesita un nombre."));
                break;
            }

            try {
                $r = $lp->guardar($codigo_usuario_sesion,
                        entero_o_null(isset($_POST["codigo_lista"]) ? $_POST["codigo_lista"] : ''),
                        $nombre,
                        entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : ''),
                        isset($_POST["vigencia_desde"]) ? fecha_o_null($_POST["vigencia_desde"]) : null,
                        (isset($_POST["activa"]) && $_POST["activa"] === '1'),
                        isset($_POST["observacion"]) ? substr(trim($_POST["observacion"]), 0, 255) : '');

                echo respuesta_json(array(
                    "success"      => true,
                    "codigo_lista" => is_array($r) && isset($r["codigo_lista"]) ? (int)$r["codigo_lista"] : null,
                    "nombre_lista" => is_array($r) && isset($r["nombre_lista"]) ? $r["nombre_lista"] : null
                ));
            } catch (Exception $e) {
                error_log('[listasprecio] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar la lista.")));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR los precios

           Solo viajan las filas que el usuario TOCO. Mandar las 57 mil
           filas de un catalogo grande en cada guardado es innecesario, y
           el procedimiento trata precio vacio o cero como "saca este
           producto de la lista".
           --------------------------------------------------------------- */
        case "guardar_detalle":

            $cl = entero_o_null(isset($_POST["codigo_lista"]) ? $_POST["codigo_lista"] : '');
            if ($cl === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Lista invalida."));
                break;
            }

            $lineas = array();
            if (!empty($_POST["lineas"]) && is_array($_POST["lineas"])) {
                foreach ($_POST["lineas"] as $l) {
                    $prod = entero_o_null(isset($l["codigo_producto"]) ? $l["codigo_producto"] : '');
                    if ($prod === null) { continue; }

                    $precio = decimal_o_null(isset($l["precio"]) ? $l["precio"] : '');

                    /* Vacio se manda como 0: es la forma de decirle al
                       procedimiento "sacalo de la lista". Lo que NO es
                       numero se rechaza en vez de arreglarse en silencio. */
                    if (isset($l["precio"]) && trim((string)$l["precio"]) !== '' && $precio === null) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Hay un precio que no es un número."));
                        break 2;
                    }
                    if ($precio !== null && $precio < 0) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Un precio no puede ser negativo."));
                        break 2;
                    }

                    $lineas[] = array(
                        "codigo_producto" => $prod,
                        "precio"          => $precio === null ? 0 : $precio
                    );
                }
            }

            if (count($lineas) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "No hay ningun precio para guardar."));
                break;
            }

            try {
                $r = $lp->guardar_detalle($codigo_usuario_sesion, $cl, $lineas);
                echo respuesta_json(array(
                    "success"    => true,
                    "guardados"  => count($lineas),
                    "con_precio" => is_array($r) && isset($r["productos_con_precio"])
                                    ? (int)$r["productos_con_precio"] : null
                ));
            } catch (Exception $e) {
                error_log('[listasprecio] guardar_detalle ' . $cl . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudieron guardar los precios.")));
            }
            break;

        /* ---------------------------------------------------------------
           COPIAR una lista a otra, con ajuste opcional
           --------------------------------------------------------------- */
        case "copiar":

            $desde = entero_o_null(isset($_POST["desde_lista"]) ? $_POST["desde_lista"] : '');
            $hacia = entero_o_null(isset($_POST["hacia_lista"]) ? $_POST["hacia_lista"] : '');

            if ($desde === null || $hacia === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Faltan las listas de origen y destino."));
                break;
            }

            $ajuste = decimal_o_null(isset($_POST["ajuste_pct"]) ? $_POST["ajuste_pct"] : '');
            if (isset($_POST["ajuste_pct"]) && trim((string)$_POST["ajuste_pct"]) !== '' && $ajuste === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "El ajuste no es un número."));
                break;
            }

            try {
                $r = $lp->copiar($codigo_usuario_sesion, $desde, $hacia,
                                 $ajuste === null ? 0 : $ajuste,
                                 (isset($_POST["pisar"]) && $_POST["pisar"] === '1'));

                echo respuesta_json(array(
                    "success"    => true,
                    "con_precio" => is_array($r) && isset($r["productos_con_precio"])
                                    ? (int)$r["productos_con_precio"] : null
                ));
            } catch (Exception $e) {
                error_log('[listasprecio] copiar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo copiar la lista.")));
            }
            break;

        /* ---------------------------------------------------------------
           ELIMINAR = baja logica. Una lista que ya se uso no se borra.
           --------------------------------------------------------------- */
        case "eliminar":
            $cl = entero_o_null(isset($_POST["codigo_lista"]) ? $_POST["codigo_lista"] : '');
            if ($cl === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Lista invalida."));
                break;
            }

            try {
                $lp->eliminar($codigo_usuario_sesion, $cl);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[listasprecio] eliminar ' . $cl . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo dar de baja la lista.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
