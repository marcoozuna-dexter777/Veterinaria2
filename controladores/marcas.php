<?php
/* =========================================================================
   CONTROLADOR DE MARCAS

   Reescrito con el mismo criterio que controladores/compras.php. Los
   comentarios explican QUE problema resuelve cada parte, porque los diez
   modulos que faltan tienen exactamente los mismos y este archivo es la
   plantilla.
   ========================================================================= */

require_once("../conexion/conexion.php");
require_once("../modelos/Marcas.php");

/* -------------------------------------------------------------------------
   1. SESION

   Antes la primera linea util era:

       $codigo_usuario_sesion = $_SESSION["codusu"];

   Sin comprobar nada. Si la sesion expiraba con el modal abierto, eso tiraba
   un warning de PHP -que con display_errors salia impreso ANTES del JSON- y
   la respuesta llegaba corrupta al navegador. El usuario veia "error" sin
   ninguna pista de que se le habia caido la sesion.
   ------------------------------------------------------------------------- */
if (!isset($_SESSION["codusu"])) {
    header('Content-Type: application/json; charset=utf-8');
    http_response_code(401);
    echo json_encode(array("success" => false, "error" => "Sesion expirada. Volve a iniciar sesion."));
    exit;
}

$codigo_usuario_sesion = (int)$_SESSION["codusu"];
$marcas = new Marcas();
$op = isset($_GET["op"]) ? $_GET["op"] : '';

/* -------------------------------------------------------------------------
   2. LAS OPERACIONES QUE ESCRIBEN, SOLO POR POST Y CON TOKEN

   Sin esto, "eliminar" se podia disparar desde cualquier lado: bastaba con
   que alguien lograra que tu navegador pidiera una URL. El token lo genera
   el formulario y viaja en el POST; una pagina de otro sitio no puede leerlo.

   hash_equals y no ==: compara en tiempo constante, sin filtrar informacion
   por cuanto tarda la comparacion.
   ------------------------------------------------------------------------- */
$operaciones_que_escriben = array("guardar", "eliminar");

if (in_array($op, $operaciones_que_escriben, true)) {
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
   3. RESPUESTA JSON A PRUEBA DE ACENTOS

   json_encode() devuelve FALSE ante un byte que no sea UTF-8 valido, y los
   textos llegan de SQL Server en Windows-1252. Una marca con tilde dejaba el
   cuerpo VACIO, y el navegador -que espera JSON- se iba por el camino de
   error sin poder decir por que. Se convierte antes de codificar.
   ------------------------------------------------------------------------- */
function respuesta_json($datos) {
    array_walk_recursive($datos, function (&$v) {
        if (is_string($v) && function_exists('mb_check_encoding')
            && !mb_check_encoding($v, 'UTF-8')) {
            $v = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
        }
    });
    return json_encode($datos);
}

switch ($op) {

    /* ---------------------------------------------------------------------
       LISTAR - para el DataTable
       --------------------------------------------------------------------- */
    case "listar":
        header('Content-Type: application/json; charset=utf-8');

        $datos = $marcas->get_marca();
        $data  = array();

        foreach ($datos as $row) {
            $sub_array = array_values($row);

            /* La grilla NO lleva columnas de Editar ni Eliminar.

               Se abre una marca haciendo click en el codigo -el enlace lo
               pone initTablaDatos en Clases/Listar.js- y se borra desde el
               boton Eliminar del formulario, al lado de Guardar. Es el mismo
               criterio que Compras.

               Antes esto agregaba tres celdas: dos botones y una vacia. El
               <thead> tenia cinco columnas y cada fila mandaba seis.

               Al sacarlas, $sub_array queda con exactamente las columnas que
               devuelve listar, que son las que declara el <thead>. */

            /* Primera celda: el checkbox de seleccion, igual que la grilla del detalle
       de una compra. La arma el SERVIDOR porque DataTables mapea aaData POR
       POSICION: una columna que el servidor no manda revienta con
       "Requested unknown parameter". */
    $cod_sel = isset($sub_array[0]) ? htmlspecialchars($sub_array[0], ENT_QUOTES, 'UTF-8') : '';
    array_unshift($sub_array,
        '<input type="checkbox" class="fila-check" data-id="' . $cod_sel . '">');

            $data[] = $sub_array;
        }

        /* =================================================================
           EL NUMERO DE PETICION

           Esto decia "sEcho" => 1, fijo. DataTables numera cada peticion y al
           recibir la respuesta hace

               if (draw * 1 < settings.iDraw) return;

           es decir, DESCARTA EN SILENCIO cualquier respuesta cuyo numero sea
           menor que el que espera, y ni siquiera saca el "Procesando...".

           Con el 1 fijo, la primera carga funciona y todo ajax.reload()
           posterior queda a merced de que DataTables use el nombre nuevo o el
           viejo. Es exactamente el bug que en Compras dejaba el listado sin
           refrescar al cerrar el modal. Hay que devolver el mismo numero que
           mando el cliente, con los dos nombres.
           ================================================================= */
        $draw = 1;
        if (isset($_POST["draw"]))      { $draw = intval($_POST["draw"]); }
        elseif (isset($_GET["draw"]))   { $draw = intval($_GET["draw"]); }
        elseif (isset($_POST["sEcho"])) { $draw = intval($_POST["sEcho"]); }
        elseif (isset($_GET["sEcho"]))  { $draw = intval($_GET["sEcho"]); }

        $total = count($data);

        echo respuesta_json(array(
            /* nombres nuevos (DataTables >= 1.10) */
            "draw"                 => $draw,
            "recordsTotal"         => $total,
            "recordsFiltered"      => $total,
            /* nombres legacy, que son los que este proyecto venia usando */
            "sEcho"                => $draw,
            "iTotalRecords"        => $total,
            "iTotalDisplayRecords" => $total,
            "aaData"               => $data));
        break;

    /* ---------------------------------------------------------------------
       MOSTRAR - una marca para el modal

       Responde SIEMPRE un JSON valido. Antes el echo estaba adentro del if,
       asi que un codigo inexistente devolvia el cuerpo vacio: el navegador
       no podia distinguir "no existe" de "fallo la consulta".
       --------------------------------------------------------------------- */
    case "mostrar":
        header('Content-Type: application/json; charset=utf-8');

        $codigo = isset($_POST["codigo_marca"]) ? trim($_POST["codigo_marca"]) : '';

        if ($codigo === '' || !is_numeric($codigo)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false, "error" => "Codigo de marca invalido."));
            break;
        }

        try {
            $datos = $marcas->get_marca_x_id((int)$codigo);
        } catch (Exception $e) {
            error_log('[marcas] mostrar: ' . $e->getMessage());
            http_response_code(500);
            echo respuesta_json(array("success" => false, "error" => "No se pudieron leer los datos de esta marca."));
            break;
        }

        if (!is_array($datos) || count($datos) === 0) {
            http_response_code(404);
            echo respuesta_json(array("success" => false, "error" => "La marca $codigo no existe."));
            break;
        }

        $row = $datos[0];
        echo respuesta_json(array(
            "success"              => true,
            "codigo_marca"         => isset($row["codigo_marca"]) ? $row["codigo_marca"] : '',
            "nombre_marca"         => isset($row["nombre_marca"]) ? $row["nombre_marca"] : '',
            "codesta"              => isset($row["codesta"]) ? $row["codesta"] : '',
            "nomesta"              => isset($row["nomesta"]) ? $row["nomesta"] : '',
            "fecha_alta"           => isset($row["fecha_alta"]) ? $row["fecha_alta"] : '',
            "fecha_modificacion"   => isset($row["fecha_modificacion"]) ? $row["fecha_modificacion"] : '',
            "fecha_baja"           => isset($row["fecha_baja"]) ? $row["fecha_baja"] : '',
            /* Los dos nombres, aceptando las dos formas.

               buscar_marca los devuelve como creado_por / modificado_por
               -masculino, que es el alias que usan los doce modulos-, y este
               controlador los buscaba como creada_por / modificada_por.
               Al no encontrarlos ponia cadena vacia, y la pestaña Auditoria
               mostraba una raya aunque el procedimiento SI estuviera trayendo
               el dato. Se aceptan las dos para no depender del genero. */
            "creada_por"           => isset($row["creado_por"]) ? $row["creado_por"]
                                    : (isset($row["creada_por"]) ? $row["creada_por"] : ''),
            "modificada_por"       => isset($row["modificado_por"]) ? $row["modificado_por"]
                                    : (isset($row["modificada_por"]) ? $row["modificada_por"] : '')));
        break;

    /* ---------------------------------------------------------------------
       GUARDAR
       --------------------------------------------------------------------- */
    case "guardar":

        /* isset() y no empty(): un <select> con "selected disabled" NO viaja
           en el POST cuando no se eligio nada -no llega vacio, no llega-, y
           leerlo directo tiraba warning y mandaba basura al procedimiento. */
        $campos_requeridos = array(
            "nombre_marca" => "Nombre de la marca",
            "codesta"      => "Estado"
        );

        $cab = array();
        $faltantes = array();

        foreach ($campos_requeridos as $campo => $etiqueta) {
            $valor = isset($_POST[$campo]) ? trim($_POST[$campo]) : '';
            if ($valor === '') { $faltantes[] = $etiqueta; }
            $cab[$campo] = $valor;
        }

        if (count($faltantes) > 0) {
            http_response_code(400);
            echo respuesta_json(array(
                "success" => false,
                "error"   => "Faltan datos obligatorios: " . implode(", ", $faltantes) . "."));
            break;
        }

        /* -----------------------------------------------------------------
           LARGO DEL NOMBRE

           La columna es varchar(50) y el parametro del procedimiento es
           NVARCHAR(50). El formulario tenia maxlength="100": se podian
           escribir 100 caracteres, SQL Server se quedaba con los primeros 50
           y NO avisaba. El usuario veia "Guardada correctamente" y el nombre
           volvia cortado a la mitad.

           El maxlength del formulario ya esta corregido a 50, pero eso solo
           vale si el POST viene del formulario: con curl, o con el atributo
           borrado desde el navegador, llega lo que sea. Por eso se verifica
           tambien aca, que es el unico lugar que no se puede saltear.

           mb_strlen y no strlen: strlen cuenta BYTES, y una tilde ocupa dos
           en UTF-8. Con strlen, "Ñandú" y compania se rechazarian antes de
           llegar a los 50 caracteres reales.
           ----------------------------------------------------------------- */
        $largo = function_exists('mb_strlen')
            ? mb_strlen($cab["nombre_marca"], 'UTF-8')
            : strlen($cab["nombre_marca"]);

        if ($largo > 50) {
            http_response_code(400);
            echo respuesta_json(array(
                "success" => false,
                "error"   => "El nombre de la marca no puede pasar de 50 caracteres (tiene $largo)."));
            break;
        }

        /* Vacio = alta. El codigo NO se toma como obligatorio: en un alta no
           existe todavia. */
        $codigo_marca = (isset($_POST["codigo_marca"]) && trim($_POST["codigo_marca"]) !== '')
            ? trim($_POST["codigo_marca"]) : null;

        /* Si viene un codigo, tiene que ser un numero. Antes se pasaba tal
           cual al procedimiento: un "abc" llegaba a un parametro INT y el
           error que volvia era de conversion, ilegible para quien lo leyera. */
        if ($codigo_marca !== null && !is_numeric($codigo_marca)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false, "error" => "Codigo de marca invalido."));
            break;
        }

        try {
            /* El usuario sale de la SESION, nunca del POST.

               Antes el formulario mandaba un hidden "codususe" con el id, y
               un campo del formulario se edita desde el navegador: cualquiera
               podia guardar la marca a nombre de otra persona. */
            $res = $marcas->insert_marca(
                $codigo_usuario_sesion,
                $codigo_marca,
                $cab["nombre_marca"],
                $cab["codesta"]);

            echo respuesta_json(array(
                "success"      => true,
                "codigo_marca" => is_array($res) && isset($res["CodigoMarca"]) ? $res["CodigoMarca"] : $codigo_marca));

        } catch (Exception $e) {
            /* El detalle tecnico al log, no a la pantalla. Antes esta rama no
               existia: el procedimiento podia fallar y el JS igual cantaba
               "Registro Confirmado", porque no miraba nada de la respuesta. */
            error_log('[marcas] guardar: ' . $e->getMessage());
            http_response_code(500);
            echo respuesta_json(array(
                "success" => false,
                "error"   => "No se pudo guardar la marca. No se registro ningun cambio."));
        }
        break;

    /* ---------------------------------------------------------------------
       ELIMINAR
       --------------------------------------------------------------------- */
    case "eliminar":
        $codigo = isset($_POST["codigo_marca"]) ? trim($_POST["codigo_marca"]) : '';

        if ($codigo === '' || !is_numeric($codigo)) {
            http_response_code(400);
            echo respuesta_json(array("success" => false, "error" => "Codigo de marca invalido."));
            break;
        }

        try {
            /* El UsuarioID tambien sale de la sesion. Antes venia del POST,
               asi que se podia borrar a nombre de otro. */
            $marcas->eliminar_marca($codigo_usuario_sesion, (int)$codigo);
            echo respuesta_json(array("success" => true));
        } catch (Exception $e) {
            error_log('[marcas] eliminar: ' . $e->getMessage());
            http_response_code(500);
            echo respuesta_json(array(
                "success" => false,
                "error"   => "No se pudo eliminar la marca. Puede estar en uso por algun producto."));
        }
        break;

    default:
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(400);
        echo json_encode(array("success" => false, "error" => "Operacion no valida."));
}
?>
