<?php
/* =========================================================================
   CONTROLADOR DE CATALOGOS

   Dos operaciones, las dos de solo lectura:

     op=firmas    -> por cada catalogo, cuantas filas tiene y una suma de
                     control de su contenido. Una consulta.
     op=opciones  -> la lista de un catalogo (id + texto), para repintar un
                     <select> sin recargar la pagina.

   Para que sirve: los combos del formulario de Compras se llenan una sola
   vez, cuando PHP arma la pagina. Si alguien da de alta un proveedor
   mientras la pantalla esta abierta, no aparece hasta recargar. Al abrir el
   modal se piden las firmas -una consulta- y solo si alguna cambio se pide
   ESE catalogo. Ver el comentario de Catalogos::firmas().

   Archivo nuevo: no toca a nadie. Los otros 19 modulos siguen igual.
   ========================================================================= */

require_once("../conexion/conexion.php");

header('Content-Type: application/json; charset=utf-8');

/* Los catalogos son datos del negocio -quienes son los proveedores, que
   depositos hay-, asi que no se sirven sin sesion. Mismo criterio que
   controladores/compras.php. */
if (!isset($_SESSION["codusu"])) {
    http_response_code(401);
    echo json_encode(array("error" => "Sesion expirada. Volve a iniciar sesion."));
    exit;
}

$op = isset($_GET["op"]) ? $_GET["op"] : '';

try {
    $cat = new Catalogos();

    switch ($op) {

        case "firmas":
            echo json_encode(array("firmas" => $cat->firmas()));
            break;

        case "opciones":
            $nombre = isset($_GET["catalogo"]) ? $_GET["catalogo"] : '';

            /* El nombre que llega se valida contra el mapa del modelo antes
               de usarse. No se arma ninguna consulta con texto del
               navegador: el nombre es una CLAVE de un arreglo fijo. */
            if (!Catalogos::existe($nombre)) {
                http_response_code(400);
                echo json_encode(array("error" => "Catalogo desconocido."));
                break;
            }

            echo json_encode(array(
                "catalogo" => $nombre,
                "opciones" => $cat->por_nombre($nombre)
            ));
            break;

        default:
            http_response_code(400);
            echo json_encode(array("error" => "Operacion no valida."));
    }

} catch (Exception $e) {
    /* El detalle tecnico al log del servidor, nunca a la pantalla: no le
       sirve a quien lo lee y de paso cuenta como esta hecho el sistema. */
    error_log('[catalogos] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode(array("error" => "No se pudieron leer los catalogos."));
}
