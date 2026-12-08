<?php
    /* =====================================================================
       RETENCIONES SUFRIDAS

       buscar_retenciones_sufridas devuelve DOS conjuntos y hay que avanzar
       con nextRowset(). Sin eso llega solo el primero: la grilla saldria
       con los comprobantes y SIN los totales del periodo, que es
       justamente lo que se descuenta en la declaracion.
       ===================================================================== */
    class Retenciones extends Conectar{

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

        public function listar($desde, $hasta, $codclie, $ver_anuladas, $texto){
            $q = $this->db()->prepare(
                "exec buscar_retenciones_sufridas @desde = :d, @hasta = :h,
                       @codclie = :c, @ver_anuladas = :v, @texto = :t");
            $q->bindValue(':d', $desde === '' ? null : $desde);
            $q->bindValue(':h', $hasta === '' ? null : $hasta);
            $q->bindValue(':c', $codclie ? (int)$codclie : null,
                          $codclie ? PDO::PARAM_INT : PDO::PARAM_NULL);
            $q->bindValue(':v', $ver_anuladas === 'SI' ? 'SI' : 'NO');
            $q->bindValue(':t', $texto === '' ? null : $texto);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return array("filas" => $c[0], "totales" => isset($c[1][0]) ? $c[1][0] : array());
        }

        public function guardar($d, $codusu){
            $q = $this->db()->prepare(
                "exec GuardarRetencionSufrida @numero_comprobante = :n, @fecha = :f,
                       @codclie = :c, @codigo_venta = :v, @iva_retenido = :iva,
                       @ire_retenido = :ire, @observacion = :o, @codusu = :u");
            $q->bindValue(':n', $d["numero"]);
            $q->bindValue(':f', $d["fecha"]);
            $q->bindValue(':c', (int)$d["codclie"], PDO::PARAM_INT);
            $q->bindValue(':v', $d["codigo_venta"] ? (int)$d["codigo_venta"] : null,
                          $d["codigo_venta"] ? PDO::PARAM_INT : PDO::PARAM_NULL);
            $q->bindValue(':iva', $d["iva"]);
            $q->bindValue(':ire', $d["ire"]);
            $q->bindValue(':o', $d["observacion"] === '' ? null : $d["observacion"]);
            $q->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 1);
            return isset($c[0][0]) ? $c[0][0] : array();
        }

        public function anular($codigo, $motivo, $codusu){
            $q = $this->db()->prepare(
                "exec AnularRetencionSufrida @codigo_retencion = :r, @motivo = :m, @codusu = :u");
            $q->bindValue(':r', (int)$codigo, PDO::PARAM_INT);
            $q->bindValue(':m', $motivo);
            $q->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 1);
            return isset($c[0][0]) ? $c[0][0] : array();
        }

        public function clientes(){
            $q = $this->db()->prepare(
                "SELECT codclie, nombre = ISNULL(razon_social, nomclie), ruc
                   FROM dbo.clientes WHERE fecha_baja IS NULL
                  ORDER BY ISNULL(razon_social, nomclie)");
            $q->execute();
            return $this->utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Las ventas del cliente, para poder atar el comprobante a una. */
        public function ventas($codclie){
            $q = $this->db()->prepare(
                "SELECT codigo_venta, numero_venta, fecha, total
                   FROM dbo.Ventas
                  WHERE codclie = :c AND fecha_baja IS NULL
                  ORDER BY fecha DESC, codigo_venta DESC");
            $q->bindValue(':c', (int)$codclie, PDO::PARAM_INT);
            $q->execute();
            return $this->utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
