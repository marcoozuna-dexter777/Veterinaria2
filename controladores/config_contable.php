<?php
    /* =====================================================================
       CONTROLADOR DE LAS CORRESPONDENCIAS CONTABLES

       Mismas reglas que los demas modulos nuevos: el usuario sale de la
       SESION, lo que escribe exige POST y token CSRF, y un solo lugar
       decide si salio bien.

       Los THROW del procedimiento (52010 en adelante) estan escritos en
       castellano para que los lea una persona, asi que se muestran tal
       cual. El error crudo del motor va al log y no a la pantalla.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/ConfigContable.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }

    $cfg    = new ConfigContable();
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

       El numero del THROW (52010 en adelante) NO VIAJA en getMessage(): ahi solo va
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
        if ($num < 52000 || $num > 52999) { return null; }

        $texto = isset($e->errorInfo[2]) ? $e->errorInfo[2] : $e->getMessage();
        /* El driver antepone "[Microsoft][ODBC Driver 17...][SQL Server]".
           Lo util empieza despues del ultimo corchete. */
        $p = strrpos($texto, ']');
        $texto = $p === false ? trim($texto) : trim(substr($texto, $p + 1));

        return $texto !== '' ? $texto : null;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';
    $operacionesQueEscriben = array("guardar", "confirmar_todo");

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
            try {
                $todo   = $cfg->get_todo();
                $estado = $cfg->get_estado();
                echo respuesta_json(array(
                    "success"  => true,
                    "sistema"  => $todo["sistema"],
                    "catalogo" => $todo["catalogo"],
                    "cuentas"  => $todo["cuentas"],
                    "estado"   => $estado["items"],
                    "resumen"  => $estado["resumen"]));
            } catch (Exception $e) {
                error_log('[config_contable] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer las correspondencias. "
                             . "Si todavia no corriste conexion/config_contable.sql, es eso."));
            }
            break;

        case "guardar":
            $tipo          = isset($_POST["tipo"])          ? strtoupper(trim($_POST["tipo"])) : '';
            $clave         = isset($_POST["clave"])         ? trim($_POST["clave"])         : '';
            $codigo_mapeo  = isset($_POST["codigo_mapeo"])  ? trim($_POST["codigo_mapeo"])  : '';
            $codigo_cuenta = isset($_POST["codigo_cuenta"]) ? trim($_POST["codigo_cuenta"]) : '';

            if (!in_array($tipo, array('SISTEMA','CATALOGO'), true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar que correspondencia se esta guardando."));
                break;
            }
            if ($tipo === 'SISTEMA' && $clave === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Falta la clave."));
                break;
            }
            if ($tipo === 'CATALOGO' && !ctype_digit($codigo_mapeo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar la fila."));
                break;
            }

            try {
                $filas = $cfg->guardar($tipo, $clave, $codigo_mapeo, $codigo_cuenta, $codusu);
                if ($filas === 0) {
                    echo respuesta_json(array("success" => false,
                        "error" => "No se encontro esa correspondencia."));
                    break;
                }
                /* Se devuelve el resumen al toque: el cartel de "que falta"
                   tiene que cambiar en el momento, no en la proxima carga. */
                echo respuesta_json(array("success" => true,
                                          "resumen" => $cfg->get_estado()["resumen"]));
            } catch (Exception $e) {
                $propio = mensaje_de($e);
                if ($propio !== null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => $propio));
                    break;
                }
                error_log('[config_contable] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo guardar. No se cambio nada."));
            }
            break;

        case "confirmar_todo":
            try {
                $filas = $cfg->confirmar_todo($codusu);
                echo respuesta_json(array("success" => true, "filas" => $filas,
                                          "resumen" => $cfg->get_estado()["resumen"]));
            } catch (Exception $e) {
                error_log('[config_contable] confirmar_todo: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo confirmar."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
