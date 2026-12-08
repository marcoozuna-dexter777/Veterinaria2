<?php
    class Productos extends Conectar{
          public function get_producto(){
            $conectar=parent::Conexion();
            $sql="exec listar 'PRODUCTOS'";
            $query=$conectar->prepare($sql);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
             }
             
        public function eliminar_pro($UsuarioID,$codigo_producto)
          {
            $conectar=parent::Conexion();
            $sql="exec EliminarProducto ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID);
            $query->bindValue(2,$codigo_producto);
            $query->execute();
        }
        
        public function insert_producto(
            $UsuarioID,
            $codigo_producto,
            $nombre,
            $descripcion_corta,
            $descripcion_larga,
            $codesta,
            $codusu,
            $codigo_barras,
            $codigo_externo,
            $codigo_marca,
            $codtip,
            $codigo_unidad,
            $contenido_neto,
            $unidad_contenido,
            $color,
            $talla,
            $modelo,
            $temporada,
            $codigo_impuesto,
            $costo_estandar,
            $costo_promedio,
            $margen_objetivo,
            $gestiona_stock,
            $stock_minimo,
            $stock_maximo,
            $punto_reorden,
            $metodo_valuacion,
            $requiere_lote,
            $requiere_serie,
            $requiere_caducidad,
            $lead_time_dias,
            $peso_neto_kg,
            $peso_bruto_kg,
            $largo_cm,
            $ancho_cm,
            $alto_cm,
            $unidades_por_caja,
            $cajas_por_pallet,
            $pais_origen,
            $nivel,
            $codigo
        ){
            try {
                $conectar = parent::Conexion();

                /* ERRMODE_EXCEPTION, y no es un detalle.

                   La conexion NO lo trae puesto. Sin esto, cuando el
                   procedimiento falla, PDO no avisa: execute() devuelve
                   false en silencio, este metodo devolvia true igual y la
                   pantalla mostraba "Producto guardado correctamente"
                   aunque no se hubiera guardado nada. Es el mismo falso
                   aviso que tenia Compras. */
                $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

                $sql = "exec GuardarActualizarProducto ?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?";
                $query = $conectar->prepare($sql);

                $query->bindValue(1,  $UsuarioID);
                $query->bindValue(2,  $codigo_producto);
                $query->bindValue(3,  $nombre);
                $query->bindValue(4,  $descripcion_corta);
                $query->bindValue(5,  $descripcion_larga);
                $query->bindValue(6,  $codesta);
                $query->bindValue(7,  $codusu);
                $query->bindValue(8,  $codigo_barras);
                $query->bindValue(9,  $codigo_externo);
                $query->bindValue(10, $codigo_marca);
                $query->bindValue(11, $codtip);
                $query->bindValue(12, $codigo_unidad);
                $query->bindValue(13, $contenido_neto);
                $query->bindValue(14, $unidad_contenido);
                $query->bindValue(15, $color);
                $query->bindValue(16, $talla);
                $query->bindValue(17, $modelo);
                $query->bindValue(18, $temporada);
                $query->bindValue(19, $codigo_impuesto);
                $query->bindValue(20, $costo_estandar);
                $query->bindValue(21, $costo_promedio);
                $query->bindValue(22, $margen_objetivo);
                $query->bindValue(23, $gestiona_stock);
                $query->bindValue(24, $stock_minimo);
                $query->bindValue(25, $stock_maximo);
                $query->bindValue(26, $punto_reorden);
                $query->bindValue(27, $metodo_valuacion);
                $query->bindValue(28, $requiere_lote);
                $query->bindValue(29, $requiere_serie);
                $query->bindValue(30, $requiere_caducidad);
                $query->bindValue(31, $lead_time_dias);
                $query->bindValue(32, $peso_neto_kg);
                $query->bindValue(33, $peso_bruto_kg);
                $query->bindValue(34, $largo_cm);
                $query->bindValue(35, $ancho_cm);
                $query->bindValue(36, $alto_cm);
                $query->bindValue(37, $unidades_por_caja);
                $query->bindValue(38, $cajas_por_pallet);
                $query->bindValue(39, $pais_origen);
                $query->bindValue(40, $nivel);
                $query->bindValue(41, $codigo);

                /* Se mira lo que devuelve execute(). Antes se devolvia true
                   sin preguntar nada. */
                if ($query->execute() === false) {
                    $info = $query->errorInfo();
                    throw new Exception("El procedimiento rechazo el producto: "
                        . (isset($info[2]) ? $info[2] : 'sin detalle'));
                }

                /* Si el procedimiento devuelve una fila -el codigo del
                   producto nuevo, por ejemplo-, se pasa al controlador para
                   que pueda contestar con el codigo real. Si no devuelve
                   nada, se informa que se grabo sin codigo, que es
                   distinto de fallar. */
                $fila = null;
                try { $fila = $query->fetch(PDO::FETCH_ASSOC); }
                catch (Exception $e) { $fila = null; }

                return is_array($fila) ? $fila : array();

            } catch (Exception $e) {
                throw new Exception("Error al guardar producto: " . $e->getMessage());
            }
        }

         public function get_producto_x_id($codigo_producto){
            $conectar=parent::Conexion();
            $sql="buscar_productos ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_producto);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }
    }
?>