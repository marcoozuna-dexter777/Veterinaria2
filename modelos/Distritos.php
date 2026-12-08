<?php
    class Distritos extends Conectar{
          public function get_dis(){
            $conectar=parent::Conexion();
            $sql="exec listar 'DISTRITOS'";
            $query=$conectar->prepare($sql);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
             }
             
        public function eliminar_dis($UsuarioID,$coddis)
          {
            $conectar=parent::Conexion();
            /* Sin ERRMODE_EXCEPTION, un error del procedimiento -no tenes
               permiso, esta en uso, no existe- se tragaba en silencio:
               execute() devolvia false, el controlador no se enteraba y el
               usuario veia "Registro Eliminado" sobre algo que seguia ahi. */
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            $sql="exec EliminarDistrito ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID);
            $query->bindValue(2,$coddis);
            $query->execute();
        }
        
           public function insert_dis($UsuarioID,$coddis,$nomdis,$coddep,$nomesta){
            $conectar=parent::conexion();
            $sql="exec GuardarActualizarDistritos ?,?,?,?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID);
            $query->bindValue(2,$coddis);
            $query->bindValue(3,$nomdis);
            $query->bindValue(4,$coddep);
            $query->bindValue(5,$nomesta);
            
            $query->execute();
        }
        
         public function get_dis_x_id($coddis){
            $conectar=parent::Conexion();
            $sql="buscar_dis ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$coddis);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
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

