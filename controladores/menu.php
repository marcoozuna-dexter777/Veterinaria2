<?php
    /* TODO: Llamando Clases */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Menu.php");
    /* TODO: Inicializando clase */
    $menu = new Menu();

    switch($_GET["op"]){

        /* TODO: Listado de registros formato JSON para Datatable JS */
        case "listar":
            $datos=$menu->get_menu_x_codusu($_POST["codusux"]);
            $data=Array();
            foreach($datos as $row){
                $sub_array = array();
                $sub_array[] = $row["MEN_NOM"];
                $data[] = $sub_array;
            }

            $results = array(
                "sEcho"=>1,
                "iTotalRecords"=>count($data),
                "iTotalDisplayRecords"=>count($data),
                "aaData"=>$data);
            echo json_encode($results);
            break;
        /* TODO: habilitar permiso */
        case "habilitar":
            $menu->update_menu_habilitar($_POST["mend_id"]);
            break;
        /* TODO: deshabilitar permiso */
        case "deshabilitar":
            $menu->update_menu_deshabilitar($_POST["mend_id"]);
            break;

        /* TODO: Registrar Nuevo rol */
        case "insert":
            $menu = new Menu();
            $menu->insert_menu_detalle_x_rol_id($_POST["rol_id"]);
            break;

    }
?>