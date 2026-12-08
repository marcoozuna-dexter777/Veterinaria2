<?php
    /* =====================================================================
       CARGOS

       Los puestos que puede ocupar un empleado. La tabla es dbo.cargo
       -SINGULAR Y MINUSCULA-: no existe 'Cargos'. Es la clase de detalle que
       cuesta una tarde si se asume el plural.

       Hasta ahora esta tabla no tenia pantalla: se editaba entrando a la
       base. Eso dejaba el combo del formulario de Empleados a merced de lo
       que alguien hubiera cargado a mano.

       Las reglas -nombre unico entre los vivos, no dar de baja un cargo que
       alguien esta ocupando- estan en los procedimientos de conexion/rrhh.sql,
       no aca.
       ===================================================================== */
    class Cargos extends Conectar{

        private function db(){
            $conectar = parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* La conexion no fija CharacterSet=UTF-8: los textos llegan en
           Windows-1252 y sin convertir un nombre con tilde sale roto. */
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
        public function get_cargos(){
            $query = $this->db()->prepare("exec listar 'cargo'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        public function get_cargo_x_id($codcar){
            $query = $this->db()->prepare("exec buscar_cargo ?");
            $query->bindValue(1, $codcar, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $filas ? $filas[0] : null;
        }

        /* Parametros POR NOMBRE y no por posicion. El motivo esta medido en
           clinica-pruebas-vacunas-y-turnos.md: cuando la firma del
           procedimiento cambia, los argumentos se corren de lugar en silencio
           hasta que uno cae en un parametro de otro tipo, y la base contesta
           "Error al convertir nvarchar a int" sin decir cual ni donde. */
        public function guardar($UsuarioID, $codcar, $nomcar){
            $query = $this->db()->prepare(
                "exec GuardarActualizarCargo @UsuarioID = :usuario,
                                             @codcar    = :codigo,
                                             @nomcar    = :nombre");
            $query->bindValue(':usuario', $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codigo',  $codcar, $codcar === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(':nombre',  $nomcar, PDO::PARAM_STR);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $this->filas_utf8(array($f))[0];
        }

        /* Baja LOGICA: los empleados ya cargados guardan su cargo, y borrarlo
           de verdad dejaria sus fichas apuntando a algo que no existe. */
        public function eliminar($UsuarioID, $codcar){
            $query = $this->db()->prepare(
                "exec EliminarCargo @UsuarioID = :usuario, @codcar = :codigo");
            $query->bindValue(':usuario', $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codigo',  $codcar,    PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Las cabeceras de la grilla, por el MISMO criterio de orden que usa
           el listado. Si los titulos se leyeran con una consulta y las celdas
           con otra, bastaria con que ordenaran distinto para que las columnas
           quedaran corridas respecto de sus encabezados. */
        public function get_cabeceras($nomtab){
            $query = $this->db()->prepare(
                "SELECT c.nomcampver, c.nomcamp1
                 FROM dbo.campos c
                 INNER JOIN dbo.tabla t ON c.codtab = t.codtab
                 WHERE t.nomtab = ? AND c.estado = 'SI'
                 ORDER BY ISNULL(c.orden, c.codcamp), c.codcamp");
            $query->execute(array($nomtab));
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            $solo_titulos = array();
            foreach ($filas as $f) { $solo_titulos[] = $f['nomcampver']; }
            return $solo_titulos;
        }
    }
?>
