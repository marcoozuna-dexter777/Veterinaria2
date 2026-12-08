<?php
    /* =====================================================================
       CONTROLADOR DE VENTAS

       Mismos controles que el resto: usuario desde la SESION, POST + token
       CSRF para lo que escribe, JSON siempre con "success" explicito.

       De la pantalla llegan producto, cantidad, precio y descuento. LOS
       TOTALES NO: los calcula GuardarVenta. Este controlador tampoco los
       suma, justamente para que no haya dos lugares donde el total pueda
       diferir.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Ventas.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $ven = new Ventas();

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

    /* Los procedimientos levantan sus errores de negocio con THROW 50001 y
       un texto escrito para leerse ("Lo cobrado no coincide con el total.
       Total 1.500, cobrado 1.000: faltan 500."). Esos pasan tal cual.

       Cualquier otro error se cambia por uno generico: el texto crudo del
       motor le cuenta al que lo lea como esta hecha la base. Se decide por
       el NUMERO y no buscando palabras, que salen en el idioma de la
       instancia. */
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

    /* Numero decimal escrito por una persona: puede venir con coma. Lo que
       no es numero NO se arregla en silencio, devuelve null y el llamador
       decide. */
    function decimal_o_null($v) {
        $v = trim(str_replace(' ', '', (string)$v));
        if ($v === '') { return null; }
        /* "1.234,5" -> "1234.5" */
        if (substr_count($v, ',') === 1 && strpos($v, '.') !== false) { $v = str_replace('.', '', $v); }
        $v = str_replace(',', '.', $v);
        return is_numeric($v) ? (float)$v : null;
    }

    /* Fecha y hora para un parametro DATETIME de SQL Server.

       OJO CON EL FORMATO. El driver manda los strings de PHP como NVARCHAR,
       y convertir NVARCHAR a DATETIME depende del idioma de la conexion:
       con la instancia en espanol, 'aaaa-mm-dd' y 'aaaa-mm-dd HH:MM' se
       rechazan con "Error al convertir el tipo de datos nvarchar a
       datetime". La forma ISO 8601 CON LA T y con segundos
       -'aaaa-mm-ddTHH:MM:SS'- es la unica que SQL Server interpreta igual
       en cualquier idioma, asi que es la que se devuelve siempre.

       Esto NO le pasa a un parametro DATE -como @vigencia_desde o el rango
       del cierre de caja-: ahi 'aaaa-mm-dd' es el formato ANSI y no depende
       del idioma. El problema es exclusivo de DATETIME. */
    function fecha_hora_o_null($v) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        /* 'aaaa-mm-dd' o 'aaaa-mm-ddTHH:MM' (tambien con espacio) */
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})([T ](\d{2}):(\d{2}))?$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }

        $hora = isset($m[5]) && $m[5] !== '' ? $m[5] . ':' . $m[6] . ':00' : '00:00:00';
        return $m[1] . '-' . $m[2] . '-' . $m[3] . 'T' . $hora;
    }

    /* La fecha de la venta.

       El <input type="date"> solo da el dia, sin hora. Si el dia es HOY se
       devuelve null a proposito: GuardarVenta hace ISNULL(@fecha, GETDATE())
       y la venta queda con la hora real en que se cobro, que es lo que sirve
       para un cierre de caja. Mandar el dia pelado la dejaria a las 00:00 y
       todas las ventas del dia tendrian la misma hora.

       Una fecha distinta de hoy -cargar algo de ayer- si viaja, a las 00:00:
       ahi no hay una hora real que conservar. */
    function fecha_de_venta($v) {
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
                foreach ($ven->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* Primera celda: el checkbox de seleccion. DataTables
                       mapea aaData POR POSICION: una columna que el servidor
                       no manda revienta con "Requested unknown parameter". */
                    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[ventas] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de ventas."));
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
           ABRIR UNA VENTA
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $numero = isset($_REQUEST["numero_venta"]) ? trim($_REQUEST["numero_venta"]) : '';
            if ($numero === '' || strlen($numero) > 20) {
                echo respuesta_json(array("error" => "No se pudo identificar la venta."));
                break;
            }

            try {
                $r = $ven->get_x_numero($numero);
                if ($r["venta"] === null) {
                    echo respuesta_json(array("error" => "No se encontro la venta " . $numero . "."));
                    break;
                }
                $v = $r["venta"];
                $v["detalle"] = $r["detalle"];
                $v["pagos"]   = $r["pagos"];
                $v["iva"]     = $r["iva"];
                $v["anulada"] = !empty($v["fecha_baja"]);
                echo respuesta_json($v);
            } catch (Exception $e) {
                error_log('[ventas] buscar ' . $numero . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos de la venta."));
            }
            break;

        /* ---------------------------------------------------------------
           DATOS DE ARRANQUE del formulario
           --------------------------------------------------------------- */
        case "arranque":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $alm = entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : '');
                echo respuesta_json(array(
                    "success"       => true,
                    "formas_cobro"  => $ven->get_formas_cobro(),
                    "lista_vigente" => $alm === null ? null : $ven->get_lista_vigente($alm)
                ));
            } catch (Exception $e) {
                error_log('[ventas] arranque: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer los datos iniciales."));
            }
            break;

        /* ---------------------------------------------------------------
           BUSCADOR DE PRODUCTOS (precio del deposito + stock)
           --------------------------------------------------------------- */
        case "buscar_productos":
            header('Content-Type: application/json; charset=utf-8');

            $texto = isset($_REQUEST["q"]) ? trim($_REQUEST["q"]) : '';
            $alm   = entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : '');

            if ($alm === null) {
                echo respuesta_json(array("success" => false,
                    "error" => "Elegí primero el depósito: el precio y el stock dependen de él."));
                break;
            }
            if (strlen($texto) < 2) {
                echo respuesta_json(array("success" => true, "productos" => array()));
                break;
            }
            try {
                echo respuesta_json(array("success" => true,
                    "productos" => $ven->buscar_productos($texto, $alm)));
            } catch (Exception $e) {
                error_log('[ventas] buscar_productos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron buscar los productos."));
            }
            break;

        /* ---------------------------------------------------------------
           LAS MASCOTAS DE UN CLIENTE
           --------------------------------------------------------------- */
        case "mascotas":
            header('Content-Type: application/json; charset=utf-8');

            $c = entero_o_null(isset($_REQUEST["codclie"]) ? $_REQUEST["codclie"] : '');
            if ($c === null) {
                echo respuesta_json(array("success" => true, "mascotas" => array()));
                break;
            }
            try {
                echo respuesta_json(array("success" => true, "mascotas" => $ven->get_mascotas_cliente($c)));
            } catch (Exception $e) {
                error_log('[ventas] mascotas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las mascotas."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR LA VENTA
           --------------------------------------------------------------- */
        case "guardar":

            $codclie = entero_o_null(isset($_POST["codclie"]) ? $_POST["codclie"] : '');
            $alm     = entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : '');

            $faltan = array();
            if ($codclie === null) { $faltan[] = "Cliente"; }
            if ($alm     === null) { $faltan[] = "Depósito"; }

            if (count($faltan) > 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Faltan datos obligatorios: " . implode(", ", $faltan)));
                break;
            }

            /* ---- las lineas ---- */
            $lineas = array();
            if (!empty($_POST["lineas"]) && is_array($_POST["lineas"])) {
                foreach ($_POST["lineas"] as $l) {
                    $prod = entero_o_null(isset($l["codigo_producto"]) ? $l["codigo_producto"] : '');
                    if ($prod === null) { continue; }

                    $cant   = decimal_o_null(isset($l["cantidad"]) ? $l["cantidad"] : '');
                    $precio = decimal_o_null(isset($l["precio_unitario"]) ? $l["precio_unitario"] : '');
                    $desc   = decimal_o_null(isset($l["descuento"]) ? $l["descuento"] : '');

                    if ($cant === null || $cant <= 0) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Hay una cantidad que no es un número mayor que cero."));
                        break 2;
                    }
                    if ($precio === null || $precio < 0) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Hay una línea sin precio o con un precio que no es un número."));
                        break 2;
                    }
                    if ($desc !== null && $desc < 0) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Un descuento no puede ser negativo."));
                        break 2;
                    }

                    $lineas[] = array(
                        "codigo_producto" => $prod,
                        "cantidad"        => $cant,
                        "precio_unitario" => $precio,
                        "descuento"       => $desc === null ? 0 : $desc
                    );
                }
            }

            if (count($lineas) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "La venta no tiene ninguna línea."));
                break;
            }

            /* ---- los pagos ---- */
            $pagos = array();
            if (!empty($_POST["pagos"]) && is_array($_POST["pagos"])) {
                foreach ($_POST["pagos"] as $p) {
                    $tipo = entero_o_null(isset($p["codigo_tipo_cobro"]) ? $p["codigo_tipo_cobro"] : '');
                    if ($tipo === null) { continue; }

                    $imp = decimal_o_null(isset($p["importe"]) ? $p["importe"] : '');
                    if ($imp === null || $imp <= 0) { continue; }

                    $pagos[] = array(
                        "codigo_tipo_cobro" => $tipo,
                        "importe"           => $imp,
                        "referencia"        => isset($p["referencia"]) ? substr(trim($p["referencia"]), 0, 60) : ''
                    );
                }
            }

            if (count($pagos) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Falta indicar cómo se cobra la venta."));
                break;
            }

            try {
                $r = $ven->guardar($codigo_usuario_sesion, $codclie,
                        entero_o_null(isset($_POST["codmasc"]) ? $_POST["codmasc"] : ''),
                        $alm,
                        fecha_de_venta(isset($_POST["fecha"]) ? $_POST["fecha"] : ''),
                        isset($_POST["observacion"]) ? substr(trim($_POST["observacion"]), 0, 255) : '',
                        $lineas, $pagos);

                echo respuesta_json(array(
                    "success"      => true,
                    "codigo_venta" => is_array($r) && isset($r["codigo_venta"]) ? (int)$r["codigo_venta"] : null,
                    "numero_venta" => is_array($r) && isset($r["numero_venta"]) ? $r["numero_venta"] : null,
                    "total"        => is_array($r) && isset($r["total"]) ? $r["total"] : null,
                    "total_iva"    => is_array($r) && isset($r["total_iva"]) ? $r["total_iva"] : null
                ));
            } catch (Exception $e) {
                error_log('[ventas] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo registrar la venta. No se guardo nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           ANULAR
           --------------------------------------------------------------- */
        case "anular":
            $codigo = isset($_POST["codigo_venta"]) ? trim($_POST["codigo_venta"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Venta invalida."));
                break;
            }

            try {
                $r = $ven->anular($codigo_usuario_sesion, (int)$codigo,
                        isset($_POST["motivo"]) ? substr(trim($_POST["motivo"]), 0, 255) : '');

                echo respuesta_json(array(
                    "success"    => true,
                    "devueltos"  => is_array($r) && isset($r["movimientos_devueltos"])
                                    ? (int)$r["movimientos_devueltos"] : 0
                ));
            } catch (Exception $e) {
                error_log('[ventas] anular ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular la venta. No se cambio nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           CIERRE DE CAJA: lo cobrado en un rango, por forma de cobro
           --------------------------------------------------------------- */
        case "caja":
            header('Content-Type: application/json; charset=utf-8');

            $desde = isset($_REQUEST["desde"]) ? fecha_hora_o_null($_REQUEST["desde"]) : null;
            $hasta = isset($_REQUEST["hasta"]) ? fecha_hora_o_null($_REQUEST["hasta"]) : null;

            if ($desde === null) { $desde = date('Y-m-d'); }
            if ($hasta === null) { $hasta = date('Y-m-d'); }

            /* "solo lo mio" limita al usuario de la sesion. El codusu NUNCA
               llega del POST: si llegara, cualquiera mira la caja de otro. */
            $solo_mio = (isset($_REQUEST["solo_mio"]) && $_REQUEST["solo_mio"] === '1');

            try {
                echo respuesta_json(array(
                    "success" => true,
                    "desde"   => substr($desde, 0, 10),
                    "hasta"   => substr($hasta, 0, 10),
                    "filas"   => $ven->get_caja(substr($desde, 0, 10), substr($hasta, 0, 10),
                                                $solo_mio ? $codigo_usuario_sesion : null)
                ));
            } catch (Exception $e) {
                error_log('[ventas] caja: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo armar el cierre de caja."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
