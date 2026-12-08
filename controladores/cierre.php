<?php
    /* =====================================================================
       CONTROLADOR DEL CIERRE DE EJERCICIO

       No hay "eliminar": un cierre no se borra. Para deshacerlo esta
       "reabrir", que hace el asiento contrario (Ley 1034/83, art. 77).

       Los THROW del procedimiento (54001 en adelante) estan escritos en
       castellano para que los lea una persona y se muestran tal cual.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/Cierre.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }

    header('Content-Type: application/json; charset=utf-8');
    $mod    = new Cierre();
    $codusu = (int)$_SESSION["codusu"];

    function rj($v) {
        $j = json_encode($v);
        return $j === false
            ? json_encode(array("success" => false,
                "error" => "La respuesta tiene caracteres que no se pudieron convertir."))
            : $j;
    }

    /* COMO SE RECONOCE UN THROW PROPIO.

       El numero del THROW (54001 en adelante) NO VIAJA en getMessage(): ahi
       solo va el SQLSTATE y el texto. Tampoco en getCode(), que devuelve el
       SQLSTATE ('42000'). El numero esta en errorInfo[1] y el texto limpio
       en errorInfo[2].

       EL RANGO EMPIEZA EN 53000 Y NO EN 54000. El cierre no graba el
       asiento por su cuenta: se lo pide a GuardarAsiento, que tira sus
       propios THROW 53xxx ("el asiento no cuadra", "el ejercicio esta
       cerrado"). Con el rango arrancando en 54000 esos mensajes -que son
       los mas utiles cuando algo sale mal- quedarian tapados por un "no se
       pudo cerrar" generico. Lo mismo vale para AnularAsiento al reabrir.

       Fuera de ese rango es un error del motor y ese no se le muestra al
       usuario: va al log. */
    function mensaje_de($e) {
        if (!($e instanceof PDOException) || !isset($e->errorInfo[1])) { return null; }

        $num = (int)$e->errorInfo[1];
        if ($num < 53000 || $num > 54999) { return null; }

        $texto = isset($e->errorInfo[2]) ? $e->errorInfo[2] : $e->getMessage();
        /* El driver antepone "[Microsoft][ODBC Driver 17...][SQL Server]".
           Lo util empieza despues del ultimo corchete. */
        $p = strrpos($texto, ']');
        $texto = $p === false ? trim($texto) : trim(substr($texto, $p + 1));

        return $texto !== '' ? $texto : null;
    }

    function fecha_ok($f) {
        if ($f === '') { return false; }
        if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $f)) { return false; }
        $p = explode('-', $f);
        return checkdate((int)$p[1], (int)$p[2], (int)$p[0]);
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';
    $escriben = array("cerrar", "reabrir", "distribuir");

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

    /* El codigo del ejercicio llega por GET al leer y por POST al escribir. */
    function ejercicio_pedido() {
        $v = isset($_POST["codigo_ejercicio"]) ? $_POST["codigo_ejercicio"]
           : (isset($_GET["codigo_ejercicio"]) ? $_GET["codigo_ejercicio"] : '');
        $v = trim((string)$v);
        return ctype_digit($v) ? (int)$v : 0;
    }

    switch($op){

        case "listar":
            try {
                echo rj(array("success" => true, "ejercicios" => $mod->ejercicios()));
            } catch (Exception $e) {
                error_log('[cierre] listar: ' . $e->getMessage());
                http_response_code(500);
                echo rj(array("success" => false,
                    "error" => "No se pudieron leer los ejercicios. "
                             . "Si todavia no corriste conexion/cierre_ejercicio.sql, es eso."));
            }
            break;

        case "control":
            $e1 = ejercicio_pedido();
            if (!$e1) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "No se pudo identificar el ejercicio."));
                break;
            }
            try {
                $c = $mod->control($e1);
                echo rj(array("success" => true,
                              "problemas" => $c["problemas"], "resumen" => $c["resumen"]));
            } catch (Exception $e) {
                error_log('[cierre] control: ' . $e->getMessage());
                http_response_code(500);
                echo rj(array("success" => false, "error" => "No se pudo controlar el ejercicio."));
            }
            break;

        /* Simular es de lectura, pero pide el mismo procedimiento que graba,
           asi que va con el mismo numero de ejercicio y sin CSRF. */
        case "simular":
            $e2 = ejercicio_pedido();
            if (!$e2) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "No se pudo identificar el ejercicio."));
                break;
            }
            try {
                $s = $mod->cerrar($e2, $codusu, true);
                echo rj(array("success" => true,
                              "lineas" => $s["lineas"], "resumen" => $s["resumen"]));
            } catch (Exception $e) {
                $m = mensaje_de($e);
                if ($m === null) { error_log('[cierre] simular: ' . $e->getMessage()); }
                http_response_code($m === null ? 500 : 409);
                echo rj(array("success" => false,
                    "error" => $m === null ? "No se pudo simular el cierre." : $m));
            }
            break;

        case "cerrar":
            $e3 = ejercicio_pedido();
            if (!$e3) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "No se pudo identificar el ejercicio."));
                break;
            }
            try {
                $r = $mod->cerrar($e3, $codusu, false);
                echo rj(array("success" => true, "resumen" => $r["resumen"]));
            } catch (Exception $e) {
                $m = mensaje_de($e);
                if ($m === null) { error_log('[cierre] cerrar: ' . $e->getMessage()); }
                http_response_code($m === null ? 500 : 409);
                echo rj(array("success" => false,
                    "error" => $m === null ? "No se pudo cerrar el ejercicio." : $m));
            }
            break;

        case "reabrir":
            $e4 = ejercicio_pedido();
            if (!$e4) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "No se pudo identificar el ejercicio."));
                break;
            }
            $motivo = isset($_POST["motivo"]) ? trim($_POST["motivo"]) : '';
            if ($motivo === '') {
                http_response_code(400);
                echo rj(array("success" => false,
                    "error" => "Hay que escribir por que se reabre. Queda en el asiento."));
                break;
            }
            try {
                echo rj(array("success" => true, "resumen" => $mod->reabrir($e4, $motivo, $codusu)));
            } catch (Exception $e) {
                $m = mensaje_de($e);
                if ($m === null) { error_log('[cierre] reabrir: ' . $e->getMessage()); }
                http_response_code($m === null ? 500 : 409);
                echo rj(array("success" => false,
                    "error" => $m === null ? "No se pudo reabrir el ejercicio." : $m));
            }
            break;

        case "simular_distribuir":
        case "distribuir":
            $f = isset($_POST["fecha"]) ? trim($_POST["fecha"])
               : (isset($_GET["fecha"]) ? trim($_GET["fecha"]) : '');
            if (!fecha_ok($f)) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "Fecha invalida."));
                break;
            }
            try {
                $d = $mod->distribuir($f, $codusu, $op === "simular_distribuir");
                echo rj(array("success" => true,
                              "lineas" => $d["lineas"], "resumen" => $d["resumen"]));
            } catch (Exception $e) {
                $m = mensaje_de($e);
                if ($m === null) { error_log('[cierre] distribuir: ' . $e->getMessage()); }
                http_response_code($m === null ? 500 : 409);
                echo rj(array("success" => false,
                    "error" => $m === null ? "No se pudo pasar el resultado." : $m));
            }
            break;

        default:
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
