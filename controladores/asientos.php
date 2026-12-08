<?php
    /* =====================================================================
       CONTROLADOR DEL LIBRO DIARIO

       No hay operacion "editar" ni "eliminar" a proposito: un asiento no se
       edita ni se borra (Ley 1034/83, art. 77). Para corregir se usa
       "anular", que crea el asiento contrario.

       Los THROW del procedimiento (53010 en adelante) estan escritos en
       castellano para que los lea una persona y se muestran tal cual.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/Asientos.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }

    $mod    = new Asientos();
    $codusu = (int)$_SESSION["codusu"];

    function respuesta_json($valor) {
        $json = json_encode($valor);
        if ($json === false) {
            return json_encode(array("success" => false,
                "error" => "La respuesta tiene caracteres que no se pudieron convertir."));
        }
        return $json;
    }

    /* COMO SE RECONOCE UN THROW PROPIO.

       El numero del THROW (53010 en adelante) NO VIAJA en getMessage(): ahi solo va
       el SQLSTATE y el texto. Tampoco en getCode(), que devuelve el
       SQLSTATE ('42000'). El numero esta en errorInfo[1], y el texto limpio
       en errorInfo[2].

       La primera version de esto buscaba el numero con una expresion
       regular sobre getMessage() y NUNCA daba verdadero, asi que todos los
       mensajes escritos en castellano quedaban tapados por un "no se pudo
       guardar" generico. Medido: un asiento descuadrado contestaba "No se
       pudo grabar el asiento" en vez de "El asiento no cuadra".

       Fuera de ese rango es un error del motor -una clave repetida, una
       conversion- y ese no se le muestra al usuario: va al log. */
    function mensaje_de($e) {
        if (!($e instanceof PDOException) || !isset($e->errorInfo[1])) { return null; }

        $num = (int)$e->errorInfo[1];
        if ($num < 53000 || $num > 53999) { return null; }

        $texto = isset($e->errorInfo[2]) ? $e->errorInfo[2] : $e->getMessage();
        /* El driver antepone "[Microsoft][ODBC Driver 17...][SQL Server]".
           Lo util empieza despues del ultimo corchete. */
        $p = strrpos($texto, ']');
        $texto = $p === false ? trim($texto) : trim(substr($texto, $p + 1));

        return $texto !== '' ? $texto : null;
    }

    /* aaaa-mm-dd es ANSI y no depende del idioma del servidor. */
    function fecha_valida($f) {
        if ($f === '') { return true; }
        if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $f)) { return false; }
        $p = explode('-', $f);
        return checkdate((int)$p[1], (int)$p[2], (int)$p[0]);
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';
    $operacionesQueEscriben = array("guardar", "anular", "guardar_ejercicio", "generar");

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
            $desde = isset($_GET["desde"]) ? trim($_GET["desde"]) : '';
            $hasta = isset($_GET["hasta"]) ? trim($_GET["hasta"]) : '';
            $tipo  = isset($_GET["tipo"])  ? trim($_GET["tipo"])  : '';
            $ver   = isset($_GET["ver_anulados"]) ? trim($_GET["ver_anulados"]) : 'SI';
            $texto = isset($_GET["texto"]) ? trim($_GET["texto"]) : '';

            if (!fecha_valida($desde) || !fecha_valida($hasta)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Fecha invalida."));
                break;
            }
            try {
                $ctrl = $mod->control(null);
                echo respuesta_json(array(
                    "success"    => true,
                    "asientos"   => $mod->get_asientos($desde, $hasta, $tipo, $ver, $texto),
                    "ejercicios" => $mod->get_ejercicios(),
                    "cuentas"    => $mod->get_cuentas(),
                    "problemas"  => $ctrl["problemas"],
                    "resumen"    => $ctrl["resumen"]));
            } catch (Exception $e) {
                error_log('[asientos] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer el libro diario. "
                             . "Si todavia no corriste conexion/asientos.sql, es eso."));
            }
            break;

        case "ver":
            header('Content-Type: application/json; charset=utf-8');
            $c = isset($_GET["codigo_asiento"]) ? trim($_GET["codigo_asiento"]) : '';
            if (!ctype_digit($c)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "No se pudo identificar el asiento."));
                break;
            }
            try {
                $a = $mod->get_asiento((int)$c);
                if (!$a["cabecera"]) {
                    http_response_code(404);
                    echo respuesta_json(array("success" => false, "error" => "Ese asiento no existe."));
                    break;
                }
                echo respuesta_json(array("success" => true,
                                          "cabecera" => $a["cabecera"], "detalle" => $a["detalle"]));
            } catch (Exception $e) {
                error_log('[asientos] ver: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer el asiento."));
            }
            break;

        case "guardar":
            $fecha    = isset($_POST["fecha"])    ? trim($_POST["fecha"])    : '';
            $concepto = isset($_POST["concepto"]) ? trim($_POST["concepto"]) : '';
            $crudo    = isset($_POST["detalle"])  ? $_POST["detalle"]        : '';

            if (!fecha_valida($fecha) || $fecha === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "La fecha no es valida."));
                break;
            }
            if ($concepto === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "El asiento necesita un concepto."));
                break;
            }

            $lineas = json_decode($crudo, true);
            if (!is_array($lineas) || count($lineas) < 2) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Un asiento necesita por lo menos dos lineas."));
                break;
            }

            /* Se rearma linea por linea en vez de reenviar lo que mando el
               navegador: asi el JSON que llega al procedimiento tiene
               exactamente las claves esperadas y nada mas. */
            $limpias = array();
            foreach ($lineas as $l) {
                if (!isset($l["cuenta"]) || !ctype_digit((string)$l["cuenta"])) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false,
                        "error" => "Hay una linea sin cuenta elegida."));
                    exit;
                }
                $limpias[] = array(
                    "cuenta"   => (int)$l["cuenta"],
                    "debe"     => isset($l["debe"])  ? round((float)$l["debe"], 4)  : 0,
                    "haber"    => isset($l["haber"]) ? round((float)$l["haber"], 4) : 0,
                    "concepto" => isset($l["concepto"]) ? mb_substr(trim($l["concepto"]), 0, 255) : null);
            }

            try {
                $r = $mod->guardar($fecha, 'DIARIO', $concepto, $limpias, null, null, $codusu);
                echo respuesta_json(array("success" => true,
                    "codigo_asiento" => isset($r["codigo_asiento"]) ? (int)$r["codigo_asiento"] : null,
                    "numero"         => isset($r["numero"]) ? (int)$r["numero"] : null));
            } catch (Exception $e) {
                $propio = mensaje_de($e);
                if ($propio !== null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => $propio));
                    break;
                }
                error_log('[asientos] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo grabar el asiento. No se grabo nada."));
            }
            break;

        case "anular":
            $c      = isset($_POST["codigo_asiento"]) ? trim($_POST["codigo_asiento"]) : '';
            $fecha  = isset($_POST["fecha"])  ? trim($_POST["fecha"])  : '';
            $motivo = isset($_POST["motivo"]) ? trim($_POST["motivo"]) : '';

            if (!ctype_digit($c)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "No se pudo identificar el asiento."));
                break;
            }
            if (!fecha_valida($fecha)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "La fecha no es valida."));
                break;
            }
            try {
                $r = $mod->anular((int)$c, $fecha, mb_substr($motivo, 0, 200), $codusu);
                echo respuesta_json(array("success" => true,
                    "numero" => isset($r["numero"]) ? (int)$r["numero"] : null));
            } catch (Exception $e) {
                $propio = mensaje_de($e);
                if ($propio !== null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => $propio));
                    break;
                }
                error_log('[asientos] anular: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo anular. No se cambio nada."));
            }
            break;

        case "guardar_ejercicio":
            $cod    = isset($_POST["codigo_ejercicio"]) ? trim($_POST["codigo_ejercicio"]) : '';
            $nombre = isset($_POST["nombre"])    ? trim($_POST["nombre"])    : '';
            $desde  = isset($_POST["desde"])     ? trim($_POST["desde"])     : '';
            $hasta  = isset($_POST["hasta"])     ? trim($_POST["hasta"])     : '';
            $bloq   = isset($_POST["bloqueado"]) ? trim($_POST["bloqueado"]) : '';

            if ($nombre === '' || !fecha_valida($desde) || $desde === ''
                || !fecha_valida($hasta) || $hasta === '' || !fecha_valida($bloq)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Faltan datos o alguna fecha no es valida."));
                break;
            }
            try {
                $r = $mod->guardar_ejercicio($cod, mb_substr($nombre, 0, 40), $desde, $hasta, $bloq, $codusu);
                echo respuesta_json(array("success" => true,
                    "codigo_ejercicio" => isset($r["codigo_ejercicio"]) ? (int)$r["codigo_ejercicio"] : null));
            } catch (Exception $e) {
                $propio = mensaje_de($e);
                if ($propio !== null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => $propio));
                    break;
                }
                error_log('[asientos] guardar_ejercicio: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo guardar el ejercicio."));
            }
            break;

        case "pendientes":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true,
                    "pendientes" => $mod->pendientes(
                        isset($_GET["desde"]) ? trim($_GET["desde"]) : '',
                        isset($_GET["hasta"]) ? trim($_GET["hasta"]) : '')));
            } catch (Exception $e) {
                error_log('[asientos] pendientes: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer que falta asentar. "
                             . "Si todavia no corriste conexion/asientos_automaticos.sql, es eso."));
            }
            break;

        case "generar":
            /* SIMULAR ES LO PREDETERMINADO. Generar de verdad exige mandar
               simular=0 expresamente: una pantalla que genera asientos por
               un clic de mas no se puede deshacer con un ctrl+Z, hay que
               revertir uno por uno. */
            $simular = !(isset($_POST["simular"]) && $_POST["simular"] === '0');
            $desde   = isset($_POST["desde"]) ? trim($_POST["desde"]) : '';
            $hasta   = isset($_POST["hasta"]) ? trim($_POST["hasta"]) : '';

            if (!fecha_valida($desde) || !fecha_valida($hasta)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Fecha invalida."));
                break;
            }
            try {
                $r = $mod->generar($desde, $hasta, $simular, $codusu);
                echo respuesta_json(array("success" => true, "simulacion" => $simular,
                                          "lineas" => $r["lineas"], "resumen" => $r["resumen"]));
            } catch (Exception $e) {
                $propio = mensaje_de($e);
                if ($propio !== null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => $propio));
                    break;
                }
                error_log('[asientos] generar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo generar. Mira el log del servidor."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
