<?php
    /* =====================================================================
       INGRESO DE MERCADERIA SIN ORDEN DE COMPRA

       Mercaderia que entra al deposito sin pasar por el circuito de
       compras: la compra de mostrador, lo que trae el proveedor sin OC, el
       ajuste de una donacion.

       USA LAS MISMAS TABLAS QUE LA RECEPCION CON OC
       -Recepciones_Mercaderia y Detalles_Recepcion, con codigo_compras en
       NULL y origen='DIRECTO'-. La mercaderia tiene que entrar por UNA
       puerta: con dos tablas de ingreso, todo lo que mira "lo que entro"
       -el kardex, el aviso de sin facturar, el vinculo con la factura, la
       anulacion que devuelve el stock- habria que escribirlo dos veces.

       La diferencia con la recepcion por OC es de donde sale el precio: con
       OC viene de la linea de la orden, sin OC lo escribe el usuario y se
       guarda en Detalles_Recepcion.precio.
       ===================================================================== */
    class IngresosDirectos extends Conectar{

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

        /* El listado del modulo. NO sale por `listar`: esa grilla no sabe
           de la columna origen y mostraria tambien las recepciones con OC,
           que tienen su propia pantalla. */
        public function get_ingresos($codprov,$desde,$hasta){
            $query=$this->db()->prepare("exec buscar_ingresos_directos ?,?,?");
            $query->bindValue(1,$codprov, $codprov === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            /* desde y hasta son DATE: para DATE el formato 'aaaa-mm-dd' es
               el ANSI y no depende del idioma de la conexion. */
            $query->bindValue(2,$desde === '' ? null : $desde);
            $query->bindValue(3,$hasta === '' ? null : $hasta);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Un ingreso entero: cabecera y lineas. */
        public function get_x_numero($numero_rm){
            $query=$this->db()->prepare("exec buscar_ingreso_directo ?");
            $query->bindValue(1,$numero_rm,PDO::PARAM_STR);
            $query->execute();

            $cab = $query->fetch(PDO::FETCH_ASSOC);
            $cab = $cab === false ? null : $this->filas_utf8(array($cab))[0];

            $query->nextRowset();
            $det = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            return array("ingreso" => $cab, "detalle" => $det);
        }

        public function guardar($UsuarioID,$codprov,$codigo_almacen,$fecha,$numero_remito,
                                $codigo_moneda,$observacion,$lineas){
            $query=$this->db()->prepare("exec GuardarIngresoDirecto ?,?,?,?,?,?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codprov,PDO::PARAM_INT);
            $query->bindValue(3,$codigo_almacen,PDO::PARAM_INT);
            /* Recepciones_Mercaderia.fecha es DATE: 'aaaa-mm-dd' esta bien.
               Ver claude/fechas-datetime-sqlserver.md. */
            $query->bindValue(4,$fecha === '' ? null : $fecha);
            $query->bindValue(5,$numero_remito === '' ? null : $numero_remito);
            $query->bindValue(6,$codigo_moneda, $codigo_moneda === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(7,$observacion === '' ? null : $observacion);
            $query->bindValue(8,json_encode($lineas),PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Anular es el MISMO procedimiento que la recepcion con OC: el
           stock vuelve leyendo los movimientos originales. */
        public function anular($UsuarioID,$codigo_recepcion){
            $query=$this->db()->prepare("exec EliminarRecepcion ?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_recepcion,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Buscador de productos, con el ultimo costo conocido para que el
           usuario no tenga que acordarse del precio. */
        public function buscar_productos($texto,$codigo_almacen){
            $query=$this->db()->prepare("exec buscar_productos_ingreso ?,?");
            $query->bindValue(1,$texto,PDO::PARAM_STR);
            $query->bindValue(2,$codigo_almacen, $codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
