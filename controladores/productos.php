<?php
    /* TODO: Llamando Clases */
    require_once("../conexion/conexion.php");
    require_once("../modelos/Productos.php");

    /* SIN SESION NO SE CONTESTA NADA.

       Antes esta linea era, directamente, $_SESSION["codusu"]. Con la sesion
       vencida pasaban las dos cosas a la vez (medido el 2026-11-01, pidiendo
       op=listar sin cookie):

       1) PHP tiraba Warning: Undefined array key "codusu" y ese texto salia
          ANTES del JSON, asi que la respuesta dejaba de ser JSON valido y la
          grilla mostraba "No se pudo cargar el listado" sin decir que el
          problema era la sesion.

       2) Y aun asi devolvia HTTP 200 CON LOS 27 PRODUCTOS. O sea que el
          listado de productos se leia sin estar logueado.

       De los 41 controladores, este era el unico que no lo controlaba; los
       otros 40 ya contestaban 401 con este mismo mensaje. */
    if (!isset($_SESSION["codusu"])) {
        header('Content-Type: application/json; charset=utf-8');
        http_response_code(401);
        echo json_encode(array("error" => "Sesion expirada"));
        exit;
    }
    $codigo_usuario_sesion = $_SESSION["codusu"];
    /* TODO: Inicializando clase */
    $pro = new Productos(); 
    switch($_GET["op"]){               
        /* TODO: Listado de registros formato JSON para Datatable JS */
           case "listar":
            $datos=$pro->get_producto();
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
                /* Estaba en 1 fijo. DataTables descarta EN SILENCIO la respuesta cuyo
                   numero sea menor que el que espera, y ni siquiera saca el cartel:
                   por eso la grilla quedaba en "Procesando..." para siempre despues
                   de la primera carga. */
                "draw" => (isset($_POST["draw"]) ? intval($_POST["draw"]) : (isset($_POST["sEcho"]) ? intval($_POST["sEcho"]) : 1)),
                "sEcho" => (isset($_POST["draw"]) ? intval($_POST["draw"]) : (isset($_POST["sEcho"]) ? intval($_POST["sEcho"]) : 1)),
                "iTotalRecords"=>count($data),
                "iTotalDisplayRecords"=>count($data),
                "aaData"=>$data);
            echo json_encode($results);
            break;
            
      case "mostrar":
       
        $datos = $pro->get_producto_x_id($_POST["codigo_producto"]);
if (is_array($datos) && count($datos) > 0) {
    foreach ($datos as $row) {
        $output["codigo_producto"]   = $row["codigo_producto"] ?? "";
        $output["nombre"]            = $row["nombre"] ?? "";
        $output["descripcion_corta"] = $row["descripcion_corta"] ?? "";
        $output["descripcion_larga"] = $row["descripcion_larga"] ?? "";
        $output["fecha_alta"]        = $row["fecha_alta"] ?? "";
        $output["fecha_baja"]        = $row["fecha_baja"] ?? "";
        $output["codesta"]           = $row["codesta"] ?? "";
        $output["nomesta"]           = $row["nomesta"] ?? "";
        $output["codusu"]            = $row["codusu"] ?? "";
        $output["nomusu"]            = $row["nomusu"] ?? "";
        $output["sku"]               = $row["sku"] ?? "";
        $output["codigo_barras"]     = $row["codigo_barras"] ?? "";
        $output["codigo_externo"]    = $row["codigo_externo"] ?? "";
        $output["codigo_marca"]      = $row["codigo_marca"] ?? "";
        $output["nombre_marca"]      = $row["nombre_marca"] ?? "";
        $output["codtip"]            = $row["codtip"] ?? "";
        $output["nomtip"]            = $row["nomtip"] ?? "";
        $output["codigo_unidad"]     = $row["codigo_unidad"] ?? "";
        $output["nombre_unidad"]     = $row["nombre_unidad"] ?? "";
        $output["contenido_neto"]    = $row["contenido_neto"] ?? "";
        $output["unidad_contenido"]  = $row["unidad_contenido"] ?? "";
        $output["color"]             = $row["color"] ?? "";
        $output["talla"]             = $row["talla"] ?? "";
        $output["modelo"]            = $row["modelo"] ?? "";
        $output["temporada"]         = $row["temporada"] ?? "";
        $output["codigo_impuesto"]   = $row["codigo_impuesto"] ?? "";
        $output["nombre_impuesto"]   = $row["nombre_impuesto"] ?? "";
        $output["costo_estandar"]    = $row["costo_estandar"] ?? "";
        $output["costo_promedio"]    = $row["costo_promedio"] ?? "";
        $output["margen_objetivo"]   = $row["margen_objetivo"] ?? "";
        $output["gestiona_stock"]    = $row["gestiona_stock"] ?? 0;
        $output["stock_minimo"]      = $row["stock_minimo"] ?? "";
        $output["stock_maximo"]      = $row["stock_maximo"] ?? "";
        $output["punto_reorden"]     = $row["punto_reorden"] ?? "";
        $output["metodo_valuacion"]  = $row["metodo_valuacion"] ?? "";
        $output["requiere_lote"]     = $row["requiere_lote"] ?? 0;
        $output["requiere_serie"]    = $row["requiere_serie"] ?? 0;
        $output["requiere_caducidad"]= $row["requiere_caducidad"] ?? 0;
        $output["lead_time_dias"]    = $row["lead_time_dias"] ?? "";
        $output["peso_neto_kg"]      = $row["peso_neto_kg"] ?? "";
        $output["peso_bruto_kg"]     = $row["peso_bruto_kg"] ?? "";
        $output["largo_cm"]          = $row["largo_cm"] ?? "";
        $output["ancho_cm"]          = $row["ancho_cm"] ?? "";
        $output["alto_cm"]           = $row["alto_cm"] ?? "";
        $output["unidades_por_caja"] = $row["unidades_por_caja"] ?? "";
        $output["cajas_por_pallet"]  = $row["cajas_por_pallet"] ?? "";
        $output["pais_origen"]       = $row["pais_origen"] ?? "";
        $output["nivel"]             = $row["nivel"] ?? "";
        $output["codigo"]            = $row["codigo"] ?? "";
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
                
                /* Se guarda lo que devuelve el modelo. Antes esta llamada se
                   hacia "al aire": pasara lo que pasara, dos lineas mas abajo
                   se contestaba "Producto guardado correctamente". Asi, un
                   producto rechazado por el procedimiento daba un cartel verde
                   y la grilla seguia igual, sin explicacion. */
                /* EL USUARIO SALE DE LA SESION, NO DEL FORMULARIO.

                   Antes llegaba en dos hidden, codususe y codusu. Dos
                   problemas:

                   1) Un campo del formulario se edita desde el navegador:
                      cualquiera podia guardar un producto a nombre de otro.

                   2) Y el que lo rompio del todo: el manejador de #btnnuevo
                      blanquea TODOS los hidden menos el csrf, asi que los dos
                      llegaban vacios. El procedimiento hace
                      "WHERE u.codusu = @UsuarioID": sin filas, @PuedeGuardar
                      queda en NULL -no en cero-, y como NULL = 0 y NULL = 1
                      son los dos UNKNOWN, no saltaba el RAISERROR ni se
                      ejecutaba el INSERT. El alta contestaba "ok", no
                      guardaba nada y no dejaba rastro en ningun log.

                   Mismo arreglo que ya tenian Unidades, Marcas, Almacenes y
                   Tipos de Producto. */
                $resultado = $pro->insert_producto(
                    $codigo_usuario_sesion,
                    isset($_POST["codigo_producto"]) ? (($_POST["codigo_producto"] == "0" || $_POST["codigo_producto"] == "" || $_POST["codigo_producto"] == null) ? null : $_POST["codigo_producto"]) : null,
                    isset($_POST["nombre"]) ? $_POST["nombre"] : "",
                    $toNull($_POST["descripcion_corta"] ?? null),
                    $toNull($_POST["descripcion_larga"] ?? null),
                    isset($_POST["codesta"]) ? $_POST["codesta"] : "",
                    $codigo_usuario_sesion,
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

                /* Si el procedimiento devolvio el codigo, se lo pasa a la
                   pantalla: con el alta, el formulario pasa a ser una edicion
                   de ESE producto y deja de pisar al anterior. */
                $codigo = null;
                if (is_array($resultado)) {
                    foreach (array('codigo_producto', 'Codigo_producto', 'codigo') as $c) {
                        if (isset($resultado[$c]) && $resultado[$c] !== '') {
                            $codigo = $resultado[$c];
                            break;
                        }
                    }
                }

                $eraAlta = !isset($_POST["codigo_producto"])
                        || $_POST["codigo_producto"] === ""
                        || $_POST["codigo_producto"] === "0";

                /* UN ALTA QUE NO DEVUELVE CODIGO NO ES UN EXITO.

                   El procedimiento puede terminar sin insertar y sin
                   quejarse -le paso cuando @UsuarioID llegaba vacio-, y
                   hasta hoy eso se contestaba como "Producto creado
                   correctamente". El usuario veia el cartel verde, la
                   grilla seguia vacia y no habia nada que mirar.

                   Si fue un alta y no volvio un codigo, no se puede afirmar
                   que se haya guardado, asi que no se afirma.

                   OJO: la version original del procedimiento NO devuelve el
                   codigo ni cuando el alta sale bien -no tiene un SELECT al
                   final-. Por eso conexion/producto_guardar_arreglo.sql es
                   obligatorio: sin el, esta comprobacion rechaza altas que si
                   funcionaron. */
                if ($eraAlta && ($codigo === null || $codigo === '')) {
                    error_log('[productos] guardar: el alta no devolvio codigo. '
                            . 'usuario=' . $codigo_usuario_sesion);
                    http_response_code(500);
                    echo json_encode([
                        "status"  => "error",
                        "message" => "No se pudo confirmar el guardado: el "
                                   . "procedimiento no devolvio el codigo del "
                                   . "producto. Corre conexion/producto_guardar_arreglo.sql."
                    ]);
                    break;
                }

                echo json_encode([
                    "status"          => "ok",
                    "codigo_producto" => $codigo,
                    "era_alta"        => $eraAlta,
                    "message"         => $eraAlta ? "Producto creado correctamente"
                                                  : "Cambios guardados correctamente"
                ]);
            } catch (Exception $e) {
                /* El detalle queda en el log del servidor y tambien va a la
                   pantalla: sin el, un rechazo del procedimiento era invisible
                   y habia que adivinar. */
                error_log('[productos] guardar: ' . $e->getMessage());
                echo json_encode([
                    "status"  => "error",
                    "message" => "No se pudo guardar el producto. " . $e->getMessage()
                ]);
            }
            break;

        
        
   case "eliminar";
            $pro->eliminar_pro($_POST["UsuarioID"],$_POST["codigo_producto"]);
            break;


}
?>




