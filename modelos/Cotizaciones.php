<?php
    /* =====================================================================
       COTIZACIONES - cuanto vale una moneda extranjera en moneda base

       Las usa RegistrarMovimiento al recibir una OC en otra moneda: toma la
       ultima cotizacion con fecha <= fecha de la recepcion. Las reglas
       (una por moneda y dia, no futura, no la moneda base) estan en
       GuardarCotizacion, en conexion/stock.sql.
       ===================================================================== */
    class Cotizaciones extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        private function filas_utf8($filas){
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) {
                    if (is_string($v) && function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                        $filas[$i][$k] = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
                    }
                }
            }
            return $filas;
        }

        /* Dos conjuntos: las cotizaciones y las monedas (con cual es la base). */
        public function get_listado(){
            $query=$this->db()->prepare("exec buscar_cotizaciones");
            $query->execute();
            $cotizaciones = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $monedas = $query->fetchAll(PDO::FETCH_ASSOC);
            return array("cotizaciones" => $this->filas_utf8($cotizaciones),
                         "monedas"      => $this->filas_utf8($monedas));
        }

        public function guardar($UsuarioID,$moneda,$fecha,$valor,$observacion){
            $query=$this->db()->prepare("exec GuardarCotizacion ?,?,?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$moneda,PDO::PARAM_INT);
            $query->bindValue(3,$fecha,PDO::PARAM_STR);
            $query->bindValue(4,$valor,PDO::PARAM_STR);
            $query->bindValue(5,$observacion === '' ? null : $observacion);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function eliminar($UsuarioID,$codigo){
            $query=$this->db()->prepare("exec EliminarCotizacion ?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }
    }
?>
