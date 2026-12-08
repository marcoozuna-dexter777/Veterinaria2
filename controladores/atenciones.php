<?php
    /* =====================================================================
       CONTROLADOR DE LA HISTORIA CLINICA

       Mismos controles que el resto: usuario desde la SESION, POST + token
       CSRF para lo que escribe, JSON siempre con "success" explicito.

       Este modulo MUEVE STOCK: el consumo interno sale del deposito dentro
       de la misma transaccion que la atencion.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Atenciones.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $at = new Atenciones();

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

    /* Decide por el NUMERO de error, no por el texto: los mensajes del
       motor vienen en el idioma de la instancia. */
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

    /* Numero escrito por una persona: puede venir con coma decimal. Lo que
       no es numero NO se arregla en silencio: devuelve null. */
    function decimal_o_null($v) {
        $v = trim(str_replace(' ', '', (string)$v));
        if ($v === '') { return null; }
        if (substr_count($v, ',') === 1 && strpos($v, '.') !== false) { $v = str_replace('.', '', $v); }
        $v = str_replace(',', '.', $v);
        return is_numeric($v) ? (float)$v : null;
    }

    /* Para un parametro DATE: 'aaaa-mm-dd' es el formato ANSI y no depende
       del idioma de la conexion. */
    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        return $v;
    }

    /* Para un parametro DATETIME: el driver manda los strings como
       NVARCHAR, y convertir NVARCHAR a DATETIME depende del idioma de la
       conexion. La forma ISO 8601 CON LA T y con segundos es la unica que
       se interpreta igual en cualquier idioma.
       Ver claude/fechas-datetime-sqlserver.md. */
    function fecha_hora_o_null($v) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})([T ](\d{2}):(\d{2}))?$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }

        $hora = isset($m[5]) && $m[5] !== '' ? $m[5] . ':' . $m[6] . ':00' : '00:00:00';
        return $m[1] . '-' . $m[2] . '-' . $m[3] . 'T' . $hora;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "anular");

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
           LISTADO para DataTables (la grilla generica)
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');

            $data = array();
            try {
                foreach ($at->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    $sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[atenciones] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de atenciones."));
                break;
            }

            /* El MISMO draw que mando el cliente: DataTables descarta en
               silencio una respuesta con draw menor al que espera. */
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
           DATOS DE ARRANQUE
           --------------------------------------------------------------- */
        case "arranque":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success"      => true,
                    "veterinarios" => $at->get_veterinarios(),
                    "tipos"        => $at->get_tipos_aplicacion()
                ));
            } catch (Exception $e) {
                error_log('[atenciones] arranque: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudieron leer los datos iniciales."));
            }
            break;

        /* ---------------------------------------------------------------
           BUSCADORES
           --------------------------------------------------------------- */
        case "mascotas":
            header('Content-Type: application/json; charset=utf-8');
            $texto = isset($_REQUEST["q"]) ? trim($_REQUEST["q"]) : '';
            if (strlen($texto) < 2) {
                echo respuesta_json(array("success" => true, "mascotas" => array()));
                break;
            }
            try {
                echo respuesta_json(array("success" => true,
                    "mascotas" => $at->buscar_mascotas(substr($texto, 0, 100))));
            } catch (Exception $e) {
                error_log('[atenciones] mascotas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron buscar las mascotas."));
            }
            break;

        case "productos":
            header('Content-Type: application/json; charset=utf-8');

            $texto = isset($_REQUEST["q"]) ? trim($_REQUEST["q"]) : '';
            $alm   = entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : '');

            if (strlen($texto) < 2 || $alm === null) {
                echo respuesta_json(array("success" => true, "productos" => array()));
                break;
            }
            try {
                echo respuesta_json(array("success" => true,
                    "productos" => $at->buscar_productos(substr($texto, 0, 100), $alm)));
            } catch (Exception $e) {
                error_log('[atenciones] productos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron buscar los productos."));
            }
            break;

        /* ---------------------------------------------------------------
           EL LISTADO CON FILTROS Y LA HISTORIA DE UNA MASCOTA
           --------------------------------------------------------------- */
        case "atenciones":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success"    => true,
                    "atenciones" => $at->get_atenciones(
                        entero_o_null(isset($_REQUEST["codmasc"]) ? $_REQUEST["codmasc"] : ''),
                        entero_o_null(isset($_REQUEST["codclie"]) ? $_REQUEST["codclie"] : ''),
                        entero_o_null(isset($_REQUEST["codusu_veterinario"]) ? $_REQUEST["codusu_veterinario"] : ''),
                        isset($_REQUEST["desde"]) ? fecha_o_null($_REQUEST["desde"]) : null,
                        isset($_REQUEST["hasta"]) ? fecha_o_null($_REQUEST["hasta"]) : null)
                ));
            } catch (Exception $e) {
                error_log('[atenciones] atenciones: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las atenciones."));
            }
            break;

        case "historia":
            header('Content-Type: application/json; charset=utf-8');

            $cm = entero_o_null(isset($_REQUEST["codmasc"]) ? $_REQUEST["codmasc"] : '');
            if ($cm === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Mascota invalida."));
                break;
            }

            try {
                $h = $at->get_historia($cm);
                if ($h["ficha"] === null) {
                    echo respuesta_json(array("success" => false, "error" => "No se encontro la mascota."));
                    break;
                }
                $h["success"] = true;
                echo respuesta_json($h);
            } catch (Exception $e) {
                error_log('[atenciones] historia ' . $cm . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la historia."));
            }
            break;

        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $numero = isset($_REQUEST["numero_atencion"]) ? trim($_REQUEST["numero_atencion"]) : '';

            /* Puede llegar el CODIGO en vez del numero, y es lo que pasa hoy:
               el enlace de la grilla manda la primera columna, que segun
               dbo.campos es CODIGO ATENCION. Un numero de documento siempre
               trae letras y guion -ATN-000004-, asi que un valor puramente
               numerico es el codigo interno y se traduce.

               Se acepta tambien codigo_atencion por si alguna pantalla lo
               manda asi. Aceptar las dos formas es lo que evita que esto se
               vuelva a romper el dia que alguien reordene las columnas desde
               Insertar Campos. Ver claude/arreglos-2026-10-17.md. */
            $codigo = isset($_REQUEST["codigo_atencion"]) ? trim($_REQUEST["codigo_atencion"]) : '';

            if ($numero !== '' && ctype_digit($numero)) { $codigo = $numero; $numero = ''; }

            if ($numero === '' && $codigo !== '' && ctype_digit($codigo)) {
                try {
                    $numero = (string)$at->get_numero_x_codigo((int)$codigo);
                } catch (Exception $e) {
                    error_log('[atenciones] numero x codigo ' . $codigo . ': ' . $e->getMessage());
                    $numero = '';
                }
                if ($numero === '') {
                    echo respuesta_json(array("error" => "Esa atencion no existe."));
                    break;
                }
            }

            if ($numero === '' || strlen($numero) > 20) {
                echo respuesta_json(array("error" => "No se pudo identificar la atencion."));
                break;
            }

            try {
                $r = $at->get_x_numero($numero);
                if ($r["atencion"] === null) {
                    echo respuesta_json(array("error" => "No se encontro la atencion " . $numero . "."));
                    break;
                }
                $a = $r["atencion"];
                $a["consumo"]      = $r["consumo"];
                $a["aplicaciones"] = $r["aplicaciones"];
                echo respuesta_json($a);
            } catch (Exception $e) {
                error_log('[atenciones] buscar ' . $numero . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos de la atencion."));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR

           El consumo sale del stock dentro de la MISMA transaccion que la
           atencion: si una ampolla no puede salir, no se guarda nada.
           --------------------------------------------------------------- */
        case "guardar":

            $codmasc = entero_o_null(isset($_POST["codmasc"]) ? $_POST["codmasc"] : '');
            if ($codmasc === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Falta la mascota."));
                break;
            }

            $peso = decimal_o_null(isset($_POST["peso"]) ? $_POST["peso"] : '');
            $temp = decimal_o_null(isset($_POST["temperatura"]) ? $_POST["temperatura"] : '');

            if (isset($_POST["peso"]) && trim((string)$_POST["peso"]) !== '' && $peso === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "El peso no es un número."));
                break;
            }
            if (isset($_POST["temperatura"]) && trim((string)$_POST["temperatura"]) !== '' && $temp === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "La temperatura no es un número."));
                break;
            }

            /* ---- consumo interno ---- */
            $consumo = array();
            if (!empty($_POST["consumo"]) && is_array($_POST["consumo"])) {
                foreach ($_POST["consumo"] as $c) {
                    $prod = entero_o_null(isset($c["codigo_producto"]) ? $c["codigo_producto"] : '');
                    if ($prod === null) { continue; }

                    $cant = decimal_o_null(isset($c["cantidad"]) ? $c["cantidad"] : '');
                    if ($cant === null || $cant <= 0) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Hay una cantidad de consumo que no es un número mayor que cero."));
                        break 2;
                    }

                    $consumo[] = array(
                        "codigo_producto" => $prod,
                        "cantidad"        => $cant,
                        "observacion"     => isset($c["observacion"])
                                             ? substr(trim($c["observacion"]), 0, 255) : ''
                    );
                }
            }

            /* ---- aplicaciones ---- */
            $aplicaciones = array();
            if (!empty($_POST["aplicaciones"]) && is_array($_POST["aplicaciones"])) {
                foreach ($_POST["aplicaciones"] as $a) {
                    $tipo = entero_o_null(isset($a["codigo_tipo_aplicacion"]) ? $a["codigo_tipo_aplicacion"] : '');
                    if ($tipo === null) { continue; }

                    $aplicaciones[] = array(
                        "codigo_tipo_aplicacion" => $tipo,
                        "proxima_fecha"          => isset($a["proxima_fecha"])
                                                    ? fecha_o_null($a["proxima_fecha"]) : null,
                        "codigo_producto"        => entero_o_null(isset($a["codigo_producto"]) ? $a["codigo_producto"] : ''),
                        "numero_lote"            => isset($a["numero_lote"])
                                                    ? substr(trim($a["numero_lote"]), 0, 50) : '',
                        "observacion"            => isset($a["observacion"])
                                                    ? substr(trim($a["observacion"]), 0, 255) : ''
                    );
                }
            }

            try {
                $r = $at->guardar($codigo_usuario_sesion,
                        entero_o_null(isset($_POST["codigo_atencion"]) ? $_POST["codigo_atencion"] : ''),
                        $codmasc,
                        entero_o_null(isset($_POST["codusu_veterinario"]) ? $_POST["codusu_veterinario"] : ''),
                        entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : ''),
                        isset($_POST["fecha"]) ? fecha_hora_o_null($_POST["fecha"]) : null,
                        entero_o_null(isset($_POST["codigo_turno"]) ? $_POST["codigo_turno"] : ''),
                        isset($_POST["motivo"])          ? substr(trim($_POST["motivo"]), 0, 255)         : '',
                        isset($_POST["anamnesis"])       ? substr(trim($_POST["anamnesis"]), 0, 2000)     : '',
                        $peso, $temp,
                        isset($_POST["diagnostico"])     ? substr(trim($_POST["diagnostico"]), 0, 2000)   : '',
                        isset($_POST["tratamiento"])     ? substr(trim($_POST["tratamiento"]), 0, 2000)   : '',
                        isset($_POST["indicaciones"])    ? substr(trim($_POST["indicaciones"]), 0, 2000)  : '',
                        isset($_POST["proximo_control"]) ? fecha_o_null($_POST["proximo_control"])        : null,
                        isset($_POST["observacion"])     ? substr(trim($_POST["observacion"]), 0, 500)    : '',
                        $consumo, $aplicaciones);

                echo respuesta_json(array(
                    "success"         => true,
                    "codigo_atencion" => is_array($r) && isset($r["codigo_atencion"]) ? (int)$r["codigo_atencion"] : null,
                    "numero_atencion" => is_array($r) && isset($r["numero_atencion"]) ? $r["numero_atencion"] : null,
                    "consumo"         => is_array($r) && isset($r["consumo"]) ? (int)$r["consumo"] : 0,
                    "aplicaciones"    => is_array($r) && isset($r["aplicaciones"]) ? (int)$r["aplicaciones"] : 0
                ));
            } catch (Exception $e) {
                error_log('[atenciones] guardar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar la atencion. No se guardo nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           ANULAR
           --------------------------------------------------------------- */
        case "anular":
            $ca = entero_o_null(isset($_POST["codigo_atencion"]) ? $_POST["codigo_atencion"] : '');
            if ($ca === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Atencion invalida."));
                break;
            }

            try {
                $r = $at->anular($codigo_usuario_sesion, $ca,
                    isset($_POST["motivo"]) ? substr(trim($_POST["motivo"]), 0, 255) : '');

                echo respuesta_json(array(
                    "success"   => true,
                    "devueltos" => is_array($r) && isset($r["devueltos"]) ? (int)$r["devueltos"] : 0
                ));
            } catch (Exception $e) {
                error_log('[atenciones] anular ' . $ca . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular la atencion.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
