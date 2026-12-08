<?php
    /* =====================================================================
       VISTAS GUARDADAS DE FILTROS

       Juegos de filtros con nombre, por usuario y por pantalla. El porque y
       como estan armadas las tablas esta en conexion/vistas_grilla.sql.

       UNA COSA IMPORTANTE SOBRE $codusu
       ---------------------------------
       Todos los metodos lo reciben, y en los procedimientos NO es
       decorativo: forma parte del WHERE. Sin el, mandando un codvista
       cualquiera se podria aplicar -y de paso leer- la vista de otro
       usuario, que es informacion sobre que mira y como trabaja.

       El controlador lo saca de $_SESSION, nunca del POST.
       ===================================================================== */
    class VistasGrilla extends Conectar{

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
                        $filas[$i][$k] = mb_convert_encoding($v, 'UTF-8', 'Windows-1252, ISO-8859-1');
                    }
                }
            }
            return $filas;
        }

        public function listar($codusu, $nomtab){
            $query = $this->db()->prepare(
                "exec ListarVistasGrilla @codusu = ?, @nomtab = ?");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->bindValue(2, $nomtab, PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function guardar($codusu, $nomtab, $nombre, $predeterminada){
            $query = $this->db()->prepare(
                "exec GuardarVistaGrilla @codusu = ?, @nomtab = ?, @nombre = ?, @predeterminada = ?");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->bindValue(2, $nomtab, PDO::PARAM_STR);
            $query->bindValue(3, $nombre, PDO::PARAM_STR);
            $query->bindValue(4, $predeterminada ? 1 : 0, PDO::PARAM_INT);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }

        public function aplicar($codusu, $codvista){
            $query = $this->db()->prepare(
                "exec AplicarVistaGrilla @codusu = ?, @codvista = ?");
            $query->bindValue(1, $codusu,   PDO::PARAM_INT);
            $query->bindValue(2, $codvista, PDO::PARAM_INT);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }

        /* La que corre al entrar a cada pantalla. Devuelve cambio = 0 y no
           hace nada si el usuario no tiene predeterminada ahi. */
        public function aplicar_predeterminada($codusu, $nomtab){
            $query = $this->db()->prepare(
                "exec AplicarVistaPredeterminada @codusu = ?, @nomtab = ?");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->bindValue(2, $nomtab, PDO::PARAM_STR);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? array("cambio" => 0) : $f;
        }

        public function marcar_predeterminada($codusu, $codvista, $valor){
            $query = $this->db()->prepare(
                "exec MarcarVistaPredeterminada @codusu = ?, @codvista = ?, @valor = ?");
            $query->bindValue(1, $codusu,   PDO::PARAM_INT);
            $query->bindValue(2, $codvista, PDO::PARAM_INT);
            $query->bindValue(3, $valor ? 1 : 0, PDO::PARAM_INT);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }

        public function borrar($codusu, $codvista){
            $query = $this->db()->prepare(
                "exec BorrarVistaGrilla @codusu = ?, @codvista = ?");
            $query->bindValue(1, $codusu,   PDO::PARAM_INT);
            $query->bindValue(2, $codvista, PDO::PARAM_INT);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }
    }
?>
