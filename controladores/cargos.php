<?php
    /* =====================================================================
       CONTROLADOR DE CARGOS

       Mismos controles que empleados.php y centro_costo.php:

       - el usuario que hace la operacion sale de la SESION, nunca del POST.
         Los modulos viejos mandaban un campo oculto con el codigo de usuario,
         o sea que cualquiera podia cambiarlo desde el navegador y guardar en
         nombre de otro;
       - las operaciones que escriben exigen POST y token CSRF;
       - todo endpoint responde SIEMPRE un JSON con "success" explicito.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Cargos.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $car = new Cargos();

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

    /* Los procedimientos levantan sus errores de negocio con RAISERROR y un
       texto escrito para leerse ("Ya existe un cargo con ese nombre"). Esos
       pasan tal cual al usuario.

       Cualquier otro error -un timeout, una clave foranea, un nombre de
       columna- se cambia por uno generico: el texto crudo del motor le cuenta
       al que lo lea como esta hecha la base. El detalle va al log.

       RAISERROR con severidad 16 llega como error nativo 50000; THROW 50001
       llega como 50001. Se aceptan los dos porque el sistema usa los dos. */
    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;

        if ($nativo === 50000 || $nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "eliminar");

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

        /* ---------------------------------------------------------------
           LISTADO para DataTables
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');

            $data = array();
            try {
                foreach ($car->get_cargos() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* Primera celda: el checkbox de seleccion. Lo arma el
                       SERVIDOR y no el navegador. Listar.js le pone la clase
                       y el ancho a esa columna, pero LA CELDA tiene que venir
                       en los datos, porque DataTables mapea aaData POR
                       POSICION.

                       Sin esta linea el <th> del checkbox existe y cada fila
                       trae una celda menos, y la grilla avisa "Requested
                       unknown parameter". Lo peor es que igual dibuja las
                       filas, asi que a simple vista parece que anda. */
                    $cod_sel = isset($sub_array[0])
                             ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[cargos] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de cargos."));
                break;
            }

            /* El MISMO draw que mando el cliente: DataTables descarta en
               silencio una respuesta con draw menor al que espera, y ni
               siquiera saca el "Procesando...". */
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
           ABRIR UN CARGO
           --------------------------------------------------------------- */
        case "mostrar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codcar"]) ? trim($_REQUEST["codcar"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar el cargo."));
                break;
            }

            try {
                $c = $car->get_cargo_x_id((int)$codigo);
                if ($c === null) {
                    echo respuesta_json(array("error" => "No se encontro el cargo."));
                    break;
                }
                echo respuesta_json($c);
            } catch (Exception $e) {
                error_log('[cargos] mostrar: ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudo abrir el cargo."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR
           --------------------------------------------------------------- */
        case "guardar":
            /* Vacio = alta. Se distingue aca y no en el procedimiento para
               que el modelo pueda mandar NULL de verdad y no un cero, que la
               base interpretaria como "el cargo numero 0". */
            $codcar_txt = isset($_POST["codcar"]) ? trim($_POST["codcar"]) : '';
            $codcar = ($codcar_txt !== '' && ctype_digit($codcar_txt)) ? (int)$codcar_txt : null;

            $nomcar = isset($_POST["nomcar"]) ? trim($_POST["nomcar"]) : '';

            if ($nomcar === '') {
                echo respuesta_json(array("success" => false,
                    "error" => "El nombre del cargo no puede quedar vacio."));
                break;
            }

            try {
                $r = $car->guardar($codigo_usuario_sesion, $codcar, $nomcar);
                echo respuesta_json(array("success" => true, "cargo" => $r));
            } catch (PDOException $e) {
                error_log('[cargos] guardar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el cargo.")));
            }
            break;

        /* ---------------------------------------------------------------
           DAR DE BAJA
           --------------------------------------------------------------- */
        case "eliminar":
            $codigo = isset($_POST["codcar"]) ? trim($_POST["codcar"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo identificar el cargo."));
                break;
            }

            try {
                $car->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (PDOException $e) {
                error_log('[cargos] eliminar: ' . $e->getMessage());
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo dar de baja el cargo.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
