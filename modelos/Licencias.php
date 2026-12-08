<?php
    /* =====================================================================
       LICENCIAS: VACACIONES Y PERMISOS

       estado: SOLICITADA -> APROBADA | RECHAZADA, o ANULADA.

       NO usa el circuito de Aprobaciones de las compras. Ese esta atado a
       origen 'COMPRA' y 'SOLICITUD' y tiene niveles configurables; una
       licencia la aprueba una sola persona y alcanza. Lo que si se copia es
       la regla que lo hace valer: NADIE RESPONDE LO SUYO. Esa la comprueba
       dbo.ResponderLicencia, no esta clase.

       Los dias de vacaciones que le corresponden a cada uno salen de
       dbo.DiasVacacionesPorAntiguedad, que tiene la escala del Codigo
       Laboral paraguayo en un solo lugar.
       ===================================================================== */
    class Licencias extends Conectar{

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

        public function get_licencias(){
            $query = $this->db()->prepare("exec listar 'Licencias'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        public function get_licencia_x_id($codigo){
            $query = $this->db()->prepare("exec buscar_licencia ?");
            $query->bindValue(1, $codigo, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $filas ? $filas[0] : null;
        }

        /* Parametros POR NOMBRE. Ver clinica-pruebas-vacunas-y-turnos.md:
           con argumentos posicionales, un parametro nuevo corre todo lo demas
           de lugar en silencio y la base contesta "Error al convertir
           nvarchar a int" sin decir cual ni donde. */
        public function guardar($UsuarioID, $codigo, $codemp, $tipo, $desde, $hasta, $dias, $motivo){
            $query = $this->db()->prepare(
                "exec GuardarActualizarLicencia @UsuarioID       = :usuario,
                                                @codigo_licencia = :codigo,
                                                @codemp          = :empleado,
                                                @tipo            = :tipo,
                                                @fecha_desde     = :desde,
                                                @fecha_hasta     = :hasta,
                                                @dias_habiles    = :dias,
                                                @motivo          = :motivo");
            $query->bindValue(':usuario',  $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codigo',   $codigo, $codigo === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(':empleado', $codemp, PDO::PARAM_INT);
            $query->bindValue(':tipo',     $tipo,   PDO::PARAM_STR);
            $query->bindValue(':desde',    $desde,  PDO::PARAM_STR);
            $query->bindValue(':hasta',    $hasta,  PDO::PARAM_STR);
            /* NULL y no cero: el procedimiento interpreta el NULL como "calculalo
               vos" y usa dbo.DiasHabiles. Un cero seria "esta licencia dura cero
               dias", que es otra cosa. */
            $query->bindValue(':dias',     $dias,   $dias   === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(':motivo',   $motivo, $motivo === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }

        /* Aprobar o rechazar. Quien responde sale de la SESION, no del
           formulario: si viajara en el POST, cualquiera podria firmar en
           nombre de otro desde el navegador. */
        public function responder($UsuarioID, $codigo, $aprobar, $comentario){
            $query = $this->db()->prepare(
                "exec ResponderLicencia @UsuarioID       = :usuario,
                                        @codigo_licencia = :codigo,
                                        @aprobar         = :aprobar,
                                        @comentario      = :comentario");
            $query->bindValue(':usuario',    $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codigo',     $codigo,    PDO::PARAM_INT);
            $query->bindValue(':aprobar',    $aprobar ? 1 : 0, PDO::PARAM_INT);
            $query->bindValue(':comentario', $comentario, $comentario === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }

        public function eliminar($UsuarioID, $codigo){
            $query = $this->db()->prepare(
                "exec EliminarLicencia @UsuarioID = :usuario, @codigo_licencia = :codigo");
            $query->bindValue(':usuario', $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codigo',  $codigo,    PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* El saldo de vacaciones de todos, para el panel de la pantalla. */
        public function get_saldos($anio = null){
            $query = $this->db()->prepare("exec buscar_saldo_vacaciones ?");
            $query->bindValue(1, $anio, $anio === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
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
