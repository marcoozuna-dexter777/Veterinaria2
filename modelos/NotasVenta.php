<?php
    /* =====================================================================
       NOTAS DE CREDITO Y DE DEBITO A CLIENTES

       Una nota emitida no se edita: se anula y se hace otra. Por eso aca no
       hay metodo de actualizar, y no es un olvido: la nota lleva numero
       fiscal y ya se le entrego al cliente.

       get_nota() devuelve TRES conjuntos porque el SP devuelve tres: los
       datos de la clinica, la cabecera y el detalle. nextRowset() es lo que
       permite leerlos; sin eso solo llega el primero.
       ===================================================================== */
    class NotasVenta extends Conectar{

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

        private function una($f){
            return $f === false || $f === null ? null : $this->filas_utf8(array($f))[0];
        }

        /* =================================================================
           LA PRIMERA FILA QUE TENGA LA COLUMNA QUE SE BUSCA

           Why: fetch() a secas devuelve el PRIMER conjunto, y el que a uno le
           interesa no siempre es ese. Es lo mismo que ya decia el comentario
           de arriba sobre get_nota(), nada mas que tambien le pasa a
           guardar(): la fila que llegaba no tenia numero_nota, asi que
           "Emitir e imprimir" abria imprimir.php?numero=undefined y la
           pagina contestaba "NOTA NO ENCONTRADA". La nota se emitia bien; lo
           unico roto era de donde se sacaba el numero.

           Recorre los conjuntos hasta encontrar uno cuya fila traiga la
           columna pedida. Si ninguno la trae devuelve null, y quien llama
           decide que hacer: es mejor eso que devolver una fila de otra cosa
           que despues se lee como si fuera la nota.
           ================================================================= */
        private function fila_con($q, $columna){
            do {
                try { $f = $q->fetch(PDO::FETCH_ASSOC); }
                catch (PDOException $e) { $f = false; }   /* conjunto sin filas */
                if (is_array($f) && array_key_exists($columna, $f)) {
                    return $this->filas_utf8(array($f))[0];
                }
            } while ($q->nextRowset());
            return null;
        }

        /* ---------------- leer ---------------- */

        public function get_notas($clase,$motivo,$codclie,$desde,$hasta,$texto){
            $q=$this->db()->prepare("exec buscar_notas_venta ?,?,?,?,?,?");
            $q->bindValue(1,$clase,   $clase   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(2,$motivo,  $motivo  === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(3,$codclie, $codclie === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(4,$desde,   $desde   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(5,$hasta,   $hasta   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(6,$texto,   $texto   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_nota($numero){
            $q=$this->db()->prepare("exec buscar_nota_venta ?");
            $q->bindValue(1,$numero,PDO::PARAM_STR);
            $q->execute();

            $clinica = $q->fetch(PDO::FETCH_ASSOC);
            $cab = null; $det = array();

            if ($q->nextRowset()) { $cab = $q->fetch(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $det = $q->fetchAll(PDO::FETCH_ASSOC); }

            return array(
                "clinica"  => $this->una($clinica),
                "cabecera" => $this->una($cab),
                "detalle"  => $this->filas_utf8($det)
            );
        }

        /* La venta, sus lineas con cuanto queda por devolver, y las notas que
           ya tiene. Tres conjuntos. */
        public function get_datos_venta($numero_venta){
            $q=$this->db()->prepare("exec datos_para_nota_venta ?");
            $q->bindValue(1,$numero_venta,PDO::PARAM_STR);
            $q->execute();

            $venta = $q->fetch(PDO::FETCH_ASSOC);
            $lineas = array(); $notas = array();

            if ($q->nextRowset()) { $lineas = $q->fetchAll(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $notas  = $q->fetchAll(PDO::FETCH_ASSOC); }

            return array(
                "venta"  => $this->una($venta),
                "lineas" => $this->filas_utf8($lineas),
                "notas"  => $this->filas_utf8($notas)
            );
        }

        public function buscar_ventas($texto,$dias){
            $q=$this->db()->prepare("exec buscar_ventas_para_nota ?,?");
            $q->bindValue(1,$texto, $texto === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(2,$dias,  $dias  === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        /* ---------------- escribir ---------------- */

        public function guardar($usuario,$clase,$motivo,$codclie,$codigo_venta,$codigo_almacen,
                               $codigo_timbrado,$fecha,$observacion,$lineas_json){
            $q=$this->db()->prepare("exec GuardarNotaVenta ?,?,?,?,?,?,?,?,?,?");
            $q->bindValue(1, $usuario,PDO::PARAM_INT);
            $q->bindValue(2, $clase,PDO::PARAM_STR);
            $q->bindValue(3, $motivo,PDO::PARAM_STR);
            $q->bindValue(4, $codclie,        $codclie        === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(5, $codigo_venta,   $codigo_venta   === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(6, $codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(7, $codigo_timbrado,$codigo_timbrado=== null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(8, $fecha,          $fecha          === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(9, $observacion,    $observacion    === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(10,$lineas_json,PDO::PARAM_STR);
            $q->execute();
            /* El SP termina con SELECT codigo_nota, numero_nota, clase,
               motivo, total, afecta_stock. Se lo busca por numero_nota y no
               se agarra el primer conjunto que venga. */
            return $this->fila_con($q, 'numero_nota');
        }

        public function anular($usuario,$codigo_nota,$motivo){
            $q=$this->db()->prepare("exec AnularNotaVenta ?,?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_nota,PDO::PARAM_INT);
            $q->bindValue(3,$motivo, $motivo === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return true;
        }
    }
?>
