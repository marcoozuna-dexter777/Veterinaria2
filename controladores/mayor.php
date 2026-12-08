<?php
    /* =====================================================================
       CONTROLADOR DEL MAYOR Y EL BALANCE

       Todo es de SOLO LECTURA: no hay ninguna operacion que escriba, asi
       que no hace falta CSRF ni comprobar el metodo. Lo unico que se exige
       es la sesion.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/Mayor.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }

    header('Content-Type: application/json; charset=utf-8');
    $mod = new Mayor();

    function rj($v) {
        $j = json_encode($v);
        return $j === false
            ? json_encode(array("success" => false,
                "error" => "La respuesta tiene caracteres que no se pudieron convertir."))
            : $j;
    }

    /* aaaa-mm-dd es ANSI y no depende del idioma del servidor. */
    function fecha_ok($f) {
        if ($f === '') { return true; }
        if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $f)) { return false; }
        $p = explode('-', $f);
        return checkdate((int)$p[1], (int)$p[2], (int)$p[0]);
    }

    $op    = isset($_GET["op"])    ? $_GET["op"] : '';
    $desde = isset($_GET["desde"]) ? trim($_GET["desde"]) : '';
    $hasta = isset($_GET["hasta"]) ? trim($_GET["hasta"]) : '';

    if (!fecha_ok($desde) || !fecha_ok($hasta)) {
        http_response_code(400);
        echo rj(array("success" => false, "error" => "Fecha invalida."));
        exit;
    }

    switch($op){

        case "inicio":
            /* Lo que la pantalla necesita para arrancar, en un solo viaje. */
            try {
                $b = $mod->balance($desde, $hasta, false, true);
                $r = $mod->resumen($desde, $hasta);
                echo rj(array("success" => true,
                              "cuentas"   => $mod->cuentas(),
                              "balance"   => $b["cuentas"],
                              "veredicto" => $b["veredicto"],
                              "grupos"    => $r["grupos"],
                              "resultado" => $r["resultado"]));
            } catch (Exception $e) {
                error_log('[mayor] inicio: ' . $e->getMessage());
                http_response_code(500);
                echo rj(array("success" => false,
                    "error" => "No se pudo armar el balance. "
                             . "Si todavia no corriste conexion/mayor_balance.sql, es eso."));
            }
            break;

        case "balance":
            try {
                $b = $mod->balance($desde, $hasta,
                        isset($_GET["solo_imputables"]) && $_GET["solo_imputables"] === '1',
                        !(isset($_GET["ver_sin_movimiento"]) && $_GET["ver_sin_movimiento"] === '1'));
                $r = $mod->resumen($desde, $hasta);
                echo rj(array("success" => true,
                              "balance" => $b["cuentas"], "veredicto" => $b["veredicto"],
                              "grupos"  => $r["grupos"],  "resultado" => $r["resultado"]));
            } catch (Exception $e) {
                error_log('[mayor] balance: ' . $e->getMessage());
                http_response_code(500);
                echo rj(array("success" => false, "error" => "No se pudo armar el balance."));
            }
            break;

        case "mayor":
            $c = isset($_GET["codigo_cuenta"]) ? trim($_GET["codigo_cuenta"]) : '';
            if (!ctype_digit($c)) {
                http_response_code(400);
                echo rj(array("success" => false, "error" => "No se pudo identificar la cuenta."));
                break;
            }
            try {
                $m = $mod->mayor((int)$c, $desde, $hasta);
                if (isset($m["error"])) {
                    http_response_code(404);
                    echo rj(array("success" => false, "error" => $m["error"]));
                    break;
                }
                echo rj(array("success" => true, "cuenta" => $m["cuenta"],
                              "movimientos" => $m["movimientos"], "totales" => $m["totales"]));
            } catch (Exception $e) {
                error_log('[mayor] mayor: ' . $e->getMessage());
                http_response_code(500);
                echo rj(array("success" => false, "error" => "No se pudo leer el mayor."));
            }
            break;

        default:
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
