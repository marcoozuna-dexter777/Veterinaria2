<?php
    /* =====================================================================
       STOCK - consulta de saldos y kardex

       Solo LEE. Lo unico que escribe stock es el procedimiento
       RegistrarMovimiento (conexion/stock.sql), y lo llaman los documentos
       que mueven mercaderia: la Recepcion, y mas adelante ajustes,
       transferencias, consumos y ventas. Esta pantalla no mueve nada.
       ===================================================================== */
    class Stock extends Conectar{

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
            $query=$this->db()->prepare("exec listar 'stock_actual'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Cabecera del kardex: tres conjuntos de resultados en un viaje
           (producto, saldo por deposito y lote, promedios por moneda). */
        public function get_producto($codigo_producto){
            $query=$this->db()->prepare("exec buscar_stock_producto ?");
            $query->bindValue(1,$codigo_producto,PDO::PARAM_INT);
            $query->execute();

            $producto = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $ubicaciones = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $promedios = $query->fetchAll(PDO::FETCH_ASSOC);

            return array(
                "producto"    => $producto ? $this->filas_utf8($producto)[0] : null,
                "ubicaciones" => $this->filas_utf8($ubicaciones),
                "promedios"   => $this->filas_utf8($promedios)
            );
        }

        public function get_kardex($codigo_producto,$codigo_almacen,$desde,$hasta){
            $query=$this->db()->prepare("exec buscar_kardex ?,?,?,?");
            $query->bindValue(1,$codigo_producto,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3,$desde,          $desde === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->bindValue(4,$hasta,          $hasta === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->execute();

            $movimientos = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $ini = $query->fetch(PDO::FETCH_ASSOC);

            return array(
                "movimientos"   => $this->filas_utf8($movimientos),
                "saldo_inicial" => $ini ? $ini["saldo_inicial"] : 0
            );
        }
    }
?>
