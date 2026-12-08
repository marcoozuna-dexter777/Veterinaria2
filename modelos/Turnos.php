<?php
    /* =====================================================================
       AGENDA DE TURNOS

       Quien viene, cuando y con que veterinario. El estado es el ciclo de
       vida de la cita: PENDIENTE -> CONFIRMADO -> ATENDIDO, o AUSENTE /
       CANCELADO.

       'ATENDIDO' NO se pone a mano: lo pone GuardarAtencion cuando la
       consulta se guarda desde el turno. Asi el estado de la agenda no
       puede mentir sobre si hubo consulta.

       dbo.GuardarTurno rechaza dos turnos superpuestos del mismo
       veterinario, y lo avisa con el turno que estorba en vez de dejar que
       alguien se entere en la sala de espera.
       ===================================================================== */
    class Turnos extends Conectar{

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

        public function get_turnos($desde,$hasta,$vet,$estado){
            /* buscar_turnos filtra por fechas y veterinario; el estado no es
               parametro suyo. Mandandole cuatro argumentos contestaba "tiene
               demasiados argumentos" y la agenda quedaba en "No se pudo leer
               la agenda" SIEMPRE, con filtro o sin filtro. El estado se
               filtra aca: el procedimiento ya devuelve la columna, son unas
               pocas filas -lo que hay en pantalla, un dia o una semana- y no
               hay que tocar la base por un filtro de la vista. */
            $query=$this->db()->prepare("exec buscar_turnos ?,?,?");
            /* desde y hasta son DATE: 'aaaa-mm-dd' esta bien. */
            $query->bindValue(1,$desde === '' ? null : $desde);
            $query->bindValue(2,$hasta === '' ? null : $hasta);
            $query->bindValue(3,$vet, $vet === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            $filas = $query->fetchAll(PDO::FETCH_ASSOC);

            if ($estado !== '' && $estado !== null) {
                $buscado = strtoupper(trim($estado));
                $filtradas = array();
                foreach ($filas as $f) {
                    if (isset($f['estado']) && strtoupper(trim($f['estado'])) === $buscado) {
                        $filtradas[] = $f;
                    }
                }
                $filas = $filtradas;
            }

            /* La grilla lee t.dia y t.hora -el separador por dia y la hora
               grande de la izquierda- y la base devuelve un solo
               fecha_hora. Sin esto la columna de la hora salia vacia y el
               separador decia "—" en vez de la fecha. Se parte el texto tal
               como viene, sin construir un Date: una hora que pase por la
               zona horaria se corre de dia. */
            foreach ($filas as $i => $f) {
                if (!isset($f['fecha_hora']) || $f['fecha_hora'] === null) { continue; }
                $v = (string)$f['fecha_hora'];
                if (!isset($f['dia']))  { $filas[$i]['dia']  = substr($v, 0, 10); }
                if (!isset($f['hora'])) { $filas[$i]['hora'] = substr($v, 11, 5); }
            }
            return $this->filas_utf8($filas);
        }

        public function guardar($UsuarioID,$codigo_turno,$fecha_hora,$duracion,$codclie,$codmasc,
                                $vet,$motivo,$estado,$observacion){
            /* Por NOMBRE y no por posicion. GuardarTurno tiene diez
               parametros y el octavo es @codigo_tipo_atencion; mandando
               diez en orden, el motivo caia en ese INT y la base contestaba
               "Error al convertir el tipo de datos nvarchar a int", que no
               dice nada de lo que pasaba. Por eso no se podia agendar
               ningun turno.

               GuardarTurno NO tiene parametro de estado: el turno nace
               PENDIENTE y una edicion no lo mueve. El estado se cambia con
               CambiarEstadoTurno, abajo. */
            $query=$this->db()->prepare(
                "exec GuardarTurno @UsuarioID=?, @codigo_turno=?, @fecha_hora=?,
                                   @duracion_minutos=?, @codclie=?, @codmasc=?,
                                   @codigo_veterinario=?, @motivo=?, @observacion=?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_turno, $codigo_turno === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            /* Turnos.fecha_hora es DATETIME: ISO 8601 CON LA T. Ver
               claude/fechas-datetime-sqlserver.md. */
            $query->bindValue(3,$fecha_hora,PDO::PARAM_STR);
            $query->bindValue(4,$duracion,PDO::PARAM_INT);
            $query->bindValue(5,$codclie, $codclie === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(6,$codmasc, $codmasc === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(7,$vet,     $vet     === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(8,$motivo === '' ? null : $motivo);
            $query->bindValue(9,$observacion === '' ? null : $observacion);
            $query->execute();
            $fila = $query->fetch(PDO::FETCH_ASSOC);
            if (!is_array($fila)) { return array(); }

            /* El estado que eligio la pantalla, en un segundo paso. Se pide
               solo si es distinto del que quedo, asi un turno que ya estaba
               CONFIRMADO no genera una escritura al vacio. 'ATENDIDO' no
               llega hasta aca: el controlador no lo acepta, lo pone
               GuardarAtencion cuando la consulta se guarda desde el turno. */
            if ($estado !== '' && $estado !== null && isset($fila['codigo_turno'])
                && (!isset($fila['estado']) || $fila['estado'] !== $estado)) {
                $this->cambiar_estado($UsuarioID, (int)$fila['codigo_turno'], $estado);
                $fila['estado'] = $estado;
            }
            return $fila;
        }

        public function cambiar_estado($UsuarioID,$codigo_turno,$estado){
            $query=$this->db()->prepare("exec CambiarEstadoTurno ?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_turno,PDO::PARAM_INT);
            $query->bindValue(3,$estado,PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function eliminar($UsuarioID,$codigo_turno){
            $query=$this->db()->prepare("exec EliminarTurno ?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_turno,PDO::PARAM_INT);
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
