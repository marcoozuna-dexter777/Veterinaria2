<?php
    /* =====================================================================
       LISTAS DE PRECIO

       De aca sale el precio de venta. Una lista ACTIVA por deposito, mas una
       lista general para lo que no tenga precio propio en ese deposito.

       El orden en que se resuelve un precio esta en la funcion
       dbo.ObtenerPrecioVenta (conexion/ventas.sql):
         1. la lista activa del deposito
         2. la lista activa general
         3. costo_promedio * (1 + margen_objetivo/100)
         4. NULL, y ahi la pantalla obliga a escribirlo a mano
       ===================================================================== */
    class ListasPrecio extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        private function a_utf8($v){
            if (!is_string($v)) { return $v; }
            if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
            return $v;
        }

        private function filas_utf8($filas){
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

        /* La grilla. FETCH_NUM: `listar` arma el SELECT pegando nomcamp y el
           controlador arma las filas por posicion. */
        public function get_listado(){
            $query=$this->db()->prepare("exec listar 'listas_precio'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Las listas, con cuantos productos tiene cada una. */
        public function get_listas(){
            $query=$this->db()->prepare("exec buscar_listas_precio");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* El detalle: TODOS los productos vivos, con precio y sin precio.

           Que vengan tambien los que no tienen precio es a proposito: asi la
           pantalla es una planilla donde se completa, en vez de tener que ir
           agregando producto por producto. */
        public function get_detalle($codigo_lista,$solo_con_precio){
            $query=$this->db()->prepare("exec buscar_lista_precio_detalle ?,?");
            $query->bindValue(1,$codigo_lista,PDO::PARAM_INT);
            $query->bindValue(2,$solo_con_precio ? 1 : 0,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function guardar($UsuarioID,$codigo_lista,$nombre,$codigo_almacen,
                                $vigencia_desde,$activa,$observacion){
            $query=$this->db()->prepare("exec GuardarListaPrecio ?,?,?,?,?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_lista,  $codigo_lista   === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3,$nombre,PDO::PARAM_STR);
            $query->bindValue(4,$codigo_almacen,$codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(5,$vigencia_desde === '' ? null : $vigencia_desde);
            $query->bindValue(6,$activa ? 1 : 0,PDO::PARAM_INT);
            $query->bindValue(7,$observacion === '' ? null : $observacion);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Los precios. Precio vacio o cero = ese producto NO tiene precio
           propio en esta lista y vuelve a heredar el de la general o el
           costo mas margen. */
        public function guardar_detalle($UsuarioID,$codigo_lista,$lineas){
            $query=$this->db()->prepare("exec GuardarListaPrecioDetalle ?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_lista,PDO::PARAM_INT);
            $query->bindValue(3,json_encode($lineas),PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Copiar una lista a otra, con un ajuste opcional. Es como se arma
           la lista de un deposito nuevo, o una lista con un aumento
           general. */
        public function copiar($UsuarioID,$desde,$hacia,$ajuste_pct,$pisar){
            $query=$this->db()->prepare("exec CopiarListaPrecio ?,?,?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$desde,PDO::PARAM_INT);
            $query->bindValue(3,$hacia,PDO::PARAM_INT);
            /* El ajuste va como texto: con PARAM_STR el driver manda el
               punto decimal tal cual. Casteado a float, la configuracion
               regional puede meterle una coma y SQL Server lo rechaza. */
            $query->bindValue(4,(string)$ajuste_pct);
            $query->bindValue(5,$pisar ? 1 : 0,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function eliminar($UsuarioID,$codigo_lista){
            $query=$this->db()->prepare("exec EliminarListaPrecio ?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_lista,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }
    }
?>
