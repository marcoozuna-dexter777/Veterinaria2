<?php
    /* TODO: Llamando Clases */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Productos.php");
    $codigo_usuario_sesion = $_SESSION["codusu"];
    /* TODO: Inicializando clase */
    $ciu = new Productos();
    switch($_GET["op"]){               
        /* TODO: Listado de registros formato JSON para Datatable JS */
         case "listar":
            $datos=$ciu->get_producto();
            $data=Array();
             foreach ($datos as $row) {
    $sub_array = array();

    // Recorremos dinámicamente todos los campos de cada fila
    foreach ($row as $campo => $valor) {
        $sub_array[] = $valor; // Agregamos cada valor al array
    }
$sub_array[] = '<button type="button" onClick="editar('.$row["codigo_producto"].')" id="'.$row["codigo_producto"].'" class="btn btn-warning btn-icon waves-effect waves-light"><i class="ri-edit-2-line"></i></button>';
$sub_array[] = '<button type="button" onClick="eliminar(' . $codigo_usuario_sesion . ','.$row["codigo_producto"].')" id="'.$row["codigo_producto"].'" class="btn btn-danger btn-icon waves-effect waves-light"><i class="ri-delete-bin-5-line"></i></button>';
    $data[] = $sub_array; // Añadimos la fila procesada al conjunto de datos
}


            
            
            $results = array(
                "sEcho"=>1,
                "iTotalRecords"=>count($data),
                "iTotalDisplayRecords"=>count($data),
                "aaData"=>$data);
            echo json_encode($results);
            break;
            
      case "mostrar":
        $datos = $ciu->get_ciu_x_id($_POST["codciu"]);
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
            try {
                // Función auxiliar para convertir valores vacíos a NULL
                $toNull = function($value) {
                    return (isset($value) && $value !== "" && $value !== null && trim($value) !== "") ? $value : null;
                };
                
                $ciu->insert_produ(
                    isset($_POST["codususe"]) ? $_POST["codususe"] : "",
                    isset($_POST["codigoproducto"]) ? (($_POST["codigoproducto"] == null || $_POST["codigoproducto"] == "" || $_POST["codigoproducto"] == null) ? null : $_POST["codigoproducto"]) : null,
                    isset($_POST["nombre"]) ? $_POST["nombre"] : "",
                    $toNull($_POST["descripcion_corta"] ?? null),
                    $toNull($_POST["descripcion_larga"] ?? null),
                    isset($_POST["codesta"]) ? $_POST["codesta"] : "",
                    $toNull($_POST["codusu"] ?? null),
                    $toNull($_POST["codigo_barras"] ?? null),
                    $toNull($_POST["codigo_externo"] ?? null),
                    $toNull($_POST["codigo_marca"] ?? null),
                    $toNull($_POST["codtip"] ?? null),
                    $toNull($_POST["codigo_unidad"] ?? null),
                    $toNull($_POST["contenido_neto"] ?? null),
                    $toNull($_POST["unidad_contenido"] ?? null),
                    $toNull($_POST["color"] ?? null),
                    $toNull($_POST["talla"] ?? null),
                    $toNull($_POST["modelo"] ?? null),
                    $toNull($_POST["temporada"] ?? null),
                    $toNull($_POST["codigo_impuesto"] ?? null),
                    $toNull($_POST["costo_estandar"] ?? null),
                    $toNull($_POST["costo_promedio"] ?? null),
                    $toNull($_POST["margen_objetivo"] ?? null),
                    isset($_POST["gestiona_stock"]) ? (($_POST["gestiona_stock"] == "on" || $_POST["gestiona_stock"] == "1") ? "1" : "0") : null,
                    $toNull($_POST["stock_minimo"] ?? null),
                    $toNull($_POST["stock_maximo"] ?? null),
                    $toNull($_POST["punto_reorden"] ?? null),
                    $toNull($_POST["metodo_valuacion"] ?? null),
                    isset($_POST["requiere_lote"]) ? (($_POST["requiere_lote"] == "on" || $_POST["requiere_lote"] == "1") ? "1" : "0") : null,
                    isset($_POST["requiere_serie"]) ? (($_POST["requiere_serie"] == "on" || $_POST["requiere_serie"] == "1") ? "1" : "0") : null,
                    isset($_POST["requiere_caducidad"]) ? (($_POST["requiere_caducidad"] == "on" || $_POST["requiere_caducidad"] == "1") ? "1" : "0") : null,
                    $toNull($_POST["lead_time_dias"] ?? null),
                    $toNull($_POST["peso_neto_kg"] ?? null),
                    $toNull($_POST["peso_bruto_kg"] ?? null),
                    $toNull($_POST["largo_cm"] ?? null),
                    $toNull($_POST["ancho_cm"] ?? null),
                    $toNull($_POST["alto_cm"] ?? null),
                    $toNull($_POST["unidades_por_caja"] ?? null),
                    $toNull($_POST["cajas_por_pallet"] ?? null),
                    $toNull($_POST["pais_origen"] ?? null),
                    $toNull($_POST["nivel"] ?? null),
                    $toNull($_POST["codigo"] ?? null)
                );
                echo json_encode([
                    "status" => "ok",
                    "message" => "Producto guardado correctamente"
                ]);
            } catch (Exception $e) {
                echo json_encode([
                    "status" => "error",
                    "message" => "Error al guardar producto: " . $e->getMessage()
                ]);
            }
            break;
   case "eliminar";
            $ciu->eliminar_ciu($_POST["UsuarioID"],$_POST["codciu"]);
            break;


}
?>

