<?php
    class Monedas extends Conectar{
          public function get_monedas(){
            $conectar=parent::Conexion();
            $sql="exec listar 'tipo_de_monedas'";
            $query=$conectar->prepare($sql);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
             }
             
        public function eliminar_monedas($UsuarioID,$codigo_tipo_de_monedas)
          {
            $conectar=parent::Conexion();
            /* Sin ERRMODE_EXCEPTION, un error del procedimiento -no tenes
               permiso, esta en uso, no existe- se tragaba en silencio:
               execute() devolvia false, el controlador no se enteraba y el
               usuario veia "Registro Eliminado" sobre algo que seguia ahi. */
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            $sql="exec EliminarTipoDeMoneda ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID);
            $query->bindValue(2,$codigo_tipo_de_monedas);
            $query->execute();
        }
        
           public function insert_monedas($UsuarioID,$codigo_tipo_de_monedas,$nombre_tipo_de_monedas,$codesta){
            $conectar=parent::conexion();
            /* Sin ERRMODE_EXCEPTION, execute() devuelve false en silencio
               cuando el procedimiento falla -por ejemplo con "No tienes
               permiso para guardar o actualizar"-. El controlador no se
               entera y contesta success sobre algo que no se guardo. */
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            $sql="exec GuardarActualizarTipoDeMoneda ?,?,?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID);
            $query->bindValue(2,$codigo_tipo_de_monedas);
            $query->bindValue(3,$nombre_tipo_de_monedas);
            $query->bindValue(4,$codesta);
            $query->execute();
        }

        /* Un registro para el modal.

           Tres cambios chicos, los tres para que un fallo se vea en vez de
           terminar en un modal vacio:

           1. "exec buscar_tipomon ?" y no "buscar_tipomon ?". Sin el exec, la
              sentencia depende de que el driver adivine que es una llamada a
              procedimiento. El resto de los modelos ya lo escribe con exec.
           2. ERRMODE_EXCEPTION: sin el, un error del procedimiento devuelve
              false y el modal se abre en blanco sin decir por que.
           3. La conversion a UTF-8: json_encode() devuelve FALSE ante un byte
              que no sea UTF-8 valido, asi que un nombre con tilde dejaba el
              cuerpo de la respuesta VACIO. */
        public function get_monedas_x_id($codigo_tipo_de_monedas){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_tipomon ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codigo_tipo_de_monedas,PDO::PARAM_INT);
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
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

        private function a_utf8($v){
            if (!is_string($v)) { return $v; }
            if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
            return $v;
        }
}
?>



