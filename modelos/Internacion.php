<?php
    /* =====================================================================
       INTERNACION

       Tres tablas: la internacion, la EVOLUCION (lo que se observa) y el
       TRATAMIENTO (lo que se hace). El tratamiento con producto descuenta
       stock dentro de la misma transaccion, por el mismo camino que una
       venta o el consumo de una atencion.

       get_internacion() devuelve CUATRO conjuntos, igual que el SP:
       cabecera, controles, tratamientos y el total facturable. nextRowset()
       es lo que permite leerlos; sin eso solo llega el primero.
       ===================================================================== */
    class Internacion extends Conectar{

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

        /* ---------------- leer ---------------- */

        public function get_internaciones($estado,$codmasc,$desde,$hasta,$texto){
            $q=$this->db()->prepare("exec buscar_internaciones ?,?,?,?,?");
            $q->bindValue(1,$estado,  $estado  === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(2,$codmasc, $codmasc === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(3,$desde,   $desde   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(4,$hasta,   $hasta   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(5,$texto,   $texto   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_internacion($numero){
            $q=$this->db()->prepare("exec buscar_internacion ?");
            $q->bindValue(1,$numero,PDO::PARAM_STR);
            $q->execute();

            $cab = $q->fetch(PDO::FETCH_ASSOC);
            $ev = array(); $tr = array(); $tot = null;

            if ($q->nextRowset()) { $ev  = $q->fetchAll(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $tr  = $q->fetchAll(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $tot = $q->fetch(PDO::FETCH_ASSOC); }

            return array(
                "cabecera"     => $this->una($cab),
                "controles"    => $this->filas_utf8($ev),
                "tratamientos" => $this->filas_utf8($tr),
                "total"        => $this->una($tot)
            );
        }

        public function get_resumen(){
            $q=$this->db()->prepare("exec resumen_internacion");
            $q->execute();
            return $this->una($q->fetch(PDO::FETCH_ASSOC));
        }

        public function buscar_mascotas($texto){
            $q=$this->db()->prepare("exec buscar_mascotas_texto ?");
            $q->bindValue(1,$texto,PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function buscar_productos($texto,$codigo_almacen){
            $q=$this->db()->prepare("exec buscar_productos_tratamiento ?,?");
            $q->bindValue(1,$texto,PDO::PARAM_STR);
            $q->bindValue(2,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_veterinarios(){
            $q=$this->db()->prepare("exec buscar_veterinarios");
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        /* ---------------- escribir ---------------- */

        public function guardar($usuario,$codigo_internacion,$codmasc,$codigo_atencion,$fecha_ingreso,
                               $codigo_veterinario,$jaula,$motivo,$diagnostico,$peso_ingreso,$observacion){
            $q=$this->db()->prepare("exec GuardarInternacion ?,?,?,?,?,?,?,?,?,?,?");
            $q->bindValue(1, $usuario, PDO::PARAM_INT);
            $q->bindValue(2, $codigo_internacion, $codigo_internacion === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(3, $codmasc,            $codmasc            === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(4, $codigo_atencion,    $codigo_atencion    === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(5, $fecha_ingreso,      $fecha_ingreso      === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(6, $codigo_veterinario, $codigo_veterinario === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(7, $jaula,              $jaula              === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(8, $motivo,             $motivo             === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(9, $diagnostico,        $diagnostico        === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            /* Los decimales van como texto: asi el separador regional de la
               conexion no cambia el numero. */
            $q->bindValue(10,$peso_ingreso === null ? null : (string)$peso_ingreso,
                              $peso_ingreso === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(11,$observacion,        $observacion        === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->una($q->fetch(PDO::FETCH_ASSOC));
        }

        public function dar_alta($usuario,$codigo_internacion,$estado,$fecha_egreso,$peso_egreso,$indicaciones){
            $q=$this->db()->prepare("exec DarAltaInternacion ?,?,?,?,?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_internacion,PDO::PARAM_INT);
            $q->bindValue(3,$estado, $estado === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(4,$fecha_egreso, $fecha_egreso === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(5,$peso_egreso === null ? null : (string)$peso_egreso,
                            $peso_egreso === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(6,$indicaciones, $indicaciones === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->una($q->fetch(PDO::FETCH_ASSOC));
        }

        /* Devuelve la fila del procedimiento, no un true a secas: trae
           "desmarcada", que dice si la anulacion le saco a la mascota la
           marca de fallecida. Es un cambio en la ficha del animal, no en la
           internacion, y la pantalla tiene que poder avisarlo. */
        public function anular($usuario,$codigo_internacion,$motivo){
            $q=$this->db()->prepare("exec AnularInternacion @UsuarioID=?, @codigo_internacion=?, @motivo=?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_internacion,PDO::PARAM_INT);
            $q->bindValue(3,$motivo, $motivo === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            $fila = $q->fetch(PDO::FETCH_ASSOC);
            return is_array($fila) ? $fila : array();
        }

        public function guardar_control($usuario,$codigo_internacion,$fecha_hora,$temperatura,$peso,
                                       $fc,$fr,$come,$animo,$notas,$codigo_veterinario){
            $q=$this->db()->prepare("exec RegistrarEvolucion ?,?,?,?,?,?,?,?,?,?,?");
            $q->bindValue(1, $usuario,PDO::PARAM_INT);
            $q->bindValue(2, $codigo_internacion,PDO::PARAM_INT);
            $q->bindValue(3, $fecha_hora, $fecha_hora === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(4, $temperatura === null ? null : (string)$temperatura,
                             $temperatura === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(5, $peso === null ? null : (string)$peso,
                             $peso === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(6, $fc, $fc === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(7, $fr, $fr === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(8, $come,  $come  === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(9, $animo, $animo === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(10,$notas, $notas === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(11,$codigo_veterinario, $codigo_veterinario === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->execute();
            return $this->una($q->fetch(PDO::FETCH_ASSOC));
        }

        public function anular_control($usuario,$codigo_evolucion){
            $q=$this->db()->prepare("exec AnularEvolucion ?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_evolucion,PDO::PARAM_INT);
            $q->execute();
            return true;
        }

        public function guardar_tratamiento($usuario,$codigo_internacion,$descripcion,$fecha_hora,
                                           $codigo_producto,$codigo_almacen,$cantidad,$dosis,$via,
                                           $facturable,$precio,$codigo_veterinario,$observacion){
            $q=$this->db()->prepare("exec RegistrarTratamientoInternacion ?,?,?,?,?,?,?,?,?,?,?,?,?");
            $q->bindValue(1, $usuario,PDO::PARAM_INT);
            $q->bindValue(2, $codigo_internacion,PDO::PARAM_INT);
            $q->bindValue(3, $descripcion,PDO::PARAM_STR);
            $q->bindValue(4, $fecha_hora, $fecha_hora === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(5, $codigo_producto, $codigo_producto === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(6, $codigo_almacen,  $codigo_almacen  === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(7, $cantidad === null ? null : (string)$cantidad,
                             $cantidad === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(8, $dosis, $dosis === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(9, $via,   $via   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(10,$facturable ? 1 : 0, PDO::PARAM_INT);
            $q->bindValue(11,$precio === null ? null : (string)$precio,
                             $precio === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(12,$codigo_veterinario, $codigo_veterinario === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(13,$observacion, $observacion === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->una($q->fetch(PDO::FETCH_ASSOC));
        }

        public function anular_tratamiento($usuario,$codigo_tratamiento){
            $q=$this->db()->prepare("exec AnularTratamientoInternacion ?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_tratamiento,PDO::PARAM_INT);
            $q->execute();
            return true;
        }
    }
?>
