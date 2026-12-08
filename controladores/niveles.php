<?php
    /* =====================================================================
       CONTROLADOR DE NIVELES DE APROBACION

       Mismos controles que el resto: el usuario sale de la SESION, las
       escrituras exigen POST y token CSRF, y todo endpoint responde JSON con
       "success" explicito.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Niveles.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $niv = new Niveles();

    function utf8_profundo($valor) {
        if (is_array($valor)) {
            $salida = array();
            foreach ($valor as $clave => $item) { $salida[$clave] = utf8_profundo($item); }
            return $salida;
        }
        if (is_string($valor) && $valor !== '') {
            if (function_exists('mb_check_encoding') && !mb_check_encoding($valor, 'UTF-8')) {
                return mb_convert_encoding($valor, 'UTF-8', 'Windows-1252, ISO-8859-1');
            }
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

    /* Los mensajes de los RAISERROR estan escritos para leerse -"Ya hay un
       nivel 2 activo", "Hay solicitudes esperando en ese nivel"-, asi que se
       dejan pasar. Cualquier otro error se cambia por un texto generico: el
       error crudo del motor cuenta como esta hecha la base. */
    function mensaje_de_sql($e, $porDefecto) {
        $msg = $e->getMessage();
        $conocidos = array('No tienes permiso', 'no existe', 'Ya hay un nivel',
                           'Hay solicitudes esperando', 'mayor que cero', 'ya estaba dado de baja');

        foreach ($conocidos as $pedazo) {
            if (stripos($msg, $pedazo) !== false) {
                $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
            }
        }
        return $porDefecto;
    }

    $operacionesQueEscriben = array("guardar", "eliminar");

    if (in_array($_GET["op"], $operacionesQueEscriben, true)) {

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

    switch($_GET["op"]){

        case "listar":
            header('Content-Type: application/json; charset=utf-8');

            $data = array();
            foreach ($niv->get_niveles() as $row) {
                $sub_array = array();
                foreach ($row as $valor) { $sub_array[] = $valor; }

                /* La celda del checkbox la manda el servidor: DataTables mapea
                   aaData POR POSICION y una columna de menos revienta la
                   grilla con "Requested unknown parameter". */
                $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                array_unshift($sub_array,
                    '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                $data[] = $sub_array;
            }

            $draw = 1;
            if (isset($_POST["draw"]))      { $draw = intval($_POST["draw"]); }
            elseif (isset($_GET["draw"]))   { $draw = intval($_GET["draw"]); }
            elseif (isset($_POST["sEcho"])) { $draw = intval($_POST["sEcho"]); }
            elseif (isset($_GET["sEcho"]))  { $draw = intval($_GET["sEcho"]); }

            $total = count($data);

            echo respuesta_json(array(
                "draw" => $draw, "recordsTotal" => $total, "recordsFiltered" => $total,
                "sEcho" => $draw, "iTotalRecords" => $total, "iTotalDisplayRecords" => $total,
                "aaData" => $data));
            break;

        /* Abrir un nivel. Llega el NIVEL (la posicion), que es lo que lleva
           el enlace de la grilla, no el codigo interno. */
        case "buscar_2":
            header('Content-Type: application/json; charset=utf-8');

            $nivel = isset($_POST["nivel"]) ? trim($_POST["nivel"]) : '';

            if ($nivel === '' || !is_numeric($nivel)) {
                echo respuesta_json(array("error" => "No se pudo identificar el nivel.",
                                          "detalle" => "nivel invalido: '" . $nivel . "'"));
                break;
            }

            try {
                $encontrado = null;
                foreach ($niv->get_vigentes() as $n) {
                    if ((int)$n["nivel"] === (int)$nivel) { $encontrado = $n; break; }
                }
            } catch (Exception $e) {
                echo respuesta_json(array("error" => "No se pudieron leer los niveles.",
                                          "detalle" => $e->getMessage()));
                break;
            }

            if (!$encontrado) {
                echo respuesta_json(array("error" => "Ese nivel ya no esta vigente."));
                break;
            }

            echo respuesta_json($encontrado);
            break;

        case "guardar":

            $nivel    = isset($_POST["nivel"])    ? trim($_POST["nivel"])    : '';
            $nomnivel = isset($_POST["nomnivel"]) ? trim($_POST["nomnivel"]) : '';
            $codrol   = isset($_POST["codrol"])   ? trim($_POST["codrol"])   : '';

            $faltantes = array();
            if ($nivel === '')    { $faltantes[] = "Nivel"; }
            if ($nomnivel === '') { $faltantes[] = "Nombre"; }
            if ($codrol === '')   { $faltantes[] = "Rol que aprueba"; }

            if ($faltantes) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Faltan datos obligatorios: " . implode(", ", $faltantes)));
                break;
            }

            if (!is_numeric($nivel) || (int)$nivel <= 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El nivel tiene que ser un numero mayor que cero."));
                break;
            }

            $codigo_nivel = isset($_POST["codigo_nivel"]) && trim($_POST["codigo_nivel"]) !== ''
                ? (int)trim($_POST["codigo_nivel"]) : null;

            /* El suplente es OPCIONAL: "Sin suplente" llega como cadena
               vacia y tiene que viajar como NULL, no como 0. Un 0 romperia
               la clave foranea contra Usuarios y el error hablaria de una
               restriccion, no de un combo vacio. */
            $codusu_suplente = isset($_POST["codusu_suplente"]) && trim($_POST["codusu_suplente"]) !== ''
                ? (int)trim($_POST["codusu_suplente"]) : null;

            try {
                $r = $niv->insert_nivel($codigo_usuario_sesion, $codigo_nivel, (int)$nivel, $nomnivel, (int)$codrol,
                                        $codusu_suplente);

                $CodigoNivel = is_array($r) && isset($r["CodigoNivel"]) ? $r["CodigoNivel"] : null;

                if ($CodigoNivel === null || $CodigoNivel === '') {
                    http_response_code(500);
                    echo respuesta_json(array("success" => false,
                        "error" => "No se pudo guardar el nivel. No se registro ningun cambio."));
                    break;
                }

                echo respuesta_json(array("success" => true, "CodigoNivel" => $CodigoNivel));

            } catch (Exception $e) {
                error_log('[niveles] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_sql($e, "No se pudo guardar el nivel.")));
            }
            break;

        case "eliminar":

            $codigo = isset($_POST["codigo_nivel"]) ? trim($_POST["codigo_nivel"]) : '';

            if ($codigo === '' || !is_numeric($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Codigo de nivel invalido."));
                break;
            }

            try {
                $niv->eliminar_nivel($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));

            } catch (Exception $e) {
                error_log('[niveles] eliminar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_sql($e, "No se pudo eliminar el nivel.")));
            }
            break;
    }
?>
