<?php
    /* =====================================================================
       CONTROLADOR DE FACTURAS DE PROVEEDOR

       Mismos controles que el resto: usuario desde la SESION, POST + token
       CSRF para lo que escribe, JSON siempre con "success" explicito.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/FacturasProveedor.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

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

    /* Decide por el NUMERO de error, no por el texto: los mensajes del
       motor vienen en el idioma de la instancia. */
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

    /* Numero escrito por una persona: puede venir con coma decimal. Lo que
       no es numero NO se arregla en silencio: devuelve null y el llamador
       decide. */
    function decimal_o_null($v) {
        $v = trim(str_replace(' ', '', (string)$v));
        if ($v === '') { return null; }
        if (substr_count($v, ',') === 1 && strpos($v, '.') !== false) { $v = str_replace('.', '', $v); }
        $v = str_replace(',', '.', $v);
        return is_numeric($v) ? (float)$v : null;
    }

    /* Los dos campos de fecha de la factura son DATE, no DATETIME: para
       DATE el formato 'aaaa-mm-dd' es el ANSI y no depende del idioma de la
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
           LISTADO para DataTables
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');

            $data = array();
            try {
                foreach ($fp->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    $sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[facturas_proveedor] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de facturas."));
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
           LAS FACTURAS CON SU SALDO

           Aparte de `listar` porque el saldo es una funcion escalar y el
           SELECT que arma `listar` no tiene lugar para una llamada por
           fila.
           --------------------------------------------------------------- */
        case "facturas":
            header('Content-Type: application/json; charset=utf-8');

            $estado = isset($_REQUEST["estado"]) ? strtoupper(trim($_REQUEST["estado"])) : 'TODAS';
            if (!in_array($estado, array('TODAS','PENDIENTES','VENCIDAS','PAGADAS'), true)) {
                $estado = 'TODAS';
            }

            try {
                echo respuesta_json(array(
                    "success"  => true,
                    "estado"   => $estado,
                    "facturas" => $fp->get_facturas(
                        entero_o_null(isset($_REQUEST["codprov"]) ? $_REQUEST["codprov"] : ''), $estado)
                ));
            } catch (Exception $e) {
                error_log('[facturas_proveedor] facturas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las facturas."));
            }
            break;

        /* ---------------------------------------------------------------
           UNA FACTURA
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $cf = entero_o_null(isset($_REQUEST["codigo_factura"]) ? $_REQUEST["codigo_factura"] : '');
            if ($cf === null) {
                echo respuesta_json(array("error" => "No se pudo identificar la factura."));
                break;
            }

            try {
                $r = $fp->get_x_codigo($cf);
                if ($r["factura"] === null) {
                    echo respuesta_json(array("error" => "No se encontro la factura."));
                    break;
                }
                $f = $r["factura"];
                $f["recepciones"] = $r["recepciones"];
                $f["compras"]     = $r["compras"];
                $f["pagos"]       = $r["pagos"];
                $f["anulada"]     = !empty($f["fecha_baja"]);
                echo respuesta_json($f);
            } catch (Exception $e) {
                error_log('[facturas_proveedor] buscar ' . $cf . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos de la factura."));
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
                error_log('[facturas_proveedor] arranque: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las monedas."));
            }
            break;

        /* ---------------------------------------------------------------
           BUSCADOR DE PROVEEDORES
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
                error_log('[facturas_proveedor] proveedores: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron buscar los proveedores."));
            }
            break;

        /* ---------------------------------------------------------------
           RECEPCIONES QUE NADIE FACTURO
           --------------------------------------------------------------- */
        case "recepciones":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success"     => true,
                    "recepciones" => $fp->get_recepciones_sin_factura(
                        entero_o_null(isset($_REQUEST["codprov"]) ? $_REQUEST["codprov"] : ''))
                ));
            } catch (Exception $e) {
                error_log('[facturas_proveedor] recepciones: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer las recepciones sin facturar."));
            }
            break;

        /* ---------------------------------------------------------------
           ORDENES DE COMPRA QUE NADIE FACTURO
           --------------------------------------------------------------- */
        case "compras":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success" => true,
                    "compras" => $fp->get_compras_sin_factura(
                        entero_o_null(isset($_REQUEST["codprov"]) ? $_REQUEST["codprov"] : ''))
                ));
            } catch (Exception $e) {
                error_log('[facturas_proveedor] compras: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer las ordenes de compra sin facturar."));
            }
            break;

        /* ---------------------------------------------------------------
           DEUDA POR PROVEEDOR
           --------------------------------------------------------------- */
        case "saldos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "saldos" => $fp->get_saldos()));
            } catch (Exception $e) {
                error_log('[facturas_proveedor] saldos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo armar la deuda por proveedor."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR
           --------------------------------------------------------------- */
        case "guardar":

            $codprov = entero_o_null(isset($_POST["codprov"]) ? $_POST["codprov"] : '');
            $numero  = isset($_POST["numero_factura"]) ? substr(trim($_POST["numero_factura"]), 0, 30) : '';
            $fecha   = fecha_o_null(isset($_POST["fecha"]) ? $_POST["fecha"] : '');
            $total   = decimal_o_null(isset($_POST["total"]) ? $_POST["total"] : '');

            $faltan = array();
            if ($codprov === null) { $faltan[] = "Proveedor"; }
            if ($numero === '')    { $faltan[] = "Número de factura"; }
            if ($fecha === null)   { $faltan[] = "Fecha"; }

            if (count($faltan) > 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Faltan datos obligatorios: " . implode(", ", $faltan)));
                break;
            }

            if ($total === null || $total <= 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El total tiene que ser un número mayor que cero."));
                break;
            }

            $iva = decimal_o_null(isset($_POST["total_iva"]) ? $_POST["total_iva"] : '');
            $exe = decimal_o_null(isset($_POST["total_exento"]) ? $_POST["total_exento"] : '');

            if (isset($_POST["total_iva"]) && trim((string)$_POST["total_iva"]) !== '' && $iva === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "El IVA no es un número."));
                break;
            }
            if (isset($_POST["total_exento"]) && trim((string)$_POST["total_exento"]) !== '' && $exe === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "El exento no es un número."));
                break;
            }

            /* Las recepciones llegan como una lista de codigos. Lo que no
               sea un entero se descarta: el procedimiento vuelve a validar
               que sean del proveedor y que no esten ya facturadas. */
            $recepciones = array();
            if (!empty($_POST["recepciones"]) && is_array($_POST["recepciones"])) {
                foreach ($_POST["recepciones"] as $r) {
                    $c = entero_o_null($r);
                    if ($c !== null) { $recepciones[] = $c; }
                }
                $recepciones = array_values(array_unique($recepciones));
            }

            /* Las ordenes de compra, igual que las recepciones: una lista
               de codigos. Lo que no sea entero se descarta; el
               procedimiento vuelve a validar que sean del proveedor y que
               no esten ya facturadas. */
            $compras = array();
            if (!empty($_POST["compras"]) && is_array($_POST["compras"])) {
                foreach ($_POST["compras"] as $c) {
                    $cc = entero_o_null($c);
                    if ($cc !== null) { $compras[] = $cc; }
                }
                $compras = array_values(array_unique($compras));
            }

            try {
                $r = $fp->guardar($codigo_usuario_sesion,
                        entero_o_null(isset($_POST["codigo_factura"]) ? $_POST["codigo_factura"] : ''),
                        $codprov, $numero,
                        isset($_POST["timbrado"]) ? substr(trim($_POST["timbrado"]), 0, 20) : '',
                        $fecha,
                        fecha_o_null(isset($_POST["fecha_vencimiento"]) ? $_POST["fecha_vencimiento"] : ''),
                        entero_o_null(isset($_POST["codigo_moneda"]) ? $_POST["codigo_moneda"] : ''),
                        $total, $iva === null ? 0 : $iva, $exe === null ? 0 : $exe,
                        isset($_POST["observacion"]) ? substr(trim($_POST["observacion"]), 0, 255) : '',
                        $recepciones, $compras);

                $codigo_guardado = is_array($r) && isset($r["codigo_factura"])
                                 ? (int)$r["codigo_factura"] : null;

                /* ------------- EL DESGLOSE POR TASA -------------

                   Segunda llamada, despues de que la factura ya existe. Si
                   falla, la factura NO se pierde: queda sin desglosar y se
                   avisa. Devolver success = false seria mentir -la factura se
                   guardo- y hacer que el usuario la cargue dos veces. */
                $aviso_desglose = null;

                $d_g10 = decimal_o_null(isset($_POST["gravado_10"]) ? $_POST["gravado_10"] : '');
                $d_i10 = decimal_o_null(isset($_POST["iva_10"])     ? $_POST["iva_10"]     : '');
                $d_g5  = decimal_o_null(isset($_POST["gravado_5"])  ? $_POST["gravado_5"]  : '');
                $d_i5  = decimal_o_null(isset($_POST["iva_5"])      ? $_POST["iva_5"]      : '');

                $vino_desglose = ($d_g10 !== null || $d_i10 !== null
                                  || $d_g5 !== null || $d_i5 !== null);

                /* Se llama tambien cuando NO vino nada, pero solo en una
                   edicion: asi vaciar los cuatro campos de una factura que ya
                   estaba desglosada efectivamente le borra el desglose. En un
                   alta no hay nada que borrar. */
                $era_edicion = entero_o_null(isset($_POST["codigo_factura"]) ? $_POST["codigo_factura"] : '') !== null;

                /* LA PANTALLA PUEDE PEDIR QUE NO SE TOQUE EL DESGLOSE.

                   Manda desglose_omitido = 1 cuando esta editando una factura
                   cuyo desglose NO se pudo leer. Sin esto, los cuatro campos
                   vacios de la pantalla le borrarian el desglose que la
                   factura ya tenia, y la factura se veria igual de bien con
                   el dato perdido. */
                $no_tocar = isset($_POST["desglose_omitido"])
                            && trim((string)$_POST["desglose_omitido"]) === '1';

                if (!$no_tocar && $codigo_guardado !== null && ($vino_desglose || $era_edicion)) {
                    try {
                        $fp->guardar_desglose($codigo_usuario_sesion, $codigo_guardado,
                                              $d_g10, $d_i10, $d_g5, $d_i5);
                    } catch (Exception $e2) {
                        error_log('[facturas_proveedor] desglose ' . $codigo_guardado . ': ' . $e2->getMessage());

                        $crudo = $e2->getMessage();
                        if (stripos($crudo, 'GuardarDesgloseFacturaProveedor') !== false
                            || stripos($crudo, 'no es un procedimiento') !== false
                            || stripos($crudo, 'could not find stored procedure') !== false) {
                            $aviso_desglose = "La factura se guardo, pero el desglose por tasa no: "
                                            . "falta correr conexion/base_fiscal_pantallas.sql en la base.";
                        } else {
                            $aviso_desglose = mensaje_de_negocio($e2,
                                "La factura se guardo, pero el desglose por tasa no.");
                        }
                    }
                }

                echo respuesta_json(array(
                    "success"        => true,
                    "codigo_factura" => $codigo_guardado,
                    "numero_factura" => is_array($r) && isset($r["numero_factura"]) ? $r["numero_factura"] : null,
                    "saldo"          => is_array($r) && isset($r["saldo"]) ? $r["saldo"] : null,
                    "aviso_desglose" => $aviso_desglose
                ));
            } catch (Exception $e) {
                error_log('[facturas_proveedor] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar la factura. No se guardo nada.")));
            }
            break;
        /* ---------------------------------------------------------------
           EL DESGLOSE DE UNA FACTURA

           Lectura aparte, en una segunda llamada: buscar_factura_proveedor
           hace un SELECT con las columnas nombradas una por una y devuelve
           CUATRO conjuntos de resultados -cabecera, recepciones, ordenes y
           pagos-. Agregarle cuatro columnas obliga a reescribirlo entero, y
           eso es como se pierde una funcion en silencio. Son cuatro numeros:
           el viaje extra no se nota.
           --------------------------------------------------------------- */
        case "desglose":
            $cf = entero_o_null(isset($_REQUEST["codigo_factura"]) ? $_REQUEST["codigo_factura"] : '');
            if ($cf === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Factura invalida."));
                break;
            }
            try {
                echo respuesta_json(array("success" => true, "desglose" => $fp->get_desglose($cf)));
            } catch (Exception $e) {
                error_log('[facturas_proveedor] desglose leer: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer el desglose."));
            }
            break;


        /* ---------------------------------------------------------------
           ANULAR
           --------------------------------------------------------------- */
        case "anular":
            $cf = entero_o_null(isset($_POST["codigo_factura"]) ? $_POST["codigo_factura"] : '');
            if ($cf === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Factura invalida."));
                break;
            }

            try {
                $fp->anular($codigo_usuario_sesion, $cf,
                    isset($_POST["motivo"]) ? substr(trim($_POST["motivo"]), 0, 255) : '');
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[facturas_proveedor] anular ' . $cf . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular la factura.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
