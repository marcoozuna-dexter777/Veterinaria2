<?php
    /* =====================================================================
       MAYOR Y BALANCE DE SUMAS Y SALDOS

       No agrega ni un dato: todo sale de dbo.Asientos y
       dbo.Asientos_Detalle. Por eso no hay tablas nuevas; un mayor guardado
       aparte seria un segundo lugar donde la verdad puede diferir.

       LOS TRES PROCEDIMIENTOS DEVUELVEN VARIOS CONJUNTOS DE RESULTADOS y hay
       que avanzar con nextRowset(). Sin eso llega solo el primero: el mayor
       saldria con la cabecera y SIN movimientos, y el balance sin su
       veredicto, las dos cosas sin ningun error a la vista.
       ===================================================================== */
    class Mayor extends Conectar{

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

        public function mayor($codigo_cuenta, $desde, $hasta){
            $q = $this->db()->prepare(
                "exec libro_mayor @codigo_cuenta = :c, @desde = :d, @hasta = :h");
            $q->bindValue(':c', (int)$codigo_cuenta, PDO::PARAM_INT);
            $q->bindValue(':d', $desde === '' ? null : $desde);
            $q->bindValue(':h', $hasta === '' ? null : $hasta);
            $q->execute();
            $c = $this->conjuntos($q, 3);

            /* Si la cuenta no existe el procedimiento devuelve un solo
               conjunto con la clave "error". */
            if (isset($c[0][0]["error"])) {
                return array("error" => $c[0][0]["error"]);
            }
            return array("cuenta"      => isset($c[0][0]) ? $c[0][0] : null,
                         "movimientos" => $c[1],
                         "totales"     => isset($c[2][0]) ? $c[2][0] : array());
        }

        public function balance($desde, $hasta, $solo_imputables, $ocultar_sin_mov){
            $q = $this->db()->prepare(
                "exec balance_sumas_saldos @desde = :d, @hasta = :h,
                                           @solo_imputables = :s,
                                           @ocultar_sin_movimiento = :o");
            $q->bindValue(':d', $desde === '' ? null : $desde);
            $q->bindValue(':h', $hasta === '' ? null : $hasta);
            $q->bindValue(':s', $solo_imputables ? 1 : 0, PDO::PARAM_INT);
            $q->bindValue(':o', $ocultar_sin_mov ? 1 : 0, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return array("cuentas"  => $c[0],
                         "veredicto"=> isset($c[1][0]) ? $c[1][0] : array());
        }

        public function resumen($desde, $hasta){
            $q = $this->db()->prepare("exec resumen_por_grupo @desde = :d, @hasta = :h");
            $q->bindValue(':d', $desde === '' ? null : $desde);
            $q->bindValue(':h', $hasta === '' ? null : $hasta);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return array("grupos"    => $c[0],
                         "resultado" => isset($c[1][0]) ? $c[1][0] : array());
        }

        /* Para el combo: solo las cuentas que pueden tener movimientos. */
        public function cuentas(){
            $q = $this->db()->prepare(
                "SELECT codigo_cuenta, codigo, nombre, naturaleza
                   FROM dbo.Plan_Cuentas
                  WHERE imputable = 'SI' AND fecha_baja IS NULL
                  ORDER BY ruta");
            $q->execute();
            return $this->utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
