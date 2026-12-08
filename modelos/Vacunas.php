<?php
    /* =====================================================================
       VACUNAS Y DESPARASITACIONES

       Lo aplicado y -sobre todo- LO QUE TOCA. La proxima fecha se calcula
       al aplicar y queda congelada: si manana alguien cambia el intervalo
       del catalogo, las vacunas ya aplicadas conservan la fecha con la que
       se le dijo al dueno que volviera.

       El recordatorio mira solo la ULTIMA aplicacion de cada par (mascota,
       tipo): si a Firulais le dieron la antirrabica en 2025 y en 2026, la
       que manda es la de 2026.
       ===================================================================== */
    class Vacunas extends Conectar{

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

        /* Lo que toca en los proximos @dias, de lo mas atrasado a lo que
           viene. Es la pantalla que genera las llamadas. */
        public function get_pendientes($dias,$codmasc){
            $query=$this->db()->prepare("exec buscar_aplicaciones_pendientes ?,?");
            $query->bindValue(1,$dias,PDO::PARAM_INT);
            $query->bindValue(2,$codmasc, $codmasc === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_tipos(){
            $query=$this->db()->prepare("exec buscar_tipos_aplicacion");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Todo lo que se le aplico a una mascota, LO ANULADO TAMBIEN. El
           recordatorio no sirve para esto: muestra una fila por par
           (mascota, tipo) y justamente la aplicacion cargada por error es la
           que tapa a la verdadera. Esta lista es de donde se elige cual
           anular. */
        public function get_aplicaciones($codmasc){
            $query=$this->db()->prepare("exec buscar_aplicaciones_mascota @codmasc=?");
            $query->bindValue(1,$codmasc,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function guardar($UsuarioID,$codmasc,$tipo,$fecha,$proxima,$vet,
                                $producto,$lote,$observacion){
            /* Por NOMBRE y no por posicion. GuardarAplicacion tiene doce
               parametros y el quinto es @codigo_atencion; mandando nueve en
               orden, la fecha caia en un INT y la base contestaba "Error al
               convertir el tipo de datos nvarchar a int", que no dice nada
               de lo que pasaba. Los que no se mandan se calculan solos:
               @dosis_numero es la que sigue a la ultima del mismo tipo, y
               @proxima_fecha sale de ProximaFechaVacuna cuando la pantalla
               no manda ninguna. */
            $query=$this->db()->prepare(
                "exec GuardarAplicacion @UsuarioID=?, @codmasc=?, @codigo_tipo_vacuna=?,
                                        @fecha=?, @proxima_fecha=?, @codigo_veterinario=?,
                                        @codigo_producto=?, @numero_lote=?, @observacion=?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codmasc,PDO::PARAM_INT);
            $query->bindValue(3,$tipo,PDO::PARAM_INT);
            /* fecha y proxima_fecha son DATE: 'aaaa-mm-dd' esta bien. */
            $query->bindValue(4,$fecha   === '' ? null : $fecha);
            $query->bindValue(5,$proxima === '' ? null : $proxima);
            $query->bindValue(6,$vet,      $vet      === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(7,$producto, $producto === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(8,$lote === '' ? null : $lote);
            $query->bindValue(9,$observacion === '' ? null : $observacion);
            $query->execute();

            $fila = $query->fetch(PDO::FETCH_ASSOC);
            if (!is_array($fila)) { return array(); }
            /* La base devuelve nombre_tipo_vacuna; el controlador y la
               pantalla leen nombre_tipo_aplicacion. La traduccion vive aca,
               en un solo lugar. */
            if (isset($fila['nombre_tipo_vacuna']) && !isset($fila['nombre_tipo_aplicacion'])) {
                $fila['nombre_tipo_aplicacion'] = $fila['nombre_tipo_vacuna'];
            }
            return $this->filas_utf8(array($fila))[0];
        }

        public function anular($UsuarioID,$codigo_aplicacion,$motivo){
            $query=$this->db()->prepare("exec AnularAplicacion ?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_aplicacion,PDO::PARAM_INT);
            $query->bindValue(3,$motivo === '' ? null : $motivo);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function buscar_mascotas($texto){
            $query=$this->db()->prepare("exec buscar_mascotas_texto ?");
            $query->bindValue(1,$texto,PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_veterinarios(){
            $query=$this->db()->prepare("exec buscar_veterinarios");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
