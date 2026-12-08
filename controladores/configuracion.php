<?php
    /* =====================================================================
       CONTROLADOR DE CONFIGURACION

       Mismas reglas que el resto de los modulos nuevos:
         - el usuario sale de la SESION, nunca del POST;
         - lo que escribe exige POST y token CSRF;
         - un solo lugar decide si salio bien: el "success" del JSON.

       Solo Administrador: estas claves cambian como se calcula el stock, con
       que moneda se costea y que sale impreso en un certificado firmado.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/Configuracion.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $cfg = new Configuracion();

    function respuesta_json($valor) {
        $json = json_encode($valor);
        if ($json === false) {
            /* json_encode devuelve false ante un solo byte invalido, y
               entonces la respuesta sale vacia: la pantalla se queda
               esperando sin decir por que. */
            return json_encode(array("success" => false,
                "error" => "La respuesta tiene caracteres que no se pudieron convertir."));
        }
        return $json;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    if ($op === "guardar") {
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
                echo respuesta_json(array("success" => true,
                                          "claves" => $cfg->get_listado()));
            } catch (Exception $e) {
                error_log('[configuracion] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo leer la configuracion."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR VARIAS CLAVES DE UNA VEZ

           La pantalla manda el grupo entero -los seis datos de la clinica,
           por ejemplo- porque es como se completa: nadie carga el RUC y se
           va. Cada clave se guarda por separado y se contesta cuales se
           guardaron y cuales no existian, en vez de cortar en la primera.
           --------------------------------------------------------------- */
        case "guardar":

            $claves = isset($_POST["claves"]) && is_array($_POST["claves"])
                    ? $_POST["claves"] : array();

            if (count($claves) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No llego ninguna clave para guardar."));
                break;
            }

            $guardadas = array();
            $inexistentes = array();

            try {
                foreach ($claves as $clave => $valor) {
                    $clave = trim((string)$clave);
                    if ($clave === '') { continue; }

                    /* El valor se guarda como lo escribio el usuario, sin
                       recortarle nada mas que los espacios de los bordes: el
                       pie de los documentos puede tener comas y puntos, y la
                       direccion tambien. */
                    $valor = is_string($valor) ? trim($valor) : (string)$valor;

                    if ($cfg->guardar($clave, $valor) > 0) {
                        $guardadas[] = $clave;
                    } else {
                        /* O la clave no existe, o el valor ya era ese. Se
                           distingue leyendola. */
                        if ($cfg->get_valor($clave) === $valor) {
                            $guardadas[] = $clave;
                        } else {
                            $inexistentes[] = $clave;
                        }
                    }
                }
            } catch (Exception $e) {
                error_log('[configuracion] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo guardar la configuracion."));
                break;
            }

            echo respuesta_json(array(
                "success"      => count($inexistentes) === 0,
                "guardadas"    => $guardadas,
                "inexistentes" => $inexistentes,
                "error"        => count($inexistentes) === 0 ? null
                    : "Estas claves no existen en la configuracion: "
                      . implode(', ', $inexistentes)
                      . ". Una clave la crea el codigo que la lee."));
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
