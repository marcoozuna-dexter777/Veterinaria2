<?php
    /* =====================================================================
       CONTROLADOR DE CAMPOS (configuracion de las grillas)

       Mismos controles que el resto: usuario desde la SESION, POST + token
       CSRF para lo que escribe, JSON siempre con "success" explicito.

       OJO: esta pantalla toca la configuracion de TODAS las grillas del
       sistema. Una carga mal hecha deja un modulo sin listado. Por eso los
       procedimientos validan antes de escribir y por eso hay un boton para
       probar la grilla sin salir de la pantalla.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Campos.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }

    $cam = new Campos();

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

    /* Los procedimientos levantan sus errores de negocio con THROW 50001 y
       un texto escrito para leerse ("La primera columna es la que ordena la
       grilla, asi que no puede estar apagada"). Esos pasan tal cual.

       Cualquier otro error se cambia por uno generico: el texto crudo del
       motor le cuenta al que lo lea como esta hecha la base. Se decide por
       el NUMERO y no buscando palabras, que salen en el idioma de la
       instancia. */
    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;

        if ($nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    /* El nombre de tabla viaja hasta procedimientos que arman consultas por
       concatenacion. Se acepta solo lo que puede ser un identificador. */
    function nombre_tabla_valido($v) {
        $v = trim((string)$v);
        return preg_match('/^[A-Za-z_][A-Za-z0-9_]{0,99}$/', $v) ? $v : null;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    $operacionesQueEscriben = array("guardar", "reparar", "registrar");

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
           EL SEMAFORO DE TODAS LAS GRILLAS
           --------------------------------------------------------------- */
        case "diagnostico":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array(
                    "success"        => true,
                    "grillas"        => $cam->get_diagnostico(),
                    "sin_registrar"  => $cam->get_tablas_sin_registrar()
                ));
            } catch (Exception $e) {
                error_log('[campos] diagnostico: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer el diagnostico."));
            }
            break;

        /* ---------------------------------------------------------------
           LOS CAMPOS DE UNA GRILLA
           --------------------------------------------------------------- */
        case "campos":
            header('Content-Type: application/json; charset=utf-8');

            $t = nombre_tabla_valido(isset($_REQUEST["nomtab"]) ? $_REQUEST["nomtab"] : '');
            if ($t === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Nombre de tabla invalido."));
                break;
            }

            try {
                $r = $cam->get_campos($t);
                $d = $cam->get_diagnostico($t);
                echo respuesta_json(array(
                    "success"     => true,
                    "nomtab"      => $t,
                    "campos"      => $r["campos"],
                    "camposjoin"  => $r["camposjoin"],
                    "diagnostico" => count($d) ? $d[0] : null
                ));
            } catch (Exception $e) {
                error_log('[campos] campos ' . $t . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudieron leer los campos.")));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR: el orden sale de la POSICION en que quedo cada fila
           --------------------------------------------------------------- */
        case "guardar":

            $t = nombre_tabla_valido(isset($_POST["nomtab"]) ? $_POST["nomtab"] : '');
            if ($t === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Nombre de tabla invalido."));
                break;
            }

            $lineas = array();
            if (!empty($_POST["lineas"]) && is_array($_POST["lineas"])) {
                $pos = 0;
                foreach ($_POST["lineas"] as $l) {
                    $cod = isset($l["codcamp"]) ? trim($l["codcamp"]) : '';
                    if (!ctype_digit($cod)) { continue; }
                    $pos++;

                    $lineas[] = array(
                        "codcamp"    => (int)$cod,
                        /* La posicion la pone el SERVIDOR contando el orden
                           en que llegaron las filas, no el navegador. Asi no
                           hay forma de mandar posiciones repetidas o con
                           huecos. */
                        "posicion"   => $pos,
                        "nomcampver" => isset($l["nomcampver"]) ? substr(trim($l["nomcampver"]), 0, 100) : '',
                        "estado"     => (isset($l["estado"])  && $l["estado"]  === 'SI') ? 'SI' : 'NO',
                        "visible"    => (isset($l["visible"]) && $l["visible"] === 'SI') ? 'SI' : 'NO',
                        "filtro"     => (isset($l["filtro"])  && $l["filtro"]  === 'SI') ? 'SI' : 'NO'
                    );
                }
            }

            if (count($lineas) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "No llego ningun campo."));
                break;
            }

            $join = isset($_POST["camposjoin"]) ? trim($_POST["camposjoin"]) : '';

            try {
                $d = $cam->guardar($t, $lineas, $join === '' ? null : $join);

                /* Despues de guardar se prueba la grilla de verdad. Es la
                   unica forma de saber si quedo andando: el diagnostico mira
                   la configuracion, no la consulta. */
                $p = $cam->probar($t);

                echo respuesta_json(array(
                    "success"     => true,
                    "diagnostico" => count($d) ? $d[0] : null,
                    "prueba"      => $p
                ));
            } catch (Exception $e) {
                error_log('[campos] guardar ' . $t . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar. No se cambio nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           PROBAR LA GRILLA (corre `listar` de verdad)
           --------------------------------------------------------------- */
        case "probar":
            header('Content-Type: application/json; charset=utf-8');

            $t = nombre_tabla_valido(isset($_REQUEST["nomtab"]) ? $_REQUEST["nomtab"] : '');
            if ($t === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Nombre de tabla invalido."));
                break;
            }
            echo respuesta_json(array("success" => true, "prueba" => $cam->probar($t)));
            break;

        /* ---------------------------------------------------------------
           REPARAR las grillas rotas
           --------------------------------------------------------------- */
        case "reparar":
            $t = isset($_POST["nomtab"]) && trim($_POST["nomtab"]) !== ''
                 ? nombre_tabla_valido($_POST["nomtab"]) : null;
            $simular = (isset($_POST["simular"]) && $_POST["simular"] === '1');

            try {
                echo respuesta_json(array(
                    "success"   => true,
                    "simulado"  => $simular,
                    "resultado" => $cam->reparar($t, $simular)
                ));
            } catch (Exception $e) {
                error_log('[campos] reparar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo reparar.")));
            }
            break;

        /* ---------------------------------------------------------------
           GENERAR la configuracion de una tabla nueva
           --------------------------------------------------------------- */
        case "registrar":
            $t = nombre_tabla_valido(isset($_POST["nomtab"]) ? $_POST["nomtab"] : '');
            if ($t === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Nombre de tabla invalido."));
                break;
            }

            $rehacer = (isset($_POST["rehacer"]) && $_POST["rehacer"] === '1');
            $max     = isset($_POST["max"]) && ctype_digit(trim($_POST["max"]))
                       ? max(1, min(60, (int)$_POST["max"])) : 12;

            try {
                $r = $cam->registrar($t, $rehacer, $max);
                echo respuesta_json(array(
                    "success"   => true,
                    "resultado" => $r,
                    "prueba"    => $cam->probar($t)
                ));
            } catch (Exception $e) {
                error_log('[campos] registrar ' . $t . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo generar la grilla.")));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
