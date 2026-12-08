<?php
    /* =====================================================================
       TIPOS DE COBRO - como cobra la veterinaria

       Efectivo, transferencia, tarjeta, cheque, QR. Es lo que se elige al
       cobrar una venta, y queda guardado en Ventas_Pagos.

       ESTE ARCHIVO ERA UNA COPIA DEL DE CIUDAD. Le habian cambiado solo el
       listar; el resto seguia llamando a los procedimientos de ciudades:

           insert_ciu()   -> exec GuardarActualizarCiudad
           eliminar_ciu() -> exec EliminarCiudad
           get_ciu_x_id() -> exec buscar_ciu

       O sea que guardar un tipo de cobro CREABA UNA CIUDAD, y el boton de
       eliminar borraba la ciudad que tuviera el codigo del tipo de cobro.
       Los procedimientos propios no existian: los crea
       conexion/mantenimiento.sql.

       La baja es logica aunque el tipo no se haya usado nunca: Ventas_Pagos
       guarda el codigo del tipo con el que se cobro cada venta, y borrarlo
       dejaria los cobros viejos sin nombre.
       ===================================================================== */
    class Tiposcobros extends Conectar{

        private function db(){
            $conectar = parent::Conexion();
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

        public function get_tco(){
            $query = $this->db()->prepare("exec listar 'tipo_cobros'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        public function get_x_id($codigo){
            $query = $this->db()->prepare("exec buscar_tipo_cobro ?");
            $query->bindValue(1, $codigo, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $filas ? $filas[0] : null;
        }

        public function guardar($UsuarioID, $codigo, $nombre, $codesta){
            $query = $this->db()->prepare("exec GuardarActualizarTipoCobro ?,?,?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codigo, $codigo === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3, $nombre, PDO::PARAM_STR);
            $query->bindValue(4, $codesta, $codesta === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function eliminar($UsuarioID, $codigo){
            $query = $this->db()->prepare("exec EliminarTipoCobro ?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codigo, PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Activo (6) e Inactivo (7). Se filtra por CODIGO y no por nombre
           porque en dbo.estados los nombres estan repetidos: hay dos filas
           'Inactivo', la 7 y la 17. Filtrando por nombre el combo mostraba la
           misma palabra dos veces. */
        public function get_estados(){
            $query = $this->db()->prepare(
                "SELECT codesta, nomesta FROM dbo.estados
                 WHERE codesta IN (6, 7)
                 ORDER BY codesta");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
