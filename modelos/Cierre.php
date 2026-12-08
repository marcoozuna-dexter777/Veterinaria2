<?php
    /* =====================================================================
       CIERRE DE EJERCICIO

       control_cierre y las simulaciones devuelven DOS conjuntos de
       resultados y hay que avanzar con nextRowset(). Sin eso llega solo el
       primero: la pantalla mostraria los problemas y NO el resumen de lo
       que se va a cerrar, sin ningun error a la vista.
       ===================================================================== */
    class Cierre extends Conectar{

        private function db(){
            $c = parent::Conexion();
            $c->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $c;
        }

        private function utf8($filas){
            foreach ($filas as $i => $f) {
                foreach ($f as $k => $v) {
                    if (is_string($v) && function_exists('mb_check_encoding')
                        && !mb_check_encoding($v, 'UTF-8')) {
                        $filas[$i][$k] = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
                    }
                }
            }
            return $filas;
        }

        private function conjuntos($q, $n){
            $r = array();
            do {
                if ($q->columnCount() > 0) {
                    $r[] = $this->utf8($q->fetchAll(PDO::FETCH_ASSOC));
                    if (count($r) >= $n) { break; }
                }
            } while ($q->nextRowset());
            while (count($r) < $n) { $r[] = array(); }
            return $r;
        }

        public function ejercicios(){
            $q = $this->db()->prepare(
                "SELECT e.codigo_ejercicio, e.nombre, e.fecha_desde, e.fecha_hasta,
                        e.estado, e.bloqueado_hasta, e.fecha_cierre, e.ultimo_numero,
                        asientos = (SELECT COUNT(*) FROM dbo.Asientos a
                                     WHERE a.codigo_ejercicio = e.codigo_ejercicio)
                   FROM dbo.Ejercicios e
                  ORDER BY e.fecha_desde DESC");
            $q->execute();
            return $this->utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function control($codigo_ejercicio){
            $q = $this->db()->prepare("exec control_cierre @codigo_ejercicio = :e");
            $q->bindValue(':e', (int)$codigo_ejercicio, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return array("problemas" => $c[0],
                         "resumen"   => isset($c[1][0]) ? $c[1][0] : array());
        }

        /* Simular y cerrar son EL MISMO procedimiento con una bandera. Dos
           caminos distintos es como se llega a que la simulacion muestre
           una cosa y se grabe otra. */
        public function cerrar($codigo_ejercicio, $codusu, $simular){
            $q = $this->db()->prepare(
                "exec CerrarEjercicio @codigo_ejercicio = :e, @codusu = :u, @simular = :s");
            $q->bindValue(':e', (int)$codigo_ejercicio, PDO::PARAM_INT);
            $q->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $q->bindValue(':s', $simular ? 1 : 0, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            /* Al grabar devuelve un solo conjunto; al simular, dos. */
            return $simular
                ? array("lineas" => $c[0], "resumen" => isset($c[1][0]) ? $c[1][0] : array())
                : array("lineas" => array(), "resumen" => isset($c[0][0]) ? $c[0][0] : array());
        }

        public function reabrir($codigo_ejercicio, $motivo, $codusu){
            $q = $this->db()->prepare(
                "exec ReabrirEjercicio @codigo_ejercicio = :e, @motivo = :m, @codusu = :u");
            $q->bindValue(':e', (int)$codigo_ejercicio, PDO::PARAM_INT);
            $q->bindValue(':m', $motivo === '' ? null : $motivo);
            $q->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 1);
            return isset($c[0][0]) ? $c[0][0] : array();
        }

        public function distribuir($fecha, $codusu, $simular){
            $q = $this->db()->prepare(
                "exec DistribuirResultado @fecha = :f, @codusu = :u, @simular = :s");
            $q->bindValue(':f', $fecha);
            $q->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $q->bindValue(':s', $simular ? 1 : 0, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return $simular
                ? array("lineas" => $c[0], "resumen" => isset($c[1][0]) ? $c[1][0] : array())
                : array("lineas" => array(), "resumen" => isset($c[0][0]) ? $c[0][0] : array());
        }
    }
?>
