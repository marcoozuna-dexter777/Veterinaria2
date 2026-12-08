<?php
    /* =====================================================================
       FACTURAS DE PROVEEDOR

       La deuda con el proveedor. El numero de factura es el DEL PROVEEDOR,
       el que esta impreso en el papel: no lo genera el sistema.

       El SALDO no se guarda en ninguna columna: lo calcula
       dbo.SaldoFacturaProveedor como total menos lo aplicado por pagos no
       anulados. Guardado habria que mantenerlo al dia en cada alta, baja y
       anulacion, y basta un camino que se olvide para que la deuda que
       muestra el sistema deje de ser la real.
       ===================================================================== */
    class FacturasProveedor extends Conectar{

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

        /* La grilla. FETCH_NUM: `listar` arma el SELECT pegando los nomcamp
           y el controlador arma las filas por posicion. */
        public function get_listado(){
            $query=$this->db()->prepare("exec listar 'facturas_proveedor'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Las facturas con su saldo y su situacion. El saldo NO puede salir
           en la grilla de `listar`: es una funcion escalar y ese SELECT no
           tiene lugar para una llamada por fila. Por eso esta consulta
           aparte. */
        public function get_facturas($codprov,$estado){
            $query=$this->db()->prepare("exec buscar_facturas_proveedor ?,?");
            $query->bindValue(1,$codprov, $codprov === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(2,$estado,PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Una factura entera: cabecera, recepciones que cubre y pagos. */
        public function get_x_codigo($codigo_factura){
            $query=$this->db()->prepare("exec buscar_factura_proveedor ?");
            $query->bindValue(1,$codigo_factura,PDO::PARAM_INT);
            $query->execute();

            $cab = $query->fetch(PDO::FETCH_ASSOC);
            $cab = $cab === false ? null : $this->filas_utf8(array($cab))[0];

            $query->nextRowset();
            $rec = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            /* Tercer conjunto: las ordenes de compra que cubre. Lo agrego
               compras_sin_oc.sql; antes eran tres conjuntos y ahora son
               cuatro. */
            $query->nextRowset();
            $com = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            $query->nextRowset();
            $pag = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            return array("factura" => $cab, "recepciones" => $rec,
                         "compras" => $com, "pagos" => $pag);
        }
        /* ---------------- EL DESGLOSE POR TASA DE IVA ----------------

           Van en llamadas APARTE y no como parametros de
           GuardarFacturaProveedor. Ese procedimiento es largo y tiene la
           logica de @recepciones y @compras; T-SQL no deja agregarle un
           parametro -hay que reescribirlo entero- y reescribir 200 lineas a
           partir de un volcado leido a medias es como se pierde una funcion
           sin que nadie se entere. Ya paso en este proyecto.

           Consecuencia asumida: NO es atomico. Si la factura se guarda y el
           desglose falla, la factura queda SIN desglosar, que es el estado
           que dbo.vw_libro_compras marca con desglosado = 0. Se abre la
           factura y se completa; el controlador avisa cuando pasa. */
        public function guardar_desglose($UsuarioID,$codigo_factura,$g10,$i10,$g5,$i5){
            $query=$this->db()->prepare(
                "exec GuardarDesgloseFacturaProveedor @UsuarioID=:usuario,
                      @codigo_factura=:factura, @gravado_10=:g10, @iva_10=:i10,
                      @gravado_5=:g5, @iva_5=:i5");
            $query->bindValue(':usuario', $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':factura', $codigo_factura, PDO::PARAM_INT);
            /* Los cuatro se mandan como NULL cuando no vinieron: el
               procedimiento entiende "los cuatro en NULL" como borrar el
               desglose, y eso es lo que corresponde cuando el usuario vacia
               los campos. Un CERO no es lo mismo: cero afirma "no hubo IVA al
               10%", y eso es un dato, no la ausencia de uno. */
            $query->bindValue(':g10', $g10);
            $query->bindValue(':i10', $i10);
            $query->bindValue(':g5',  $g5);
            $query->bindValue(':i5',  $i5);
            $query->execute();
            return true;
        }

        public function get_desglose($codigo_factura){
            $query=$this->db()->prepare(
                "exec buscar_desglose_factura_proveedor @codigo_factura=:factura");
            $query->bindValue(':factura', $codigo_factura, PDO::PARAM_INT);
            $query->execute();
            $f=$query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }


        public function guardar($UsuarioID,$codigo_factura,$codprov,$numero_factura,$timbrado,
                                $fecha,$fecha_vencimiento,$codigo_moneda,$total,$total_iva,
                                $total_exento,$observacion,$recepciones,$compras){
            $query=$this->db()->prepare("exec GuardarFacturaProveedor ?,?,?,?,?,?,?,?,?,?,?,?,?,?");
            $query->bindValue(1, $UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2, $codigo_factura, $codigo_factura === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3, $codprov,PDO::PARAM_INT);
            $query->bindValue(4, $numero_factura,PDO::PARAM_STR);
            $query->bindValue(5, $timbrado === '' ? null : $timbrado);
            /* fecha y fecha_vencimiento son DATE, no DATETIME: para DATE el
               formato 'aaaa-mm-dd' es el ANSI y no depende del idioma de la
               conexion. Ver claude/fechas-datetime-sqlserver.md. */
            $query->bindValue(6, $fecha,PDO::PARAM_STR);
            $query->bindValue(7, $fecha_vencimiento === '' ? null : $fecha_vencimiento);
            $query->bindValue(8, $codigo_moneda, $codigo_moneda === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            /* Los importes van como texto: casteados a float, la
               configuracion regional puede meterles una coma decimal y SQL
               Server los rechaza. */
            $query->bindValue(9, (string)$total);
            $query->bindValue(10,(string)$total_iva);
            $query->bindValue(11,(string)$total_exento);
            $query->bindValue(12,$observacion === '' ? null : $observacion);
            $query->bindValue(13,json_encode($recepciones),PDO::PARAM_STR);
            $query->bindValue(14,json_encode($compras),PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Baja logica. Con pagos aplicados el procedimiento la rechaza:
           quedaria plata imputada a una factura que no existe. */
        public function anular($UsuarioID,$codigo_factura,$motivo){
            $query=$this->db()->prepare("exec AnularFacturaProveedor ?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_factura,PDO::PARAM_INT);
            $query->bindValue(3,$motivo === '' ? null : $motivo);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Recepciones que todavia no estan en ninguna factura. Sirve para
           llenar una factura nueva y como aviso de lo que falta facturar. */
        public function get_recepciones_sin_factura($codprov){
            $query=$this->db()->prepare("exec buscar_recepciones_sin_factura ?");
            $query->bindValue(1,$codprov, $codprov === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Ordenes de compra que todavia no estan en ninguna factura. Solo
           las aprobadas: una OC sin aprobar no es una obligacion con
           nadie todavia. */
        public function get_compras_sin_factura($codprov){
            $query=$this->db()->prepare("exec buscar_compras_sin_factura ?");
            $query->bindValue(1,$codprov, $codprov === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Cuanto se le debe a cada proveedor y cuanto esta vencido. */
        public function get_saldos(){
            $query=$this->db()->prepare("exec buscar_saldos_proveedor");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function buscar_proveedores($texto){
            $query=$this->db()->prepare("exec buscar_proveedores_texto ?");
            $query->bindValue(1,$texto,PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_monedas(){
            $query=$this->db()->prepare(
                "SELECT m.codigo_tipo_de_monedas, m.nombre_tipo_de_monedas,
                        CASE WHEN m.codigo_tipo_de_monedas =
                             TRY_CAST(dbo.ObtenerConfiguracion('moneda_base','0') AS INT)
                             THEN 1 ELSE 0 END AS es_base
                 FROM dbo.tipo_de_monedas m
                 WHERE m.fecha_baja IS NULL
                 ORDER BY es_base DESC, m.nombre_tipo_de_monedas");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
