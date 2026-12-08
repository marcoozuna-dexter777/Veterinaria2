<?php
    /* =====================================================================
       ESTADOS CONTABLES: BALANCE GENERAL Y ESTADO DE RESULTADOS

       Igual que el mayor, no guarda nada: sale todo de dbo.Asientos. Un
       balance guardado aparte seria un segundo lugar donde la verdad puede
       diferir del libro.

       LOS DOS PROCEDIMIENTOS DEVUELVEN DOS CONJUNTOS y hay que avanzar con
       nextRowset(). Sin eso el balance llegaria con las lineas y SIN los
       totales, es decir sin saber si cuadra, y sin ningun error a la vista.
       ===================================================================== */
    class EstadosContables extends Conectar{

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

        public function resultados($desde, $hasta){
            $q = $this->db()->prepare("exec estado_resultados @desde = :d, @hasta = :h");
            $q->bindValue(':d', $desde === '' ? null : $desde);
            $q->bindValue(':h', $hasta === '' ? null : $hasta);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return array("lineas"  => $c[0],
                         "totales" => isset($c[1][0]) ? $c[1][0] : array());
        }

        public function balance($hasta){
            $q = $this->db()->prepare("exec balance_general @hasta = :h");
            $q->bindValue(':h', $hasta === '' ? null : $hasta);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return array("lineas"  => $c[0],
                         "totales" => isset($c[1][0]) ? $c[1][0] : array());
        }

        /* Para el combo de ejercicios: el balance es una foto a una fecha y
           el estado de resultados un periodo, y los dos se piden casi
           siempre por ejercicio. */
        public function ejercicios(){
            $q = $this->db()->prepare(
                "SELECT codigo_ejercicio, nombre, fecha_desde, fecha_hasta, estado
                   FROM dbo.Ejercicios
                  ORDER BY fecha_desde DESC");
            $q->execute();
            return $this->utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
