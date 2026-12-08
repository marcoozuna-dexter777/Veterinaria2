<?php
    /* =====================================================================
       MASCOTAS - los pacientes de la veterinaria

       Las reglas -la raza tiene que ser de la especie elegida, microchip
       unico, no dar de baja una mascota con citas- estan en los
       procedimientos de conexion/clientes_mascotas.sql.

       OJO con la diferencia entre dos cosas que se parecen:
         - FALLECIDA es un hecho del animal: se sigue viendo, con su fecha.
         - BAJA es para una carga equivocada: desaparece de la grilla.
       Son columnas distintas y el procedimiento no las mezcla.
       ===================================================================== */
    class Mascotas extends Conectar{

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

        public function get_listado(){
            $query=$this->db()->prepare("exec listar 'MASCOTAS'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        public function get_x_id($codmasc){
            $query=$this->db()->prepare("exec buscar_mascota ?");
            $query->bindValue(1,$codmasc,PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $filas ? $filas[0] : null;
        }

        public function guardar($UsuarioID,$codmasc,$codclie,$nommasc,$codigo_especie,$codigo_raza,
                                $sexo,$castrado,$color,$peso_actual,$microchip,$FechaNacimiento,
                                $fallecida,$fecha_fallecimiento,$observacion){
            $query=$this->db()->prepare("exec GuardarMascota ?,?,?,?,?,?,?,?,?,?,?,?,?,?,?");
            $query->bindValue(1, $UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2, $codmasc, $codmasc === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3, $codclie, PDO::PARAM_INT);
            $query->bindValue(4, $nommasc, PDO::PARAM_STR);
            $query->bindValue(5, $codigo_especie, PDO::PARAM_INT);
            $query->bindValue(6, $codigo_raza, $codigo_raza === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(7, $sexo      === '' ? null : $sexo);
            $query->bindValue(8, $castrado ? 1 : 0, PDO::PARAM_INT);
            $query->bindValue(9, $color     === '' ? null : $color);
            /* El peso va como texto: con PARAM_STR el driver manda el punto
               decimal tal cual. Casteado a float, la configuracion regional
               puede meterle una coma y SQL Server lo rechaza. */
            $query->bindValue(10,$peso_actual === null ? null : (string)$peso_actual);
            $query->bindValue(11,$microchip === '' ? null : $microchip);
            $query->bindValue(12,$FechaNacimiento === '' ? null : $FechaNacimiento);
            $query->bindValue(13,$fallecida ? 1 : 0, PDO::PARAM_INT);
            $query->bindValue(14,$fecha_fallecimiento === '' ? null : $fecha_fallecimiento);
            $query->bindValue(15,$observacion === '' ? null : $observacion);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function eliminar($UsuarioID,$codmasc){
            $query=$this->db()->prepare("exec EliminarMascota ?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codmasc,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Las razas de una especie: llena el segundo combo cuando se elige
           la primera. Sin especie, devuelve todas. */
        public function get_razas($codigo_especie){
            $query=$this->db()->prepare("exec buscar_razas ?");
            $query->bindValue(1,$codigo_especie,
                              $codigo_especie === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Alta rapida de una raza desde el propio formulario: si el animal
           que esta en el mostrador es de una raza que no esta en la lista,
           obligar a ir a otra pantalla es perder al cliente. */
        public function guardar_raza($UsuarioID,$codigo_especie,$nombre_raza){
            $sql = "IF NOT EXISTS (SELECT 1 FROM dbo.Razas
                                   WHERE codigo_especie = ? AND nombre_raza = ?)
                        INSERT INTO dbo.Razas (codigo_especie, nombre_raza, codusu)
                        VALUES (?, ?, ?);
                    SELECT codigo_raza, nombre_raza FROM dbo.Razas
                    WHERE codigo_especie = ? AND nombre_raza = ?;";
            $query=$this->db()->prepare($sql);
            $query->bindValue(1,$codigo_especie,PDO::PARAM_INT);
            $query->bindValue(2,$nombre_raza,PDO::PARAM_STR);
            $query->bindValue(3,$codigo_especie,PDO::PARAM_INT);
            $query->bindValue(4,$nombre_raza,PDO::PARAM_STR);
            $query->bindValue(5,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(6,$codigo_especie,PDO::PARAM_INT);
            $query->bindValue(7,$nombre_raza,PDO::PARAM_STR);
            $query->execute();

            /* El INSERT condicional no devuelve filas: hay que avanzar hasta
               el SELECT. nextRowset() sobre el ultimo conjunto devuelve
               false, por eso el while corta solo. */
            do {
                $filas = $query->fetchAll(PDO::FETCH_ASSOC);
                if ($filas) { return $this->filas_utf8($filas)[0]; }
            } while ($query->nextRowset());

            return null;
        }
    }
?>
