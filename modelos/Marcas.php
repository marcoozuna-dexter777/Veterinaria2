<?php
    class Marcas extends Conectar{

        /* Los textos llegan de SQL Server en Windows-1252 y la pagina es
           UTF-8. Sin convertir, una marca con tilde sale con el caracter de
           reemplazo. Mismo helper que en modelos/Compras.php. */
        private function a_utf8($v){
            if (!is_string($v)) { return $v; }
            if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
            return $v;
        }

        /* Titulos de la grilla.

           Era la MISMA consulta a dbo.campos escrita a mano en los doce
           modelos. Ahora la hace buscar_cabeceras y aca solo se la llama.

           El ORDER BY vive dentro del procedimiento, igual que en listar: si
           las dos consultas no ordenan por lo mismo, los titulos salen en un
           orden y las celdas en otro. Eso es lo que pasaba en Ciudad.

           a_utf8 sobre cada titulo no es decorativo: vienen en Windows-1252 y
           la pagina es UTF-8. Sin convertir, "CODIGO" con tilde llega roto al
           DOM... y el filtro le manda al procedimiento el texto de la cabecera
           TAL COMO ESTA EN EL DOM, asi que nunca coincide con
           campos.nomcampver y el filtro devuelve cero filas sin dar error. */
        public function get_cabeceras($nombre_tabla){
            $conectar=parent::Conexion();
            $sql="exec buscar_cabeceras ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$nombre_tabla);
            $query->execute();

            $salida=array();
            foreach ($query->fetchAll(PDO::FETCH_ASSOC) as $fila) {
                $salida[] = $this->a_utf8($fila["nomcampver"]);
            }
            return $salida;
        }

          public function get_marca(){
            $conectar=parent::Conexion();
            $sql="exec listar 'marca'";
            $query=$conectar->prepare($sql);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
             }

        public function eliminar_marca($UsuarioID,$codigo_marca)
          {
            $conectar=parent::Conexion();

            /* Why: sin ERRMODE_EXCEPTION, un error del procedimiento -por
               ejemplo una marca en uso por algun producto- se tragaba en
               silencio: execute() devolvia false, el controlador no se
               enteraba y el usuario veia "Registro Eliminado" sobre algo que
               seguia ahi. */
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec EliminarMarca ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_marca,PDO::PARAM_INT);
            $query->execute();
        }

           public function insert_marca($UsuarioID,$codigo_marca,$nombre_marca,$codesta){
            $conectar=parent::conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec GuardarActualizarMarca ?,?,?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_marca);
            $query->bindValue(3,$nombre_marca);
            $query->bindValue(4,$codesta);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Una marca para el modal.

           Why: esto era un SELECT escrito aca adentro. Lo puse yo porque
           buscar_marca no devolvia los sellos de auditoria NI codesta -solo
           nomesta, o sea el nombre del estado y no su codigo, con lo cual el
           combo no se preseleccionaba al editar-.

           Las dos cosas ya estan en buscar_marca, asi que la consulta vuelve
           a la base y aca solo se la llama. */
        public function get_marca_x_id($codigo_marca){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_marca ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_marca,PDO::PARAM_INT);
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }
    }
?>
