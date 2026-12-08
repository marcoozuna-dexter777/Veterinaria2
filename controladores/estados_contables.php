<?php
    /* =====================================================================
       CONTROLADOR DE LOS ESTADOS CONTABLES

       Todo de SOLO LECTURA: no hay nada que escriba, asi que no hace falta
       CSRF ni comprobar el metodo. Lo unico que se exige es la sesion.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/EstadosContables.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }

    header('Content-Type: application/json; charset=utf-8');
    $mod = new EstadosContables();

    function rj($v) {
        $j = json_encode($v);
        return $j === false
            ? json_encode(array("success" => false,
                "error" => "La respuesta tiene caracteres que no se pudieron convertir."))
            : $j;
    }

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
            /* Los dos estados y los ejercicios en un solo viaje. */
            try {
                $r = $mod->resultados($desde, $hasta);
                $b = $mod->balance($hasta);
                echo rj(array("success" => true,
                              "ejercicios"      => $mod->ejercicios(),
                              "resultados"      => $r["lineas"],
                              "res_totales"     => $r["totales"],
                              "balance"         => $b["lineas"],
                              "bal_totales"     => $b["totales"]));
            } catch (Exception $e) {
                error_log('[estados_contables] inicio: ' . $e->getMessage());
                http_response_code(500);
                echo rj(array("success" => false,
                    "error" => "No se pudieron armar los estados. "
                             . "Si todavia no corriste conexion/estados_contables.sql, es eso."));
            }
            break;

        case "estados":
            try {
                $r = $mod->resultados($desde, $hasta);
                $b = $mod->balance($hasta);
                echo rj(array("success" => true,
                              "resultados"  => $r["lineas"], "res_totales" => $r["totales"],
                              "balance"     => $b["lineas"], "bal_totales" => $b["totales"]));
            } catch (Exception $e) {
                error_log('[estados_contables] estados: ' . $e->getMessage());
                http_response_code(500);
                echo rj(array("success" => false, "error" => "No se pudieron armar los estados."));
            }
            break;

        default:
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
