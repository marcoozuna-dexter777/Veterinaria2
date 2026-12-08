<?php
    /* =====================================================================
       CONTROLADOR DE MASCOTAS

       Mismos controles que controladores/clientes.php: usuario desde la
       sesion, POST + CSRF para lo que escribe, JSON siempre.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Mascotas.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $mas = new Mascotas();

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

    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;

        if ($nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    function entero_o_null($v) {
        $v = trim((string)$v);
        return ($v !== '' && ctype_digit($v) && (int)$v > 0) ? (int)$v : null;
    }

    /* Fecha 'aaaa-mm-dd' de verdad, o null. Sin esto cualquier texto llega
       al procedimiento y SQL Server lo convierte en 1900-01-01. */
    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 1950) { return null; }
        return $v;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "eliminar", "guardar_raza");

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
                foreach ($mas->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[mascotas] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de mascotas."));
                break;
            }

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
           ABRIR UNA MASCOTA
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_REQUEST["codmasc"]) ? trim($_REQUEST["codmasc"]) : '';
            if (!ctype_digit($codigo)) {
                echo respuesta_json(array("error" => "No se pudo identificar la mascota."));
                break;
            }

            try {
                $m = $mas->get_x_id((int)$codigo);
                if ($m === null) {
                    echo respuesta_json(array("error" => "No se encontro la mascota."));
                    break;
                }
                $m["dado_de_baja"] = !empty($m["fecha_baja"]);
                /* Las razas de SU especie viajan con la mascota: sin esto el
                   combo de raza queda vacio al abrir y parece que se perdio
                   el dato. */
                $m["razas"] = $m["codigo_especie"] === null
                    ? array() : $mas->get_razas((int)$m["codigo_especie"]);
                echo respuesta_json($m);
            } catch (Exception $e) {
                error_log('[mascotas] buscar ' . $codigo . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos de la mascota."));
            }
            break;

        /* ---------------------------------------------------------------
           LAS RAZAS DE UNA ESPECIE (segundo combo)
           --------------------------------------------------------------- */
        case "razas":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $e = entero_o_null(isset($_REQUEST["codigo_especie"]) ? $_REQUEST["codigo_especie"] : '');
                echo respuesta_json(array("success" => true, "razas" => $mas->get_razas($e)));
            } catch (Exception $e) {
                error_log('[mascotas] razas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las razas."));
            }
            break;

        /* ---------------------------------------------------------------
           ALTA RAPIDA DE UNA RAZA desde el propio formulario
           --------------------------------------------------------------- */
        case "guardar_raza":
            $esp    = entero_o_null(isset($_POST["codigo_especie"]) ? $_POST["codigo_especie"] : '');
            $nombre = isset($_POST["nombre_raza"]) ? substr(trim($_POST["nombre_raza"]), 0, 60) : '';

            if ($esp === null || $nombre === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Para agregar una raza hace falta la especie y el nombre."));
                break;
            }

            /* Se guarda en mayusculas, igual que el catalogo de arranque y
               que la migracion: si no, "Labrador" y "LABRADOR" conviven como
               dos razas distintas y vuelve el problema del texto libre. */
            $nombre = function_exists('mb_strtoupper')
                ? mb_strtoupper($nombre, 'UTF-8') : strtoupper($nombre);

            try {
                $r = $mas->guardar_raza($codigo_usuario_sesion, $esp, $nombre);
                echo respuesta_json(array(
                    "success"     => true,
                    "codigo_raza" => is_array($r) && isset($r["codigo_raza"]) ? (int)$r["codigo_raza"] : null,
                    "nombre_raza" => is_array($r) && isset($r["nombre_raza"]) ? $r["nombre_raza"] : $nombre
                ));
            } catch (Exception $e) {
                error_log('[mascotas] guardar_raza: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo agregar la raza.")));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR (alta y edicion)
           --------------------------------------------------------------- */
        case "guardar":

            $codmasc = isset($_POST["codmasc"]) ? trim($_POST["codmasc"]) : '';
            $nommasc = isset($_POST["nommasc"]) ? substr(trim($_POST["nommasc"]), 0, 100) : '';
            $codclie = entero_o_null(isset($_POST["codclie"]) ? $_POST["codclie"] : '');
            $esp     = entero_o_null(isset($_POST["codigo_especie"]) ? $_POST["codigo_especie"] : '');

            $faltan = array();
            if ($nommasc === '')   { $faltan[] = "Nombre"; }
            if ($codclie === null) { $faltan[] = "Dueño"; }
            if ($esp     === null) { $faltan[] = "Especie"; }

            if (count($faltan) > 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Faltan datos obligatorios: " . implode(", ", $faltan)));
                break;
            }

            $sexo = isset($_POST["sexo"]) ? strtoupper(trim($_POST["sexo"])) : '';
            if ($sexo !== '' && $sexo !== 'M' && $sexo !== 'H') { $sexo = ''; }

            /* El peso llega como lo escribio el usuario: puede venir con
               coma decimal. Se normaliza a punto y lo que no es numero NO se
               arregla en silencio, se rechaza. */
            $peso = isset($_POST["peso_actual"]) ? trim(str_replace(',', '.', $_POST["peso_actual"])) : '';
            if ($peso !== '' && (!is_numeric($peso) || (float)$peso <= 0)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "El peso tiene que ser un número mayor que cero, o quedar vacío."));
                break;
            }

            $fallecida = (isset($_POST["fallecida"]) && $_POST["fallecida"] === '1');

            try {
                $r = $mas->guardar($codigo_usuario_sesion,
                        ctype_digit($codmasc) && (int)$codmasc > 0 ? (int)$codmasc : null,
                        $codclie, $nommasc, $esp,
                        entero_o_null(isset($_POST["codigo_raza"]) ? $_POST["codigo_raza"] : ''),
                        $sexo,
                        (isset($_POST["castrado"]) && $_POST["castrado"] === '1'),
                        isset($_POST["color"]) ? substr(trim($_POST["color"]), 0, 50) : '',
                        $peso === '' ? null : $peso,
                        isset($_POST["microchip"]) ? substr(trim($_POST["microchip"]), 0, 30) : '',
                        fecha_o_null(isset($_POST["FechaNacimiento"]) ? $_POST["FechaNacimiento"] : ''),
                        $fallecida,
                        fecha_o_null(isset($_POST["fecha_fallecimiento"]) ? $_POST["fecha_fallecimiento"] : ''),
                        isset($_POST["observacion"]) ? substr(trim($_POST["observacion"]), 0, 500) : '');

                echo respuesta_json(array(
                    "success"  => true,
                    "codmasc"  => is_array($r) && isset($r["codmasc"]) ? (int)$r["codmasc"] : null,
                    "nommasc"  => is_array($r) && isset($r["nommasc"]) ? $r["nommasc"] : null,
                    "era_alta" => !(ctype_digit($codmasc) && (int)$codmasc > 0)
                ));
            } catch (Exception $e) {
                error_log('[mascotas] guardar ' . $codmasc . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar la mascota. No se guardo nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           ELIMINAR = baja logica
           --------------------------------------------------------------- */
        case "eliminar":
            $codigo = isset($_POST["codmasc"]) ? trim($_POST["codmasc"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Mascota invalida."));
                break;
            }

            try {
                $mas->eliminar($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[mascotas] eliminar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo dar de baja la mascota.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
