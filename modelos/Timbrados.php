<?php
    /* =====================================================================
       TIMBRADOS: LA NUMERACION FISCAL

       No emite numeros: eso lo hace dbo.SiguienteNumeroComprobante desde
       adentro del SP que emite la nota o la remision, en la misma
       transaccion. Aca solo se cargan y se leen los timbrados.

       Pedir el numero desde PHP y despues guardar el comprobante en otra
       llamada dejaria numeros quemados cada vez que la segunda llamada
       falle.
       ===================================================================== */
    class Timbrados extends Conectar{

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

        public function get_timbrados($tipo,$solo_activos){
            $q=$this->db()->prepare("exec buscar_timbrados ?,?");
            $q->bindValue(1,$tipo, $tipo === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(2,$solo_activos ? 1 : 0, PDO::PARAM_INT);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_activos($tipo){
            $q=$this->db()->prepare("exec buscar_timbrados_activos ?");
            $q->bindValue(1,$tipo,PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function guardar($usuario,$codigo_timbrado,$tipo,$numero,$establecimiento,
                               $punto,$desde,$hasta,$proximo,$vig_desde,$vig_hasta,$activo,$observacion){
            $q=$this->db()->prepare("exec GuardarTimbrado ?,?,?,?,?,?,?,?,?,?,?,?,?");
            $q->bindValue(1, $usuario,PDO::PARAM_INT);
            $q->bindValue(2, $codigo_timbrado, $codigo_timbrado === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(3, $tipo,PDO::PARAM_STR);
            $q->bindValue(4, $numero,PDO::PARAM_STR);
            $q->bindValue(5, $establecimiento,PDO::PARAM_STR);
            $q->bindValue(6, $punto,PDO::PARAM_STR);
            $q->bindValue(7, $desde,PDO::PARAM_INT);
            $q->bindValue(8, $hasta, $hasta === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(9, $proximo, $proximo === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(10,$vig_desde, $vig_desde === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(11,$vig_hasta, $vig_hasta === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(12,$activo ? 1 : 0, PDO::PARAM_INT);
            $q->bindValue(13,$observacion, $observacion === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            $f = $q->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $this->filas_utf8(array($f))[0];
        }

        public function dar_de_baja($usuario,$codigo_timbrado){
            $q=$this->db()->prepare("exec DarDeBajaTimbrado ?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_timbrado,PDO::PARAM_INT);
            $q->execute();
            return true;
        }
    }
?>
