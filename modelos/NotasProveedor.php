<?php
    /* =====================================================================
       NOTAS DE CREDITO Y DE DEBITO DE PROVEEDORES

       El numero y el timbrado los pone el proveedor: aca no se emite nada,
       se carga lo que llego, igual que una factura de proveedor.

       La nota va contra el saldo de la factura, y ese saldo lo calcula
       dbo.SaldoFacturaProveedor -que notas_proveedor.sql reemplazo para que
       las tenga en cuenta-.
       ===================================================================== */
    class NotasProveedor extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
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

        private function una($f){
            return $f === false || $f === null ? null : $this->filas_utf8(array($f))[0];
        }

        /* ---------------- leer ---------------- */

        public function get_notas($clase,$motivo,$codprov,$desde,$hasta,$texto){
            $q=$this->db()->prepare("exec buscar_notas_proveedor ?,?,?,?,?,?");
            $q->bindValue(1,$clase,   $clase   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(2,$motivo,  $motivo  === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(3,$codprov, $codprov === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(4,$desde,   $desde   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(5,$hasta,   $hasta   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(6,$texto,   $texto   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_nota($codigo_nota_prov){
            $q=$this->db()->prepare("exec buscar_nota_proveedor ?");
            $q->bindValue(1,$codigo_nota_prov,PDO::PARAM_INT);
            $q->execute();

            $cab = $q->fetch(PDO::FETCH_ASSOC);
            $det = array();
            if ($q->nextRowset()) { $det = $q->fetchAll(PDO::FETCH_ASSOC); }

            return array("cabecera" => $this->una($cab), "detalle" => $this->filas_utf8($det));
        }

        public function get_facturas($codprov,$texto){
            $q=$this->db()->prepare("exec buscar_facturas_para_nota ?,?");
            $q->bindValue(1,$codprov,PDO::PARAM_INT);
            $q->bindValue(2,$texto, $texto === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Los productos recibidos por esa factura y los lotes con stock.
           Dos conjuntos. */
        public function get_productos($codigo_factura,$codigo_almacen){
            $q=$this->db()->prepare("exec productos_para_nota_proveedor ?,?");
            $q->bindValue(1,$codigo_factura,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->execute();

            $productos = $q->fetchAll(PDO::FETCH_ASSOC);
            $lotes = array();
            if ($q->nextRowset()) { $lotes = $q->fetchAll(PDO::FETCH_ASSOC); }

            return array("productos" => $this->filas_utf8($productos),
                         "lotes"     => $this->filas_utf8($lotes));
        }

        public function buscar_proveedores($texto){
            $q=$this->db()->prepare("exec buscar_proveedores_texto ?");
            $q->bindValue(1,$texto,PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        /* ---------------- escribir ---------------- */

        public function guardar($usuario,$clase,$motivo,$codprov,$numero_nota,$timbrado,$fecha,
                               $codigo_factura,$codigo_moneda,$codigo_almacen,$observacion,$lineas_json){
            $q=$this->db()->prepare("exec GuardarNotaProveedor ?,?,?,?,?,?,?,?,?,?,?,?");
            $q->bindValue(1, $usuario,PDO::PARAM_INT);
            $q->bindValue(2, $clase,PDO::PARAM_STR);
            $q->bindValue(3, $motivo,PDO::PARAM_STR);
            $q->bindValue(4, $codprov,        $codprov        === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(5, $numero_nota,PDO::PARAM_STR);
            $q->bindValue(6, $timbrado,       $timbrado       === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(7, $fecha,          $fecha          === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(8, $codigo_factura, $codigo_factura === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(9, $codigo_moneda,  $codigo_moneda  === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(10,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(11,$observacion,    $observacion    === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(12,$lineas_json,PDO::PARAM_STR);
            $q->execute();
            return $this->una($q->fetch(PDO::FETCH_ASSOC));
        }

        public function anular($usuario,$codigo_nota_prov,$motivo){
            $q=$this->db()->prepare("exec AnularNotaProveedor ?,?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_nota_prov,PDO::PARAM_INT);
            $q->bindValue(3,$motivo, $motivo === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return true;
        }
    }
?>
