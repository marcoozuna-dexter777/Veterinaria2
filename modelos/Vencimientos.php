<?php
    /* =====================================================================
       LOTES POR VENCER

       No hay tablas propias: todo sale de dbo.Stock + dbo.lote_productos.

       Lo que se mira es el STOCK, no los lotes: un lote vencido con
       cantidad cero ya se uso y no es problema de nadie. Listarlo llenaria
       la pantalla de ruido viejo y haria que la gente deje de mirarla, que
       es la peor forma de que una alerta falle.

       Los dias de anticipacion salen de la configuracion
       'stock_dias_aviso_vencimiento', la MISMA que usa la consulta de
       stock para marcar POR VENCER: si los dos lugares usaran criterios
       distintos, uno de los dos estaria mintiendo.
       ===================================================================== */
    class Vencimientos extends Conectar{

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

        public function get_lotes($dias,$codigo_almacen,$incluir_vencidos){
            $query=$this->db()->prepare("exec buscar_lotes_por_vencer ?,?,?");
            $query->bindValue(1,$dias, $dias === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(2,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3,$incluir_vencidos ? 1 : 0,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_resumen($dias,$codigo_almacen){
            $query=$this->db()->prepare("exec resumen_vencimientos ?,?");
            $query->bindValue(1,$dias, $dias === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(2,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $this->filas_utf8(array($f))[0];
        }
    }
?>
