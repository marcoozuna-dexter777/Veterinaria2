<?php
    /* =====================================================================
       ROLES

       Un rol es un juego de permisos. Los usuarios tienen uno o varios.

       Las reglas -nombre unico entre los vivos, no dar de baja un rol que
       todavia usa alguien, no renombrar ni dar de baja Administrador- estan
       en los procedimientos de conexion/mantenimiento.sql.
       ===================================================================== */
    class Rol extends Conectar{

        private function db(){
            $conectar = parent::Conexion();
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

        /* FETCH_NUM: el controlador arma las filas por posicion. */
        public function get_roles(){
            $query = $this->db()->prepare("exec listar 'ROLES'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Trae tambien cuantos usuarios tienen el rol, para que la pantalla
           pueda avisar antes de intentar darlo de baja en vez de dejar que
           falle el procedimiento. */
        public function get_rol_x_id($codrol){
            $query = $this->db()->prepare("exec buscar_rol ?");
            $query->bindValue(1, $codrol, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $filas ? $filas[0] : null;
        }

        public function guardar($UsuarioID, $codrol, $nomrol, $descripcion, $codesta){
            $query = $this->db()->prepare("exec GuardarActualizarRoles ?,?,?,?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codrol, $codrol === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3, $nomrol, PDO::PARAM_STR);
            $query->bindValue(4, ($descripcion === null || $descripcion === '') ? null : $descripcion);
            $query->bindValue(5, $codesta, $codesta === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Baja LOGICA. Antes hacia DELETE y no tocaba UsuariosRoles: con las
           cinco claves foraneas que dependen de Roles, fallaba siempre que el
           rol estuviera en uso, y la pantalla no mostraba el error. */
        public function eliminar($UsuarioID, $codrol){
            $query = $this->db()->prepare("exec EliminarRol ?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codrol, PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Activo (6) e Inactivo (7), para el combo. La tabla estados es un
           cajon de sastre: 40 filas con 'Enviado', 'Entregado', 'En Progreso'
           y otras que vienen de pedidos y tareas y no significan nada aca. De
           ahi que el rol Administrador figure hoy como 'Procesando'.

           Se filtra por CODIGO y no por nombre porque los nombres estan
           repetidos: hay dos filas 'Inactivo', la 7 y la 17. Filtrando por
           nombre el combo mostraba la misma palabra dos veces y no habia
           forma de saber cual elegir. */
        public function get_estados(){
            $query = $this->db()->prepare(
                "SELECT codesta, nomesta FROM dbo.estados
                 WHERE codesta IN (6, 7)
                 ORDER BY codesta");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
