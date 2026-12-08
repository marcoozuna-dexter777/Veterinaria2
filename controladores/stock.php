<?php
    /* =====================================================================
       CONTROLADOR DE STOCK (solo lectura)

       - listar: la grilla (vista vw_stock_actual via dbo.campos).
       - kardex: la cabecera del producto + sus movimientos, con filtro de
         deposito y fechas.

       No hay operaciones que escriban: el stock lo mueven los documentos
       (recepcion, y mas adelante ajustes, consumos y ventas).
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Stock.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }

    $stk = new Stock();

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

    /* Los procedimientos de recepcion levantan sus errores de negocio con
       THROW 50001 y un texto escrito para leerse ("De Purina faltan recibir 3
       y se cargaron 5..."). Esos pasan tal cual.

       Cualquier otro error -un timeout, una FK, un nombre de columna- se
       cambia por uno generico: el texto crudo del motor le cuenta al que lo
       lea como esta hecha la base. El detalle va al log. Se decide por el
       NUMERO de error y no buscando palabras en el mensaje, que sale en el
       idioma de la instancia. */
    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;

        if ($nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    /* Fecha 'aaaa-mm-dd' o null. Cualquier otra cosa se ignora. */
    function fecha_o_null($v) {
        $v = trim((string)$v);
        return preg_match('/^\d{4}-\d{2}-\d{2}$/', $v) ? $v : null;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    switch($op){

        case "listar":
            header('Content-Type: application/json; charset=utf-8');

            $data = array();
            try {
                foreach ($stk->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* Primera celda: el checkbox de seleccion. DataTables mapea
                       aaData POR POSICION: una columna que el servidor no manda
                       revienta con "Requested unknown parameter". */
                    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[stock] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de stock."));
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
           KARDEX DE UN PRODUCTO
           --------------------------------------------------------------- */
        case "kardex":
            header('Content-Type: application/json; charset=utf-8');

            $p = isset($_REQUEST["codigo_producto"]) ? (int)$_REQUEST["codigo_producto"] : 0;
            if ($p <= 0) {
                echo respuesta_json(array("success" => false, "error" => "Falta el producto."));
                break;
            }
            $alm   = (isset($_REQUEST["codigo_almacen"]) && (int)$_REQUEST["codigo_almacen"] > 0) ? (int)$_REQUEST["codigo_almacen"] : null;
            $desde = isset($_REQUEST["desde"]) ? fecha_o_null($_REQUEST["desde"]) : null;
            $hasta = isset($_REQUEST["hasta"]) ? fecha_o_null($_REQUEST["hasta"]) : null;

            try {
                $cab = $stk->get_producto($p);
                if ($cab["producto"] === null) {
                    echo respuesta_json(array("success" => false, "error" => "El producto no existe."));
                    break;
                }
                $k = $stk->get_kardex($p, $alm, $desde, $hasta);
                echo respuesta_json(array(
                    "success"       => true,
                    "producto"      => $cab["producto"],
                    "ubicaciones"   => $cab["ubicaciones"],
                    "promedios"     => $cab["promedios"],
                    "movimientos"   => $k["movimientos"],
                    "saldo_inicial" => $k["saldo_inicial"]
                ));
            } catch (Exception $e) {
                error_log('[stock] kardex: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer el kardex."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("success" => false, "error" => "Operacion desconocida."));
    }
?>
