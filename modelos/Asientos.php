<?php
    /* =====================================================================
       ASIENTOS - EL LIBRO DIARIO

       UN ASIENTO NO SE EDITA NI SE BORRA. La Ley 1034/83, articulo 77,
       prohibe alterar, enmendar o tachar asientos. Por eso aca no hay
       metodo "editar": para corregir se hace el asiento contrario con
       anular() y despues el correcto. Los dos quedan a la vista.

       TODOS LOS exec VAN CON PARAMETROS CON NOMBRE: una lista posicional
       se corre en silencio si alguien agrega un parametro.

       EL DETALLE VIAJA COMO JSON porque el procedimiento lo lee con
       OPENJSON. Se arma con json_encode y NO concatenando texto: un
       concepto con una comilla rompe la cadena armada a mano.
       ===================================================================== */
    class Asientos extends Conectar{

        private function db(){
            $conectar = parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        private function utf8($filas){
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) {
                    if (is_string($v) && function_exists('mb_check_encoding')
                        && !mb_check_encoding($v, 'UTF-8')) {
                        $filas[$i][$k] = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
                    }
                }
            }
            return $filas;
        }

        /* Los procedimientos devuelven varios conjuntos y algunos dejan uno
           vacio adelante. Sin nextRowset() llega solo el primero y la
           pantalla sale a medias SIN ningun error. */
        private function conjuntos($query, $cuantos){
            $r = array();
            do {
                if ($query->columnCount() > 0) {
                    $r[] = $this->utf8($query->fetchAll(PDO::FETCH_ASSOC));
                    if (count($r) >= $cuantos) { break; }
                }
            } while ($query->nextRowset());
            while (count($r) < $cuantos) { $r[] = array(); }
            return $r;
        }

        public function get_ejercicios(){
            $q = $this->db()->prepare("exec buscar_ejercicios");
            $q->execute();
            return $this->conjuntos($q, 1)[0];
        }

        public function get_asientos($desde, $hasta, $tipo, $ver_anulados, $texto){
            $q = $this->db()->prepare(
                "exec buscar_asientos @desde = :d, @hasta = :h, @tipo = :t,
                                      @ver_anulados = :v, @texto = :x");
            $q->bindValue(':d', $desde === '' ? null : $desde);
            $q->bindValue(':h', $hasta === '' ? null : $hasta);
            $q->bindValue(':t', $tipo  === '' ? null : $tipo);
            $q->bindValue(':v', $ver_anulados === 'NO' ? 'NO' : 'SI', PDO::PARAM_STR);
            $q->bindValue(':x', $texto === '' ? null : $texto);
            $q->execute();
            return $this->conjuntos($q, 1)[0];
        }

        public function get_asiento($codigo_asiento){
            $q = $this->db()->prepare("exec buscar_asiento @codigo_asiento = :c");
            $q->bindValue(':c', (int)$codigo_asiento, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return array("cabecera" => isset($c[0][0]) ? $c[0][0] : null,
                         "detalle"  => $c[1]);
        }

        /* $lineas: array de array("cuenta"=>int, "debe"=>num, "haber"=>num,
           "concepto"=>string|null). */
        public function guardar($fecha, $tipo, $concepto, $lineas,
                                $origen_modulo, $origen_codigo, $codusu){

            $json = json_encode(array_values($lineas), JSON_UNESCAPED_UNICODE);
            if ($json === false) {
                throw new Exception('El detalle del asiento tiene caracteres que no se pudieron convertir.');
            }

            $q = $this->db()->prepare(
                "exec GuardarAsiento @fecha = :f, @tipo = :t, @concepto = :c,
                                     @detalle_json = :j, @origen_modulo = :om,
                                     @origen_codigo = :oc, @codusu = :u");
            $q->bindValue(':f', $fecha, PDO::PARAM_STR);
            $q->bindValue(':t', $tipo, PDO::PARAM_STR);
            $q->bindValue(':c', $concepto, PDO::PARAM_STR);
            $q->bindValue(':j', $json, PDO::PARAM_STR);
            $q->bindValue(':om', $origen_modulo === '' ? null : $origen_modulo);
            if ($origen_codigo === null || $origen_codigo === '') {
                $q->bindValue(':oc', null, PDO::PARAM_NULL);
            } else {
                $q->bindValue(':oc', (int)$origen_codigo, PDO::PARAM_INT);
            }
            $q->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 1);
            return isset($c[0][0]) ? $c[0][0] : array();
        }

        public function anular($codigo_asiento, $fecha, $motivo, $codusu){
            $q = $this->db()->prepare(
                "exec AnularAsiento @codigo_asiento = :c, @fecha = :f,
                                    @motivo = :m, @codusu = :u");
            $q->bindValue(':c', (int)$codigo_asiento, PDO::PARAM_INT);
            $q->bindValue(':f', $fecha === '' ? null : $fecha);
            $q->bindValue(':m', $motivo === '' ? null : $motivo);
            $q->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 1);
            return isset($c[0][0]) ? $c[0][0] : array();
        }

        public function guardar_ejercicio($codigo, $nombre, $desde, $hasta, $bloqueado, $codusu){
            $q = $this->db()->prepare(
                "exec GuardarEjercicio @codigo_ejercicio = :c, @nombre = :n,
                                       @fecha_desde = :d, @fecha_hasta = :h,
                                       @bloqueado_hasta = :b, @codusu = :u");
            if ($codigo === null || $codigo === '' || (int)$codigo === 0) {
                $q->bindValue(':c', null, PDO::PARAM_NULL);
            } else {
                $q->bindValue(':c', (int)$codigo, PDO::PARAM_INT);
            }
            $q->bindValue(':n', $nombre, PDO::PARAM_STR);
            $q->bindValue(':d', $desde, PDO::PARAM_STR);
            $q->bindValue(':h', $hasta, PDO::PARAM_STR);
            $q->bindValue(':b', $bloqueado === '' ? null : $bloqueado);
            $q->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 1);
            return isset($c[0][0]) ? $c[0][0] : array();
        }

        /* El control que demuestra que el libro cuadra. Dos conjuntos: los
           problemas y el resumen. */
        public function control($codigo_ejercicio){
            $q = $this->db()->prepare("exec control_libro_diario @codigo_ejercicio = :e");
            if ($codigo_ejercicio === null || $codigo_ejercicio === '') {
                $q->bindValue(':e', null, PDO::PARAM_NULL);
            } else {
                $q->bindValue(':e', (int)$codigo_ejercicio, PDO::PARAM_INT);
            }
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return array("problemas" => $c[0],
                         "resumen"   => isset($c[1][0]) ? $c[1][0] : array());
        }

        /* ---------- PUNTO 4: los asientos que se cargan solos ---------- */

        /* Que documentos estan esperando asiento, y cual no se puede y por que. */
        public function pendientes($desde, $hasta){
            $q = $this->db()->prepare(
                "exec asientos_pendientes @desde = :d, @hasta = :h");
            $q->bindValue(':d', $desde === '' ? null : $desde);
            $q->bindValue(':h', $hasta === '' ? null : $hasta);
            $q->execute();
            return $this->conjuntos($q, 1)[0];
        }

        /* $simular = true NO GRABA NADA: devuelve exactamente lo que haria,
           armado con las mismas funciones que usa la generacion de verdad.
           Dos caminos distintos para simular y para hacer es como se llega a
           que la simulacion diga una cosa y el resultado sea otra. */
        public function generar($desde, $hasta, $simular, $codusu){
            $q = $this->db()->prepare(
                "exec generar_asientos @desde = :d, @hasta = :h,
                                       @simular = :s, @codusu = :u");
            $q->bindValue(':d', $desde === '' ? null : $desde);
            $q->bindValue(':h', $hasta === '' ? null : $hasta);
            $q->bindValue(':s', $simular ? 1 : 0, PDO::PARAM_INT);
            $q->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $q->execute();
            $c = $this->conjuntos($q, 2);
            return array("lineas"  => $c[0],
                         "resumen" => isset($c[1][0]) ? $c[1][0] : array());
        }

        /* Las cuentas que pueden recibir un asiento. */
        public function get_cuentas(){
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
