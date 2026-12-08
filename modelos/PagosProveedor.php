<?php
    /* =====================================================================
       PAGOS A PROVEEDORES

       Un pago es UNA salida de plata: una transferencia, un cheque, un
       sobre con efectivo. Tiene UN proveedor y UNA moneda, y por dentro se
       reparte entre las facturas que cubre.

       EL IMPORTE DEL PAGO NO VIAJA DESDE EL NAVEGADOR: lo calcula
       dbo.GuardarPagoProveedor como la suma de las aplicaciones. Un importe
       escrito aparte puede no coincidir con lo que realmente se imputo, y
       entonces la deuda del proveedor deja de cuadrar con la plata que
       salio.

       Un pago no se edita: se anula y se hace otro. El saldo de las
       facturas vuelve solo, porque el saldo se calcula y la funcion ignora
       los pagos anulados.
       ===================================================================== */
    class PagosProveedor extends Conectar{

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

        public function get_listado(){
            $query=$this->db()->prepare("exec listar 'pagos_proveedor'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Un pago entero: cabecera y a que facturas se imputo. */
        public function get_x_numero($numero_pago){
            $query=$this->db()->prepare("exec buscar_pago_proveedor ?");
            $query->bindValue(1,$numero_pago,PDO::PARAM_STR);
            $query->execute();

            $cab = $query->fetch(PDO::FETCH_ASSOC);
            $cab = $cab === false ? null : $this->filas_utf8(array($cab))[0];

            $query->nextRowset();
            $det = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            return array("pago" => $cab, "detalle" => $det);
        }

        /* Lo que le queda por pagar a un proveedor, de lo mas viejo a lo
           mas nuevo: es el orden en que se paga. */
        public function get_pendientes($codprov){
            $query=$this->db()->prepare("exec buscar_facturas_pendientes_proveedor ?");
            $query->bindValue(1,$codprov,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function guardar($UsuarioID,$codprov,$codigo_tipo_pago,$fecha,$referencia,
                                $observacion,$aplicaciones){
            $query=$this->db()->prepare("exec GuardarPagoProveedor ?,?,?,?,?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codprov,PDO::PARAM_INT);
            $query->bindValue(3,$codigo_tipo_pago,PDO::PARAM_INT);
            /* Pagos_Proveedor.fecha es DATETIME: el formato tiene que ser
               ISO 8601 CON LA T -'aaaa-mm-ddTHH:MM:SS'-, que es el unico
               que SQL Server lee igual en cualquier idioma. Ver
               claude/fechas-datetime-sqlserver.md. */
            $query->bindValue(4,$fecha === null || $fecha === '' ? null : $fecha);
            $query->bindValue(5,$referencia === '' ? null : $referencia);
            $query->bindValue(6,$observacion === '' ? null : $observacion);
            $query->bindValue(7,json_encode($aplicaciones),PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function anular($UsuarioID,$codigo_pago,$motivo){
            $query=$this->db()->prepare("exec AnularPagoProveedor ?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_pago,PDO::PARAM_INT);
            $query->bindValue(3,$motivo === '' ? null : $motivo);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function get_formas_pago(){
            $query=$this->db()->prepare(
                "SELECT t.codigo_tipo_pago, t.nombre_tipo_pago
                 FROM dbo.tipo_pagos t
                 LEFT JOIN dbo.estados e ON e.codesta = t.codesta
                 WHERE t.fecha_baja IS NULL
                   AND ISNULL(e.nomesta, 'Activo') <> 'Inactivo'
                 ORDER BY CASE WHEN t.nombre_tipo_pago = 'TRANSFERENCIA' THEN 0 ELSE 1 END,
                          t.nombre_tipo_pago");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
