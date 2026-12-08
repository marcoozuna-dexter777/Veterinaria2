<?php
    /* =====================================================================
       MOTIVOS DE AJUSTE DE STOCK - dbo.Motivos_Ajuste

       Cada ajuste de inventario guarda POR QUE se ajusto. Sin eso no se
       puede contestar "cuanto perdimos por vencimiento este ano", que es
       justamente la pregunta que hace que valga la pena pedir el motivo.

       La tabla vino sembrada con siete motivos (vencimiento, rotura, robo o
       perdida, uso interno, donacion, error de carga, sobrante de conteo) y
       hasta ahora no tenia pantalla: agregar uno nuevo obligaba a entrar a
       la base.

       LA BAJA ES LOGICA, y no es una preferencia: Movimientos_Stock tiene
       una clave foranea a esta tabla, asi que un motivo ya usado no se puede
       borrar sin romper el kardex. Se le pone fecha_baja: deja de ofrecerse
       en los ajustes nuevos y los movimientos viejos siguen explicados.
       ===================================================================== */
    class MotivosAjuste extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        private function filas_utf8($filas){
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) {
                    if (is_string($v) && function_exists('mb_check_encoding')
                        && !mb_check_encoding($v, 'UTF-8')) {
                        $filas[$i][$k] = mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
                    }
                }
            }
            return $filas;
        }

        /* TODOS, incluidos los dados de baja: la pantalla los muestra en
           gris y permite reactivarlos. Un motivo dado de baja por error se
           arregla desde aca y no por SQL. Las pantallas de ajuste, en
           cambio, piden solo los vivos: eso lo hace inventarios.php. */
        public function get_listado(){
            $query=$this->db()->prepare(
                "SELECT codigo_motivo, nombre_motivo, tipo, descripcion, fecha_baja,
                        (SELECT COUNT(*) FROM dbo.Movimientos_Stock ms
                         WHERE ms.codigo_motivo = m.codigo_motivo) AS usos
                 FROM dbo.Motivos_Ajuste m
                 ORDER BY CASE WHEN m.fecha_baja IS NULL THEN 0 ELSE 1 END,
                          m.nombre_motivo");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Codigo vacio = alta. Con valor = edicion.

           El nombre es UNIQUE en la tabla, asi que un repetido salta como
           error del motor; el controlador lo traduce a un mensaje que se
           entienda antes de que eso pase. */
        public function guardar($codigo,$nombre,$tipo,$descripcion){
            if ($codigo === null || $codigo === '' || (int)$codigo === 0) {
                $query=$this->db()->prepare(
                    "INSERT INTO dbo.Motivos_Ajuste (nombre_motivo, tipo, descripcion)
                     VALUES (?, ?, ?);
                     SELECT CAST(SCOPE_IDENTITY() AS INT) AS codigo_motivo;");
                $query->bindValue(1,$nombre,PDO::PARAM_STR);
                $query->bindValue(2,$tipo,PDO::PARAM_STR);
                $query->bindValue(3,$descripcion === '' ? null : $descripcion);
                $query->execute();
                $query->nextRowset();
                $fila = $query->fetch(PDO::FETCH_ASSOC);
                return array("era_alta" => true,
                             "codigo_motivo" => $fila ? (int)$fila["codigo_motivo"] : null);
            }

            $query=$this->db()->prepare(
                "UPDATE dbo.Motivos_Ajuste
                 SET nombre_motivo = ?, tipo = ?, descripcion = ?
                 WHERE codigo_motivo = ?");
            $query->bindValue(1,$nombre,PDO::PARAM_STR);
            $query->bindValue(2,$tipo,PDO::PARAM_STR);
            $query->bindValue(3,$descripcion === '' ? null : $descripcion);
            $query->bindValue(4,(int)$codigo,PDO::PARAM_INT);
            $query->execute();
            return array("era_alta" => false,
                         "codigo_motivo" => (int)$codigo,
                         "filas" => $query->rowCount());
        }

        public function existe_nombre($nombre,$codigo_excluir){
            $query=$this->db()->prepare(
                "SELECT TOP 1 codigo_motivo FROM dbo.Motivos_Ajuste
                 WHERE nombre_motivo = ? AND (? = 0 OR codigo_motivo <> ?)");
            $query->bindValue(1,$nombre,PDO::PARAM_STR);
            $query->bindValue(2,(int)$codigo_excluir,PDO::PARAM_INT);
            $query->bindValue(3,(int)$codigo_excluir,PDO::PARAM_INT);
            $query->execute();
            $fila=$query->fetch(PDO::FETCH_ASSOC);
            return $fila ? (int)$fila["codigo_motivo"] : null;
        }

        public function dar_de_baja($codigo){
            $query=$this->db()->prepare(
                "UPDATE dbo.Motivos_Ajuste SET fecha_baja = SYSDATETIME()
                 WHERE codigo_motivo = ? AND fecha_baja IS NULL");
            $query->bindValue(1,(int)$codigo,PDO::PARAM_INT);
            $query->execute();
            return $query->rowCount();
        }

        public function reactivar($codigo){
            $query=$this->db()->prepare(
                "UPDATE dbo.Motivos_Ajuste SET fecha_baja = NULL
                 WHERE codigo_motivo = ? AND fecha_baja IS NOT NULL");
            $query->bindValue(1,(int)$codigo,PDO::PARAM_INT);
            $query->execute();
            return $query->rowCount();
        }
    }
?>
