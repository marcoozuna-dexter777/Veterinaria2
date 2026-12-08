<?php
    /* =====================================================================
       CONTROLADOR DE MOTIVOS DE AJUSTE

       Mismas reglas que el resto de los modulos nuevos: el usuario sale de
       la SESION, lo que escribe exige POST y token CSRF, y un solo lugar
       decide si salio bien -el "success" del JSON-.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/MotivosAjuste.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }

    $mot = new MotivosAjuste();

    function respuesta_json($valor) {
        $json = json_encode($valor);
        if ($json === false) {
            return json_encode(array("success" => false,
                "error" => "La respuesta tiene caracteres que no se pudieron convertir."));
        }
        return $json;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';
    $operacionesQueEscriben = array("guardar", "eliminar", "reactivar");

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
                echo respuesta_json(array("success" => true,
                                          "motivos" => $mot->get_listado()));
            } catch (Exception $e) {
                error_log('[motivos_ajuste] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer los motivos."));
            }
            break;

        case "guardar":

            $codigo      = isset($_POST["codigo_motivo"]) ? trim($_POST["codigo_motivo"]) : '';
            $nombre      = isset($_POST["nombre_motivo"]) ? trim($_POST["nombre_motivo"]) : '';
            $tipo        = isset($_POST["tipo"]) ? strtoupper(trim($_POST["tipo"])) : '';
            $descripcion = isset($_POST["descripcion"]) ? trim($_POST["descripcion"]) : '';

            if ($nombre === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El motivo necesita un nombre."));
                break;
            }

            if (strlen($nombre) > 50) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El nombre no puede pasar de 50 caracteres."));
                break;
            }

            /* El CHECK de la tabla solo admite estos tres. Se comprueba aca
               para dar un mensaje claro en vez de un error del motor. */
            if (!in_array($tipo, array('SALIDA', 'ENTRADA', 'AMBOS'), true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El tipo tiene que ser SALIDA, ENTRADA o AMBOS."));
                break;
            }

            if (strlen($descripcion) > 255) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La descripcion no puede pasar de 255 caracteres."));
                break;
            }

            try {
                /* El nombre es UNIQUE en la tabla. Se avisa antes de que
                   salte el indice, para que el mensaje diga que pasa. */
                $repetido = $mot->existe_nombre($nombre,
                    ($codigo === '' ? 0 : (int)$codigo));

                if ($repetido !== null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false,
                        "error" => "Ya hay un motivo con ese nombre (codigo "
                                 . $repetido . ")."));
                    break;
                }

                $r = $mot->guardar($codigo, $nombre, $tipo, $descripcion);

                echo respuesta_json(array(
                    "success"       => true,
                    "era_alta"      => $r["era_alta"],
                    "codigo_motivo" => $r["codigo_motivo"]));

            } catch (Exception $e) {
                error_log('[motivos_ajuste] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo guardar el motivo. No se guardo nada."));
            }
            break;

        case "eliminar":
        case "reactivar":

            $codigo = isset($_POST["codigo_motivo"]) ? trim($_POST["codigo_motivo"]) : '';

            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar el motivo."));
                break;
            }

            try {
                $filas = ($op === "eliminar")
                       ? $mot->dar_de_baja((int)$codigo)
                       : $mot->reactivar((int)$codigo);

                if ($filas === 0) {
                    echo respuesta_json(array("success" => false,
                        "error" => $op === "eliminar"
                            ? "Ese motivo no existe o ya estaba dado de baja."
                            : "Ese motivo no existe o ya estaba activo."));
                    break;
                }

                echo respuesta_json(array("success" => true));

            } catch (Exception $e) {
                error_log('[motivos_ajuste] ' . $op . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo cambiar el motivo."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
