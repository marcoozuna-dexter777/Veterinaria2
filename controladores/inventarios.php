<?php
    /* =====================================================================
       CONTROLADOR DE INVENTARIOS

       Mismos controles que controladores/recepciones.php y compras.php:

       - el usuario sale de la SESION, nunca del POST;
       - las operaciones que escriben exigen POST y token CSRF;
       - todo endpoint responde SIEMPRE un JSON con "success" explicito,
         salvo "planilla", que devuelve el archivo;
       - respuesta_json() convierte a UTF-8 antes de serializar, porque
         json_encode() devuelve false ante un byte invalido.

       La importacion del Excel tambien escribe, asi que pasa por los mismos
       controles: va por POST y lleva el token.
       ===================================================================== */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Inventarios.php");
    require_once("../modelos/PlanillaInventario.php");

    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    $inv = new Inventarios();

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
       un texto escrito para leerse ("Ya hay un inventario sin cerrar en
       Nemby..."). Esos pasan tal cual.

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

    /* Fecha 'aaaa-mm-dd' de verdad, o null. Sin esto cualquier texto llega
       al procedimiento y SQL Server lo convierte en 1900-01-01. */
    function fecha_o_null($v) {
        $v = trim((string)$v);
        if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/', $v, $m)) { return null; }
        if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1]) || (int)$m[1] < 2000) { return null; }
        return $v;
    }

    function entero_o_null($v) {
        $v = trim((string)$v);
        return ($v !== '' && ctype_digit($v) && (int)$v > 0) ? (int)$v : null;
    }

    $op = isset($_GET["op"]) ? $_GET["op"] : '';

    /* "planilla" LEE, pero se descarga desde un link: no puede exigir POST.
       Todo lo demas que escribe, si. */
    $operacionesQueEscriben = array("abrir", "guardar_detalle", "importar", "cerrar", "anular");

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
                foreach ($inv->get_listado() as $row) {
                    $sub_array = array();
                    foreach ($row as $valor) { $sub_array[] = $valor; }

                    /* Primera celda: el checkbox de seleccion. DataTables
                       mapea aaData POR POSICION: una columna que el servidor
                       no manda revienta con "Requested unknown parameter". */
                    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
                    array_unshift($sub_array,
                        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

                    $data[] = $sub_array;
                }
            } catch (Exception $e) {
                error_log('[inventarios] listar: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("error" => "No se pudo leer el listado de inventarios."));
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
           LOS MOTIVOS DE AJUSTE (combos)
           --------------------------------------------------------------- */
        case "motivos":
            header('Content-Type: application/json; charset=utf-8');
            try {
                echo respuesta_json(array("success" => true, "motivos" => $inv->get_motivos()));
            } catch (Exception $e) {
                error_log('[inventarios] motivos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron leer los motivos."));
            }
            break;

        /* ---------------------------------------------------------------
           ABRIR: congela el teorico del deposito
           --------------------------------------------------------------- */
        case "abrir":
            $codigo_almacen = isset($_POST["codigo_almacen"]) ? trim($_POST["codigo_almacen"]) : '';
            $fecha          = isset($_POST["fecha"]) ? fecha_o_null($_POST["fecha"]) : null;
            $observacion    = isset($_POST["observacion"]) ? trim($_POST["observacion"]) : '';

            if (!ctype_digit($codigo_almacen)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Elegi un deposito."));
                break;
            }
            if ($fecha === null) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La fecha no es valida. Use el formato AAAA-MM-DD."));
                break;
            }
            if (strlen($observacion) > 255) { $observacion = substr($observacion, 0, 255); }

            /* Ciego por defecto: si el que cuenta ve lo que el sistema cree
               que hay, escribe eso. El conteo a ciegas es el unico que
               detecta algo. */
            $ciego             = (isset($_POST["ciego"]) && $_POST["ciego"] === '0') ? 0 : 1;
            $incluir_sin_saldo = (isset($_POST["incluir_sin_saldo"]) && $_POST["incluir_sin_saldo"] === '1') ? 1 : 0;

            try {
                $r = $inv->abrir($codigo_usuario_sesion, (int)$codigo_almacen, $fecha,
                                 $ciego, $incluir_sin_saldo,
                                 entero_o_null(isset($_POST["codtip"]) ? $_POST["codtip"] : ''),
                                 entero_o_null(isset($_POST["codigo_marca"]) ? $_POST["codigo_marca"] : ''),
                                 entero_o_null(isset($_POST["vence_en_dias"]) ? $_POST["vence_en_dias"] : ''),
                                 $observacion);

                echo respuesta_json(array(
                    "success"           => true,
                    "codigo_inventario" => is_array($r) && isset($r["codigo_inventario"]) ? $r["codigo_inventario"] : null,
                    "numero_inventario" => is_array($r) && isset($r["numero_inventario"]) ? $r["numero_inventario"] : null,
                    "lineas"            => is_array($r) && isset($r["lineas"]) ? (int)$r["lineas"] : 0,
                    "ciego"             => is_array($r) && isset($r["ciego"]) ? (int)$r["ciego"] : 1
                ));
            } catch (Exception $e) {
                error_log('[inventarios] abrir deposito ' . $codigo_almacen . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo abrir el inventario. No se guardo nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           ABRIR UN INVENTARIO QUE YA EXISTE (por su numero)
           --------------------------------------------------------------- */
        case "buscar":
            header('Content-Type: application/json; charset=utf-8');

            $numero = isset($_POST["numero_inventario"]) ? trim($_POST["numero_inventario"]) : '';
            if ($numero === '' || strlen($numero) > 20) {
                echo respuesta_json(array("error" => "No se pudo identificar el inventario."));
                break;
            }

            try {
                $cab = $inv->get_x_numero($numero);
                if (count($cab) === 0) {
                    echo respuesta_json(array("error" => "No se encontro el inventario " . $numero . "."));
                    break;
                }
                $cab = $cab[0];
                $det = $inv->get_detalle((int)$cab["codigo_inventario"]);
                $cab["lineas"]  = $det["lineas"];
                $cab["totales"] = $det["totales"];
                $cab["motivos"] = $inv->get_motivos();
                echo respuesta_json($cab);
            } catch (Exception $e) {
                error_log('[inventarios] buscar ' . $numero . ': ' . $e->getMessage());
                echo respuesta_json(array("error" => "No se pudieron leer los datos del inventario."));
            }
            break;

        /* ---------------------------------------------------------------
           DESCARGAR LA PLANILLA
           --------------------------------------------------------------- */
        case "planilla":
            $codigo = isset($_GET["codigo_inventario"]) ? trim($_GET["codigo_inventario"]) : '';
            if (!ctype_digit($codigo)) {
                header('Content-Type: application/json; charset=utf-8');
                http_response_code(400);
                echo json_encode(array("success" => false, "error" => "Inventario invalido."));
                break;
            }

            try {
                $cab = $inv->get_detalle((int)$codigo);   // solo para comprobar que existe
                $filas = $inv->get_planilla((int)$codigo);

                /* La cabecera para el encabezado de la hoja. */
                $meta = array("numero_inventario" => 'INV-' . str_pad($codigo, 6, '0', STR_PAD_LEFT),
                              "deposito" => '', "fecha" => '', "ciego" => 1);
                $c = $inv->get_x_numero($meta["numero_inventario"]);
                if (count($c) > 0) {
                    $meta["numero_inventario"] = $c[0]["numero_inventario"];
                    $meta["deposito"]          = $c[0]["nombre_almacen"];
                    $meta["fecha"]             = $c[0]["fecha"];
                    $meta["ciego"]             = (int)$c[0]["ciego"];
                }

                if (count($filas) === 0) {
                    header('Content-Type: application/json; charset=utf-8');
                    echo json_encode(array("success" => false, "error" => "El inventario no tiene lineas."));
                    break;
                }

                $r = PlanillaInventario::escribir($meta, $filas);

                /* Si no se pudo armar un .xlsx, escribir() devuelve el CSV y
                   se manda como CSV: es preferible a fallar. */
                if (is_array($r) && isset($r["tipo"]) && $r["tipo"] === 'csv') {
                    $nombre = 'Inventario_' . $meta["numero_inventario"] . '.csv';
                    header('Content-Type: text/csv; charset=utf-8');
                    $contenido = $r["contenido"];
                } else {
                    $nombre = 'Inventario_' . $meta["numero_inventario"] . '.xlsx';
                    header('Content-Type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
                    $contenido = is_array($r) ? $r["contenido"] : $r;
                }

                header('Content-Disposition: attachment; filename="' . $nombre . '"');
                header('Content-Length: ' . strlen($contenido));
                header('Cache-Control: no-store');
                echo $contenido;

            } catch (Exception $e) {
                error_log('[inventarios] planilla ' . $codigo . ': ' . $e->getMessage());
                header('Content-Type: application/json; charset=utf-8');
                http_response_code(500);
                echo json_encode(array("success" => false, "error" => "No se pudo generar la planilla."));
            }
            break;

        /* ---------------------------------------------------------------
           IMPORTAR LA PLANILLA CONTADA

           Escribe SOLO el detalle. El stock no se toca hasta el cierre.
           --------------------------------------------------------------- */
        case "importar":
            $codigo = isset($_POST["codigo_inventario"]) ? trim($_POST["codigo_inventario"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Inventario invalido."));
                break;
            }

            if (!isset($_FILES["planilla"]) || $_FILES["planilla"]["error"] !== UPLOAD_ERR_OK) {
                $motivo = "No llego ningun archivo.";
                if (isset($_FILES["planilla"]["error"])) {
                    if ($_FILES["planilla"]["error"] === UPLOAD_ERR_INI_SIZE
                        || $_FILES["planilla"]["error"] === UPLOAD_ERR_FORM_SIZE) {
                        $motivo = "El archivo es mas grande de lo que el servidor acepta.";
                    }
                }
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => $motivo));
                break;
            }

            $nombre_original = $_FILES["planilla"]["name"];
            $ext = strtolower(pathinfo($nombre_original, PATHINFO_EXTENSION));
            if (!in_array($ext, array('xlsx','csv','txt'), true)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "Subi la planilla en formato .xlsx o .csv. Los .xls viejos no se pueden leer."));
                break;
            }

            try {
                $leidas = PlanillaInventario::leer($_FILES["planilla"]["tmp_name"], $nombre_original);
            } catch (Exception $e) {
                error_log('[inventarios] leer planilla: ' . $e->getMessage());
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => $e->getMessage()));
                break;
            }

            if (count($leidas) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "La planilla no tiene ninguna fila con datos. "
                             . "Revisa que sea la que bajaste de este inventario."));
                break;
            }

            /* Lo que el inventario tiene hoy: sirve para avisar que filas de
               la planilla no pertenecen a este inventario en vez de
               descartarlas en silencio. */
            $det = $inv->get_detalle((int)$codigo);
            $validos = array();
            foreach ($det["lineas"] as $l) { $validos[(int)$l["codigo_detalle_inventario"]] = true; }

            $lineas = array();
            $ajenas = 0; $mal_numero = 0; $vacias = 0;

            foreach ($leidas as $f) {
                if (!isset($validos[$f["id"]])) { $ajenas++; continue; }

                $cant = str_replace(' ', '', (string)$f["cantidad"]);

                /* VACIO NO ES CERO. Vacio = todavia no se conto: la linea se
                   deja como esta. Cero = se conto y no hay. Si el vacio se
                   tomara como cero, una planilla a medio llenar vaciaria
                   medio deposito. */
                if ($cant === '') { $vacias++; continue; }

                /* En la planilla la gente escribe "1.234,5" o "1,5". Se
                   normaliza a punto decimal. Lo que no es un numero NO se
                   arregla en silencio: se cuenta y se avisa. */
                if (substr_count($cant, ',') === 1 && strpos($cant, '.') !== false) {
                    $cant = str_replace('.', '', $cant);   // 1.234,5 -> 1234,5
                }
                $cant = str_replace(',', '.', $cant);

                if (!is_numeric($cant) || (float)$cant < 0) { $mal_numero++; continue; }

                $lineas[] = array(
                    "codigo_detalle_inventario" => $f["id"],
                    "cantidad"                  => (float)$cant,
                    "observacion"               => $f["observacion"] === '' ? null
                                                   : substr($f["observacion"], 0, 255)
                );
            }

            if (count($lineas) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false,
                    "error" => "No se pudo tomar ninguna cantidad de la planilla."
                             . ($ajenas > 0 ? " Hay " . $ajenas . " fila(s) que no son de este inventario." : "")
                             . ($mal_numero > 0 ? " Hay " . $mal_numero . " cantidad(es) que no son numeros." : "")));
                break;
            }

            try {
                $r = $inv->guardar_detalle($codigo_usuario_sesion, (int)$codigo, $lineas);

                echo respuesta_json(array(
                    "success"        => true,
                    "importadas"     => count($lineas),
                    "sin_contar"     => $vacias,
                    "ajenas"         => $ajenas,
                    "mal_numero"     => $mal_numero,
                    "lineas"         => is_array($r) && isset($r["lineas"])         ? (int)$r["lineas"] : null,
                    "contadas"       => is_array($r) && isset($r["contadas"])       ? (int)$r["contadas"] : null,
                    "con_diferencia" => is_array($r) && isset($r["con_diferencia"]) ? (int)$r["con_diferencia"] : null
                ));
            } catch (Exception $e) {
                error_log('[inventarios] importar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar lo importado. No se guardo nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           GUARDAR EL DETALLE editado a mano en la grilla
           --------------------------------------------------------------- */
        case "guardar_detalle":
            $codigo = isset($_POST["codigo_inventario"]) ? trim($_POST["codigo_inventario"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Inventario invalido."));
                break;
            }

            $lineas = array();
            if (!empty($_POST["lineas"]) && is_array($_POST["lineas"])) {
                foreach ($_POST["lineas"] as $l) {

                    $id   = isset($l["codigo_detalle_inventario"]) ? trim($l["codigo_detalle_inventario"]) : '';
                    $prod = isset($l["codigo_producto"]) ? trim($l["codigo_producto"]) : '';
                    $cant = isset($l["cantidad"]) ? trim(str_replace(',', '.', $l["cantidad"])) : '';

                    /* O es una linea de la planilla, o es un producto que
                       aparecio y hay que agregar. Cualquier otra cosa se
                       descarta. */
                    if (!ctype_digit($id) && !ctype_digit($prod)) { continue; }

                    if ($cant !== '' && (!is_numeric($cant) || (float)$cant < 0)) {
                        http_response_code(400);
                        echo respuesta_json(array("success" => false,
                            "error" => "Las cantidades contadas tienen que ser numeros mayores o iguales a cero."));
                        break 2;
                    }

                    $linea = array(
                        "codigo_detalle_inventario" => ctype_digit($id)   ? (int)$id   : null,
                        "codigo_producto"           => ctype_digit($prod) ? (int)$prod : null,
                        "cantidad"                  => $cant === '' ? null : (float)$cant,
                        "codigo_motivo"             => entero_o_null(isset($l["codigo_motivo"]) ? $l["codigo_motivo"] : ''),
                        "observacion"               => isset($l["observacion"]) && trim($l["observacion"]) !== ''
                                                       ? substr(trim($l["observacion"]), 0, 255) : null
                    );

                    /* Solo las lineas agregadas traen lote: las de la
                       planilla ya lo tienen congelado. */
                    if ($linea["codigo_detalle_inventario"] === null) {
                        $linea["numero_lote"] = isset($l["numero_lote"])
                            ? substr(trim($l["numero_lote"]), 0, 50) : '';
                        $venc = isset($l["fecha_vencimiento"]) ? fecha_o_null($l["fecha_vencimiento"]) : null;
                        $linea["fecha_vencimiento"] = $venc;
                    }

                    $lineas[] = $linea;
                }
            }

            if (count($lineas) === 0) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "No hay nada para guardar."));
                break;
            }

            try {
                $r = $inv->guardar_detalle($codigo_usuario_sesion, (int)$codigo, $lineas);
                echo respuesta_json(array(
                    "success"        => true,
                    "lineas"         => is_array($r) && isset($r["lineas"])         ? (int)$r["lineas"] : null,
                    "contadas"       => is_array($r) && isset($r["contadas"])       ? (int)$r["contadas"] : null,
                    "con_diferencia" => is_array($r) && isset($r["con_diferencia"]) ? (int)$r["con_diferencia"] : null
                ));
            } catch (Exception $e) {
                error_log('[inventarios] guardar_detalle ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo guardar el conteo. No se guardo nada.")));
            }
            break;

        /* ---------------------------------------------------------------
           CERRAR: el unico paso que mueve stock
           --------------------------------------------------------------- */
        case "cerrar":
            $codigo = isset($_POST["codigo_inventario"]) ? trim($_POST["codigo_inventario"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Inventario invalido."));
                break;
            }

            $no_contadas = (isset($_POST["no_contadas"]) && $_POST["no_contadas"] === 'CERO') ? 'CERO' : 'DEJAR';
            $motivo      = entero_o_null(isset($_POST["codigo_motivo_defecto"]) ? $_POST["codigo_motivo_defecto"] : '');

            try {
                $r = $inv->cerrar($codigo_usuario_sesion, (int)$codigo, $no_contadas, $motivo);
                echo respuesta_json(array(
                    "success"           => true,
                    "numero_inventario" => is_array($r) && isset($r["numero_inventario"]) ? $r["numero_inventario"] : null,
                    "ajustes"           => is_array($r) && isset($r["ajustes"])  ? (int)$r["ajustes"] : 0,
                    "entradas"          => is_array($r) && isset($r["entradas"]) ? (int)$r["entradas"] : 0,
                    "salidas"           => is_array($r) && isset($r["salidas"])  ? (int)$r["salidas"] : 0
                ));
            } catch (Exception $e) {
                error_log('[inventarios] cerrar ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo cerrar el inventario. No se aplico ningun ajuste.")));
            }
            break;

        /* ---------------------------------------------------------------
           ANULAR
           --------------------------------------------------------------- */
        case "anular":
            $codigo = isset($_POST["codigo_inventario"]) ? trim($_POST["codigo_inventario"]) : '';
            if (!ctype_digit($codigo)) {
                http_response_code(400);
                echo respuesta_json(array("success" => false, "error" => "Inventario invalido."));
                break;
            }

            try {
                $inv->anular($codigo_usuario_sesion, (int)$codigo);
                echo respuesta_json(array("success" => true));
            } catch (Exception $e) {
                error_log('[inventarios] anular ' . $codigo . ': ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false,
                    "error" => mensaje_de_negocio($e, "No se pudo anular el inventario.")));
            }
            break;

        /* ---------------------------------------------------------------
           BUSCADOR DE PRODUCTOS (para agregar lo que aparecio)
           --------------------------------------------------------------- */
        case "buscar_productos":
            header('Content-Type: application/json; charset=utf-8');

            $texto = isset($_REQUEST["q"]) ? trim($_REQUEST["q"]) : '';
            if (strlen($texto) < 2) {
                echo respuesta_json(array("success" => true, "productos" => array()));
                break;
            }
            try {
                echo respuesta_json(array("success" => true, "productos" => $inv->buscar_productos($texto)));
            } catch (Exception $e) {
                error_log('[inventarios] buscar_productos: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudieron buscar los productos."));
            }
            break;

        /* ---------------------------------------------------------------
           INFORME DE MOVIMIENTOS POR PERIODO

           No es el inventario: es el kardex resumido -que habia, que entro,
           que se vendio, que se tiro, que queda-.
           --------------------------------------------------------------- */
        case "resumen":
            header('Content-Type: application/json; charset=utf-8');

            $alm    = entero_o_null(isset($_REQUEST["codigo_almacen"]) ? $_REQUEST["codigo_almacen"] : '');
            $codtip = entero_o_null(isset($_REQUEST["codtip"]) ? $_REQUEST["codtip"] : '');
            $desde  = isset($_REQUEST["desde"]) ? fecha_o_null($_REQUEST["desde"]) : null;
            $hasta  = isset($_REQUEST["hasta"]) ? fecha_o_null($_REQUEST["hasta"]) : null;

            try {
                echo respuesta_json(array("success" => true,
                    "filas" => $inv->get_resumen($alm, $desde, $hasta, $codtip)));
            } catch (Exception $e) {
                error_log('[inventarios] resumen: ' . $e->getMessage());
                http_response_code(500);
                echo respuesta_json(array("success" => false, "error" => "No se pudo armar el informe."));
            }
            break;

        default:
            header('Content-Type: application/json; charset=utf-8');
            http_response_code(400);
            echo json_encode(array("error" => "Operacion desconocida."));
            break;
    }
?>
