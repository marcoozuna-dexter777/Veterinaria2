<?php
    /* =====================================================================
       NOTAS DE REMISION

       Dos clases, y mueven el stock distinto:

         DE_VENTA       el stock ya salio con la venta: la remision no mueve
                        nada.
         INDEPENDIENTE  la mercaderia sale ahora; se factura despues.

       facturar() llama a dbo.GuardarVenta con @sin_movimiento_stock = 1 y la
       lista de remisiones: la venta se registra y las remisiones quedan
       FACTURADAS, sin descontar stock otra vez.
       ===================================================================== */
    class Remisiones extends Conectar{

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

        public function get_remisiones($estado,$origen,$codclie,$desde,$hasta,$texto){
            $q=$this->db()->prepare("exec buscar_remisiones ?,?,?,?,?,?");
            $q->bindValue(1,$estado,  $estado  === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(2,$origen,  $origen  === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(3,$codclie, $codclie === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(4,$desde,   $desde   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(5,$hasta,   $hasta   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(6,$texto,   $texto   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_remision($numero){
            $q=$this->db()->prepare("exec buscar_remision ?");
            $q->bindValue(1,$numero,PDO::PARAM_STR);
            $q->execute();

            $clinica = $q->fetch(PDO::FETCH_ASSOC);
            $cab = null; $det = array();
            if ($q->nextRowset()) { $cab = $q->fetch(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $det = $q->fetchAll(PDO::FETCH_ASSOC); }

            return array(
                "clinica"  => $this->una($clinica),
                "cabecera" => $this->una($cab),
                "detalle"  => $this->filas_utf8($det)
            );
        }

        public function get_datos_venta($numero_venta){
            $q=$this->db()->prepare("exec datos_para_remision ?");
            $q->bindValue(1,$numero_venta,PDO::PARAM_STR);
            $q->execute();

            $venta = $q->fetch(PDO::FETCH_ASSOC);
            $lineas = array(); $remisiones = array();
            if ($q->nextRowset()) { $lineas     = $q->fetchAll(PDO::FETCH_ASSOC); }
            if ($q->nextRowset()) { $remisiones = $q->fetchAll(PDO::FETCH_ASSOC); }

            return array("venta" => $this->una($venta),
                         "lineas" => $this->filas_utf8($lineas),
                         "remisiones" => $this->filas_utf8($remisiones));
        }

        public function sin_facturar($codclie,$texto){
            $q=$this->db()->prepare("exec buscar_remisiones_sin_facturar ?,?");
            $q->bindValue(1,$codclie, $codclie === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(2,$texto,   $texto   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function lineas_de($remisiones_json){
            $q=$this->db()->prepare("exec lineas_de_remisiones ?");
            $q->bindValue(1,$remisiones_json,PDO::PARAM_STR);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function buscar_ventas($texto,$dias){
            $q=$this->db()->prepare("exec buscar_ventas_para_nota ?,?");
            $q->bindValue(1,$texto, $texto === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(2,$dias,  $dias  === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Las formas de cobro activas, para el combo de la facturacion.
           Es la MISMA consulta que usa el punto de venta -modelos/Ventas.php-
           a proposito: dos consultas distintas terminarian ofreciendo formas
           de cobro distintas en dos pantallas que cobran lo mismo. */
        public function get_formas_cobro(){
            $q=$this->db()->prepare(
                "SELECT t.codigo_tipo_cobro, t.nombre_tipo_cobro
                 FROM dbo.tipo_cobros t
                 LEFT JOIN dbo.estados e ON e.codesta = t.codesta
                 WHERE ISNULL(e.nomesta, 'Activo') <> 'Inactivo'
                 ORDER BY CASE WHEN t.nombre_tipo_cobro = 'EFECTIVO' THEN 0 ELSE 1 END,
                          t.nombre_tipo_cobro");
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        public function buscar_productos($texto,$codigo_almacen){
            $q=$this->db()->prepare("exec buscar_productos_venta ?,?");
            $q->bindValue(1,$texto,PDO::PARAM_STR);
            $q->bindValue(2,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->execute();
            return $this->filas_utf8($q->fetchAll(PDO::FETCH_ASSOC));
        }

        /* ---------------- escribir ---------------- */

        public function guardar($usuario,$origen,$motivo,$codigo_venta,$codclie,$codigo_almacen,
                               $codigo_timbrado,$fecha,$fecha_traslado,$partida,$llegada,
                               $transportista,$ruc,$chapa,$conductor,$doc_conductor,
                               $observacion,$lineas_json){
            $q=$this->db()->prepare("exec GuardarRemision ?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?");
            $q->bindValue(1, $usuario,PDO::PARAM_INT);
            $q->bindValue(2, $origen,PDO::PARAM_STR);
            $q->bindValue(3, $motivo,        $motivo        === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(4, $codigo_venta,  $codigo_venta  === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(5, $codclie,       $codclie       === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(6, $codigo_almacen,$codigo_almacen=== null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(7, $codigo_timbrado,$codigo_timbrado === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(8, $fecha,         $fecha         === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(9, $fecha_traslado,$fecha_traslado=== null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(10,$partida,       $partida       === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(11,$llegada,       $llegada       === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(12,$transportista, $transportista === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(13,$ruc,           $ruc           === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(14,$chapa,         $chapa         === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(15,$conductor,     $conductor     === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(16,$doc_conductor, $doc_conductor === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(17,$observacion,   $observacion   === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(18,$lineas_json,PDO::PARAM_STR);
            $q->execute();
            return $this->una($q->fetch(PDO::FETCH_ASSOC));
        }

        public function cambiar_estado($usuario,$codigo_remision,$estado){
            $q=$this->db()->prepare("exec CambiarEstadoRemision ?,?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_remision,PDO::PARAM_INT);
            $q->bindValue(3,$estado,PDO::PARAM_STR);
            $q->execute();
            return true;
        }

        public function anular($usuario,$codigo_remision,$motivo){
            $q=$this->db()->prepare("exec AnularRemision ?,?,?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codigo_remision,PDO::PARAM_INT);
            $q->bindValue(3,$motivo, $motivo === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->execute();
            return true;
        }

        /* Facturar una o varias remisiones independientes.

           @sin_movimiento_stock = 1 porque la mercaderia ya salio con la
           remision. Se manda por NOMBRE y no por posicion: son los dos
           parametros que remisiones.sql agrego al final de GuardarVenta, y
           nombrarlos deja claro en el codigo que no son de la venta comun. */
        public function facturar($usuario,$codclie,$codmasc,$codigo_almacen,$fecha,
                                $observacion,$lineas_json,$pagos_json,$remisiones_json){
            $q=$this->db()->prepare(
                "exec GuardarVenta @UsuarioID=?, @codclie=?, @codmasc=?, @codigo_almacen=?,
                                   @fecha=?, @observacion=?, @lineas=?, @pagos=?,
                                   @sin_movimiento_stock=1, @remisiones=?");
            $q->bindValue(1,$usuario,PDO::PARAM_INT);
            $q->bindValue(2,$codclie,PDO::PARAM_INT);
            $q->bindValue(3,$codmasc, $codmasc === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $q->bindValue(4,$codigo_almacen,PDO::PARAM_INT);
            $q->bindValue(5,$fecha, $fecha === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(6,$observacion, $observacion === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $q->bindValue(7,$lineas_json,PDO::PARAM_STR);
            $q->bindValue(8,$pagos_json,PDO::PARAM_STR);
            $q->bindValue(9,$remisiones_json,PDO::PARAM_STR);
            $q->execute();
            return $this->una($q->fetch(PDO::FETCH_ASSOC));
        }
    }
?>
