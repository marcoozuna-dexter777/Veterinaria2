<?php
    /* TODO: Llamando Clases */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Lotes.php");
    
/* -------------------------------------------------------------------------
   SESION

   Antes la primera linea util era

       $codigo_usuario_sesion = $_SESSION["codusu"];

   sin comprobar nada. Si la sesion expiraba con el modal abierto eso tiraba
   un warning de PHP que, con display_errors, salia impreso ANTES del JSON:
   la respuesta llegaba corrupta y el usuario veia "error" sin ninguna pista
   de que se le habia caido la sesion.
   ------------------------------------------------------------------------- */
if (!isset($_SESSION["codusu"])) {
    header('Content-Type: application/json; charset=utf-8');
    http_response_code(401);
    echo json_encode(array("success" => false, "error" => "Sesion expirada. Volve a iniciar sesion."));
    exit;
}
$codigo_usuario_sesion = (int)$_SESSION["codusu"];

$op = isset($_GET["op"]) ? $_GET["op"] : '';

/* -------------------------------------------------------------------------
   LAS OPERACIONES QUE ESCRIBEN, SOLO POR POST Y CON TOKEN

   Sin esto, "eliminar" se podia disparar desde cualquier lado: bastaba con
   que alguien lograra que tu navegador pidiera una URL. El token lo genera
   el formulario y viaja en el POST; una pagina de otro sitio no puede leerlo.

   hash_equals y no ==: compara en tiempo constante.
   ------------------------------------------------------------------------- */
if (in_array($op, array("guardar", "eliminar"), true)) {
    header('Content-Type: application/json; charset=utf-8');

    if ($_SERVER["REQUEST_METHOD"] !== 'POST') {
        http_response_code(405);
        echo json_encode(array("success" => false, "error" => "Metodo no permitido."));
        exit;
    }
    if (!isset($_SESSION["csrf"]) || !isset($_POST["csrf"])
        || !hash_equals($_SESSION["csrf"], $_POST["csrf"])) {
        http_response_code(403);
        echo json_encode(array("success" => false, "error" => "La pagina expiro. Recargala y volve a intentar."));
        exit;
    }
}

/* -------------------------------------------------------------------------
   RESPUESTA JSON A PRUEBA DE ACENTOS

   json_encode() devuelve FALSE ante un byte que no sea UTF-8 valido, y los
   textos llegan de SQL Server en Windows-1252. Un nombre con tilde dejaba el
   cuerpo VACIO y el navegador -que espera JSON- se iba por el camino de error
   sin poder decir por que.
   ------------------------------------------------------------------------- */
if (!function_exists('respuesta_json')) {
    function respuesta_json($datos) {
        array_walk_recursive($datos, function (&$v) {
            if (is_string($v) && function_exists('mb_check_encoding')
                && !mb_check_encoding($v, 'UTF-8')) {
                $v = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
        });
        return json_encode($datos);
    }
}

    /* TODO: Inicializando clase */
    $lotes = new Lotes();
    switch($_GET["op"]){               
        /* TODO: Listado de registros formato JSON para Datatable JS */
         case "listar":
            $datos=$lotes->get_lotes();
            $data=Array();
             foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
    /* Aca se agregaban dos celdas con los botones Editar y Eliminar y
       una tercera vacia. Se sacaron: la grilla ya no tiene esas columnas.
       Si sobran celdas, DataTables corta con "Requested unknown parameter". */
    /* Primera celda: el checkbox de seleccion, igual que la grilla del detalle
       de una compra. La arma el SERVIDOR y no el navegador porque DataTables
       mapea aaData POR POSICION: una columna que el servidor no manda revienta
       con "Requested unknown parameter".

       array_unshift y no un $sub_array[] al final: la columna va primera.

       data-id lleva el codigo de la fila, para poder hacer algo con lo marcado
       sin tener que volver a leer la tabla. */
    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
    array_unshift($sub_array,
        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}


            
            

            /* =============================================================
               EL NUMERO DE PETICION

               Esto decia "sEcho"=>1, fijo. DataTables numera cada peticion y
               al recibir la respuesta hace

                   if (draw * 1 < settings.iDraw) return;

               es decir DESCARTA EN SILENCIO cualquier respuesta cuyo numero
               sea menor que el que espera, y ni siquiera saca el
               "Procesando...". Con el 1 fijo, la primera carga funciona y
               todo ajax.reload() posterior queda a merced de cual de los dos
               nombres use DataTables. Hay que devolver el que mando el
               cliente, con los dos nombres.
               ============================================================= */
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

            
      case "mostrar":
        $datos = $lotes->get_lotes_x_id($_POST["Codigo_lote"]);
        if (is_array($datos) == true and count($datos) > 0) {
            foreach ($datos as $row) {
                $output["Codigo_lote"] = $row["Codigo_lote"];
                $output["Fecha_emision"] = $row["Fecha_emision"];
                $output["Fecha_vencimiento"] = $row["Fecha_vencimiento"];
                $output["nomesta"] = $row["nomesta"];
                $output["codesta"] = $row["codesta"];
            }
            /* Lo que devuelva buscar_lotes pasa TAL CUAL a la respuesta.

               Antes de esto, $output se armaba nombrando campo por campo, asi
               que una columna nueva en el procedimiento no llegaba al
               navegador aunque el procedimiento la devolviera: habia que
               acordarse de agregarla tambien aca.

               Con el array_merge, el dia que buscar_lotes devuelva
               fecha_alta, fecha_modificacion, fecha_baja y los dos usuarios,
               la pestaña Auditoria se llena sola. Hasta entonces esos cinco
               campos se ven vacios: el formulario ya esta, faltan los datos.

               Las claves que ya estaban siguen ganando, porque van despues. */
            $output = array_merge($row, $output);

            /* SIN header('Content-Type: application/json') a proposito.

               El editar() de estos modulos hace:

                   $.post(url, {...}, function (data) { data = JSON.parse(data); ... });

               Si la respuesta viene con Content-Type JSON, jQuery la parsea
               SOLA y entrega un objeto; JSON.parse() de un objeto lanza, la
               funcion muere en esa linea y el modal se abre con TODOS los
               campos vacios -codigo incluido-. Y como el codigo queda vacio,
               al guardar el procedimiento entiende "alta nueva" y crea un
               duplicado en vez de actualizar.

               Devolviendo texto plano, jQuery no toca nada y el JSON.parse()
               de siempre sigue funcionando. Compras y Marcas si usan
               dataType:'json' y por eso alla el header va bien.

               respuesta_json() igual, por los acentos: json_encode() devuelve
               FALSE ante un byte que no sea UTF-8 valido y dejaria el cuerpo
               vacio. */
            echo respuesta_json($output);
        }
        break;
        
        
             case "guardar":
                 /* Antes esto llamaba al insert y hacia break; SIN IMPRIMIR NADA.
                    Mientras el JS no miraba la respuesta no se notaba. Ahora usa
                    dataType:"json", y un cuerpo vacio es un error de parseo: el
                    registro se guardaba igual, pero el navegador se iba por el
                    camino de error, no cerraba el modal y no recargaba la grilla.
                    Parecia que no guardaba. */
                 try {
                $lotes->insert_lotes(
                    $codigo_usuario_sesion /* antes $_POST["codususe"]: editable desde el navegador */,
                    $_POST["Codigo_lote"],
                    $_POST["Fecha_emision"],      
                    $_POST["Fecha_vencimiento"],
                    $_POST["codesta"]
                );
                     echo respuesta_json(array("success" => true));

                 } catch (Exception $e) {
                     error_log('[lotes] guardar: ' . $e->getMessage());
                     http_response_code(500);
                     echo respuesta_json(array("success" => false,
                         "error" => "No se pudo guardar. No se registro ningun cambio."));
                 }
                 break;
        
        
        
   /* ---------------------------------------------------------------------
      ELIMINAR

      Como estaba:

          case "eliminar";                                   <- punto y coma
              $lotes->eliminar_lotes($_POST["UsuarioID"], $_POST["Codigo_lote"]);
              break;

      Dos problemas serios en dos lineas:

      1. El UsuarioID venia del POST. Un campo del formulario se edita desde
         el navegador, asi que cualquiera podia borrar a nombre de otra
         persona -y el procedimiento comprueba los permisos DE ESE usuario,
         no de quien realmente aprieta el boton-. Ahora sale de la sesion.
      2. No respondia nada: ni JSON, ni codigo de error. El JS no tenia forma
         de saber si el borrado habia salido bien, y cantaba "Registro
         Eliminado" siempre.

      El "case ... ;" en vez de "case ... :" PHP lo acepta -son equivalentes-
      pero es lo que delata que esto nunca se reviso.

      Que hace el borrado -baja logica o borrado real- no lo decide este
      archivo: lo decide la fila 'borrado_modo' de dbo.configuracion, que lee
      el procedimiento EliminarLote.
      --------------------------------------------------------------------- */
   case "eliminar":
        $codigo = isset($_POST["Codigo_lote"]) ? trim($_POST["Codigo_lote"]) : '';

        if ($codigo === '' || !is_numeric($codigo)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false, "error" => "Codigo invalido."));
            break;
        }

        try {
            $lotes->eliminar_lotes($codigo_usuario_sesion, (int)$codigo);
            echo respuesta_json(array("success" => true));

        } catch (Exception $e) {
            /* Los RAISERROR del procedimiento son mensajes pensados para
               leerse -"No tienes permiso para eliminar", "El registro 9 no
               existe", "hay registros que usan este..."- asi que se dejan
               pasar. Cualquier otra cosa se cambia por un texto generico: un
               error de motor le cuenta al que lo lea como esta hecha la base. */
            $msg = $e->getMessage();
            error_log('[lotes] eliminar ' . $codigo . ': ' . $msg);

            $para_el_usuario = 'No se pudo eliminar. No se registro ningun cambio.';
            foreach (array('No tienes permiso', 'no existe', 'ya estaba dado de baja', 'No se puede eliminar') as $pedazo) {
                if (stripos($msg, $pedazo) !== false) {
                    $limpio = preg_replace('/^.*?\]\s*/s', '', $msg);
                    if (trim($limpio) !== '') { $para_el_usuario = trim($limpio); }
                    break;
                }
            }
            http_response_code(500);
            echo respuesta_json(array("success" => false, "error" => $para_el_usuario));
        }
        break;



}
?>

