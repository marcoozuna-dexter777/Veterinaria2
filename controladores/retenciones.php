<?php
    /* =====================================================================
       CONTROLADOR DE LAS RETENCIONES SUFRIDAS

       No hay "editar": un comprobante de retencion lo emite el cliente, y
       corregirlo de este lado seria inventar. Se anula y se carga de nuevo.

       Los THROW van de 55001 a 55022, pero el rango que se muestra arranca
       en 53000: guardar llama a GuardarAsiento, que tira sus propios 53xxx
       ("el ejercicio esta cerrado", "el asiento no cuadra"), y esos son
       justamente los mensajes utiles cuando algo sale mal.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/Retenciones.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }

    header('Content-Type: application/json; charset=utf-8');
    $mod    = new Retenciones();
    $codusu = (int)$_SESSION["codusu"];

    function rj($v) {
        $j = json_encode($v);
        return $j === false
            ? json_encode(array("success" => false,
                "error" => "La respuesta tiene caracteres que no se pudieron convertir."))
            : $j;
    }

    /* El numero del THROW NO VIAJA en getMessage(): ahi solo va el SQLSTATE
       y el texto. Tampoco en getCode(), que devuelve el SQLSTATE ('42000').
       Esta en errorInfo[1], y el texto limpio en errorInfo[2]. */
    function mensaje_de($e) {
        if (!($e instanceof PDOException) || !isset($e->errorInfo[1])) { return null; }
        $num = (int)$e->errorInfo[1];
        if ($num < 53000 || $num > 55999) { return null; }
        $texto = isset($e->errorInfo[2]) ? $e->errorInfo[2] : $e->getMessage();
        /* El driver antepone "[Microsoft][ODBC Driver 17...][SQL Server]". */
        $p = strrpos($texto, ']');
        $texto = $p === false ? trim($texto) : trim(substr($texto, $p + 1));
        return $texto !== '' ? $texto : null;
    }

    function fecha_ok($f, $obligatoria = false) {
        if ($f === '') { return !$obligatoria; }
        if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $f)) { return false; }
        $p = explode('-', $f);
        return checkdate((int)$p[1], (int)$p[2], (int)$p[0]);
    }

    /* Acepta "1.234,56" (como se escribe aca) y "1234.56" (como lo manda
       un campo number). LA COMA DECIDE: si hay coma, el punto es separador
       de miles y la coma es el decimal; si no hay coma, el punto ES el
       decimal.

       Borrar los puntos siempre, que es lo que parece obvio, convierte
       "1234.56" en 123456: cien veces mas, sin ningun aviso. Devuelve -1
       cuando no es un numero, para que el controlador lo rechace en vez de
       guardar un cero. */
    function numero($v) {
        $v = trim((string)$v);
        if ($v === '') { return 0.0; }

        if (strpos($v, ',') !== false) {
            /* Hay coma: los puntos son miles. */
            $v = str_replace('.', '', $v);
            $v = str_replace(',', '.', $v);
        } else if (substr_count($v, '.') > 1) {
            /* "1.234.567": dos puntos o mas solo pueden ser miles. */
            $v = str_replace('.', '', $v);
        } else if (preg_match('/^-?\d{1,3}(\.\d{3})$/', $v)) {
            /* Un solo punto seguido de EXACTAMENTE tres digitos: en
               guaranies eso es "1.234" = mil doscientos treinta y cuatro,
               no uno coma doscientos treinta y cuatro. Con cualquier otra
               cantidad de digitos ("1234.56") el punto es decimal. */
            $v = str_replace('.', '', $v);
        }
        return is_numeric($v) ? (float)$v : -1.0;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';
    $escriben = array("guardar", "anular");

    if (in_array($op, $escriben, true)) {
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
            $desde = isset($_GET["desde"]) ? trim($_GET["desde"]) : '';
            $hasta = isset($_GET["hasta"]) ? trim($_GET["hasta"]) : '';
            if (!fecha_ok($desde) || !fecha_ok($hasta)) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "Fecha invalida."));
                break;
            }
            try {
                $r = $mod->listar($desde, $hasta,
                        isset($_GET["codclie"]) ? trim($_GET["codclie"]) : '',
                        (isset($_GET["ver_anuladas"]) && $_GET["ver_anuladas"] === 'NO') ? 'NO' : 'SI',
                        isset($_GET["texto"]) ? trim($_GET["texto"]) : '');
                echo rj(array("success" => true, "filas" => $r["filas"],
                              "totales" => $r["totales"], "clientes" => $mod->clientes()));
            } catch (Exception $e) {
                error_log('[retenciones] listar: ' . $e->getMessage());
                http_response_code(500);
                echo rj(array("success" => false,
                    "error" => "No se pudieron leer los comprobantes. "
                             . "Si todavia no corriste conexion/retenciones.sql, es eso."));
            }
            break;

        case "ventas":
            $c = isset($_GET["codclie"]) ? trim($_GET["codclie"]) : '';
            if (!ctype_digit($c)) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "No se pudo identificar el cliente."));
                break;
            }
            try {
                echo rj(array("success" => true, "ventas" => $mod->ventas((int)$c)));
            } catch (Exception $e) {
                error_log('[retenciones] ventas: ' . $e->getMessage());
                http_response_code(500);
                echo rj(array("success" => false, "error" => "No se pudieron leer las ventas."));
            }
            break;

        case "guardar":
            $numero  = isset($_POST["numero"])  ? trim($_POST["numero"])  : '';
            $fecha   = isset($_POST["fecha"])   ? trim($_POST["fecha"])   : '';
            $codclie = isset($_POST["codclie"]) ? trim($_POST["codclie"]) : '';
            $venta   = isset($_POST["codigo_venta"]) ? trim($_POST["codigo_venta"]) : '';
            $iva     = numero(isset($_POST["iva"]) ? $_POST["iva"] : '');
            $ire     = numero(isset($_POST["ire"]) ? $_POST["ire"] : '');

            if ($numero === '') {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "Falta el numero del comprobante."));
                break;
            }
            if (!fecha_ok($fecha, true)) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "La fecha es invalida."));
                break;
            }
            if (!ctype_digit($codclie)) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "Hay que elegir el cliente."));
                break;
            }
            if ($venta !== '' && !ctype_digit($venta)) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "No se pudo identificar la venta."));
                break;
            }
            /* numero() devuelve -1 cuando el texto no es un numero. Sin esto
               una letra se convertiria en 0 y el comprobante se guardaria
               con el importe equivocado sin avisar. */
            if ($iva < 0 || $ire < 0) {
                http_response_code(400);
                echo rj(array("success" => false,
                    "error" => "Los importes tienen que ser numeros y no pueden ser negativos."));
                break;
            }
            try {
                echo rj(array("success" => true, "resultado" => $mod->guardar(array(
                    "numero" => $numero, "fecha" => $fecha, "codclie" => $codclie,
                    "codigo_venta" => $venta, "iva" => $iva, "ire" => $ire,
                    "observacion" => isset($_POST["observacion"]) ? trim($_POST["observacion"]) : ''
                ), $codusu)));
            } catch (Exception $e) {
                $m = mensaje_de($e);
                if ($m === null) { error_log('[retenciones] guardar: ' . $e->getMessage()); }
                http_response_code($m === null ? 500 : 409);
                echo rj(array("success" => false,
                    "error" => $m === null ? "No se pudo guardar el comprobante." : $m));
            }
            break;

        case "anular":
            $r = isset($_POST["codigo_retencion"]) ? trim($_POST["codigo_retencion"]) : '';
            $motivo = isset($_POST["motivo"]) ? trim($_POST["motivo"]) : '';
            if (!ctype_digit($r)) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "No se pudo identificar el comprobante."));
                break;
            }
            if ($motivo === '') {
                http_response_code(400);
                echo rj(array("success" => false,
                    "error" => "Hay que escribir por que se anula. Queda en el asiento contrario."));
                break;
            }
            try {
                echo rj(array("success" => true, "resultado" => $mod->anular((int)$r, $motivo, $codusu)));
            } catch (Exception $e) {
                $m = mensaje_de($e);
                if ($m === null) { error_log('[retenciones] anular: ' . $e->getMessage()); }
                http_response_code($m === null ? 500 : 409);
                echo rj(array("success" => false,
                    "error" => $m === null ? "No se pudo anular el comprobante." : $m));
            }
            break;

        default:
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
