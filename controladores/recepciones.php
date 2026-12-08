<?php
    /* =====================================================================
       CONTROLADOR DE RECEPCION DE MERCADERIAS

       Mismos controles que controladores/solicitudes.php y compras.php, por
       los mismos motivos:

       - el usuario sale de la SESION, nunca del POST;
       - las operaciones que escriben exigen POST y token CSRF;
       - todo endpoint responde SIEMPRE un JSON, con "success" explicito;
       - respuesta_json() convierte a UTF-8 antes de serializar, porque
         json_encode() devuelve false ante un byte invalido.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Recepciones.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $rec = new Recepciones();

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

    /* Los procedimientos de recepcion levantan sus errores de negocio con
       THROW 50001 y un texto escrito para leerse ("De Purina faltan recibir 3
       y se cargaron 5..."). Esos pasan tal cual.

       Cualquier otro error -un timeout, una FK, un nombre de columna- se
       cambia por uno generico: el texto crudo del motor le cuenta al que lo
       lea como esta hecha la base. El detalle va al log. Se decide por el
       NUMERO de error y no buscando palabras en el mensaje, que sale en el
       idioma de la instancia. */
    function mensaje_de_negocio($e, $porDefecto) {
        $nativo = (isset($e->errorInfo) && is_array($e->errorInfo) && isset($e->errorInfo[1]))
            ? (int)$e->errorInfo[1] : 0;

        if ($nativo === 50001) {
            $limpio = preg_replace('/^.*\[SQL Server\]\s*/s', '', $e->getMessage());
            return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
        }
        return $porDefecto;
    }

    $operacionesQueEscriben = array("guardar", "anular");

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

        /* ---------------------------------------------------------------
           LISTADO para DataTables
           --------------------------------------------------------------- */
        case "listar":
            header('Content-Type: application/json; charset=utf-8');

            $data = array();
            try {
                foreach ($rec->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* Primera celda: el checkbox de seleccion. DataTables mapea
                       aaData POR POSICION: una columna que el servidor no manda
                       revienta con "Requested unknown parameter". */
                    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[recepciones] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de recepciones."));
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
           LAS OC QUE SE PUEDEN RECIBIR (para el combo)
           --------------------------------------------------------------- */
        case "ordenes_pendientes":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "ordenes" => $rec->get_ordenes_pendientes()));
            } catch (Exception $e) {
                error_log('[recepciones] ordenes_pendientes: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer las ordenes pendientes."));
            }
            break;

        /* ---------------------------------------------------------------
           LO QUE FALTA RECIBIR DE UNA OC
           --------------------------------------------------------------- */
        case "pendiente":
            header('Content-Type: application/json; charset=utf-8');

            $codigo = isset($_POST["codigo_compras"]) ? trim($_POST["codigo_compras"]) : '';
            if ($codigo === '' || !ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Orden de compra invalida."));
                break;
            }

            try {
                $filas = $rec->get_pendiente((int)$codigo);
            } catch (Exception $e) {
                error_log('[recepciones] pendiente ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo leer la orden de compra."));
                break;
            }

            if (count($filas) === 0) {
                echo respuesta_json(array("success" => false,
                    "error" => "La orden no existe, esta anulada o no tiene productos."));
                break;
            }

            $cab = $filas[0];
            $lineas = array();
            foreach ($filas as $f) {
                $lineas[] = array(
                    "codigo_detalle_compra" => $f["codigo_detalle_compra"],
                    "codigo_producto"       => $f["codigo_producto"],
                    "nombre_producto"       => $f["nombre_producto"],
                    "cantidad_pedida"       => (int)$f["cantidad_pedida"],
                    "cantidad_recibida"     => (int)$f["cantidad_recibida"],
                    "cantidad_pendiente"    => (int)$f["cantidad_pendiente"],
                    "requiere_lote"         => ((int)$f["requiere_lote"] === 1),
                    "requiere_vencimiento"  => ((int)$f["requiere_vencimiento"] === 1)
                );
            }

            echo respuesta_json(array(
                "success"           => true,
                "codigo_compras"    => (int)$cab["codigo_compras"],
                "numero_oc"         => $cab["numero_oc"],
                "estado_aprobacion" => $cab["estado_aprobacion"],
                "estado_recepcion"  => $cab["estado_recepcion"],
                "nomprov"           => $cab["nomprov"],
                "codigo_almacen"    => $cab["codigo_almacen"],
                "nombre_almacen"    => $cab["nombre_almacen"],
                "lineas"            => $lineas
            ));
            break;

        /* ---------------------------------------------------------------
           GUARDAR (alta). Una recepcion no se edita: se anula y se hace otra.
           --------------------------------------------------------------- */
        case "guardar":

            $codigo_compras = isset($_POST["codigo_compras"]) ? trim($_POST["codigo_compras"]) : '';
            $fecha          = isset($_POST["fecha"])          ? trim($_POST["fecha"])          : '';
            $codigo_almacen = isset($_POST["codigo_almacen"]) ? trim($_POST["codigo_almacen"]) : '';
            $numero_remito  = isset($_POST["numero_remito"])  ? trim($_POST["numero_remito"])  : '';
            $observacion    = isset($_POST["observacion"])    ? trim($_POST["observacion"])    : '';

            $faltan = array();
            if (!ctype_digit($codigo_compras)) { $faltan[] = "Orden de compra"; }
            if ($fecha === '')                 { $faltan[] = "Fecha"; }
            if (!ctype_digit($codigo_almacen)) { $faltan[] = "Deposito"; }

            if (count($faltan) > 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Faltan datos obligatorios: " . implode(", ", $faltan)));
                break;
            }

            /* La fecha tiene que ser una fecha de verdad: sin esto, cualquier
               texto llega al procedimiento y SQL Server lo convierte en
               1900-01-01. */
            $p = explode('-', $fecha);
            if (count($p) !== 3 || !ctype_digit($p[0]) || !ctype_digit($p[1]) || !ctype_digit($p[2])
                || !checkdate((int)$p[1], (int)$p[2], (int)$p[0]) || (int)$p[0] < 2000) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La fecha no es valida. Use el formato AAAA-MM-DD."));
                break;
            }

            if (strlen($numero_remito) > 30) { $numero_remito = substr($numero_remito, 0, 30); }
            if (strlen($observacion)   > 255) { $observacion  = substr($observacion, 0, 255); }

            /* Las lineas. Solo se arman con los tres datos que decide quien
               recibe: cuanto llego, que lote, que vencimiento. El producto NO
               viaja: el procedimiento lo toma de la linea de la OC. */
            $lineas = array();
            if (!empty($_POST["lineas"]) && is_array($_POST["lineas"])) {
                foreach ($_POST["lineas"] as $l) {
                    $id  = isset($l["codigo_detalle_compra"]) ? trim($l["codigo_detalle_compra"]) : '';
                    $cant = isset($l["cantidad"]) ? trim($l["cantidad"]) : '';

                    if (!ctype_digit($id)) { continue; }

                    /* Cantidad vacia = no llego en esta entrega. Una cantidad
                       que no es un entero no se "arregla" en silencio: se
                       rechaza, porque redondearla seria recibir otra cosa. */
                    if ($cant === '' || $cant === '0') { continue; }
                    if (!ctype_digit($cant)) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Las cantidades recibidas tienen que ser numeros enteros mayores que cero."));
                        break 2;
                    }

                    $venc = isset($l["fecha_vencimiento"]) ? trim($l["fecha_vencimiento"]) : '';

                    $lineas[] = array(
                        "codigo_detalle_compra" => (int)$id,
                        "cantidad"              => (int)$cant,
                        "numero_lote"           => isset($l["numero_lote"]) ? substr(trim($l["numero_lote"]), 0, 50) : '',
                        "fecha_vencimiento"     => $venc === '' ? null : $venc
                    );
                }
            }

            if (count($lineas) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se cargo ninguna cantidad recibida."));
                break;
            }

            try {
                $r = $rec->guardar($codigo_usuario_sesion, (int)$codigo_compras, $fecha,
                                   (int)$codigo_almacen, $numero_remito, $observacion, $lineas);

                echo respuesta_json(array(
                    "success"          => true,
                    "CodigoRecepcion"  => is_array($r) && isset($r["CodigoRecepcion"])  ? $r["CodigoRecepcion"]  : null,
                    "numero_rm"        => is_array($r) && isset($r["numero_rm"])        ? $r["numero_rm"]        : null,
                    "estado_recepcion" => is_array($r) && isset($r["estado_recepcion"]) ? $r["estado_recepcion"] : null
                ));

            } catch (Exception $e) {
                error_log('[recepciones] guardar OC ' . $codigo_compras . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo registrar la recepcion. No se guardo nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           ANULAR
           --------------------------------------------------------------- */
        case "anular":
            $codigo = isset($_POST["codigo_recepcion"]) ? trim($_POST["codigo_recepcion"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Recepcion invalida."));
                break;
            }

            try {
                $rec->anular($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[recepciones] anular ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular la recepcion.")));
            }
            break;

        /* ---------------------------------------------------------------
           ABRIR UNA RECEPCION (por numero RM, o por codigo interno)
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $numero = isset($_POST["numero_rm"]) ? trim($_POST["numero_rm"]) : '';

            /* El enlace de la grilla manda lo que haya en la celda, y eso
               depende de que columna quedo primera en dbo.campos -se cambia
               desde Insertar Campos, sin tocar codigo-. Si viene el codigo
               interno, buscar_recepcion no encuentra nada y la pantalla
               contesta "No se encontro la recepcion 18".

               Un numero_rm de verdad SIEMPRE trae letras y guion
               ('RM-000018'), asi que un valor puramente numerico no puede ser
               otra cosa que el codigo. Se traduce y sigue el mismo camino, que
               es el unico lugar que arma la respuesta del modal. Es el mismo
               arreglo que tienen Compras y Solicitud de Compra. */
            if ($numero !== '' && ctype_digit($numero)) {
                try {
                    $n = $rec->get_numero_x_codigo((int)$numero);
                    if ($n !== null) { $numero = $n; }
                } catch (Exception $e) {
                    error_log('[recepciones] get_numero_x_codigo: ' . $e->getMessage());
                }
            }

            /* Tambien se acepta el codigo en su propio campo, que es como lo
               manda el enlace de una notificacion. */
            if ($numero === '' && isset($_POST["codigo_recepcion"])
                && ctype_digit(trim($_POST["codigo_recepcion"]))) {
                try {
                    $n = $rec->get_numero_x_codigo((int)trim($_POST["codigo_recepcion"]));
                    if ($n !== null) { $numero = $n; }
                } catch (Exception $e) {
                    error_log('[recepciones] get_numero_x_codigo: ' . $e->getMessage());
                }
            }

            if ($numero === '' || strlen($numero) > 20) {
                echo respuesta_json(array("error" => "No se pudo identificar la recepcion."));
                break;
            }

            try {
                $cab = $rec->get_x_numero($numero);
                if (count($cab) === 0) {
                    echo respuesta_json(array("error" => "No se encontro la recepcion " . $numero . "."));
                    break;
                }
                $cab = $cab[0];
                $cab["detalles"] = $rec->get_detalle((int)$cab["codigo_recepcion"]);
                $cab["anulada"]  = !empty($cab["fecha_baja"]);
                echo respuesta_json($cab);
            } catch (Exception $e) {
                error_log('[recepciones] buscar ' . $numero . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos de la recepcion."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
