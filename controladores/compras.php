<?php
    /* TODO: Llamando Clases */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Compras.php");

    /* =====================================================================
       Quien es el usuario lo decide el SERVIDOR, no el formulario.

       Why: la vista imprimia el id de sesion en dos <input type="hidden">
       (codususe y codusu) y aqui se leia $_POST["codususe"]. Como
       guardar() manda el form con FormData, ese valor viajaba tal como
       estuviera en el DOM: abriendo DevTools y cambiando el campo, la
       compra quedaba registrada a nombre de otro usuario. Comprobado el
       2026-09-06 con la sesion de marozu (codusu 7) falseada a 1.

       El guard ademas cubre un caso que antes fallaba mudo: si la sesion
       expiraba con el modal abierto, $_SESSION["codusu"] no existia y se
       insertaba la compra con usuario nulo. Ahora responde 401.
       ===================================================================== */
    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];

    /* TODO: Inicializando clase */
    $comp = new Compras();

    /* =====================================================================
       Helpers de respuesta JSON.

       Why: json_encode() devuelve FALSE (y por tanto se imprimia una cadena
       vacia) cuando algun texto viene de SQL Server en Latin1/Windows-1252
       en lugar de UTF-8 -- por ejemplo un nombre de producto o proveedor con
       tilde o con "n" con virgulilla. Eso hacia que una compra concreta
       "no funcionara" mientras otras si, sin ningun mensaje de error.
       ===================================================================== */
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
       leerse -"No podes aprobar tu propio documento", "No hay ningun nivel de
       aprobacion configurado"-, asi que se dejan pasar tal cual. Cualquier
       otro error se cambia por un texto generico: el error crudo del motor le
       cuenta al que lo lea como esta hecha la base.

       Es la misma funcion que en controladores/solicitudes.php. Se copia y no
       se saca a un archivo compartido: son dos controladores y el dia que uno
       necesite un mensaje distinto, no hay que desenredar nada. */
    function mensaje_de_aprobacion($e, $porDefecto) {
        $msg = $e->getMessage();
        $conocidos = array('No tienes permiso', 'no existe', 'ya esta en aprobacion',
                           'ya esta aprobada', 'ya esta aprobado', 'Solo quien creo',
                           'Solo quien lo creo', 'ningun nivel de aprobacion',
                           'ningun producto cargado', 'no esta esperando aprobacion',
                           'ya fue respondido', 'No tenes el rol', 'tu propio documento',
                           'escribir el motivo');

        foreach ($conocidos as $pedazo) {
            if (stripos($msg, $pedazo) !== false) {
                $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                return trim($limpio) !== '' ? trim($limpio) : $porDefecto;
            }
        }
        return $porDefecto;
    }
    /* =====================================================================
       Puerta de las operaciones que ESCRIBEN.

       Dos controles, y hacen falta los dos:

       1. Metodo POST. Antes daba lo mismo: `op=guardar` por GET llegaba hasta
          la validacion. No podia hacer dano porque los datos se leen de $_POST
          y una URL no los provee, pero un <img src="...?op=guardar"> no tiene
          por que llegar tan adentro.

       2. Token CSRF. Es el control de verdad. La cookie de sesion viaja sola en
          cada pedido, asi que sin esto una pagina de otro sitio podia hacer que
          TU navegador guardara una compra con TU sesion. Y desde el punto 6 esa
          compra quedaria registrada a tu nombre, sin rastro de que vino de
          afuera. El token esta en el HTML del formulario, que un sitio ajeno no
          puede leer.

       hash_equals y no ==: compara en tiempo constante, sin filtrar informacion
       por cuanto tarda en encontrar la primera diferencia.

       Solo se exige en guardar y eliminar. Las lecturas (listar, buscar,
       buscar_2) no lo piden: no cambian nada y pedirselo obligaria a tocar
       llamadas del JS que hoy andan bien.
       ===================================================================== */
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
        /* TODO: Listado de registros formato JSON para Datatable JS */
         case "listar":
            $datos=$comp->get_comp();
            $data=Array();
             foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $camp => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
    /* La grilla NO lleva columnas de Editar ni Eliminar: se abre un registro
       haciendo click en el codigo (el enlace lo pone initTablaDatos en
       Clases/Listar.js) y se borra desde el boton Eliminar del formulario,
       al lado de Guardar.

       Aca habia dos lineas comentadas que armaban esos botones con
       $row["codciu"] -el codigo de CIUDAD, que en una fila de Compras no
       existe- y llamaban a un eliminar() que terminaba en EliminarCiudad.
       Se borraron: no eran de este modulo. */

    /* Primera celda: el checkbox de seleccion, igual que la grilla del detalle
       de una compra. La arma el SERVIDOR porque DataTables mapea aaData POR
       POSICION: una columna que el servidor no manda revienta con
       "Requested unknown parameter". */
    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
    array_unshift($sub_array,
        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}


            
            
            /* =============================================================
               ESTE ERA EL BUG DEL "Procesando..." QUE NO TERMINABA.

               DataTables numera cada peticion: manda 'draw' (>= 1.10) o
               'sEcho' (legacy) y al recibir la respuesta hace

                   if (draw * 1 < settings.iDraw) return;

               es decir, DESCARTA EN SILENCIO cualquier respuesta cuyo draw
               sea menor que el que espera, sin quitar el "Procesando...".

               Con "sEcho" => 1 fijo, la primera carga (draw 1) funcionaba y
               TODO ajax.reload() posterior (draw 2, 3, 4...) se descartaba.
               Por eso el listado nunca se refrescaba al cerrar el modal.

               Hay que devolver el mismo numero que mando el cliente.
               ============================================================= */
            $draw = 1;
            if (isset($_POST["draw"]))          { $draw = intval($_POST["draw"]); }
            elseif (isset($_GET["draw"]))       { $draw = intval($_GET["draw"]); }
            elseif (isset($_POST["sEcho"]))     { $draw = intval($_POST["sEcho"]); }
            elseif (isset($_GET["sEcho"]))      { $draw = intval($_GET["sEcho"]); }

            $total = count($data);

            $results = array(
                /* nombres nuevos (DataTables >= 1.10) */
                "draw"                 => $draw,
                "recordsTotal"         => $total,
                "recordsFiltered"      => $total,
                /* nombres legacy, que son los que este proyecto venia usando */
                "sEcho"                => $draw,
                "iTotalRecords"        => $total,
                "iTotalDisplayRecords" => $total,
                "aaData"               => $data);

            echo respuesta_json($results);
            break;
            
      case "mostrar":
        $datos = $comp->get_ciu_x_id($_POST["codciu"]);
        if (is_array($datos) == true and count($datos) > 0) {
            foreach ($datos as $row) {
                $output["codciu"] = $row["codciu"];
                $output["nomciu"] = $row["nomciu"];
                $output["coddis"] = $row["coddis"];
                $output["nomdis"] = $row["nomdis"];
                $output["nomesta"] = $row["nomesta"];
                $output["codesta"] = $row["codesta"];
            }
            echo json_encode($output);
        }
        break;
case "guardar":

    /* =====================================================================
       Este endpoint tiene que responder SIEMPRE un JSON que diga si guardo
       o no.

       Why: antes, cualquier excepcion de PDO salia como un fatal de PHP en
       HTML pero con status 200. Del otro lado, guardar() usaba $.ajax sin
       dataType, asi que jQuery tomaba ese HTML como respuesta valida, se
       iba por success:, cerraba el modal y mostraba "Cabecera guardada
       correctamente". El usuario perdia lo cargado y creia que estaba
       guardado.

       Ahora: Content-Type json, try/catch alrededor de todo, y un campo
       "success" explicito que el JS mira antes de cantar victoria. El
       cliente decide por el contenido de la respuesta, no por el hecho de
       que haya llegado una.
       ===================================================================== */
    header('Content-Type: application/json; charset=utf-8');

    /* =====================================================================
       Validar la cabecera ANTES de tocar la base.

       Why: los <select> del formulario tienen como placeholder
       <option selected disabled value="">. Una opcion deshabilitada no
       cuenta como seleccionada, asi que si el usuario no elige nada el
       campo NO llega vacio: no llega. Leer $_POST["codprov"] directo daba
       "Undefined array key" y le mandaba null al procedimiento.

       Hasta ahora eso lo tapaba el required del navegador, que es solo del
       lado del cliente: desaparece con un POST directo al controlador.
       La validacion de verdad tiene que estar aca.
       ===================================================================== */
    $campos_requeridos = array(
        "fecha"                  => "Fecha",
        "codprov"                => "Proveedor",
        "codigo_almacen"         => "Almacen",
        /* 2026-09-20: "codesta" salio de aca. El Estado dejo de ser un combo
           del formulario: lo escribe el circuito de aprobacion. El parametro
           del procedimiento se mantiene -GuardarActualizarCompra lo ignora-
           para no cambiarle la firma. */
        "codigo_tipo_de_monedas" => "Moneda",
        /* "coddep" salio de aca: el deposito ya no se guarda. */
        "codigo_centro_costo"    => "Centro de costo"
    );

    $cab = array();
    $faltantes = array();

    foreach ($campos_requeridos as $campo => $etiqueta) {
        $valor = isset($_POST[$campo]) ? trim($_POST[$campo]) : '';
        if ($valor === '') {
            $faltantes[] = $etiqueta;
        }
        $cab[$campo] = $valor;
    }

    if (count($faltantes) > 0) {
        http_response_code(400);
        echo respuesta_json(array(
            "success" => false,
            "error"   => "Faltan datos obligatorios: " . implode(", ", $faltantes)
        ));
        break;
    }

    /* =====================================================================
       La fecha, ademas de venir, tiene que ser una fecha.

       Why: el min/max del <input type="date"> es del navegador y desaparece
       con un POST directo. Sin este control, cualquier texto llegaba al
       procedimiento; SQL Server convierte lo que no entiende en 1900-01-01,
       que es su fecha cero, y asi quedo guardada la compra 16.

       checkdate() valida que el dia exista de verdad: descarta 2026-02-30,
       que un formato AAAA-MM-DD acepta sin chistar.
       ===================================================================== */
    $partes = explode('-', $cab["fecha"]);

    $fechaValida = count($partes) === 3
        && ctype_digit($partes[0]) && ctype_digit($partes[1]) && ctype_digit($partes[2])
        && checkdate((int)$partes[1], (int)$partes[2], (int)$partes[0])
        && (int)$partes[0] >= 2000 && (int)$partes[0] <= 2100;

    if (!$fechaValida) {
        http_response_code(400);
        echo respuesta_json(array(
            "success" => false,
            "error"   => "La fecha no es valida. Use el formato AAAA-MM-DD, con un ano entre 2000 y 2100.",
            "detalle" => "fecha recibida: '" . $cab["fecha"] . "'"
        ));
        break;
    }

    /* Vacio = alta nueva; con valor = edicion. */
    $codigo_compras = isset($_POST["codigo_compras"]) && trim($_POST["codigo_compras"]) !== ''
        ? trim($_POST["codigo_compras"])
        : null;

    /* =====================================================================
       Un producto no puede repetirse dentro de la misma compra.

       Why: regla de negocio confirmada por Marco. Se controla ACA, antes de
       tocar la base, para que un detalle repetido no guarde la cabecera y
       recien falle a mitad de camino dejando la compra a medias.

       Esto no reemplaza al control en el motor: GuardarActualizarCompraDetalle
       tiene su IF EXISTS y la tabla su UNIQUE (codigo_compras, codigo_producto).
       Esta validacion existe para dar un mensaje entendible; la garantia la da
       la base.
       ===================================================================== */
    if (!empty($_POST["productos"])) {

        $vistos     = array();
        $repetidos  = array();

        /* Lineas a las que les falta cantidad o precio.

           2026-09-20: esta comprobacion estaba ADENTRO del try, en el mismo
           foreach que guarda cada linea. O sea que la cabecera ya estaba
           insertada cuando saltaba, y la compra quedaba creada con CERO
           lineas: asi nacieron OC-000023 y OC-000024.

           Con "Generar orden de compra" eso dejo de ser un caso raro y paso a
           ser el caso NORMAL: las lineas llegan desde la solicitud con el
           precio vacio a proposito, porque lo pone el comprador. Si se le
           escapa uno, no puede quedar una orden fantasma en el listado.

           Va junto a la de productos repetidos, ANTES de tocar la base: o se
           guarda todo, o no se guarda nada. */
        $incompletos = array();

        foreach ($_POST["productos"] as $prod) {
            $cod = isset($prod["codigo_producto"]) ? trim($prod["codigo_producto"]) : '';
            if ($cod === '') { continue; }

            if (isset($vistos[$cod])) {
                $repetidos[$cod] = true;
            }
            $vistos[$cod] = true;

            $cantidad = isset($prod["cantidad"]) ? trim($prod["cantidad"]) : '';
            $precio   = isset($prod["precio"])   ? trim($prod["precio"])   : '';

            if ($cantidad === '' || $precio === '') { $incompletos[$cod] = true; }
        }

        if (count($repetidos) > 0) {
            http_response_code(400);
            echo respuesta_json(array(
                "success" => false,
                "error"   => "El detalle tiene productos repetidos: " . implode(", ", array_keys($repetidos))
                             . ". Cada producto puede figurar una sola vez por compra."
            ));
            break;
        }

        if (count($incompletos) > 0) {
            http_response_code(400);
            echo respuesta_json(array(
                "success" => false,
                "error"   => "Falta la cantidad o el precio en " . count($incompletos)
                             . (count($incompletos) === 1 ? " producto: " : " productos: ")
                             . implode(", ", array_keys($incompletos))
                             . ". No se guardo nada; completa esas filas y volve a guardar."
            ));
            break;
        }
    }

    /* De que solicitud de compra sale esta orden, si sale de alguna.

       Llega de un hidden que puso "Generar orden de compra". Que venga del
       navegador no lo hace peligroso: el procedimiento comprueba que la
       solicitud exista, este APROBADA y no haya generado otra orden, y un
       indice unico filtrado lo garantiza aunque dos personas aprieten el
       boton a la vez. Aca solo se limpia el formato. */
    $solicitud_origen = isset($_POST["codigo_solicitud"]) ? trim($_POST["codigo_solicitud"]) : '';
    $solicitud_origen = ($solicitud_origen !== '' && is_numeric($solicitud_origen))
        ? (int)$solicitud_origen : null;

    try {

        // Guardar cabecera
        $compr = $comp->insert_compras(
            $codigo_usuario_sesion,
            $codigo_compras,
            $cab["fecha"],
            $cab["codprov"],
            $cab["codigo_almacen"],
            null,                    /* codesta: lo decide el circuito */
            $cab["codigo_tipo_de_monedas"],
            $cab["codigo_centro_costo"],
            $solicitud_origen
        );

        /* El SP tiene que devolver el codigo. Si no vino, no hay compra:
           antes esto seguia adelante con $CodigoCompra nulo y guardaba los
           detalles colgados de la nada. */
        $CodigoCompra = is_array($compr) && isset($compr["CodigoCompra"]) ? $compr["CodigoCompra"] : null;

        if ($CodigoCompra === null || $CodigoCompra === '') {
            http_response_code(500);
            echo respuesta_json(array(
                "success" => false,
                "error"   => "No se pudo guardar la compra. No se registro ningun cambio.",
                "detalle" => "GuardarActualizarCompra no devolvio CodigoCompra."
            ));
            break;
        }

        /* SI LOS PRECIOS DE ESTA COMPRA LLEVAN IVA.

           Va en su propia llamada, despues de la cabecera: el procedimiento
           grande no recibe este dato y reescribirlo entero para agregar una
           columna es como se borran arreglos ajenos sin enterarse.

           El procedimiento se niega a cambiarlo si la compra ya tiene
           mercaderia recibida -el costo de stock se calculo con el valor
           anterior-, y ese rechazo tiene que llegar al usuario, no morir en
           el log: por eso NO va dentro de un try que lo trague. */
        $comp->fijar_precios_con_iva(
            $CodigoCompra,
            (isset($_POST["precios_con_iva"]) && trim($_POST["precios_con_iva"]) === '1')
        );

        /* =================================================================
           Lineas que el usuario saco de la grilla.

           Se borran ANTES de guardar el resto: asi el recalculo del total que
           hace GuardarActualizarCompraDetalle al final de cada linea ya no
           cuenta las borradas. Si no queda ninguna linea por guardar, ese SP
           no se llama y el total se recalcula abajo a mano.

           El modelo filtra por codigo_compras, asi que un id manipulado no
           puede borrar el detalle de otra compra.
           ================================================================= */
        $DetallesEliminados = 0;

        if (!empty($_POST["eliminados"]) && is_array($_POST["eliminados"])) {
            foreach ($_POST["eliminados"] as $idDetalle) {
                $idDetalle = trim($idDetalle);
                if ($idDetalle === '' || !is_numeric($idDetalle)) { continue; }

                $DetallesEliminados += $comp->eliminar_detalle_compra($CodigoCompra, (int)$idDetalle);
            }
        }

        $DetallesGuardados = array();

        if (!empty($_POST["productos"])) {
            foreach ($_POST["productos"] as $prod) {

                /* No guardar filas vacias del grid */
                if (!isset($prod["codigo_producto"]) || trim($prod["codigo_producto"]) === '') {
                    continue;
                }

                /* Mismo criterio que arriba: las celdas del grid tampoco
                   tienen por que llegar. Sin isset, una fila a medio cargar
                   generaba warnings y le mandaba null al procedimiento. */
                /* Que falte cantidad o precio ya se comprobo ARRIBA, antes de
                   tocar la base. Aca solo se leen. */
                $cantidad = isset($prod["cantidad"]) ? trim($prod["cantidad"]) : '';
                $precio   = isset($prod["precio"])   ? trim($prod["precio"])   : '';

                $detalle = $comp->insert_compras_detalles(
                    $codigo_usuario_sesion,
                    !empty($prod["codigo_detalle_compra"]) ? $prod["codigo_detalle_compra"] : null,
                    $CodigoCompra,
                    $prod["codigo_producto"],
                    $cantidad,
                    $precio
                );
                $DetallesGuardados[] = is_array($detalle) && isset($detalle["CodigoDetalleCompra"])
                    ? $detalle["CodigoDetalleCompra"]
                    : null;
            }
        }

        /* Si se borraron lineas y no quedo ninguna por guardar, el SP del
           detalle no corrio ni una vez y el total seguiria con el valor viejo. */
        if ($DetallesEliminados > 0 && count($DetallesGuardados) === 0) {
            $comp->recalcular_total_compra($CodigoCompra);
        }

        echo respuesta_json(array(
            "success"      => true,
            "CodigoCompra" => $CodigoCompra,
            "Detalles"     => $DetallesGuardados,
            "Eliminados"   => $DetallesEliminados
        ));

    } catch (Exception $e) {

        /* OJO: si la cabecera ya se inserto y falla un detalle, la cabecera
           queda guardada. No hay transaccion que abarque los dos SP, asi
           que se avisa con el codigo para que se pueda revisar a mano.

           El error va TAMBIEN al log: el usuario ve un cartel generico y el
           "detalle" de este JSON solo se ve si a alguien se le ocurre abrir
           la consola. Sin el log, un fallo aca no deja rastro en ningun
           lado. */
        error_log('[compras] guardar (compra ' . (isset($CodigoCompra) ? $CodigoCompra : '?') . '): '
                  . $e->getMessage());

        http_response_code(500);
        echo respuesta_json(array(
            "success" => false,
            "error"   => "No se pudo completar el guardado de la compra.",
            "detalle" => $e->getMessage(),
            "CodigoCompra" => isset($CodigoCompra) ? $CodigoCompra : null
        ));
    }

    break;
    /* ---------------------------------------------------------------------
       ELIMINAR

       Como estaba:

           case "eliminar";                              <- punto y coma
               $comp->eliminar_ciu($codigo_usuario_sesion, $_POST["codciu"]);
               break;

       Tres cosas mal en tres lineas:

       1. "case ... ;" en vez de "case ... :". PHP lo acepta -son
          equivalentes- pero es lo que delata que esto nunca se ejecuto.
       2. $_POST["codciu"] es el codigo de CIUDAD. En Compras no llega nunca,
          asi que esto tiraba un warning y mandaba null.
       3. eliminar_ciu() ejecuta EliminarCiudad, que hace DELETE FROM ciudad.
          Con el boton activo, borrar la compra 21 borraba la ciudad 21.

       Ademas no respondia NADA: ni JSON, ni codigo de error. El JS no tenia
       forma de saber si el borrado habia salido bien.

       Que hace el borrado -baja logica o borrado real- no lo decide este
       archivo: lo decide la fila 'borrado_modo' de dbo.configuracion, que
       lee el procedimiento. Cambiar de uno a otro es un UPDATE en esa tabla,
       sin tocar codigo.
       --------------------------------------------------------------------- */
    case "eliminar":
        header('Content-Type: application/json; charset=utf-8');

        if ($_SERVER["REQUEST_METHOD"] !== 'POST') {
            http_response_code(405);
            echo json_encode(array("success" => false, "error" => "Metodo no permitido."));
            break;
        }

        /* El token tambien en el borrado: es una escritura. Sin esto bastaba
           con que alguien lograra que tu navegador pidiera una URL. */
        if (!isset($_SESSION["csrf"]) || !isset($_POST["csrf"])
            || !hash_equals($_SESSION["csrf"], $_POST["csrf"])) {
            http_response_code(403);
            echo json_encode(array("success" => false, "error" => "La pagina expiro. Recargala y volve a intentar."));
            break;
        }

        $codigo = isset($_POST["codigo_compra"]) ? trim($_POST["codigo_compra"]) : '';

        if ($codigo === '' || !is_numeric($codigo)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false, "error" => "Codigo de compra invalido."));
            break;
        }

        try {
            /* El UsuarioID sale de la SESION, nunca del POST. */
            $comp->eliminar_compra($codigo_usuario_sesion, (int)$codigo);
            echo respuesta_json(array("success" => true));

        } catch (Exception $e) {
            /* Los RAISERROR del procedimiento son mensajes pensados para
               leerse -"No tienes permiso para eliminar", "La compra 99 no
               existe", "ya estaba dada de baja"-, asi que se dejan pasar.
               Cualquier otra cosa se cambia por un texto generico: un error
               de motor le cuenta al que lo lea como esta hecha la base. */
            $msg = $e->getMessage();
            error_log('[compras] eliminar ' . $codigo . ': ' . $msg);

            $conocidos = array('No tienes permiso', 'no existe', 'ya estaba dada de baja');
            $para_el_usuario = 'No se pudo eliminar la compra. No se registro ningun cambio.';

            foreach ($conocidos as $pedazo) {
                if (stripos($msg, $pedazo) !== false) {
                    /* El driver antepone "SQLSTATE[...]: ...": se corta y se
                       deja solo la frase del RAISERROR. */
                    $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                    $para_el_usuario = trim($limpio) !== '' ? trim($limpio) : $para_el_usuario;
                    break;
                }
            }

            http_response_code(500);
            echo respuesta_json(array("success" => false, "error" => $para_el_usuario));
        }
        break;
   case "buscar":

        /* =================================================================
           Este endpoint tiene que responder SIEMPRE un JSON valido.

           Why: antes el echo estaba dentro del if, asi que un codigo
           inexistente devolvia el cuerpo vacio. Con dataType:'json' jQuery
           no puede parsear un cuerpo vacio, se va por error: y la celda
           Producto mostraba "Error". La rama else del JS, que dice
           "No encontrado", era inalcanzable.

           Se usa respuesta_json() y no json_encode() a proposito: los
           nombres vienen de SQL Server en Windows-1252 y json_encode()
           devuelve false ante un byte invalido, lo que dejaria otra vez el
           cuerpo vacio y el mismo "Error" sin explicacion. Hoy ningun
           producto tiene tildes, pero el primero que se cargue con una
           rompia la busqueda. Es el mismo motivo por el que listar y
           buscar_2 ya pasan por ese helper.
           ================================================================= */
        header('Content-Type: application/json; charset=utf-8');

        $codigo_producto = isset($_POST["codigo_producto"]) ? trim($_POST["codigo_producto"]) : '';

        if ($codigo_producto === '') {
            echo respuesta_json(array("nombre" => null));
            break;
        }

        $datos  = $comp->get_prod_x_id($codigo_producto);
        $nombre = (is_array($datos) && count($datos) > 0) ? $datos[0]["nombre"] : null;

        echo respuesta_json(array("nombre" => $nombre));
        break;
  case "buscar_2":

        header('Content-Type: application/json; charset=utf-8');

        /* Lo que llega en codigo_compra es el NUMERO DE OC.

           El nombre del parametro se deja como esta para no tocar el JS ni el
           resto de los modulos: es el id con el que la grilla identifica la
           fila, y desde que codigo_compras tiene estado='NO' esa columna ya no
           viaja al navegador, asi que el enlace lleva el numero de OC.
           buscar_compra busca por numero_oc, que es lo que corresponde.

           El codigo_compras -el que hace falta para el detalle, para guardar y
           para eliminar- sale mas abajo, de la fila que devuelve el
           procedimiento.

           Validar antes de tocar la BD: si llega vacio, el SP devolvia un
           PDOException en HTML en lugar de JSON.

           No se valida que sea numerico ni se castea a int: numero_oc es
           VARCHAR(20) y trae valores como 'OC-000022'. Un (int) lo dejaria en
           0 y el modal se abriria vacio. */
        $numero_oc = isset($_POST["codigo_compra"]) ? trim($_POST["codigo_compra"]) : '';

        /* Tambien se puede abrir por el codigo INTERNO: es lo que lleva el
           enlace de la notificacion (?compra=21), que guarda la clave real y
           no el numero. Se traduce aca a numero_oc y sigue el mismo camino,
           asi hay un solo lugar que arma la respuesta del modal. Es lo mismo
           que hace op=buscar_2 de solicitudes. */
        if ($numero_oc === '' && isset($_POST["codigo_compras"]) && is_numeric(trim($_POST["codigo_compras"]))) {
            $n = $comp->get_numero_x_codigo((int)trim($_POST["codigo_compras"]));
            if ($n !== null) { $numero_oc = $n; }
        }

        /* TAMBIEN SE TRADUCE CUANDO EL CODIGO LLEGA EN codigo_compra.

           El comentario de arriba dice que el enlace de la grilla lleva el
           numero de OC "desde que codigo_compras tiene estado='NO'". Eso
           depende de la configuracion de dbo.campos, que se cambia desde
           Insertar Campos: si la columna del codigo vuelve a verse, el
           enlace manda un numero como 21 y buscar_compra no encuentra nada
           -o falla con un error de conversion-. El modal se abre vacio o con
           un error, y el motivo queda en la consola.

           Un numero_oc de verdad SIEMPRE trae letras y guion ('OC-000022'),
           asi que un valor puramente numerico no puede ser otra cosa que el
           codigo interno. Es el mismo arreglo que se le hizo a
           controladores/solicitudes.php. */
        if ($numero_oc !== '' && ctype_digit($numero_oc)) {
            try {
                $n = $comp->get_numero_x_codigo((int)$numero_oc);
                if ($n !== null) { $numero_oc = $n; }
            } catch (Exception $e) {
                error_log('[compras] get_numero_x_codigo: ' . $e->getMessage());
            }
        }

        if ($numero_oc === '' || strlen($numero_oc) > 20) {
            echo respuesta_json(array(
                "error"   => "No se pudo identificar la compra que intentas abrir.",
                "detalle" => "numero_oc invalido: '" . $numero_oc . "'"
            ));
            break;
        }

        /* Why: la conexion PDO no tiene ERRMODE_EXCEPTION global, asi que un
           fallo del SP devolvia un array vacio y el modal se abria en blanco
           sin ningun aviso. get_comp_x_id() ahora si lanza excepcion. */
        try {
            $datos = $comp->get_comp_x_id($numero_oc);
        } catch (Exception $e) {
            echo respuesta_json(array(
                "error"   => "No se pudieron leer los datos de esta compra.",
                "detalle" => "buscar_compra fallo para la OC " . $numero_oc . ": " . $e->getMessage()
            ));
            break;
        }

        if (!is_array($datos) || count($datos) === 0) {
            /* Existe en el listado pero buscar_comp no la devuelve: casi
               siempre es un INNER JOIN contra detalles/proveedor/almacen que
               deja fuera a las compras con ese dato en NULL. */
            echo respuesta_json(array(
                "error"   => "No se encontraron los datos de esta compra.",
                "detalle" => "buscar_compra no devolvio ninguna fila para la OC " . $numero_oc .
                             ". La cabecera existe en el listado: revisar los JOIN del procedimiento."
            ));
            break;
        }

        $output = array();

        /* La cabecera se toma una sola vez (viene repetida en cada fila) */
        $row = $datos[0];

        /* Aca aparece el codigo_compras. Es la clave real de la compra: lo que
           llego por POST era el numero de OC. Todo lo que viene despues -el
           detalle, y el guardar y el eliminar del formulario- usa este. */
        $codigo_compra = isset($row["codigo_compras"]) ? (int)$row["codigo_compras"] : 0;

        if ($codigo_compra === 0) {
            echo respuesta_json(array(
                "error"   => "No se pudo identificar la compra que intentas abrir.",
                "detalle" => "buscar_compra devolvio la OC " . $numero_oc . " sin codigo_compras."
            ));
            break;
        }

        $output["codigo_compras"]         = $codigo_compra;

        /* El numero de OC. El JS lo guarda para poder volver a abrir la misma
           compra despues de responder el circuito: cargarCompraEnModal() abre
           por numero, no por el codigo interno, y el formulario no tiene
           ningun campo donde ese numero quede. */
        $output["numero_oc"]              = isset($row["numero_oc"]) ? $row["numero_oc"] : $numero_oc;

        $output["fecha"]                  = isset($row["fecha"]) ? $row["fecha"] : '';
        $output["codigo_almacen"]         = isset($row["codigo_almacen"]) ? $row["codigo_almacen"] : '';
        $output["nombre_almacen"]         = isset($row["nombre_almacen"]) ? $row["nombre_almacen"] : '';
        /* buscar_compra ya no selecciona nomusu: el usuario viene como
           creado_por. Se deja la clave para no cambiarle el contrato al JS. */
        $output["nomusu"]                 = isset($row["nomusu"]) ? $row["nomusu"]
                                          : (isset($row["creado_por"]) ? $row["creado_por"] : '');
        $output["total_compras"]          = isset($row["total_compras"]) ? $row["total_compras"] : '';
        $output["codigo_tipo_de_monedas"] = isset($row["codigo_tipo_de_monedas"]) ? $row["codigo_tipo_de_monedas"] : '';
        $output["nombre_tipo_de_monedas"] = isset($row["nombre_tipo_de_monedas"]) ? $row["nombre_tipo_de_monedas"] : '';

        /* Si los precios de esta compra llevan IVA. Se contempla que
           buscar_compra lo devuelva algun dia, y mientras tanto se lee
           aparte, para no tocar un procedimiento que comparten varias
           pantallas. */
        $output["precios_con_iva"]        = isset($row["precios_con_iva"])
                                          ? ((int)$row["precios_con_iva"] === 1 ? 1 : 0)
                                          : $comp->get_precios_con_iva($codigo_compra);
        /* coddep y nomdep ya no se devuelven: el formulario no tiene ese
           campo. buscar_comp los sigue seleccionando hasta que se actualice
           ese procedimiento, pero aca se cortan. */

        /* Sellos de auditoria. Van al formulario como texto de solo lectura.

           No se formatean aca: la fecha llega tal cual la devuelve SQL Server
           y el JS decide como mostrarla. Formatear en el servidor obligaria a
           volver a parsear del otro lado si algun dia hay que ordenarlas. */
        /* Los sellos vienen en la misma fila que el resto: get_comp_x_id()
           ya no llama a buscar_comp, consulta la tabla y los trae de una. */
        $output["fecha_alta"]         = isset($row["fecha_alta"]) ? $row["fecha_alta"] : '';
        $output["fecha_modificacion"] = isset($row["fecha_modificacion"]) ? $row["fecha_modificacion"] : '';
        $output["fecha_baja"]         = isset($row["fecha_baja"]) ? $row["fecha_baja"] : '';
        /* buscar_compra los devuelve como creado_por / modificado_por; las
           dos formas se contemplan para no depender de como se llamen hoy en
           el procedimiento. */
        $output["creada_por"]         = isset($row["creado_por"]) ? $row["creado_por"]
                                      : (isset($row["creada_por"]) ? $row["creada_por"] : '');
        $output["modificada_por"]     = isset($row["modificado_por"]) ? $row["modificado_por"]
                                      : (isset($row["modificada_por"]) ? $row["modificada_por"] : '');
        $output["codprov"]                = isset($row["codprov"]) ? $row["codprov"] : '';
        $output["nomprov"]                = isset($row["nomprov"]) ? $row["nomprov"] : '';
        $output["codigo_centro_costo"]    = isset($row["codigo_centro_costo"]) ? $row["codigo_centro_costo"] : '';
        $output["nombre_centro_costo"]    = isset($row["nombre_centro_costo"]) ? $row["nombre_centro_costo"] : '';
        $output["codesta"]                = isset($row["codesta"]) ? $row["codesta"] : '';
        $output["nomesta"]                = isset($row["nomesta"]) ? $row["nomesta"] : '';

        /* De que solicitud salio esta orden. Va aparte de buscar_compra a
           proposito (ver el comentario en el modelo). Si generar_oc.sql
           todavia no se corrio, devuelve null y el aviso no se muestra. */
        $origen = $comp->get_solicitud_origen($codigo_compra);
        $output["codigo_solicitud"] = $origen ? $origen["codigo_solicitud"] : null;
        $output["numero_sc_origen"] = $origen ? $origen["numero_sc"]        : null;

        /* En que punto del circuito esta la orden, y si a QUIEN ESTA MIRANDO
           le toca responder ahora. Lo segundo lo decide el servidor: la
           pantalla no tiene con que saberlo y, si lo supiera, seguiria siendo
           una sugerencia -el procedimiento vuelve a comprobarlo antes de
           escribir-. Es lo mismo que hace op=buscar_2 de solicitudes. */
        $output["estado_aprobacion"] = isset($row["estado_aprobacion"]) ? $row["estado_aprobacion"] : 'BORRADOR';
        $output["nivel_actual"]      = isset($row["nivel_actual"])      ? $row["nivel_actual"]      : null;
        $output["es_mia"]            = (isset($row["codusu"]) && (int)$row["codusu"] === (int)$codigo_usuario_sesion);

        try {
            /* Ademas del si o el no viaja el POR QUE NO, para que la pantalla
               pueda decirlo en vez de limitarse a esconder los botones. */
            $estado_resp = $comp->estado_respuesta($codigo_usuario_sesion, $codigo_compra);
            $output["puede_responder"]  = $estado_resp["puede"];
            $output["motivo_respuesta"] = $estado_resp["motivo"];
            $output["aprobaciones"]     = $comp->get_aprobaciones($codigo_compra);
        } catch (Exception $e) {
            /* Un fallo del circuito no tiene que impedir abrir la compra: se
               abre igual, sin esa parte. */
            error_log('[compras] circuito no disponible: ' . $e->getMessage());
            $output["puede_responder"]  = false;
            $output["motivo_respuesta"] = null;
            $output["aprobaciones"]     = array();
        }

        /* La recepcion de la mercaderia: estado, recepciones hechas y si el
           que mira puede registrar una nueva. Nunca tira: si recepcion.sql no
           esta corrido devuelve vacio y el modal se abre igual. */
        $info_rec = $comp->get_info_recepcion($codigo_compra, $codigo_usuario_sesion);
        $output["estado_recepcion"] = $info_rec["estado_recepcion"];
        $output["recepciones"]      = $info_rec["recepciones"];
        $output["puede_recibir"]    = $info_rec["puede_recibir"];

        /* Detalle: se lee de Detalles_Compras, NO de las filas de buscar_comp.

           Why: buscar_comp no selecciona codigo_detalle_compra (devuelve 21
           columnas y esa no esta). Sin el id, al guardar una compra existente
           GuardarActualizarCompraDetalle recibia NULL, entendia "linea nueva"
           y reinsertaba todo el detalle: la compra 20 quedo con 25 lineas del
           mismo producto.

           get_detalle_x_compra() ademas trae el nombre con un JOIN, asi que el
           JS ya no necesita pedir cada nombre por separado con op=buscar. */
        $output["detalles"] = array();

        try {
            $detalles = $comp->get_detalle_x_compra($codigo_compra);
        } catch (Exception $e) {
            echo respuesta_json(array(
                "error"   => "No se pudo leer el detalle de esta compra.",
                "detalle" => "get_detalle_x_compra fallo para la compra " . $codigo_compra . ": " . $e->getMessage()
            ));
            break;
        }

        foreach ($detalles as $det) {

            $codigo_producto = isset($det["codigo_producto"]) ? $det["codigo_producto"] : '';

            /* Filas sin producto (compra sin detalle) no generan linea */
            if ($codigo_producto === '' || $codigo_producto === null) {
                continue;
            }

            $output["detalles"][] = array(
                "codigo_detalle_compra" => isset($det["codigo_detalle_compra"]) ? $det["codigo_detalle_compra"] : null,
                "codigo_producto"       => $codigo_producto,
                "nombre_producto"       => isset($det["nombre_producto"]) ? $det["nombre_producto"] : '',
                "cantidad"              => isset($det["cantidad"]) ? $det["cantidad"] : 0,
                "precio"                => isset($det["precio"]) ? $det["precio"] : 0,
                "valor_total"           => isset($det["valor_total"]) ? $det["valor_total"] : 0
            );
        }

        /* Siempre se responde un JSON valido: antes, si no habia filas no se
           imprimia nada y el JSON.parse('') del JS reventaba. */
        echo respuesta_json($output);
        break;

    /* =====================================================================
       CIRCUITO DE APROBACION DE LA ORDEN DE COMPRA

       Copia de los dos endpoints de controladores/solicitudes.php. Las dos
       operaciones ESCRIBEN, asi que estan en $operacionesQueEscriben y pasan
       por POST + token CSRF antes de llegar hasta aca.

       Los mensajes de los RAISERROR de los procedimientos estan escritos para
       leerse -"No podes aprobar tu propio documento", "No hay ningun nivel de
       aprobacion configurado"-, asi que se dejan pasar tal cual. Cualquier
       otro error se cambia por un texto generico: el error crudo del motor le
       cuenta al que lo lea como esta hecha la base.
       ===================================================================== */
    case "enviar_aprobacion":
        header('Content-Type: application/json; charset=utf-8');

        $codigo = isset($_POST["codigo_compras"]) ? trim($_POST["codigo_compras"]) : '';

        if ($codigo === '' || !is_numeric($codigo)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false, "error" => "Codigo de compra invalido."));
            break;
        }

        try {
            $r = $comp->enviar_aprobacion($codigo_usuario_sesion, (int)$codigo);

            echo respuesta_json(array(
                "success"      => true,
                "nivel_actual" => is_array($r) && isset($r["nivel_actual"]) ? $r["nivel_actual"] : null
            ));

        } catch (Exception $e) {
            error_log('[compras] enviar_aprobacion ' . $codigo . ': ' . $e->getMessage());
            http_response_code(500);
            echo respuesta_json(array("success" => false,
                "error" => mensaje_de_aprobacion($e, "No se pudo enviar la compra a aprobacion.")));
        }
        break;

    case "responder_aprobacion":
        header('Content-Type: application/json; charset=utf-8');

        $codigo     = isset($_POST["codigo_compras"]) ? trim($_POST["codigo_compras"]) : '';
        $resultado  = isset($_POST["resultado"])      ? trim($_POST["resultado"])      : '';
        $comentario = isset($_POST["comentario"])     ? trim($_POST["comentario"])     : '';

        if ($codigo === '' || !is_numeric($codigo)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false, "error" => "Codigo de compra invalido."));
            break;
        }

        if (!in_array($resultado, array('APROBADA','RECHAZADA'), true)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false,
                "error" => "La respuesta tiene que ser APROBADA o RECHAZADA."));
            break;
        }

        /* El motivo del rechazo tambien se pide aca, antes de viajar: asi el
           usuario se entera al toque y no despues de un ida y vuelta. */
        if ($resultado === 'RECHAZADA' && $comentario === '') {
            http_response_code(400);
            echo respuesta_json(array("success" => false,
                "error" => "Para rechazar hay que escribir el motivo."));
            break;
        }

        if (strlen($comentario) > 255) { $comentario = substr($comentario, 0, 255); }

        try {
            $r = $comp->responder_aprobacion($codigo_usuario_sesion, (int)$codigo, $resultado,
                                             $comentario === '' ? null : $comentario);

            echo respuesta_json(array(
                "success"           => true,
                "estado_aprobacion" => is_array($r) && isset($r["estado_aprobacion"]) ? $r["estado_aprobacion"] : null,
                "nivel_actual"      => is_array($r) && isset($r["nivel_actual"])      ? $r["nivel_actual"]      : null
            ));

        } catch (Exception $e) {
            error_log('[compras] responder_aprobacion ' . $codigo . ': ' . $e->getMessage());
            http_response_code(500);
            echo respuesta_json(array("success" => false,
                "error" => mensaje_de_aprobacion($e, "No se pudo registrar la respuesta.")));
        }
        break;
}
?>


