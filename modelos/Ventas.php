<?php
    /* =====================================================================
       VENTAS - venta de mostrador

       Las reglas -el precio sale de la lista del deposito, el IVA se copia
       a la linea al vender, los totales los calcula la base, la suma de los
       pagos tiene que dar exacto, el stock sale por FEFO- estan en los
       procedimientos de conexion/ventas.sql, no aca.

       LOS TOTALES NO SE MANDAN. De la pantalla viajan producto, cantidad,
       precio y descuento; las sumas y el IVA los hace GuardarVenta. Si los
       totales vinieran de afuera, cualquiera cambia el precio desde el
       inspector del navegador.

       Todo usa ERRMODE_EXCEPTION: un THROW del procedimiento tiene que
       llegar al controlador como excepcion. Sin eso execute() devuelve
       false en silencio y el usuario ve "venta guardada" sobre algo que no
       se guardo (ver compras_guardar_roto).
       ===================================================================== */
    class Ventas extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* La conexion no fija CharacterSet=UTF-8: los textos llegan en
           Windows-1252 y sin convertir un producto con tilde sale con el
           caracter de reemplazo (ver encoding_sqlserver). */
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

        /* La grilla. FETCH_NUM: `listar` arma el SELECT pegando
           dbo.campos.nomcamp y el controlador arma las filas por posicion
           (ver grilla_columnas_duplicadas). */
        public function get_listado(){
            $query=$this->db()->prepare("exec listar 'ventas'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Una venta completa: cabecera, detalle, pagos y el desglose de IVA.
           Cuatro conjuntos de resultados en un solo viaje. */
        public function get_x_numero($numero){
            $query=$this->db()->prepare("exec buscar_venta ?");
            $query->bindValue(1,$numero,PDO::PARAM_STR);
            $query->execute();

            $cab = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $det = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $pag = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $iva = $query->fetchAll(PDO::FETCH_ASSOC);

            return array(
                "venta"   => $cab ? $this->filas_utf8($cab)[0] : null,
                "detalle" => $this->filas_utf8($det),
                "pagos"   => $this->filas_utf8($pag),
                "iva"     => $this->filas_utf8($iva)
            );
        }

        /* Alta. $lineas y $pagos son arrays PHP; aca se pasan a JSON y el
           procedimiento los lee con OPENJSON. Una sola llamada y una sola
           transaccion: o entra todo o no entra nada. */
        public function guardar($UsuarioID,$codclie,$codmasc,$codigo_almacen,$fecha,
                                $observacion,$lineas,$pagos){
            $query=$this->db()->prepare("exec GuardarVenta ?,?,?,?,?,?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codclie,PDO::PARAM_INT);
            $query->bindValue(3,$codmasc, $codmasc === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(4,$codigo_almacen,PDO::PARAM_INT);
            $query->bindValue(5,$fecha === null || $fecha === '' ? null : $fecha);
            $query->bindValue(6,$observacion === '' ? null : $observacion);
            $query->bindValue(7,json_encode($lineas),PDO::PARAM_STR);
            $query->bindValue(8,json_encode($pagos),PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Anular: baja logica y el stock vuelve, leyendo los movimientos
           originales. Una venta no se edita. */
        public function anular($UsuarioID,$codigo_venta,$motivo){
            $query=$this->db()->prepare("exec AnularVenta ?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_venta,PDO::PARAM_INT);
            $query->bindValue(3,$motivo === '' ? null : $motivo);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* El buscador del mostrador: precio del deposito y stock que queda,
           porque las dos cosas se deciden juntas. */
        public function buscar_productos($texto,$codigo_almacen){
            $query=$this->db()->prepare("exec buscar_productos_venta ?,?");
            $query->bindValue(1,$texto,PDO::PARAM_STR);
            $query->bindValue(2,$codigo_almacen,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Las formas de cobro activas, para el combo de pagos. */
        public function get_formas_cobro(){
            $query=$this->db()->prepare(
                "SELECT t.codigo_tipo_cobro, t.nombre_tipo_cobro
                 FROM dbo.tipo_cobros t
                 LEFT JOIN dbo.estados e ON e.codesta = t.codesta
                 WHERE ISNULL(e.nomesta, 'Activo') <> 'Inactivo'
                 ORDER BY CASE WHEN t.nombre_tipo_cobro = 'EFECTIVO' THEN 0 ELSE 1 END,
                          t.nombre_tipo_cobro");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Que lista de precios rige en un deposito: la pantalla lo muestra
           para que el vendedor sepa con que precios esta trabajando. */
        public function get_lista_vigente($codigo_almacen){
            $query=$this->db()->prepare(
                "SELECT l.codigo_lista, l.nombre_lista, l.codigo_almacen, a.nombre_almacen
                 FROM dbo.Listas_Precio l
                 LEFT JOIN dbo.almacenes a ON a.codigo_almacen = l.codigo_almacen
                 WHERE l.codigo_lista = dbo.ObtenerListaVigente(?)");
            $query->bindValue(1,$codigo_almacen,PDO::PARAM_INT);
            $query->execute();
            $f = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $f ? $f[0] : null;
        }

        /* Las mascotas de un cliente, para el combo del formulario. */
        public function get_mascotas_cliente($codclie){
            $query=$this->db()->prepare(
                "SELECT m.codmasc, m.nommasc, e.nombre_especie
                 FROM dbo.Mascotas m
                 LEFT JOIN dbo.Especies e ON e.codigo_especie = m.codigo_especie
                 WHERE m.codclie = ? AND m.fecha_baja IS NULL
                 ORDER BY m.nommasc");
            $query->bindValue(1,$codclie,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Cierre de caja: lo cobrado en un dia, por forma de cobro. Sale de
           Ventas_Pagos, que es donde vive el reparto del total. */
        public function get_caja($desde,$hasta,$codusu){
            $sql = "SELECT t.nombre_tipo_cobro,
                           COUNT(DISTINCT v.codigo_venta) AS ventas,
                           CAST(SUM(g.importe) AS DECIMAL(18,2)) AS importe
                    FROM dbo.Ventas_Pagos g
                    JOIN dbo.Ventas v      ON v.codigo_venta = g.codigo_venta
                    JOIN dbo.tipo_cobros t ON t.codigo_tipo_cobro = g.codigo_tipo_cobro
                    WHERE v.fecha_baja IS NULL
                      AND CAST(v.fecha AS DATE) BETWEEN ? AND ?
                      AND (? IS NULL OR v.codusu = ?)
                    GROUP BY t.nombre_tipo_cobro
                    ORDER BY t.nombre_tipo_cobro";
            $query=$this->db()->prepare($sql);
            $query->bindValue(1,$desde,PDO::PARAM_STR);
            $query->bindValue(2,$hasta,PDO::PARAM_STR);
            $query->bindValue(3,$codusu, $codusu === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(4,$codusu, $codusu === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
