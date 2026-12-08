<?php
    /* =====================================================================
       REPOSICION: QUE HAY QUE COMPRAR

       No tiene tablas propias. Todo sale de dbo.productos (que ya tenia
       stock_minimo, punto_reorden, stock_maximo y lead_time_dias),
       dbo.Stock y dbo.Movimientos_Stock.

       generar_solicitud() no compra: pide. Llama al SP que arma una
       Solicitud de Compra en BORRADOR, asi el pedido pasa por el mismo
       circuito de aprobacion que cualquier otro.
       ===================================================================== */
    class Reposicion extends Conectar{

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

        public function get_listado($codigo_almacen,$dias,$solo_faltantes,$texto){
            $q=$this->db()->prepare("exec buscar_reposicion ?,?,?,?");
            $q->bindValue(1,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(2,$dias,           $dias           === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(3,$solo_faltantes ? 1 : 0, PDO::PARAM_INT);
            $q->bindValue(4,$texto,          $texto          === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_resumen($codigo_almacen){
            $q=$this->db()->prepare("exec resumen_reposicion ?");
            $q->bindValue(1,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->execute();
            $f = $q->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $this->filas_utf8(array($f))[0];
        }

        public function generar_solicitud($usuario,$codigo_almacen,$lineas_json,
                                          $fecha_requerida,$prioridad,$motivo){
            $q=$this->db()->prepare("exec GenerarSolicitudReposicion ?,?,?,?,?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_almacen,PDO::PARAM_INT);
            $q->bindValue(3,$lineas_json,PDO::PARAM_STR);
            $q->bindValue(4,$fecha_requerida, $fecha_requerida === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(5,$prioridad,       $prioridad       === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(6,$motivo,          $motivo          === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            $f = $q->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $this->filas_utf8(array($f))[0];
        }
    }
?>
