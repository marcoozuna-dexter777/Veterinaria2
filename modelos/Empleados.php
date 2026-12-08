<?php
    /* =====================================================================
       EMPLEADOS

       Las personas que trabajan en la veterinaria. Cada usuario del sistema
       se engancha a un empleado: dbo.Usuarios.codemp apunta aca, y de ahi
       salen el nombre y el apellido que se ven arriba a la derecha una vez
       adentro.

       Las reglas -cedula unica entre los vivos, nombre y apellido
       obligatorios, no dar de baja a alguien que todavia tiene usuarios
       activos- estan en los procedimientos de conexion/empleados.sql, no
       aca.
       ===================================================================== */
    class Empleados extends Conectar{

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

        /* FETCH_NUM y no FETCH_ASSOC: `listar` arma el SELECT pegando los
           nomcamp de dbo.campos, y dos columnas pueden llamarse igual. El
           controlador arma las filas por posicion. */
        public function get_empleados(){
            $query = $this->db()->prepare("exec listar 'EMPLEADOS'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        public function get_empleado_x_id($codemp){
            $query = $this->db()->prepare("exec buscar_empleado ?");
            $query->bindValue(1, $codemp, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $filas ? $filas[0] : null;
        }

        /* Los datos del legajo -ingreso, egreso, contrato, matricula, mail y
           contacto de emergencia- llegan en $legajo, un arreglo asociativo.
           Van juntos y no como seis parametros sueltos porque ya son
           dieciseis argumentos: una lista de ese largo se llama mal una vez
           y el error no se ve.

           Los parametros van CON NOMBRE (@nomemp = ?) y no por posicion.
           Esto es por lo que nos paso en Clinica: con parametros por
           posicion, agregar uno en el medio corre a todos los que siguen en
           silencio, y el motor recien se queja cuando alguno cae en un tipo
           distinto -"Error al convertir nvarchar a int"- sin decir cual. Con
           nombre, cada valor llega donde dice que va. */
        public function guardar($UsuarioID, $codemp, $nomemp, $apeemp, $cedulaemp,
                                $codciu, $codcar, $telemp, $activo, $legajo = array()){

            $sql = "exec GuardarActualizarEmpleado
                        @UsuarioID             = ?,
                        @codemp                = ?,
                        @nomemp                = ?,
                        @apeemp                = ?,
                        @cedulaemp             = ?,
                        @codciu                = ?,
                        @codcar                = ?,
                        @telemp                = ?,
                        @activo                = ?,
                        @fecha_ingreso         = ?,
                        @fecha_egreso          = ?,
                        @tipo_contrato         = ?,
                        @matricula_profesional = ?,
                        @email                 = ?,
                        @emergencia_nombre     = ?,
                        @emergencia_telefono   = ?";

            $query = $this->db()->prepare($sql);
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codemp,    $codemp    === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3, $nomemp,    PDO::PARAM_STR);
            $query->bindValue(4, $apeemp,    PDO::PARAM_STR);
            $query->bindValue(5, $cedulaemp, $cedulaemp === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(6, $codciu,    $codciu    === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(7, $codcar,    $codcar    === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(8, $telemp,    $telemp    === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->bindValue(9, $activo ? 1 : 0, PDO::PARAM_INT);

            /* El orden de este arreglo es el orden de los ? de arriba. */
            $campos = array('fecha_ingreso', 'fecha_egreso', 'tipo_contrato',
                            'matricula_profesional', 'email',
                            'emergencia_nombre', 'emergencia_telefono');

            $posicion = 10;
            foreach ($campos as $campo) {
                $valor = isset($legajo[$campo]) && $legajo[$campo] !== '' ? $legajo[$campo] : null;
                $query->bindValue($posicion, $valor,
                                  $valor === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
                $posicion++;
            }

            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $this->filas_utf8(array($f))[0];
        }

        /* Baja LOGICA. dbo.Usuarios.codemp apunta aca con NO_ACTION: un
           DELETE sobre un empleado con usuarios falla, y aunque no los
           tuviera, borrarlo dejaria sin nombre a los registros viejos. */
        public function eliminar($UsuarioID, $codemp){
            $query = $this->db()->prepare("exec EliminarEmpleado ?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codemp,    PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function reactivar($UsuarioID, $codemp){
            $query = $this->db()->prepare("exec ReactivarEmpleado ?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codemp,    PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Los cargos VIVOS, para el combo. dbo.cargo -singular, minuscula- es
           el nombre real de la tabla; no hay 'Cargos'.

           El WHERE es del 2026-12-07, y su ausencia NO era un olvido:
           dbo.cargo no tenia columna fecha_baja, asi que no habia por donde
           filtrar. La agrega conexion/rrhh.sql junto con la pantalla de
           Cargos. Sin esta linea, un cargo dado de baja seguia ofreciendose
           al crear un empleado, que es justo lo que la baja quiso evitar. */
        public function get_cargos(){
            $query = $this->db()->prepare(
                "SELECT codcar, nomcar FROM dbo.cargo
                 WHERE fecha_baja IS NULL
                 ORDER BY nomcar");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Las ciudades vivas, para el combo. */
        public function get_ciudades(){
            $query = $this->db()->prepare(
                "SELECT codciu, nomciu FROM dbo.ciudad
                 WHERE fecha_baja IS NULL
                 ORDER BY nomciu");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Las cabeceras de la grilla. */
        public function get_cabeceras($nomtab){
            $query = $this->db()->prepare(
                "SELECT c.nomcampver, c.nomcamp1
                 FROM dbo.campos c
                 INNER JOIN dbo.tabla t ON c.codtab = t.codtab
                 WHERE t.nomtab = ? AND c.estado = 'SI'
                 ORDER BY ISNULL(c.orden, c.codcamp), c.codcamp");
            $query->execute(array($nomtab));
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
