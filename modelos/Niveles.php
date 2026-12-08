<?php
    /* =====================================================================
       NIVELES DE APROBACION

       Los niveles del circuito de las solicitudes de compra. Cada uno es una
       posicion -1 responde primero, 2 despues- y un ROL: cualquiera con ese
       rol puede responder ese nivel.

       La baja es LOGICA. Un nivel que se saca no se borra: las solicitudes
       que ya pasaron por el tienen que poder seguir mostrando por donde
       pasaron.
       ===================================================================== */
    class Niveles extends Conectar{

        /* El listado de la grilla, igual que el resto de los modulos: que
           columnas salen y en que orden se configura en dbo.campos. */
        public function get_niveles(){
            $conectar=parent::Conexion();
            $sql="exec listar 'Niveles_Aprobacion'";
            $query=$conectar->prepare($sql);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }

        /* Los niveles vigentes en orden. Lo usa el combo y la pantalla de la
           solicitud para mostrar el circuito. */
        public function get_vigentes(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $query=$conectar->prepare("exec buscar_niveles_aprobacion");
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

        /* Un nivel, para abrir el formulario.

           Sale de la lista de vigentes y no de una consulta propia: son
           cuatro filas y evita un SP mas para lo mismo. */
        public function get_nivel_x_id($codigo_nivel){
            foreach ($this->get_vigentes() as $n) {
                if ((int)$n["codigo_nivel"] === (int)$codigo_nivel) { return $n; }
            }
            return null;
        }

        /* $codusu_suplente: quien firma este nivel cuando NO queda nadie con
           el rol porque el unico que lo tiene es el que cargo el documento.
           NULL es valido y quiere decir "sin suplente".

           Los parametros van POR NOMBRE y no por posicion. El motivo esta
           medido en clinica-pruebas-vacunas-y-turnos.md: cuando la firma del
           procedimiento cambia, los argumentos posicionales se corren de
           lugar en silencio hasta que uno cae en un parametro de otro tipo, y
           la base contesta "Error al convertir nvarchar a int" sin decir cual
           ni donde. Este procedimiento acaba de ganar un parametro, que es
           exactamente el momento en que eso pasa. */
        public function insert_nivel($UsuarioID,$codigo_nivel,$nivel,$nomnivel,$codrol,$codusu_suplente=null){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec GuardarActualizarNivelAprobacion
                      @UsuarioID = :usuario,
                      @CodigoNivel = :codigo,
                      @nivel = :nivel,
                      @nomnivel = :nombre,
                      @codrol = :rol,
                      @codusu_suplente = :suplente";
            $query=$conectar->prepare($sql);
            $query->bindValue(':usuario',$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(':codigo',$codigo_nivel);
            $query->bindValue(':nivel',$nivel);
            $query->bindValue(':nombre',$nomnivel);
            $query->bindValue(':rol',$codrol);
            $query->bindValue(':suplente',$codusu_suplente,
                              $codusu_suplente === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function eliminar_nivel($UsuarioID,$codigo_nivel){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec EliminarNivelAprobacion ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_nivel,PDO::PARAM_INT);
            $query->execute();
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
