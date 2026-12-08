<?php
    /* =====================================================================
       CENTROS DE COSTO - dbo.centro_costo

       El centro de costo dice A QUE AREA se le carga una compra o un gasto:
       la clinica, el salon, la peluqueria o la administracion. Es lo que
       despues permite contestar "cuanto gasto la peluqueria este mes", que
       es la unica razon por la que vale la pena pedirlo al cargar.

       La tabla existia desde antes pero NO TENIA PANTALLA, y vaciar_datos la
       vacia junto con el resto de los catalogos. Como el combo de Compras es
       obligatorio, cada reseteo de datos dejaba el modulo Compras sin poder
       guardar nada y sin forma de arreglarlo desde el sistema.

       LA BAJA ES LOGICA. Las compras ya cargadas guardan
       codigo_centro_costo: borrar la fila las dejaria apuntando a un centro
       inexistente y el gasto de esa area desapareceria de los informes.
       ===================================================================== */
    class CentroCosto extends Conectar{

        /* La grilla, igual que el resto de los catalogos: la arma dbo.listar
           leyendo dbo.tabla y dbo.campos, asi que las columnas y su orden se
           configuran desde Configuracion > Configuracion de Grillas y no
           tocando este archivo. */
        public function get_centros(){
            $conectar=parent::Conexion();
            $sql="exec listar 'centro_costo'";
            $query=$conectar->prepare($sql);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }

        public function get_centro_x_id($codigo_centro_costo){
            $conectar=parent::Conexion();
            $sql="exec buscar_centro_costo ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,(int)$codigo_centro_costo,PDO::PARAM_INT);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }

        /* Codigo vacio = alta. Con valor = edicion. Lo decide el
           procedimiento, no este archivo.

           ERRMODE_EXCEPTION no es decorativo: sin el, un RAISERROR del
           procedimiento -nombre repetido, no existe- hace que execute()
           devuelva false en silencio, el controlador no se entera y el
           usuario ve "Registro Confirmado" sobre algo que no se guardo. Es
           exactamente lo que pasaba en Unidades antes de que se arreglara. */
        public function guardar($UsuarioID,$codigo,$nombre,$descripcion,$codesta){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec GuardarActualizarCentroCosto ?,?,?,?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,(int)$UsuarioID,PDO::PARAM_INT);

            /* NULL y no cadena vacia: el procedimiento decide alta o edicion
               con "@codigo IS NULL OR = 0", y una cadena vacia llega como 0
               en un parametro INT nada mas que por suerte. Mejor explicito. */
            if ($codigo === null || $codigo === '' || (int)$codigo === 0) {
                $query->bindValue(2,null,PDO::PARAM_NULL);
            } else {
                $query->bindValue(2,(int)$codigo,PDO::PARAM_INT);
            }

            $query->bindValue(3,$nombre,PDO::PARAM_STR);
            $query->bindValue(4,($descripcion === '' ? null : $descripcion));
            $query->bindValue(5,($codesta === '' || $codesta === null)
                                 ? null : (int)$codesta, PDO::PARAM_INT);
            $query->execute();

            /* El procedimiento devuelve el codigo: en un alta es el unico
               lugar de donde se puede sacar, y sirve para comprobar que la
               fila entro de verdad en vez de confiar en que no hubo error. */
            $fila = $query->fetch(PDO::FETCH_ASSOC);
            return ($fila && isset($fila["codigo_centro_costo"]))
                   ? (int)$fila["codigo_centro_costo"] : null;
        }

        public function eliminar($UsuarioID,$codigo_centro_costo){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            $sql="exec EliminarCentroCosto ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,(int)$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,(int)$codigo_centro_costo,PDO::PARAM_INT);
            $query->execute();
        }

        /* Titulos de la grilla. Los devuelve buscar_cabeceras, el mismo
           procedimiento que usan los demas modulos, para que titulos y celdas
           salgan siempre en el mismo orden: si las dos consultas no ordenan
           igual, las columnas quedan corridas respecto de los encabezados. */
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

        /* Los textos llegan de SQL Server en Windows-1252 y la pagina es
           UTF-8. Sin convertir, "Peluqueria" con tilde llega rota al DOM. */
        private function a_utf8($v){
            if (!is_string($v)) { return $v; }
            if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
            return $v;
        }
    }
?>
