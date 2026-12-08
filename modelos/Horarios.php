<?php
    /* =====================================================================
       HORARIOS DE TRABAJO

       Una fila por empleado y dia de la semana. El que trabaja de lunes a
       viernes tiene cinco filas; el que no trabaja un dia simplemente no la
       tiene, que es mas claro que una fila con horas en cero.

       dia_semana: 1 = domingo ... 7 = sabado. Queda escrito en todos lados
       porque es la clase de cosa que uno asume y despues no coincide.

       Las reglas -un solo horario por empleado y dia, el empleado tiene que
       estar vivo- estan en los procedimientos de conexion/rrhh.sql.
       ===================================================================== */
    class Horarios extends Conectar{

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

        /* FETCH_NUM: `listar` arma el SELECT pegando los nomcamp de
           dbo.campos y dos columnas pueden llamarse igual. El controlador
           arma las filas por posicion. */
        public function get_horarios(){
            $query = $this->db()->prepare("exec listar 'Horarios_Empleado'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        public function get_horario_x_id($codigo){
            $query = $this->db()->prepare("exec buscar_horario ?");
            $query->bindValue(1, $codigo, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $filas ? $filas[0] : null;
        }

        /* Parametros POR NOMBRE. El motivo esta medido en
           clinica-pruebas-vacunas-y-turnos.md: cuando la firma cambia, los
           argumentos posicionales se corren en silencio y la base contesta
           "Error al convertir nvarchar a int" sin decir cual ni donde. */
        public function guardar($UsuarioID, $codigo, $codemp, $dia, $desde, $hasta){
            $query = $this->db()->prepare(
                "exec GuardarActualizarHorario @UsuarioID      = :usuario,
                                               @codigo_horario = :codigo,
                                               @codemp         = :empleado,
                                               @dia_semana     = :dia,
                                               @hora_desde     = :desde,
                                               @hora_hasta     = :hasta");
            $query->bindValue(':usuario',  $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codigo',   $codigo, $codigo === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(':empleado', $codemp, PDO::PARAM_INT);
            $query->bindValue(':dia',      $dia,    PDO::PARAM_INT);
            /* Las horas viajan como texto 'HH:MM' y las convierte el
               procedimiento: PDO no tiene un tipo TIME, y mandarlas como
               DateTime las ata a una fecha que no existe. */
            $query->bindValue(':desde',    $desde,  PDO::PARAM_STR);
            $query->bindValue(':hasta',    $hasta,  PDO::PARAM_STR);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }

        public function eliminar($UsuarioID, $codigo){
            $query = $this->db()->prepare(
                "exec EliminarHorario @UsuarioID = :usuario, @codigo_horario = :codigo");
            $query->bindValue(':usuario', $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codigo',  $codigo,    PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Los empleados vivos, para el combo. Se arma el nombre completo aca
           y no en el navegador para que la pantalla no tenga que saber que la
           tabla guarda nombre y apellido por separado. */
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
