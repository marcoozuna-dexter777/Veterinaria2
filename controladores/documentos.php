<?php
    /* =====================================================================
       CONTROLADOR DE RECETAS Y CERTIFICADOS

       No hay operacion de editar: un documento emitido se anula y se hace
       otro. Un papel firmado que cambia de contenido sin dejar rastro no
       sirve como respaldo de nada.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Documentos.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $dc = new Documentos();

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

    function texto_o_null($v, $max) {
        $v = trim((string)$v);
        if ($v === '') { return null; }
        return function_exists('mb_substr') ? mb_substr($v, 0, $max) : substr($v, 0, $max);
    }

    /* Para un parametro DATE: 'aaaa-mm-dd' es el formato ANSI y no depende
       del idioma de la conexion. */
    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        return $v;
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
           EL LISTADO
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $tipo = texto_o_null(isset($_REQUEST["tipo"]) ? $_REQUEST["tipo"] : '', 20);
                $tipos_validos = array('RECETA','CERT_VACUNACION','CERT_SALUD','CONSTANCIA');
                if ($tipo !== null && !in_array(strtoupper($tipo), $tipos_validos, true)) { $tipo = null; }

                /* Vigentes, anulados o los dos. Un valor que no sea ninguno
                   de los tres se manda en NULL y el procedimiento usa
                   VIGENTES, que es lo que se veia hasta ahora. */
                $estado = texto_o_null(isset($_REQUEST["estado"]) ? $_REQUEST["estado"] : '', 10);
                if ($estado !== null) {
                    $estado = strtoupper($estado);
                    if (!in_array($estado, array('VIGENTES','ANULADOS','TODOS'), true)) { $estado = null; }
                }

                echo respuesta_json(array(
                    "success"    => true,
                    "documentos" => $dc->get_documentos(
                        entero_o_null(isset($_REQUEST["codmasc"]) ? $_REQUEST["codmasc"] : ''),
                        $tipo === null ? null : strtoupper($tipo),
                        fecha_o_null(isset($_REQUEST["desde"]) ? $_REQUEST["desde"] : ''),
                        fecha_o_null(isset($_REQUEST["hasta"]) ? $_REQUEST["hasta"] : ''),
                        texto_o_null(isset($_REQUEST["texto"]) ? $_REQUEST["texto"] : '', 80),
                        $estado
                    )
                ));
            } catch (Exception $e) {
                error_log('[documentos] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer el listado."));
            }
            break;

        /* ---------------------------------------------------------------
           UN DOCUMENTO, PARA VERLO O IMPRIMIRLO
           --------------------------------------------------------------- */
        case "ver":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $numero = texto_o_null(isset($_REQUEST["numero"]) ? $_REQUEST["numero"] : '', 20);
                if ($numero === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Falta el numero del documento."));
                    break;
                }
                $d = $dc->get_documento($numero);
                if ($d["cabecera"] === null) {
                    http_response_code(404);
                    echo respuesta_json(array("success" => false, "error" => "Ese documento no existe."));
                    break;
                }
                echo respuesta_json(array_merge(array("success" => true), $d));
            } catch (Exception $e) {
                error_log('[documentos] ver: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer el documento."));
            }
            break;

        /* ---------------------------------------------------------------
           LO QUE HACE FALTA PARA ARMAR UNO NUEVO
           --------------------------------------------------------------- */
        case "datos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $codmasc = entero_o_null(isset($_REQUEST["codmasc"]) ? $_REQUEST["codmasc"] : '');
                if ($codmasc === null) {
                    http_response_code(400);
                    echo respuesta_json(array("success" => false, "error" => "Falta la mascota."));
                    break;
                }
                echo respuesta_json(array_merge(array("success" => true), $dc->get_datos($codmasc)));
            } catch (Exception $e) {
                error_log('[documentos] datos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer los datos."));
            }
            break;

        case "buscar_mascotas":
            header('Content-Type: application/json; charset=utf-8');
            try {
                $t = texto_o_null(isset($_REQUEST["q"]) ? $_REQUEST["q"] : '', 100);
                /* Menos de dos letras devolveria media base: no es una
                   busqueda, es un volcado. */
                if ($t === null || strlen($t) < 2) {
                    echo respuesta_json(array("success" => true, "mascotas" => array()));
                    break;
                }
                echo respuesta_json(array("success" => true, "mascotas" => $dc->buscar_mascotas($t)));
            } catch (Exception $e) {
                error_log('[documentos] buscar_mascotas: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo buscar."));
            }
            break;

        case "veterinarios":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "veterinarios" => $dc->get_veterinarios()));
            } catch (Exception $e) {
                error_log('[documentos] veterinarios: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la lista."));
            }
            break;

        /* ---------------------------------------------------------------
           EMITIR
           --------------------------------------------------------------- */
        case "guardar":
            try {
                $tipo = strtoupper(trim((string)(isset($_POST["tipo"]) ? $_POST["tipo"] : '')));
                $tipos_validos = array('RECETA','CERT_VACUNACION','CERT_SALUD','CONSTANCIA');
                if (!in_array($tipo, $tipos_validos, true)) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Elegi el tipo de documento."));
                    break;
                }

                $codmasc = entero_o_null(isset($_POST["codmasc"]) ? $_POST["codmasc"] : '');
                if ($codmasc === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Elegi la mascota."));
                    break;
                }

                /* Las lineas llegan como JSON armado por la pantalla. Se
                   revisa aca que sea JSON de verdad antes de pasarlo: el SP
                   tambien lo comprueba, pero el error propio se entiende
                   mejor que el del motor. */
                $lineas = trim((string)(isset($_POST["lineas"]) ? $_POST["lineas"] : ''));
                if ($lineas === '' || $lineas === '[]') { $lineas = null; }
                if ($lineas !== null && json_decode($lineas, true) === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "El detalle llego mal armado."));
                    break;
                }

                $r = $dc->guardar(
                    $codigo_usuario_sesion,
                    $tipo,
                    $codmasc,
                    entero_o_null(isset($_POST["codigo_atencion"]) ? $_POST["codigo_atencion"] : ''),
                    entero_o_null(isset($_POST["codigo_veterinario"]) ? $_POST["codigo_veterinario"] : ''),
                    fecha_o_null(isset($_POST["fecha"]) ? $_POST["fecha"] : ''),
                    texto_o_null(isset($_POST["diagnostico"]) ? $_POST["diagnostico"] : '', 500),
                    texto_o_null(isset($_POST["cuerpo"]) ? $_POST["cuerpo"] : '', 4000),
                    fecha_o_null(isset($_POST["vigencia_hasta"]) ? $_POST["vigencia_hasta"] : ''),
                    texto_o_null(isset($_POST["observacion"]) ? $_POST["observacion"] : '', 500),
                    $lineas
                );

                echo respuesta_json(array("success" => true, "documento" => $r));
            } catch (Exception $e) {
                error_log('[documentos] guardar: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo emitir el documento.")));
            }
            break;

        case "anular":
            try {
                $cd = entero_o_null(isset($_POST["codigo_documento"]) ? $_POST["codigo_documento"] : '');
                if ($cd === null) {
                    http_response_code(400);
                    echo json_encode(array("success" => false, "error" => "Falta el documento."));
                    break;
                }
                $dc->anular($codigo_usuario_sesion, $cd,
                            texto_o_null(isset($_POST["motivo"]) ? $_POST["motivo"] : '', 255));
                echo json_encode(array("success" => true));
            } catch (Exception $e) {
                error_log('[documentos] anular: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular el documento.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
