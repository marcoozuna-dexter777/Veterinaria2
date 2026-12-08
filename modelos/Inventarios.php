<?php
    /* =====================================================================
       INVENTARIOS (toma de inventario / conteo fisico)

       Las reglas -congelar el teorico al abrir, vacio distinto de cero, la
       diferencia se aplica sin pisar lo que se movio en el medio, un solo
       inventario sin cerrar por deposito- estan en los procedimientos de
       conexion/inventario.sql, no aca: este modelo solo los llama.

       Todo usa ERRMODE_EXCEPTION: un THROW del procedimiento tiene que
       llegar al controlador como excepcion. Sin eso, execute() devuelve
       false en silencio y el usuario ve "guardado" sobre algo que no se
       guardo (ver compras_guardar_roto).
       ===================================================================== */
    class Inventarios extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* La conexion no fija CharacterSet=UTF-8: los textos llegan en
           Windows-1252 y sin convertir un deposito con tilde sale con el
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

        /* La grilla. FETCH_NUM y no FETCH_ASSOC: `listar` arma el SELECT
           pegando dbo.campos.nomcamp y el controlador arma las filas por
           posicion (ver grilla_columnas_duplicadas). */
        public function get_listado(){
            $query=$this->db()->prepare("exec listar 'inventarios'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Abrir: crea la cabecera y CONGELA el teorico del deposito. */
        public function abrir($UsuarioID,$codigo_almacen,$fecha,$ciego,$incluir_sin_saldo,
                              $codtip,$codigo_marca,$vence_en_dias,$observacion){
            $query=$this->db()->prepare("exec AbrirInventario ?,?,?,?,?,?,?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_almacen,PDO::PARAM_INT);
            $query->bindValue(3,$fecha,PDO::PARAM_STR);
            $query->bindValue(4,$ciego,PDO::PARAM_INT);
            $query->bindValue(5,$incluir_sin_saldo,PDO::PARAM_INT);
            $query->bindValue(6,$codtip,       $codtip       === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(7,$codigo_marca, $codigo_marca === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(8,$vence_en_dias,$vence_en_dias=== null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(9,$observacion === '' ? null : $observacion);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* La cabecera, por su numero ('INV-000001'). */
        public function get_x_numero($numero){
            $query=$this->db()->prepare("exec buscar_inventario ?");
            $query->bindValue(1,$numero,PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* El detalle + los totales: dos conjuntos de resultados en un viaje. */
        public function get_detalle($codigo_inventario){
            $query=$this->db()->prepare("exec buscar_inventario_detalle ?");
            $query->bindValue(1,$codigo_inventario,PDO::PARAM_INT);
            $query->execute();

            $lineas = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $totales = $query->fetch(PDO::FETCH_ASSOC);

            return array(
                "lineas"  => $this->filas_utf8($lineas),
                "totales" => $totales ? $totales : array()
            );
        }

        /* Las filas que van al Excel. */
        public function get_planilla($codigo_inventario){
            $query=$this->db()->prepare("exec buscar_planilla_inventario ?");
            $query->bindValue(1,$codigo_inventario,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Guardar lo contado. $lineas es un array PHP; aca se pasa a JSON y
           el procedimiento lo lee con OPENJSON. Lo usan por igual la
           importacion del Excel y la edicion a mano de la grilla. */
        public function guardar_detalle($UsuarioID,$codigo_inventario,$lineas){
            $query=$this->db()->prepare("exec GuardarDetalleInventario ?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_inventario,PDO::PARAM_INT);
            $query->bindValue(3,json_encode($lineas),PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Cerrar: genera los ajustes. Es el unico paso que mueve stock. */
        public function cerrar($UsuarioID,$codigo_inventario,$no_contadas,$codigo_motivo_defecto){
            $query=$this->db()->prepare("exec CerrarInventario ?,?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_inventario,PDO::PARAM_INT);
            $query->bindValue(3,$no_contadas,PDO::PARAM_STR);
            $query->bindValue(4,$codigo_motivo_defecto,
                              $codigo_motivo_defecto === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function anular($UsuarioID,$codigo_inventario){
            $query=$this->db()->prepare("exec AnularInventario ?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_inventario,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* El catalogo de motivos de ajuste, para los combos. */
        public function get_motivos(){
            $query=$this->db()->prepare(
                "SELECT codigo_motivo, nombre_motivo, tipo, descripcion
                 FROM dbo.Motivos_Ajuste WHERE fecha_baja IS NULL
                 ORDER BY nombre_motivo");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* El informe de movimientos por periodo. NO es el inventario: es el
           kardex resumido que contesta que habia, que entro, que se vendio,
           que se tiro y que queda. */
        public function get_resumen($codigo_almacen,$desde,$hasta,$codtip){
            $query=$this->db()->prepare("exec buscar_resumen_stock ?,?,?,?");
            $query->bindValue(1,$codigo_almacen,$codigo_almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(2,$desde,         $desde          === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->bindValue(3,$hasta,         $hasta          === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->bindValue(4,$codtip,        $codtip         === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Para el buscador de productos del boton "Agregar producto": lo que
           aparecio en el deposito y no estaba en la planilla. */
        public function buscar_productos($texto){
            $query=$this->db()->prepare(
                "SELECT TOP 20 p.codigo_producto, p.nombre, p.codigo_barras,
                        u.nombre_unidad,
                        CAST(ISNULL(p.requiere_lote,0)      AS INT) AS requiere_lote,
                        CAST(ISNULL(p.requiere_caducidad,0) AS INT) AS requiere_caducidad
                 FROM dbo.productos p
                 LEFT JOIN dbo.unidad_medida u ON u.codigo_unidad = p.codigo_unidad
                 WHERE ISNULL(p.gestiona_stock,0) = 1
                   AND p.fecha_baja IS NULL
                   AND (p.nombre LIKE ? OR p.codigo_barras LIKE ? OR CAST(p.codigo_producto AS VARCHAR(20)) = ?)
                 ORDER BY p.nombre");
            $like = '%' . $texto . '%';
            $query->bindValue(1,$like,PDO::PARAM_STR);
            $query->bindValue(2,$like,PDO::PARAM_STR);
            $query->bindValue(3,$texto,PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
