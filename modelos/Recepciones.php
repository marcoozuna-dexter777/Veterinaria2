<?php
    /* =====================================================================
       RECEPCION DE MERCADERIAS (RM)

       Lo que efectivamente llego de una orden de compra aprobada. Las reglas
       -no recibir mas de lo pedido, lote y vencimiento donde el producto los
       pide, una recepcion por OC a la vez- estan en los procedimientos de
       conexion/recepcion.sql, no aca: este modelo solo los llama.

       Todo usa ERRMODE_EXCEPTION: un THROW del procedimiento tiene que llegar
       al controlador como excepcion. Sin eso, execute() devuelve false en
       silencio y el usuario ve "guardado" sobre algo que no se guardo.
       ===================================================================== */
    class Recepciones extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* Los textos llegan en Windows-1252 y la pagina es UTF-8: sin
           convertir, un almacen con tilde sale con el caracter de reemplazo. */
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

        /* El listado de la grilla. FETCH_NUM y no FETCH_ASSOC: `listar` arma
           el SELECT pegando dbo.campos.nomcamp y el controlador arma las
           filas por posicion. Ver grilla_columnas_duplicadas. */
        public function get_listado(){
            $query=$this->db()->prepare("exec listar 'recepciones_mercaderia'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Lo que falta recibir de una OC, renglon por renglon, con la cabecera
           de la OC repetida en cada fila. */
        public function get_pendiente($codigo_compras){
            $query=$this->db()->prepare("exec buscar_pendiente_recepcion ?");
            $query->bindValue(1,$codigo_compras,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Las OC aprobadas a las que todavia les falta algo por llegar: son
           las unicas desde las que se puede generar una recepcion. Alimenta
           el combo del formulario. */
        public function get_ordenes_pendientes(){
            $sql="SELECT c.codigo_compras, c.numero_oc, p.nomprov,
                         ISNULL(c.estado_recepcion, 'PENDIENTE') AS estado_recepcion
                  FROM dbo.Compras c
                  LEFT JOIN dbo.Proveedores p ON p.codprov = c.codprov
                  WHERE c.estado_aprobacion = 'APROBADA'
                    AND c.fecha_baja IS NULL
                    AND ISNULL(c.estado_recepcion, 'PENDIENTE') <> 'RECIBIDA'
                  ORDER BY c.codigo_compras DESC";
            $query=$this->db()->prepare($sql);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Alta: cabecera + lineas en una sola llamada y una sola transaccion.
           $lineas es un array PHP; aca se pasa a JSON y el procedimiento lo
           lee con OPENJSON. */
        public function guardar($UsuarioID,$codigo_compras,$fecha,$codigo_almacen,$numero_remito,$observacion,$lineas){
            $query=$this->db()->prepare("exec GuardarRecepcion ?,?,?,?,?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_compras,PDO::PARAM_INT);
            $query->bindValue(3,$fecha,PDO::PARAM_STR);
            $query->bindValue(4,$codigo_almacen,PDO::PARAM_INT);
            $query->bindValue(5,$numero_remito === '' ? null : $numero_remito);
            $query->bindValue(6,$observacion   === '' ? null : $observacion);
            $query->bindValue(7,json_encode($lineas),PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Anular = baja logica. El procedimiento recalcula el estado de
           recepcion de la OC en la misma transaccion. */
        public function anular($UsuarioID,$codigo_recepcion){
            $query=$this->db()->prepare("exec EliminarRecepcion ?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_recepcion,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* El numero de una recepcion a partir de su codigo interno.

           Hace falta porque el enlace de la grilla manda lo que haya en la
           celda, y eso depende de que columna quedo primera en dbo.campos:
           puede ser el codigo (18) o el numero ('RM-000018'). buscar_recepcion
           busca por el numero, asi que el controlador traduce cuando le llega
           el codigo. Es el mismo arreglo que tienen Compras y Solicitud de
           Compra.

           SELECT directo y no un procedimiento nuevo: es una sola columna por
           clave primaria. */
        public function get_numero_x_codigo($codigo_recepcion){
            $query=$this->db()->prepare(
                "SELECT numero_rm FROM dbo.Recepciones_Mercaderia
                 WHERE codigo_recepcion = ?");
            $query->bindValue(1,$codigo_recepcion,PDO::PARAM_INT);
            $query->execute();
            $fila = $query->fetch(PDO::FETCH_ASSOC);
            return ($fila && isset($fila["numero_rm"])) ? $fila["numero_rm"] : null;
        }

        /* La cabecera de una recepcion, por su numero ('RM-000001'). */
        public function get_x_numero($numero_rm){
            $query=$this->db()->prepare("exec buscar_recepcion ?");
            $query->bindValue(1,$numero_rm,PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_detalle($codigo_recepcion){
            $query=$this->db()->prepare("exec buscar_recepcion_detalle ?");
            $query->bindValue(1,$codigo_recepcion,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Las recepciones de una OC: las muestra el modal de Compras. */
        public function get_de_compra($codigo_compras){
            $query=$this->db()->prepare("exec buscar_recepciones_de_compra ?");
            $query->bindValue(1,$codigo_compras,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
