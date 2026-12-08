<?php
    /* =====================================================================
       RECETAS Y CERTIFICADOS

       Un documento emitido NO se edita: se anula y se hace otro. Por eso
       aca no hay ningun metodo de actualizacion, y no es un olvido.

       get_documento() devuelve CUATRO conjuntos porque el SP devuelve
       cuatro: los datos de la clinica, la cabecera, el detalle y las
       vacunas que la mascota tenia al momento de emitirlo. nextRowset() es
       lo que permite leerlos en orden; sin eso solo llega el primero.
       ===================================================================== */
    class Documentos extends Conectar{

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

        /* ---------------- leer ---------------- */

        /* $estado: VIGENTES (lo de siempre), ANULADOS o TODOS. Por nombre y
           no por posicion, para que agregar un parametro manana no corra en
           silencio a los que ya estaban. */
        public function get_documentos($codmasc,$tipo,$desde,$hasta,$texto,$estado=null){
            $q=$this->db()->prepare(
                "exec buscar_documentos_clinicos @codmasc=?, @tipo=?, @desde=?,
                                                 @hasta=?, @texto=?, @estado=?");
            $q->bindValue(1,$codmasc, $codmasc === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(2,$tipo,    $tipo    === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(3,$desde,   $desde   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(4,$hasta,   $hasta   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(5,$texto,   $texto   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(6,$estado,  $estado  === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_documento($numero){
            $q=$this->db()->prepare("exec buscar_documento_clinico ?");
            $q->bindValue(1,$numero,PDO::PARAM_STR);
            $q->execute();

            $clinica  = $q->fetch(PDO::FETCH_ASSOC);
            $cabecera = null; $detalle = array(); $vacunas = array();

            if ($q->nextRowset()) { $cabecera = $q->fetch(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $detalle  = $q->fetchAll(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $vacunas  = $q->fetchAll(PDO::FETCH_ASSOC); }

            return array(
                "clinica"  => $clinica  === false ? null : $this->filas_utf8(array($clinica))[0],
                "cabecera" => $cabecera === false || $cabecera === null ? null : $this->filas_utf8(array($cabecera))[0],
                "detalle"  => $this->filas_utf8($detalle),
                "vacunas"  => $this->filas_utf8($vacunas)
            );
        }

        /* Lo que hace falta para armar uno nuevo: clinica, ficha de la
           mascota, sus aplicaciones y sus ultimas atenciones. */
        public function get_datos($codmasc){
            $q=$this->db()->prepare("exec datos_para_documento ?");
            $q->bindValue(1,$codmasc,PDO::PARAM_INT);
            $q->execute();

            $clinica = $q->fetch(PDO::FETCH_ASSOC);
            $ficha = null; $vacunas = array(); $atenciones = array();

            if ($q->nextRowset()) { $ficha      = $q->fetch(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $vacunas    = $q->fetchAll(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $atenciones = $q->fetchAll(PDO::FETCH_ASSOC); }

            return array(
                "clinica"    => $clinica === false ? null : $this->filas_utf8(array($clinica))[0],
                "ficha"      => $ficha === false || $ficha === null ? null : $this->filas_utf8(array($ficha))[0],
                "vacunas"    => $this->filas_utf8($vacunas),
                "atenciones" => $this->filas_utf8($atenciones)
            );
        }

        /* Buscar la mascota. Reusa el SP de la historia clinica: si hubiera
           dos busquedas distintas, tarde o temprano una encontraria cosas
           que la otra no. */
        public function buscar_mascotas($texto){
            $q=$this->db()->prepare("exec buscar_mascotas_texto ?");
            $q->bindValue(1,$texto,PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_veterinarios(){
            $q=$this->db()->prepare("exec buscar_veterinarios");
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        /* ---------------- escribir ---------------- */

        public function guardar($usuario,$tipo,$codmasc,$codigo_atencion,$codigo_veterinario,
                               $fecha,$diagnostico,$cuerpo,$vigencia_hasta,$observacion,$lineas_json){
            $q=$this->db()->prepare("exec GuardarDocumentoClinico ?,?,?,?,?,?,?,?,?,?,?");
            $q->bindValue(1, $usuario, PDO::PARAM_INT);
            $q->bindValue(2, $tipo,    PDO::PARAM_STR);
            $q->bindValue(3, $codmasc, PDO::PARAM_INT);
            $q->bindValue(4, $codigo_atencion,    $codigo_atencion    === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(5, $codigo_veterinario, $codigo_veterinario === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(6, $fecha,          $fecha          === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(7, $diagnostico,    $diagnostico    === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(8, $cuerpo,         $cuerpo         === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(9, $vigencia_hasta, $vigencia_hasta === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(10,$observacion,    $observacion    === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(11,$lineas_json,    $lineas_json    === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            $f = $q->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $this->filas_utf8(array($f))[0];
        }

        public function anular($usuario,$codigo_documento,$motivo){
            $q=$this->db()->prepare("exec AnularDocumentoClinico ?,?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_documento,PDO::PARAM_INT);
            $q->bindValue(3,$motivo, $motivo === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return true;
        }
    }
?>
