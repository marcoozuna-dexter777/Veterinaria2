<?php
    /* =====================================================================
       ASISTENCIA

       Una fila por empleado y dia: la entrada y la salida.

       hora_salida queda en NULL mientras la persona esta adentro. Asi "entro
       y todavia no salio" y "no vino" son estados distintos, que es justo lo
       que se quiere saber a las seis de la tarde.

       Las horas trabajadas NO se guardan: las calcula dbo.HorasTrabajadas.
       Un total guardado se desincroniza el dia que alguien corrige la hora de
       entrada y se olvida del total.

       Las reglas -una sola marcacion por empleado y dia, nada con fecha
       futura, no hay salida sin entrada- estan en conexion/rrhh.sql.
       ===================================================================== */
    class Asistencias extends Conectar{

        private function db(){
            $conectar = parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* La conexion no fija CharacterSet=UTF-8: los textos llegan en
           Windows-1252 y sin convertir un apellido con tilde sale roto. */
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

        public function get_asistencias(){
            $query = $this->db()->prepare("exec listar 'Asistencias'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        public function get_asistencia_x_id($codigo){
            $query = $this->db()->prepare("exec buscar_asistencia ?");
            $query->bindValue(1, $codigo, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $filas ? $filas[0] : null;
        }

        /* Parametros POR NOMBRE. Ver clinica-pruebas-vacunas-y-turnos.md:
           con argumentos posicionales, un parametro nuevo corre todo lo demas
           de lugar en silencio. */
        public function guardar($UsuarioID, $codigo, $codemp, $fecha, $entrada, $salida, $observacion){
            $query = $this->db()->prepare(
                "exec GuardarActualizarAsistencia @UsuarioID         = :usuario,
                                                  @codigo_asistencia = :codigo,
                                                  @codemp            = :empleado,
                                                  @fecha             = :fecha,
                                                  @hora_entrada      = :entrada,
                                                  @hora_salida       = :salida,
                                                  @observacion       = :obs");
            $query->bindValue(':usuario',  $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codigo',   $codigo, $codigo === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(':empleado', $codemp, PDO::PARAM_INT);
            $query->bindValue(':fecha',    $fecha,  PDO::PARAM_STR);
            /* Las horas viajan como texto 'HH:MM': PDO no tiene tipo TIME, y
               mandarlas como DateTime las ata a una fecha que no existe. El
               vacio va como NULL de verdad, no como cadena vacia, para que
               "no marco salida" se distinga de "marco a las 00:00". */
            $query->bindValue(':entrada',  $entrada, $entrada === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->bindValue(':salida',   $salida,  $salida  === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->bindValue(':obs',      $observacion, $observacion === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }

        public function eliminar($UsuarioID, $codigo){
            $query = $this->db()->prepare(
                "exec EliminarAsistencia @UsuarioID = :usuario, @codigo_asistencia = :codigo");
            $query->bindValue(':usuario', $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codigo',  $codigo,    PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function get_empleados(){
            $query = $this->db()->prepare(
                "SELECT codemp, nombre = nomemp + ' ' + ISNULL(apeemp, '')
                 FROM dbo.Empleados
                 WHERE fecha_baja IS NULL
                 ORDER BY nomemp, apeemp");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_cabeceras($nomtab){
            $query = $this->db()->prepare(
                "SELECT c.nomcampver
                 FROM dbo.campos c
                 INNER JOIN dbo.tabla t ON c.codtab = t.codtab
                 WHERE t.nomtab = ? AND c.estado = 'SI'
                 ORDER BY ISNULL(c.orden, c.codcamp), c.codcamp");
            $query->execute(array($nomtab));
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            $titulos = array();
            foreach ($filas as $f) { $titulos[] = $f['nomcampver']; }
            return $titulos;
        }
    }
?>
