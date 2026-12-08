<?php
    /* =====================================================================
       CONTROLADOR DE SOLICITUD DE COMPRA

       Copia de controladores/compras.php. Los controles son los mismos y
       estan por los mismos motivos, que estan explicados alla:

       - el usuario sale de la SESION, nunca del POST;
       - las operaciones que escriben exigen POST y token CSRF;
       - todo endpoint responde SIEMPRE un JSON, con "success" explicito, para
         que el JS no cante victoria porque llego una respuesta;
       - respuesta_json() convierte los textos de Windows-1252 a UTF-8 antes
         de serializar, porque json_encode() devuelve false ante un byte
         invalido y dejaba el cuerpo vacio.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Solicitudes.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $sol = new Solicitudes();

    function utf8_profundo($valor) {
        if (is_array($valor)) {
            $salida = array();
            foreach ($valor as $clave => $item) {
                $salida[$clave] = utf8_profundo($item);
            }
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
            $json = json_encode(array(
                "error" => "json_encode fallo: " . json_last_error_msg()
            ));
        }
        return $json;
    }

    /* Los RAISERROR de los procedimientos de aprobacion estan escritos para
       leerse -"No podes aprobar tu propia solicitud", "No hay ningun nivel de
       aprobacion configurado"-, asi que se dejan pasar tal cual. Cualquier
       otro error se cambia por un texto generico: el error crudo del motor le
       cuenta al que lo lea como esta hecha la base. */
    function mensaje_de_aprobacion($e, $porDefecto) {
        $msg = $e->getMessage();
        $conocidos = array('No tienes permiso', 'no existe', 'ya esta en aprobacion',
                           'ya esta aprobada', 'Solo quien creo', 'ningun nivel de aprobacion',
                           'ningun producto cargado', 'no esta esperando aprobacion',
                           'ya fue respondido', 'No tenes el rol', 'tu propia solicitud',
                           'escribir el motivo');

        foreach ($conocidos as $pedazo) {
            if (stripos($msg, $pedazo) !== false) {
                $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
            }
        }
        return $porDefecto;
    }

    /* Puerta de las operaciones que ESCRIBEN: POST + token CSRF. Las
       lecturas no lo piden, no cambian nada. */
    $operacionesQueEscriben = array("guardar", "eliminar", "enviar_aprobacion", "responder_aprobacion");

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
            echo json_encode(array(
                "success" => false,
                "error"   => "Tu sesion no es valida. Recarga la pagina y volve a intentar."
            ));
            exit;
        }
    }

    switch($_GET["op"]){

        /* ---------------------------------------------------------------
           LISTADO para DataTables
           --------------------------------------------------------------- */
        case "listar":
            $datos = $sol->get_sol();
            $data  = array();

            foreach ($datos as $row) {
                $sub_array = array();
                foreach ($row as $camp => $valor) { $sub_array[] = $valor; }

                /* Primera celda: el checkbox de seleccion. Lo arma el
                   SERVIDOR porque DataTables mapea aaData POR POSICION: una
                   columna que el servidor no manda revienta con "Requested
                   unknown parameter". */
                $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                array_unshift($sub_array,
                    '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                $data[] = $sub_array;
            }

            /* Hay que devolver el MISMO draw que mando el cliente: DataTables
               descarta en silencio una respuesta con draw menor al que espera
               y el "Procesando..." no se va nunca. */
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

        /* ---------------------------------------------------------------
           GUARDAR (cabecera + detalle)
           --------------------------------------------------------------- */
        case "guardar":

            header('Content-Type: application/json; charset=utf-8');

            /* Los <select> tienen un placeholder <option selected disabled
               value="">. Una opcion deshabilitada no cuenta como
               seleccionada, asi que el campo no llega vacio: NO LLEGA. Por
               eso el isset antes del trim.

               El required del navegador no sirve como validacion: desaparece
               con un POST directo al controlador. */
            $campos_requeridos = array(
                "fecha"           => "Fecha",
                "fecha_requerida" => "Fecha requerida",
                "prioridad"       => "Prioridad",
                "codigo_almacen"  => "Sector"
            );

            /* 2026-09-20: el Estado dejo de pedirse. Ya no es un combo del
               formulario: lo escribe el circuito de aprobacion. El parametro
               del procedimiento se mantiene -GuardarActualizarSolicitud lo
               ignora- para no cambiarle la firma y romper otras llamadas. */

            $cab       = array();
            $faltantes = array();

            foreach ($campos_requeridos as $campo => $etiqueta) {
                $valor = isset($_POST[$campo]) ? trim($_POST[$campo]) : '';
                if ($valor === '') { $faltantes[] = $etiqueta; }
                $cab[$campo] = $valor;
            }

            /* El motivo es el unico opcional de la cabecera. */
            $cab["motivo"] = isset($_POST["motivo"]) ? trim($_POST["motivo"]) : '';

            if (count($faltantes) > 0) {
                http_response_code(400);
                echo respuesta_json(array(
                    "success" => false,
                    "error"   => "Faltan datos obligatorios: " . implode(", ", $faltantes)
                ));
                break;
            }

            /* Las dos fechas, ademas de venir, tienen que ser fechas.

               El min/max del <input type="date"> es del navegador y
               desaparece con un POST directo. Sin este control, cualquier
               texto llega al procedimiento y SQL Server lo convierte en
               1900-01-01, que es su fecha cero.

               checkdate() descarta 2026-02-30, que el formato AAAA-MM-DD
               acepta sin chistar. */
            foreach (array("fecha" => "La fecha", "fecha_requerida" => "La fecha requerida") as $campo => $etiqueta) {
                $partes = explode('-', $cab[$campo]);

                $valida = count($partes) === 3
                    && ctype_digit($partes[0]) && ctype_digit($partes[1]) && ctype_digit($partes[2])
                    && checkdate((int)$partes[1], (int)$partes[2], (int)$partes[0])
                    && (int)$partes[0] >= 2000 && (int)$partes[0] <= 2100;

                if (!$valida) {
                    http_response_code(400);
                    echo respuesta_json(array(
                        "success" => false,
                        "error"   => $etiqueta . " no es valida. Use el formato AAAA-MM-DD, con un ano entre 2000 y 2100.",
                        "detalle" => $campo . " recibida: '" . $cab[$campo] . "'"
                    ));
                    break 2;
                }
            }

            if ($cab["fecha_requerida"] < $cab["fecha"]) {
                http_response_code(400);
                echo respuesta_json(array(
                    "success" => false,
                    "error"   => "La fecha requerida no puede ser anterior a la fecha de la solicitud."
                ));
                break;
            }

            /* Prioridad: lista cerrada. El combo del formulario ya trae solo
               estas tres, pero el POST directo no pasa por el combo. */
            $prioridades = array("Alta", "Media", "Baja");
            if (!in_array($cab["prioridad"], $prioridades, true)) {
                http_response_code(400);
                echo respuesta_json(array(
                    "success" => false,
                    "error"   => "La prioridad tiene que ser Alta, Media o Baja.",
                    "detalle" => "prioridad recibida: '" . $cab["prioridad"] . "'"
                ));
                break;
            }

            /* Vacio = alta nueva; con valor = edicion. */
            $codigo_solicitud = isset($_POST["codigo_solicitud"]) && trim($_POST["codigo_solicitud"]) !== ''
                ? trim($_POST["codigo_solicitud"])
                : null;

            /* Un producto no puede repetirse dentro de la misma solicitud.

               Se controla ACA, antes de tocar la base, para que un detalle
               repetido no guarde la cabecera y recien falle a mitad de camino.
               No reemplaza al control del motor: el procedimiento tiene su IF
               EXISTS y la tabla su UNIQUE. Esto existe para dar un mensaje
               entendible; la garantia la da la base. */
            if (!empty($_POST["productos"])) {

                $vistos    = array();
                $repetidos = array();

                /* Lineas a las que les falta cantidad o unidad de medida.

                   2026-09-20: esto estaba ADENTRO del try, en el mismo foreach
                   que guarda cada linea, asi que la cabecera ya estaba
                   insertada cuando saltaba y la solicitud quedaba creada con
                   CERO lineas. Va junto a la de repetidos, ANTES de tocar la
                   base: o se guarda todo, o no se guarda nada. */
                $incompletos = array();

                foreach ($_POST["productos"] as $prod) {
                    $cod = isset($prod["codigo_producto"]) ? trim($prod["codigo_producto"]) : '';
                    if ($cod === '') { continue; }

                    if (isset($vistos[$cod])) { $repetidos[$cod] = true; }
                    $vistos[$cod] = true;

                    $cantidad      = isset($prod["cantidad"])      ? trim($prod["cantidad"])      : '';
                    $codigo_unidad = isset($prod["codigo_unidad"]) ? trim($prod["codigo_unidad"]) : '';

                    if ($cantidad === '' || $codigo_unidad === '') { $incompletos[$cod] = true; }
                }

                if (count($repetidos) > 0) {
                    http_response_code(400);
                    echo respuesta_json(array(
                        "success" => false,
                        "error"   => "El detalle tiene productos repetidos: " . implode(", ", array_keys($repetidos))
                                     . ". Cada producto puede figurar una sola vez por solicitud."
                    ));
                    break;
                }

                if (count($incompletos) > 0) {
                    http_response_code(400);
                    echo respuesta_json(array(
                        "success" => false,
                        "error"   => "Falta la cantidad o la unidad de medida en " . count($incompletos)
                                     . (count($incompletos) === 1 ? " producto: " : " productos: ")
                                     . implode(", ", array_keys($incompletos))
                                     . ". No se guardo nada; completa esas filas y volve a guardar."
                    ));
                    break;
                }
            }

            try {

                $r = $sol->insert_solicitud(
                    $codigo_usuario_sesion,
                    $codigo_solicitud,
                    $cab["fecha"],
                    $cab["fecha_requerida"],
                    $cab["prioridad"],
                    $cab["motivo"],
                    $cab["codigo_almacen"],
                    null                     /* codesta: lo decide el circuito */
                );

                /* El SP tiene que devolver el codigo. Si no vino, no hay
                   solicitud: seguir adelante guardaria detalles colgados de
                   la nada. */
                $CodigoSolicitud = is_array($r) && isset($r["CodigoSolicitud"]) ? $r["CodigoSolicitud"] : null;

                if ($CodigoSolicitud === null || $CodigoSolicitud === '') {
                    http_response_code(500);
                    echo respuesta_json(array(
                        "success" => false,
                        "error"   => "No se pudo guardar la solicitud. No se registro ningun cambio.",
                        "detalle" => "GuardarActualizarSolicitud no devolvio CodigoSolicitud."
                    ));
                    break;
                }

                /* Lineas que el usuario saco de la grilla. Se borran ANTES de
                   guardar el resto. El modelo filtra por codigo_solicitud,
                   asi que un id manipulado no puede borrar el detalle de otra
                   solicitud. */
                $DetallesEliminados = 0;

                if (!empty($_POST["eliminados"]) && is_array($_POST["eliminados"])) {
                    foreach ($_POST["eliminados"] as $idDetalle) {
                        $idDetalle = trim($idDetalle);
                        if ($idDetalle === '' || !is_numeric($idDetalle)) { continue; }

                        $DetallesEliminados += $sol->eliminar_detalle_solicitud($CodigoSolicitud, (int)$idDetalle);
                    }
                }

                $DetallesGuardados = array();

                if (!empty($_POST["productos"])) {
                    foreach ($_POST["productos"] as $prod) {

                        /* No guardar filas vacias del grid */
                        if (!isset($prod["codigo_producto"]) || trim($prod["codigo_producto"]) === '') {
                            continue;
                        }

                        /* Que falte cantidad o unidad ya se comprobo ARRIBA,
                           antes de tocar la base. Aca solo se leen. */
                        $cantidad      = isset($prod["cantidad"])      ? trim($prod["cantidad"])      : '';
                        $codigo_unidad = isset($prod["codigo_unidad"]) ? trim($prod["codigo_unidad"]) : '';

                        $detalle = $sol->insert_solicitud_detalle(
                            $codigo_usuario_sesion,
                            !empty($prod["codigo_detalle_solicitud"]) ? $prod["codigo_detalle_solicitud"] : null,
                            $CodigoSolicitud,
                            $prod["codigo_producto"],
                            $cantidad,
                            $codigo_unidad
                        );
                        $DetallesGuardados[] = is_array($detalle) && isset($detalle["CodigoDetalleSolicitud"])
                            ? $detalle["CodigoDetalleSolicitud"]
                            : null;
                    }
                }

                echo respuesta_json(array(
                    "success"         => true,
                    "CodigoSolicitud" => $CodigoSolicitud,
                    "Detalles"        => $DetallesGuardados,
                    "Eliminados"      => $DetallesEliminados
                ));

            } catch (Exception $e) {

                /* OJO: si la cabecera ya se inserto y falla un detalle, la
                   cabecera queda guardada. No hay transaccion que abarque los
                   dos SP, asi que se avisa con el codigo para poder revisar.

                   El error va TAMBIEN al log: el usuario ve un cartel generico
                   y el "detalle" de este JSON solo se ve abriendo la consola.
                   Sin el log, un fallo aca no deja rastro en ningun lado. */
                error_log('[solicitudes] guardar (solicitud '
                          . (isset($CodigoSolicitud) ? $CodigoSolicitud : '?') . '): ' . $e->getMessage());

                http_response_code(500);
                echo respuesta_json(array(
                    "success" => false,
                    "error"   => "No se pudo completar el guardado de la solicitud.",
                    "detalle" => $e->getMessage(),
                    "CodigoSolicitud" => isset($CodigoSolicitud) ? $CodigoSolicitud : null
                ));
            }

            break;

        /* ---------------------------------------------------------------
           ELIMINAR

           Que sea baja logica o borrado real lo decide la fila
           'borrado_modo' de dbo.configuracion, no este archivo.
           --------------------------------------------------------------- */
        case "eliminar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_POST["codigo_solicitud"]) ? trim($_POST["codigo_solicitud"]) : '';

            if ($codigo === '' || !is_numeric($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Codigo de solicitud invalido."));
                break;
            }

            try {
                /* El UsuarioID sale de la SESION, nunca del POST. */
                $sol->eliminar_solicitud($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));

            } catch (Exception $e) {
                /* Los RAISERROR del procedimiento son mensajes pensados para
                   leerse, asi que se dejan pasar. Cualquier otra cosa se
                   cambia por un texto generico: un error de motor le cuenta
                   al que lo lea como esta hecha la base. */
                $msg = $e->getMessage();
                error_log('[solicitudes] eliminar ' . $codigo . ': ' . $msg);

                $conocidos = array('No tienes permiso', 'no existe', 'ya estaba dada de baja');
                $para_el_usuario = 'No se pudo eliminar la solicitud. No se registro ningun cambio.';

                foreach ($conocidos as $pedazo) {
                    if (stripos($msg, $pedazo) !== false) {
                        $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                        $para_el_usuario = trim($limpio) !== '' ? trim($limpio) : $para_el_usuario;
                        break;
                    }
                }

                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => $para_el_usuario));
            }
            break;

        /* ---------------------------------------------------------------
           BUSCAR el nombre de un producto (celda Producto del detalle)

           Responde SIEMPRE un JSON valido: con dataType:'json' un cuerpo
           vacio hace que jQuery se vaya por error: y la celda muestre
           "Error" en lugar de "No encontrado".
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $codigo_producto = isset($_POST["codigo_producto"]) ? trim($_POST["codigo_producto"]) : '';

            if ($codigo_producto === '') {
                echo respuesta_json(array("nombre" => null));
                break;
            }

            $datos  = $sol->get_prod_x_id($codigo_producto);
            $nombre = (is_array($datos) && count($datos) > 0) ? $datos[0]["nombre"] : null;

            echo respuesta_json(array("nombre" => $nombre));
            break;

        /* ---------------------------------------------------------------
           ABRIR UNA SOLICITUD

           Lo que llega en numero_sc es el NUMERO DE SC: es lo que la grilla
           lleva en el enlace, porque codigo_solicitud tiene estado='NO' y no
           viaja al navegador.

           No se valida que sea numerico ni se castea a int: numero_sc es
           VARCHAR(20) y trae valores como 'SC-000001'.

           El codigo_solicitud real sale de la fila que devuelve el
           procedimiento, y es el que usan el detalle, el guardar y el
           eliminar.
           --------------------------------------------------------------- */
        case "buscar_2":
            header('Content-Type: application/json; charset=utf-8');

            $numero_sc = isset($_POST["numero_sc"]) ? trim($_POST["numero_sc"]) : '';

            /* Tambien se puede abrir por el codigo interno: es lo que lleva el
               enlace de la notificacion, que guarda la clave real y no el
               numero. Se traduce aca a numero_sc y sigue el mismo camino, asi
               hay un solo lugar que arma la respuesta del modal. */
            if ($numero_sc === '' && isset($_POST["codigo_solicitud"]) && is_numeric(trim($_POST["codigo_solicitud"]))) {
                try {
                    $n = $sol->get_numero_x_codigo((int)trim($_POST["codigo_solicitud"]));
                    if ($n !== null) { $numero_sc = $n; }
                } catch (Exception $e) {
                    error_log('[solicitudes] get_numero_x_codigo: ' . $e->getMessage());
                }
            }

            /* TAMBIEN SE TRADUCE CUANDO EL CODIGO LLEGA EN numero_sc.

               El enlace de la grilla manda lo que tenga en la celda, y eso
               depende de la configuracion de dbo.campos: hoy la columna 1 de
               Solicitud de Compra es CODIGO SOLICITUD -o sea un numero como
               1006- y la 2 es NUMERO SC -'SC-001006'-. El JS lo manda como
               numero_sc, y buscar_solicitud no encontraba nada: el modal se
               abria con todos los campos vacios y el motivo quedaba en la
               consola ("no devolvio ninguna fila para la SC 1006").

               Un numero_sc de verdad SIEMPRE trae letras y guion ('SC-...'),
               asi que un valor puramente numerico no puede ser otra cosa que
               el codigo interno. Se traduce y sigue el mismo camino, que es
               el unico lugar que arma la respuesta del modal.

               Asi la pantalla funciona con la columna del codigo o con la del
               numero, y no hay que acordarse de que configuracion tiene la
               grilla cada vez que se cambia desde Insertar Campos. */
            if ($numero_sc !== '' && ctype_digit($numero_sc)) {
                try {
                    $n = $sol->get_numero_x_codigo((int)$numero_sc);
                    if ($n !== null) { $numero_sc = $n; }
                } catch (Exception $e) {
                    error_log('[solicitudes] get_numero_x_codigo: ' . $e->getMessage());
                }
            }

            if ($numero_sc === '' || strlen($numero_sc) > 20) {
                echo respuesta_json(array(
                    "error"   => "No se pudo identificar la solicitud que intentas abrir.",
                    "detalle" => "numero_sc invalido: '" . $numero_sc . "'"
                ));
                break;
            }

            /* La conexion PDO no tiene ERRMODE_EXCEPTION global; el modelo se
               lo pone. Sin eso, un fallo del SP devolvia un array vacio y el
               modal se abria en blanco sin ningun aviso. */
            try {
                $datos = $sol->get_sol_x_numero($numero_sc);
            } catch (Exception $e) {
                echo respuesta_json(array(
                    "error"   => "No se pudieron leer los datos de esta solicitud.",
                    "detalle" => "buscar_solicitud fallo para la SC " . $numero_sc . ": " . $e->getMessage()
                ));
                break;
            }

            if (!is_array($datos) || count($datos) === 0) {
                echo respuesta_json(array(
                    "error"   => "No se encontraron los datos de esta solicitud.",
                    "detalle" => "buscar_solicitud no devolvio ninguna fila para la SC " . $numero_sc . "."
                ));
                break;
            }

            $row = $datos[0];

            $codigo_solicitud = isset($row["codigo_solicitud"]) ? (int)$row["codigo_solicitud"] : 0;

            if ($codigo_solicitud === 0) {
                echo respuesta_json(array(
                    "error"   => "No se pudo identificar la solicitud que intentas abrir.",
                    "detalle" => "buscar_solicitud devolvio la SC " . $numero_sc . " sin codigo_solicitud."
                ));
                break;
            }

            $output = array();
            $output["codigo_solicitud"] = $codigo_solicitud;
            $output["numero_sc"]        = isset($row["numero_sc"])       ? $row["numero_sc"]       : '';
            $output["fecha"]            = isset($row["fecha"])           ? $row["fecha"]           : '';
            $output["fecha_requerida"]  = isset($row["fecha_requerida"]) ? $row["fecha_requerida"] : '';
            $output["prioridad"]        = isset($row["prioridad"])       ? $row["prioridad"]       : '';
            $output["motivo"]           = isset($row["motivo"])          ? $row["motivo"]          : '';
            $output["codigo_almacen"]   = isset($row["codigo_almacen"])  ? $row["codigo_almacen"]  : '';
            $output["nombre_almacen"]   = isset($row["nombre_almacen"])  ? $row["nombre_almacen"]  : '';
            $output["codusu"]           = isset($row["codusu"])          ? $row["codusu"]          : '';
            $output["solicitante"]      = isset($row["solicitante"])     ? $row["solicitante"]     : '';
            $output["codesta"]          = isset($row["codesta"])         ? $row["codesta"]         : '';
            $output["nomesta"]          = isset($row["nomesta"])         ? $row["nomesta"]         : '';

            /* En que punto del circuito esta, y si a QUIEN ESTA MIRANDO le
               toca responder ahora. Lo segundo lo decide el servidor: la
               pantalla no tiene con que saberlo y, si lo supiera, seguiria
               siendo una sugerencia -el procedimiento vuelve a comprobarlo
               antes de escribir-. */
            $output["estado_aprobacion"] = isset($row["estado_aprobacion"]) ? $row["estado_aprobacion"] : 'BORRADOR';
            $output["nivel_actual"]      = isset($row["nivel_actual"])      ? $row["nivel_actual"]      : null;
            $output["es_mia"]            = ((int)$output["codusu"] === (int)$codigo_usuario_sesion);

            try {
                $output["puede_responder"] = $sol->puede_responder($codigo_usuario_sesion, $codigo_solicitud);
                $output["aprobaciones"]    = $sol->get_aprobaciones($codigo_solicitud);
            } catch (Exception $e) {
                /* Todavia sin correr conexion/aprobaciones.sql, o un fallo del
                   motor: el modal se abre igual, solo sin la parte del
                   circuito. Una solicitud se tiene que poder leer aunque la
                   aprobacion no este disponible. */
                error_log('[solicitudes] circuito no disponible: ' . $e->getMessage());
                $output["puede_responder"] = false;
                $output["aprobaciones"]    = array();
            }

            /* Si esta solicitud ya genero su orden de compra. Con esto el JS
               decide si muestra el boton "Generar orden de compra" o el aviso
               de cual genero. Devuelve null mientras generar_oc.sql no este
               corrido, asi que el modal se abre igual. */
            $output["oc_generada"] = $sol->get_oc_generada($codigo_solicitud);

            /* Si a QUIEN ESTA MIRANDO le toca generar la orden. Lo decide el
               servidor, igual que puede_responder: la pantalla no tiene con
               que saberlo. El procedimiento lo vuelve a comprobar al guardar.

               El try/catch cubre el rato en que rol_compras.sql todavia no se
               corrio: sin el rol, nadie lo tiene, y lo que corresponde es que
               el boton no aparezca, no que el modal reviente. */
            try {
                $output["es_de_compras"] = $sol->es_de_compras($codigo_usuario_sesion);
            } catch (Exception $e) {
                error_log('[solicitudes] es_de_compras: ' . $e->getMessage());
                $output["es_de_compras"] = false;
            }

            /* Sellos de auditoria. Van al formulario como texto de solo
               lectura. No se formatean aca: la fecha llega tal cual la
               devuelve SQL Server y el JS decide como mostrarla. */
            $output["fecha_alta"]         = isset($row["fecha_alta"])         ? $row["fecha_alta"]         : '';
            $output["fecha_modificacion"] = isset($row["fecha_modificacion"]) ? $row["fecha_modificacion"] : '';
            $output["fecha_baja"]         = isset($row["fecha_baja"])         ? $row["fecha_baja"]         : '';
            $output["creada_por"]         = isset($row["creado_por"])         ? $row["creado_por"]         : '';
            $output["modificada_por"]     = isset($row["modificado_por"])     ? $row["modificado_por"]     : '';

            /* El detalle se lee de su propia tabla y trae el
               codigo_detalle_solicitud. Sin ese id, al guardar una solicitud
               existente el procedimiento entiende "linea nueva" y reinserta
               todo el detalle. */
            $output["detalles"] = array();

            try {
                $detalles = $sol->get_detalle_x_solicitud($codigo_solicitud);
            } catch (Exception $e) {
                echo respuesta_json(array(
                    "error"   => "No se pudo leer el detalle de esta solicitud.",
                    "detalle" => "get_detalle_x_solicitud fallo para la solicitud " . $codigo_solicitud . ": " . $e->getMessage()
                ));
                break;
            }

            foreach ($detalles as $det) {

                $codigo_producto = isset($det["codigo_producto"]) ? $det["codigo_producto"] : '';

                /* Filas sin producto no generan linea */
                if ($codigo_producto === '' || $codigo_producto === null) { continue; }

                $output["detalles"][] = array(
                    "codigo_detalle_solicitud" => isset($det["codigo_detalle_solicitud"]) ? $det["codigo_detalle_solicitud"] : null,
                    "codigo_producto"          => $codigo_producto,
                    "nombre_producto"          => isset($det["nombre_producto"]) ? $det["nombre_producto"] : '',
                    "cantidad"                 => isset($det["cantidad"])        ? $det["cantidad"]        : 0,
                    "codigo_unidad"            => isset($det["codigo_unidad"])   ? $det["codigo_unidad"]   : '',
                    "nombre_unidad"            => isset($det["nombre_unidad"])   ? $det["nombre_unidad"]   : ''
                );
            }

            echo respuesta_json($output);
            break;

        /* ---------------------------------------------------------------
           ENVIAR A APROBACION

           Arranca el circuito. Solo el que creo la solicitud puede hacerlo,
           y eso lo comprueba el procedimiento.
           --------------------------------------------------------------- */
        case "enviar_aprobacion":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_POST["codigo_solicitud"]) ? trim($_POST["codigo_solicitud"]) : '';

            if ($codigo === '' || !is_numeric($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Codigo de solicitud invalido."));
                break;
            }

            try {
                $r = $sol->enviar_aprobacion($codigo_usuario_sesion, (int)$codigo);

                echo respuesta_json(array(
                    "success"      => true,
                    "nivel_actual" => is_array($r) && isset($r["nivel_actual"]) ? $r["nivel_actual"] : null
                ));

            } catch (Exception $e) {
                error_log('[solicitudes] enviar_aprobacion ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_aprobacion($e, "No se pudo enviar la solicitud a aprobacion.")));
            }
            break;

        /* ---------------------------------------------------------------
           APROBAR O RECHAZAR el nivel en el que esta parada
           --------------------------------------------------------------- */
        case "responder_aprobacion":
            header('Content-Type: application/json; charset=utf-8');

            $codigo     = isset($_POST["codigo_solicitud"]) ? trim($_POST["codigo_solicitud"]) : '';
            $resultado  = isset($_POST["resultado"])        ? trim($_POST["resultado"])        : '';
            $comentario = isset($_POST["comentario"])       ? trim($_POST["comentario"])       : '';

            if ($codigo === '' || !is_numeric($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Codigo de solicitud invalido."));
                break;
            }

            if (!in_array($resultado, array('APROBADA','RECHAZADA'), true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La respuesta tiene que ser APROBADA o RECHAZADA."));
                break;
            }

            /* El motivo del rechazo tambien se pide aca, antes de viajar: asi
               el usuario se entera al toque y no despues de un ida y vuelta. */
            if ($resultado === 'RECHAZADA' && $comentario === '') {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Para rechazar hay que escribir el motivo."));
                break;
            }

            if (strlen($comentario) > 255) { $comentario = substr($comentario, 0, 255); }

            try {
                $r = $sol->responder_aprobacion($codigo_usuario_sesion, (int)$codigo, $resultado,
                                                $comentario === '' ? null : $comentario);

                echo respuesta_json(array(
                    "success"           => true,
                    "estado_aprobacion" => is_array($r) && isset($r["estado_aprobacion"]) ? $r["estado_aprobacion"] : null,
                    "nivel_actual"      => is_array($r) && isset($r["nivel_actual"])      ? $r["nivel_actual"]      : null
                ));

            } catch (Exception $e) {
                error_log('[solicitudes] responder_aprobacion ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_aprobacion($e, "No se pudo registrar la respuesta.")));
            }
            break;
    }
?>
