<?php
    /* =====================================================================
       CONTROLADOR DE INTERNACION

       Los tratamientos con producto descuentan stock: son escrituras de
       verdad y van por POST con token, igual que una venta.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Internacion.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $it = new Internacion();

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

    function texto_o_null($v, $max) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        return function_exists('mb_substr') ? mb_substr($v, 0, $max) : substr($v, 0, $max);
    }

    function decimal_o_null($v) {
        $v = trim(str_replace(' ', '', (string)$v));
        if ($v === '') { return null; }
        if (substr_count($v, ',') === 1 && strpos($v, '.') !== false) { $v = str_replace('.', '', $v); }
        $v = str_replace(',', '.', $v);
        return is_numeric($v) ? (float)$v : null;
    }

    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        return $v;
    }

    /* Para un parametro DATETIME: el driver manda los strings como NVARCHAR,
       y convertir NVARCHAR a DATETIME depende del idioma de la conexion. La
       forma ISO 8601 CON LA T y con segundos es la unica que se interpreta
       igual en cualquier idioma.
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

    $operacionesQueEscriben = array("guardar", "alta", "anular",
                                    "guardar_control", "anular_control",
                                    "guardar_tratamiento", "anular_tratamiento");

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
           EL TABLERO
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $estado = strtoupper(trim((string)(isset($_REQUEST["estado"]) ? $_REQUEST["estado"] : 'INTERNADO')));
                if (!in_array($estado, array('INTERNADO','ALTA','DERIVADO','FALLECIDO','TODOS'), true)) {
                    $estado = 'INTERNADO';
                }

                echo respuesta_json(array(
                    "success"       => true,
                    "resumen"       => $it->get_resumen(),
                    "internaciones" => $it->get_internaciones(
                        $estado,
                        entero_o_null(isset($_REQUEST["codmasc"]) ? $_REQUEST["codmasc"] : ''),
                        fecha_o_null(isset($_REQUEST["desde"]) ? $_REQUEST["desde"] : ''),
                        fecha_o_null(isset($_REQUEST["hasta"]) ? $_REQUEST["hasta"] : ''),
                        texto_o_null(isset($_REQUEST["texto"]) ? $_REQUEST["texto"] : '', 80)
                    )
                ));
            } catch (Exception $e) {
                error_log('[internacion] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer el tablero."));
            }
            break;

        case "ver":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $numero = texto_o_null(isset($_REQUEST["numero"]) ? $_REQUEST["numero"] : '', 20);
                if ($numero === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Falta el numero."));
                    break;
                }
                $d = $it->get_internacion($numero);
                if ($d["cabecera"] === null) {
                    http_response_code(404);
                    echo respuesta_json(array("success" => false, "error" => "Esa internacion no existe."));
                    break;
                }
                echo respuesta_json(array_merge(array("success" => true), $d));
            } catch (Exception $e) {
                error_log('[internacion] ver: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la internacion."));
            }
            break;

        case "buscar_mascotas":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $t = texto_o_null(isset($_REQUEST["q"]) ? $_REQUEST["q"] : '', 100);
                if ($t === null || strlen($t) < 2) {
                    echo respuesta_json(array("success" => true, "mascotas" => array()));
                    break;
                }
                echo respuesta_json(array("success" => true, "mascotas" => $it->buscar_mascotas($t)));
            } catch (Exception $e) {
                error_log('[internacion] buscar_mascotas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo buscar."));
            }
            break;

        case "buscar_productos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $t = texto_o_null(isset($_REQUEST["q"]) ? $_REQUEST["q"] : '', 80);
                if ($t === null || strlen($t) < 2) {
                    echo respuesta_json(array("success" => true, "productos" => array()));
                    break;
                }
                echo respuesta_json(array("success" => true, "productos" => $it->buscar_productos($t,
                    entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : ''))));
            } catch (Exception $e) {
                error_log('[internacion] buscar_productos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo buscar."));
            }
            break;

        case "veterinarios":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "veterinarios" => $it->get_veterinarios()));
            } catch (Exception $e) {
                error_log('[internacion] veterinarios: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la lista."));
            }
            break;

        /* ---------------------------------------------------------------
           INTERNAR / EDITAR
           --------------------------------------------------------------- */
        case "guardar":
            try {
                $ci = entero_o_null(isset($_POST["codigo_internacion"]) ? $_POST["codigo_internacion"] : '');
                $cm = entero_o_null(isset($_POST["codmasc"]) ? $_POST["codmasc"] : '');

                if ($ci === null && $cm === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Elegi la mascota."));
                    break;
                }

                $r = $it->guardar(
                    $codigo_usuario_sesion, $ci, $cm,
                    entero_o_null(isset($_POST["codigo_atencion"]) ? $_POST["codigo_atencion"] : ''),
                    fecha_hora_o_null(isset($_POST["fecha_ingreso"]) ? $_POST["fecha_ingreso"] : ''),
                    entero_o_null(isset($_POST["codigo_veterinario"]) ? $_POST["codigo_veterinario"] : ''),
                    texto_o_null(isset($_POST["jaula"]) ? $_POST["jaula"] : '', 30),
                    texto_o_null(isset($_POST["motivo"]) ? $_POST["motivo"] : '', 255),
                    texto_o_null(isset($_POST["diagnostico"]) ? $_POST["diagnostico"] : '', 2000),
                    decimal_o_null(isset($_POST["peso_ingreso"]) ? $_POST["peso_ingreso"] : ''),
                    texto_o_null(isset($_POST["observacion"]) ? $_POST["observacion"] : '', 500)
                );

                echo respuesta_json(array("success" => true, "internacion" => $r));
            } catch (Exception $e) {
                error_log('[internacion] guardar: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar la internacion.")));
            }
            break;

        case "alta":
            try {
                $ci = entero_o_null(isset($_POST["codigo_internacion"]) ? $_POST["codigo_internacion"] : '');
                if ($ci === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta la internacion."));
                    break;
                }
                $estado = strtoupper(trim((string)(isset($_POST["estado"]) ? $_POST["estado"] : 'ALTA')));
                if (!in_array($estado, array('ALTA','DERIVADO','FALLECIDO'), true)) { $estado = 'ALTA'; }

                $r = $it->dar_alta($codigo_usuario_sesion, $ci, $estado,
                    fecha_hora_o_null(isset($_POST["fecha_egreso"]) ? $_POST["fecha_egreso"] : ''),
                    decimal_o_null(isset($_POST["peso_egreso"]) ? $_POST["peso_egreso"] : ''),
                    texto_o_null(isset($_POST["indicaciones_alta"]) ? $_POST["indicaciones_alta"] : '', 2000));

                echo respuesta_json(array("success" => true, "internacion" => $r));
            } catch (Exception $e) {
                error_log('[internacion] alta: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo dar el alta.")));
            }
            break;

        case "anular":
            try {
                $ci = entero_o_null(isset($_POST["codigo_internacion"]) ? $_POST["codigo_internacion"] : '');
                if ($ci === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta la internacion."));
                    break;
                }
                $r = $it->anular($codigo_usuario_sesion, $ci,
                            texto_o_null(isset($_POST["motivo"]) ? $_POST["motivo"] : '', 255));
                /* desmarcada: si el egreso habia sido FALLECIDO, la anulacion
                   le saco la marca a la ficha de la mascota. La pantalla lo
                   avisa, porque vuelve a entrar en los avisos de vacunas. */
                echo json_encode(array(
                    "success"    => true,
                    "desmarcada" => (is_array($r) && isset($r["desmarcada"])) ? (int)$r["desmarcada"] : 0
                ));
            } catch (Exception $e) {
                error_log('[internacion] anular: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular la internacion.")));
            }
            break;

        /* ---------------------------------------------------------------
           LOS CONTROLES
           --------------------------------------------------------------- */
        case "guardar_control":
            try {
                $ci = entero_o_null(isset($_POST["codigo_internacion"]) ? $_POST["codigo_internacion"] : '');
                if ($ci === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta la internacion."));
                    break;
                }

                $come  = strtoupper(trim((string)(isset($_POST["come"]) ? $_POST["come"] : '')));
                $animo = strtoupper(trim((string)(isset($_POST["animo"]) ? $_POST["animo"] : '')));
                if (!in_array($come,  array('BIEN','POCO','NADA'), true))          { $come  = null; }
                if (!in_array($animo, array('BIEN','DECAIDO','GRAVE'), true))      { $animo = null; }

                $r = $it->guardar_control($codigo_usuario_sesion, $ci,
                    fecha_hora_o_null(isset($_POST["fecha_hora"]) ? $_POST["fecha_hora"] : ''),
                    decimal_o_null(isset($_POST["temperatura"]) ? $_POST["temperatura"] : ''),
                    decimal_o_null(isset($_POST["peso"]) ? $_POST["peso"] : ''),
                    entero_o_null(isset($_POST["frecuencia_cardiaca"]) ? $_POST["frecuencia_cardiaca"] : ''),
                    entero_o_null(isset($_POST["frecuencia_respiratoria"]) ? $_POST["frecuencia_respiratoria"] : ''),
                    $come, $animo,
                    texto_o_null(isset($_POST["notas"]) ? $_POST["notas"] : '', 2000),
                    entero_o_null(isset($_POST["codigo_veterinario"]) ? $_POST["codigo_veterinario"] : ''));

                echo respuesta_json(array("success" => true, "control" => $r));
            } catch (Exception $e) {
                error_log('[internacion] guardar_control: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el control.")));
            }
            break;

        case "anular_control":
            try {
                $ce = entero_o_null(isset($_POST["codigo_evolucion"]) ? $_POST["codigo_evolucion"] : '');
                if ($ce === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta el control."));
                    break;
                }
                $it->anular_control($codigo_usuario_sesion, $ce);
                echo json_encode(array("success" => true));
            } catch (Exception $e) {
                error_log('[internacion] anular_control: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo quitar el control.")));
            }
            break;

        /* ---------------------------------------------------------------
           LOS TRATAMIENTOS  -  descuentan stock
           --------------------------------------------------------------- */
        case "guardar_tratamiento":
            try {
                $ci = entero_o_null(isset($_POST["codigo_internacion"]) ? $_POST["codigo_internacion"] : '');
                $desc = texto_o_null(isset($_POST["descripcion"]) ? $_POST["descripcion"] : '', 200);

                if ($ci === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta la internacion."));
                    break;
                }
                if ($desc === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Escribi que se le hizo."));
                    break;
                }

                $via = strtoupper(trim((string)(isset($_POST["via"]) ? $_POST["via"] : '')));
                if (!in_array($via, array('ORAL','IM','IV','SC','TOPICA','OTRA'), true)) { $via = null; }

                $r = $it->guardar_tratamiento($codigo_usuario_sesion, $ci, $desc,
                    fecha_hora_o_null(isset($_POST["fecha_hora"]) ? $_POST["fecha_hora"] : ''),
                    entero_o_null(isset($_POST["codigo_producto"]) ? $_POST["codigo_producto"] : ''),
                    entero_o_null(isset($_POST["codigo_almacen"]) ? $_POST["codigo_almacen"] : ''),
                    decimal_o_null(isset($_POST["cantidad"]) ? $_POST["cantidad"] : ''),
                    texto_o_null(isset($_POST["dosis"]) ? $_POST["dosis"] : '', 100),
                    $via,
                    !(isset($_POST["facturable"]) && $_POST["facturable"] === '0'),
                    decimal_o_null(isset($_POST["precio"]) ? $_POST["precio"] : ''),
                    entero_o_null(isset($_POST["codigo_veterinario"]) ? $_POST["codigo_veterinario"] : ''),
                    texto_o_null(isset($_POST["observacion"]) ? $_POST["observacion"] : '', 255));

                echo respuesta_json(array("success" => true, "tratamiento" => $r));
            } catch (Exception $e) {
                error_log('[internacion] guardar_tratamiento: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el tratamiento.")));
            }
            break;

        case "anular_tratamiento":
            try {
                $ct = entero_o_null(isset($_POST["codigo_tratamiento"]) ? $_POST["codigo_tratamiento"] : '');
                if ($ct === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta el tratamiento."));
                    break;
                }
                $it->anular_tratamiento($codigo_usuario_sesion, $ct);
                echo json_encode(array("success" => true));
            } catch (Exception $e) {
                error_log('[internacion] anular_tratamiento: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo quitar el tratamiento.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
