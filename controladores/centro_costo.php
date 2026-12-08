<?php
    /* =====================================================================
       CONTROLADOR DE CENTROS DE COSTO

       Mismas reglas que el resto de los modulos: el usuario sale de la
       SESION y nunca del POST, lo que escribe exige POST y token CSRF, y un
       solo lugar decide si salio bien -el "success" del JSON-.
       ===================================================================== */

    require_once("../conexion/conexion.php");
    require_once("../modelos/CentroCosto.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("success" => false,
                               "error" => "Sesion expirada. Volve a iniciar sesion."));
        exit;
    }
    $codigo_usuario_sesion = (int)$_SESSION["codusu"];

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    /* Las operaciones que escriben, solo por POST y con token. Sin esto,
       "eliminar" se dispara desde cualquier lado: basta con que alguien logre
       que tu navegador pida una URL. hash_equals compara en tiempo constante. */
    if (in_array($op, array("guardar", "eliminar"), true)) {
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
                "error" => "La pagina expiro. Recargala y volve a intentar."));
            exit;
        }
    }

    /* json_encode() devuelve FALSE ante un byte que no sea UTF-8 valido, y
       los textos llegan de SQL Server en Windows-1252: un nombre con tilde
       dejaba el cuerpo VACIO y el navegador se iba por el camino de error sin
       poder decir por que. */
    if (!function_exists('respuesta_json')) {
        function respuesta_json($datos) {
            array_walk_recursive($datos, function (&$v) {
                if (is_string($v) && function_exists('mb_check_encoding')
                    && !mb_check_encoding($v, 'UTF-8')) {
                    $v = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
                }
            });
            return json_encode($datos);
        }
    }

    $cc = new CentroCosto();

    switch($op){

        case "listar":
            $datos = $cc->get_centros();
            $data  = array();

            foreach ($datos as $row) {
                $sub_array = array();
                foreach ($row as $valor) { $sub_array[] = $valor; }

                /* Primera celda: el checkbox de seleccion. Lo arma el
                   SERVIDOR y no el navegador porque DataTables mapea aaData
                   POR POSICION: una columna que el servidor no manda revienta
                   con "Requested unknown parameter". */
                $cod_sel = isset($sub_array[0])
                         ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                array_unshift($sub_array,
                    '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                $data[] = $sub_array;
            }

            /* El numero de peticion tiene que ser EL QUE MANDO EL CLIENTE.
               DataTables descarta en silencio cualquier respuesta cuyo numero
               sea menor que el que espera, y ni siquiera saca el
               "Procesando...": con un 1 fijo, la primera carga anda y todo
               ajax.reload() posterior queda colgado. */
            $draw = 1;
            if (isset($_POST["draw"]))      { $draw = intval($_POST["draw"]); }
            elseif (isset($_GET["draw"]))   { $draw = intval($_GET["draw"]); }
            elseif (isset($_POST["sEcho"])) { $draw = intval($_POST["sEcho"]); }
            elseif (isset($_GET["sEcho"]))  { $draw = intval($_GET["sEcho"]); }

            $total = count($data);

            echo respuesta_json(array(
                "draw"                 => $draw,
                "recordsTotal"         => $total,
                "recordsFiltered"      => $total,
                "sEcho"                => $draw,
                "iTotalRecords"        => $total,
                "iTotalDisplayRecords" => $total,
                "aaData"               => $data));
            break;

        case "mostrar":
            $codigo = isset($_POST["codigo_centro_costo"])
                    ? trim($_POST["codigo_centro_costo"]) : '';

            if ($codigo === '' || !ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "Codigo invalido."));
                break;
            }

            $datos = $cc->get_centro_x_id((int)$codigo);

            if (is_array($datos) && count($datos) > 0) {
                /* La fila pasa TAL CUAL a la respuesta. Armarla nombrando
                   campo por campo obliga a acordarse de tocar este archivo
                   cada vez que el procedimiento devuelve una columna nueva, y
                   la pestana Auditoria se llena sola justamente porque esto
                   no filtra nada. */
                echo respuesta_json($datos[0]);
            } else {
                echo respuesta_json(array("error" => "Ese centro de costo no existe."));
            }

            /* SIN header('Content-Type: application/json') a proposito: el
               editar() de estos modulos hace JSON.parse(data) a mano, y si la
               respuesta viene marcada como JSON jQuery la parsea sola, el
               JSON.parse() de un objeto lanza, y el modal se abre con todos
               los campos vacios -codigo incluido-. Con el codigo vacio, al
               guardar el procedimiento entiende "alta" y crea un duplicado. */
            break;

        case "guardar":
            $codigo      = isset($_POST["codigo_centro_costo"]) ? trim($_POST["codigo_centro_costo"]) : '';
            $nombre      = isset($_POST["nombre_centro_costo"]) ? trim($_POST["nombre_centro_costo"]) : '';
            $descripcion = isset($_POST["descripcion"])         ? trim($_POST["descripcion"]) : '';
            $codesta     = isset($_POST["codesta"])             ? trim($_POST["codesta"]) : '';

            if ($nombre === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El centro de costo necesita un nombre."));
                break;
            }
            if (mb_strlen($nombre) > 100) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El nombre no puede pasar de 100 caracteres."));
                break;
            }
            if (mb_strlen($descripcion) > 255) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La descripcion no puede pasar de 255 caracteres."));
                break;
            }

            try {
                $nuevo = $cc->guardar($codigo_usuario_sesion, $codigo,
                                      $nombre, $descripcion, $codesta);

                /* Red de seguridad: si el procedimiento no devolvio codigo,
                   no hay prueba de que la fila exista. Decir "guardado" ahi es
                   lo que hizo perder una tarde en Productos. */
                if ($nuevo === null) {
                    http_response_code(500);
                    echo respuesta_json(array("success" => false,
                        "error" => "El servidor no confirmo el guardado. "
                                 . "Revisa la grilla antes de volver a intentar."));
                    break;
                }

                echo respuesta_json(array("success" => true,
                                          "codigo_centro_costo" => $nuevo));

            } catch (Exception $e) {
                $msg = $e->getMessage();
                error_log('[centro_costo] guardar: ' . $msg);

                /* Los RAISERROR del procedimiento estan escritos para leerse.
                   Se dejan pasar; cualquier otra cosa se reemplaza por un
                   texto generico, porque un error de motor le cuenta al que lo
                   lea como esta hecha la base. */
                $para_el_usuario = 'No se pudo guardar. No se registro ningun cambio.';
                foreach (array('necesita un nombre', 'Ya hay un centro', 'no existe') as $pedazo) {
                    if (stripos($msg, $pedazo) !== false) {
                        $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                        if (trim($limpio) !== '') { $para_el_usuario = trim($limpio); }
                        break;
                    }
                }
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => $para_el_usuario));
            }
            break;

        case "eliminar":
            $codigo = isset($_POST["codigo_centro_costo"]) ? trim($_POST["codigo_centro_costo"]) : '';

            if ($codigo === '' || !ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Codigo invalido."));
                break;
            }

            try {
                $cc->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));

            } catch (Exception $e) {
                $msg = $e->getMessage();
                error_log('[centro_costo] eliminar ' . $codigo . ': ' . $msg);

                $para_el_usuario = 'No se pudo eliminar. No se registro ningun cambio.';
                foreach (array('no existe', 'ya estaba dado de baja') as $pedazo) {
                    if (stripos($msg, $pedazo) !== false) {
                        $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                        if (trim($limpio) !== '') { $para_el_usuario = trim($limpio); }
                        break;
                    }
                }
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => $para_el_usuario));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("success" => false, "error" => "Operacion desconocida."));
            break;
    }
?>
