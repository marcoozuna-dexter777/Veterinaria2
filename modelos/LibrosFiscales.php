<?php
    /* =====================================================================
       LIBROS FISCALES: VENTAS, COMPRAS Y LIQUIDACION DE IVA

       Es un modulo de SOLO LECTURA. No hay guardar ni eliminar, y eso no es
       un olvido: un libro no se edita. Si un numero esta mal, lo que se
       corrige es el documento que lo genero -la venta, la factura- y el
       libro lo refleja solo.

       Los tres procedimientos devuelven DOS conjuntos de resultados: el
       detalle y los totales. Los totales se calculan en SQL Server y no en
       el navegador a proposito: sumar en JavaScript las filas de la pagina
       que se esta viendo da el total de ESA pagina, y con paginado eso es un
       numero que no significa nada.

       Todo por nombre y no por posicion: es la regla del proyecto desde los
       parametros corridos de vacunas y turnos.
       ===================================================================== */
    class LibrosFiscales extends Conectar{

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

        /* Lee los dos conjuntos: detalle y totales.

           nextRowset() es lo que permite leer el segundo. Sin eso solo llega
           el primero y los totales vuelven vacios sin ningun error: es el
           mismo problema que costo tiempo en Atenciones y en Documentos. */
        private function detalle_y_totales($sp, $desde, $hasta){
            $q=$this->db()->prepare(
                "exec $sp @desde=:desde, @hasta=:hasta");
            $q->bindValue(':desde', $desde, PDO::PARAM_STR);
            $q->bindValue(':hasta', $hasta, PDO::PARAM_STR);
            $q->execute();

            $detalle = $q->fetchAll(PDO::FETCH_ASSOC);
            $totales = array();

            if ($q->nextRowset()) {
                $t = $q->fetch(PDO::FETCH_ASSOC);
                if (is_array($t)) { $totales = $t; }
            }

            return array(
                "detalle" => $this->filas_utf8($detalle),
                "totales" => count($totales) ? $this->filas_utf8(array($totales))[0] : array()
            );
        }

        public function libro_ventas($desde, $hasta){
            return $this->detalle_y_totales('buscar_libro_ventas', $desde, $hasta);
        }

        public function libro_compras($desde, $hasta){
            return $this->detalle_y_totales('buscar_libro_compras', $desde, $hasta);
        }

        /* La liquidacion devuelve UN solo conjunto con una sola fila. */
        public function liquidacion($desde, $hasta){
            $q=$this->db()->prepare("exec liquidacion_iva @desde=:desde, @hasta=:hasta");
            $q->bindValue(':desde', $desde, PDO::PARAM_STR);
            $q->bindValue(':hasta', $hasta, PDO::PARAM_STR);
            $q->execute();
            $f=$q->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $this->filas_utf8(array($f))[0];
        }
    }
?>
