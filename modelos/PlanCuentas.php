<?php
    /* =====================================================================
       PLAN DE CUENTAS - dbo.Plan_Cuentas

       El arbol de cuentas contra el que se imputan los asientos. Es el
       cimiento del modulo de contabilidad: cambiarlo despues de que haya
       asientos obliga a rehacerlos.

       LAS REGLAS NO ESTAN ACA, ESTAN EN LOS PROCEDIMIENTOS. Este archivo
       solo llama. Que una cuenta con subcuentas no pueda ser imputable, que
       el codigo tenga que colgar del padre, que una cuenta con asientos no
       se pueda mover: todo eso lo decide dbo.GuardarCuenta. Si estuviera
       aca, alcanzaria con mandar un POST sin pasar por la pantalla para
       saltearlo.

       TODOS LOS exec VAN CON PARAMETROS CON NOMBRE. Es la regla de la casa
       y tiene una razon fea: una lista posicional se corre en silencio si
       alguien agrega un parametro al procedimiento, y SQL Server avisa con
       un "Error al convertir el tipo de datos nvarchar a int" que no dice
       donde esta el problema.
       ===================================================================== */
    class PlanCuentas extends Conectar{

        private function db(){
            $conectar = parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        private function filas_utf8($filas){
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) {
                    if (is_string($v) && function_exists('mb_check_encoding')
                        && !mb_check_encoding($v, 'UTF-8')) {
                        $filas[$i][$k] = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
                    }
                }
            }
            return $filas;
        }

        /* Un SET NOCOUNT dentro de un procedimiento puede dejar adelante un
           conjunto de resultados vacio; sin avanzar, fetch() revienta con
           "The active result for the query contains no fields" y parece que
           el procedimiento no devolvio nada. */
        private function primer_resultado($query){
            do {
                if ($query->columnCount() > 0) {
                    return $query->fetchAll(PDO::FETCH_ASSOC);
                }
            } while ($query->nextRowset());
            return array();
        }

        /* El arbol entero, ya ordenado por el procedimiento (por "ruta", no
           por codigo: en texto '1.10' cae entre '1.1' y '1.2'). */
        public function get_arbol($incluir_bajas = 'SI'){
            $query = $this->db()->prepare(
                "exec buscar_plan_cuentas @incluir_bajas = :ib");
            $query->bindValue(':ib', $incluir_bajas === 'NO' ? 'NO' : 'SI', PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($this->primer_resultado($query));
        }

        /* Lo que la pantalla propone al elegir un padre. */
        public function siguiente_codigo($codigo_padre){
            $query = $this->db()->prepare(
                "exec siguiente_codigo_cuenta @codigo_padre = :p");
            $query->bindValue(':p', (int)$codigo_padre, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->primer_resultado($query);
            return $filas ? $filas[0] : array("codigo" => null, "error" => "Sin respuesta.");
        }

        /* Codigo vacio o 0 = alta. Con valor = edicion.
           Los THROW del procedimiento suben como PDOException y el
           controlador los muestra tal cual: estan escritos para que los lea
           una persona. */
        public function guardar($codigo_cuenta, $codigo, $nombre, $codigo_padre,
                                $imputable, $naturaleza, $descripcion, $codusu){
            $query = $this->db()->prepare(
                "exec GuardarCuenta @codigo_cuenta = :cc, @codigo = :co, @nombre = :no,
                                    @codigo_padre = :pa, @imputable = :im,
                                    @naturaleza = :na, @descripcion = :de, @codusu = :us");

            if ($codigo_cuenta === null || $codigo_cuenta === '' || (int)$codigo_cuenta === 0) {
                $query->bindValue(':cc', null, PDO::PARAM_NULL);
            } else {
                $query->bindValue(':cc', (int)$codigo_cuenta, PDO::PARAM_INT);
            }

            $query->bindValue(':co', $codigo, PDO::PARAM_STR);
            $query->bindValue(':no', $nombre, PDO::PARAM_STR);

            if ($codigo_padre === null || $codigo_padre === '' || (int)$codigo_padre === 0) {
                $query->bindValue(':pa', null, PDO::PARAM_NULL);
            } else {
                $query->bindValue(':pa', (int)$codigo_padre, PDO::PARAM_INT);
            }

            $query->bindValue(':im', $imputable,  PDO::PARAM_STR);
            $query->bindValue(':na', $naturaleza, PDO::PARAM_STR);
            $query->bindValue(':de', $descripcion === '' ? null : $descripcion);
            $query->bindValue(':us', (int)$codusu, PDO::PARAM_INT);

            $query->execute();
            $filas = $this->primer_resultado($query);
            return $filas ? $filas[0] : array();
        }

        public function dar_de_baja($codigo_cuenta, $codusu){
            $query = $this->db()->prepare(
                "exec BajaCuenta @codigo_cuenta = :c, @codusu = :u");
            $query->bindValue(':c', (int)$codigo_cuenta, PDO::PARAM_INT);
            $query->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->primer_resultado($query);
            return $filas ? (int)$filas[0]["filas"] : 0;
        }

        public function reactivar($codigo_cuenta, $codusu){
            $query = $this->db()->prepare(
                "exec ReactivarCuenta @codigo_cuenta = :c, @codusu = :u");
            $query->bindValue(':c', (int)$codigo_cuenta, PDO::PARAM_INT);
            $query->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->primer_resultado($query);
            return $filas ? (int)$filas[0]["filas"] : 0;
        }
    }
?>
