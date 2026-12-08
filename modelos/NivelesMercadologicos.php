<?php
    /* =====================================================================
       NIVELES MERCADOLOGICOS - familia, categoria, conjunto, grupo y sub

       Cinco tablas encadenadas que clasifican los productos:

           familia -> categoria -> conjunto -> grupo -> sub

       Hasta ahora no tenian pantalla. Se veian como un arbol adentro del
       formulario de Productos y se cargaban entrando a la base.

       SE LLAMA NivelesMercadologicos Y NO Niveles A PROPOSITO: ya existe
       modelos/Niveles.php, que es el de los Niveles de Aprobacion del
       circuito de compras. Son dos cosas distintas que se llaman parecido.

       TODA LA LOGICA ESTA EN LOS PROCEDIMIENTOS, no aca. Que una categoria
       no pueda quedar sin familia, que no se repitan nombres entre hermanos
       y que no se de de baja algo con hijos vivos son reglas del negocio:
       puestas en PHP, un INSERT directo por SQL las saltea. Estan en
       conexion/niveles_mercadologicos.sql.
       ===================================================================== */
    class NivelesMercadologicos extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* Los nombres vienen de SQL Server en Windows-1252 y la pagina es
           UTF-8. Sin esto, "Analgésicos" llega como "Analg?sicos". */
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

        /* El arbol entero en una lista plana.

           @solo_activos = 0 para la pantalla de mantenimiento: lo que se
           anula se tiene que poder ver, y reactivar. Los combos piden 1. */
        public function get_arbol($solo_activos = 0){
            $query=$this->db()->prepare("{CALL dbo.buscar_niveles(?)}");
            $query->bindValue(1,(int)$solo_activos,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_uno($nivel,$codigo){
            $query=$this->db()->prepare("{CALL dbo.buscar_nivel(?,?)}");
            $query->bindValue(1,(int)$nivel,PDO::PARAM_INT);
            $query->bindValue(2,(int)$codigo,PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return count($filas) ? $filas[0] : null;
        }

        /* Codigo vacio = alta. Con valor = edicion.

           El procedimiento devuelve el nivel y el codigo resultante; con el
           alta, la pantalla pasa a estar editando ESE registro y deja de
           pisar al anterior. */
        public function guardar($nivel,$codigo,$nombre,$codigo_padre,$codesta,$codusu){
            $query=$this->db()->prepare(
                "{CALL dbo.GuardarNivel(?,?,?,?,?,?)}");
            $query->bindValue(1,(int)$nivel,PDO::PARAM_INT);
            $query->bindValue(2,($codigo === null || $codigo === '' || (int)$codigo === 0)
                                ? null : (int)$codigo, PDO::PARAM_INT);
            $query->bindValue(3,$nombre,PDO::PARAM_STR);
            $query->bindValue(4,($codigo_padre === null || $codigo_padre === '')
                                ? null : (int)$codigo_padre, PDO::PARAM_INT);
            $query->bindValue(5,($codesta === null || $codesta === '')
                                ? null : (int)$codesta, PDO::PARAM_INT);
            $query->bindValue(6,(int)$codusu,PDO::PARAM_INT);
            $query->execute();
            $fila = $query->fetch(PDO::FETCH_ASSOC);
            return $fila ? $fila : array();
        }

        /* NO es un DELETE. Un nivel con productos colgando no se puede
           borrar sin dejarlos apuntando a la nada. Se le pone fecha_baja.

           @en_cascada = 0 hace que el procedimiento FALLE si tiene hijos
           vivos, en vez de dejar categorias activas colgando de una familia
           que ya no esta. La pantalla pregunta y recien ahi manda 1. */
        public function dar_de_baja($nivel,$codigo,$codusu,$en_cascada = 0){
            $query=$this->db()->prepare("{CALL dbo.AnularNivel(?,?,?,?)}");
            $query->bindValue(1,(int)$nivel,PDO::PARAM_INT);
            $query->bindValue(2,(int)$codigo,PDO::PARAM_INT);
            $query->bindValue(3,(int)$codusu,PDO::PARAM_INT);
            $query->bindValue(4,(int)$en_cascada,PDO::PARAM_INT);
            $query->execute();
            $fila = $query->fetch(PDO::FETCH_ASSOC);
            return $fila ? $fila : array();
        }

        public function reactivar($nivel,$codigo,$codusu){
            $query=$this->db()->prepare("{CALL dbo.ReactivarNivel(?,?,?)}");
            $query->bindValue(1,(int)$nivel,PDO::PARAM_INT);
            $query->bindValue(2,(int)$codigo,PDO::PARAM_INT);
            $query->bindValue(3,(int)$codusu,PDO::PARAM_INT);
            $query->execute();
            $fila = $query->fetch(PDO::FETCH_ASSOC);
            return $fila ? $fila : array();
        }
    }
?>
