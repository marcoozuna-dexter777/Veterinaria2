<?php
    /* =====================================================================
       CAMPOS - la configuracion de las grillas (dbo.tabla + dbo.campos)

       De aca sale QUE columnas muestra cada grilla, EN QUE ORDEN y con que
       titulo. Es la tabla que, mal cargada, deja una grilla vacia con cara
       de "se borraron los datos": el 2026-09-26 habia 18 de 27 asi.

       Las reglas estan en los procedimientos de conexion/campos_admin.sql,
       no aca. Este modelo solo los llama.
       ===================================================================== */
    class Campos extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* La conexion no fija CharacterSet=UTF-8: los textos llegan en
           Windows-1252 y sin convertir un titulo con tilde sale con el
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

        /* El semaforo de todas las grillas. */
        public function get_diagnostico($nomtab = null){
            $query=$this->db()->prepare("exec diagnosticar_grillas ?");
            $query->bindValue(1,$nomtab,$nomtab === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Los campos de una grilla + el FROM, en un solo viaje. */
        public function get_campos($nomtab){
            $query=$this->db()->prepare("exec buscar_campos_tabla ?");
            $query->bindValue(1,$nomtab,PDO::PARAM_STR);
            $query->execute();

            $campos = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $join   = $query->fetchAll(PDO::FETCH_ASSOC);

            return array(
                "campos"     => $this->filas_utf8($campos),
                "camposjoin" => $join ? $this->a_utf8($join[0]["camposjoin"]) : null
            );
        }

        /* Guardar el orden y las banderas. $lineas viene EN EL ORDEN en que
           quedo la lista despues de arrastrar; el procedimiento saca de ahi
           el campo `orden`. */
        public function guardar($nomtab,$lineas,$camposjoin){
            $query=$this->db()->prepare("exec GuardarCamposTabla ?,?,?");
            $query->bindValue(1,$nomtab,PDO::PARAM_STR);
            $query->bindValue(2,json_encode($lineas),PDO::PARAM_STR);
            $query->bindValue(3,$camposjoin === null || $camposjoin === '' ? null : $camposjoin);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function reparar($nomtab = null, $simular = 0){
            $query=$this->db()->prepare("exec RepararOrdenCampos ?,?");
            $query->bindValue(1,$nomtab,$nomtab === null ? PDO::PARAM_NULL : PDO::PARAM_STR);
            $query->bindValue(2,$simular ? 1 : 0,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Generar la configuracion de una tabla que todavia no la tiene. */
        public function registrar($nomtab,$rehacer,$max){
            $query=$this->db()->prepare("exec RegistrarTablaYCampos ?,?,?");
            $query->bindValue(1,$nomtab,PDO::PARAM_STR);
            $query->bindValue(2,$rehacer ? 1 : 0,PDO::PARAM_INT);
            $query->bindValue(3,$max,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Las tablas y vistas de la base que TODAVIA no estan registradas:
           alimenta el combo de "generar una grilla nueva". */
        public function get_tablas_sin_registrar(){
            $sql = "SELECT o.name AS nomtab, o.type_desc
                    FROM sys.objects o
                    WHERE o.type IN ('U','V') AND o.is_ms_shipped = 0
                      AND o.name NOT IN ('campos','tabla','filtro','TablaTemporalFiltros')
                      AND NOT EXISTS (SELECT 1 FROM dbo.tabla t WHERE t.nomtab = o.name)
                    ORDER BY o.name";
            $query=$this->db()->prepare($sql);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* LA PRUEBA DE FUEGO: correr `listar` de verdad.

           El diagnostico mira la configuracion; esto ejecuta la consulta.
           Son cosas distintas: una grilla puede cumplir las seis reglas y
           fallar igual porque el camposjoin nombra una tabla que no existe
           o una columna quedo ambigua. Por eso la pantalla tiene el boton.

           Devuelve cuantas filas trajo, o el error tal cual. */
        public function probar($nomtab){
            try {
                $query=$this->db()->prepare("exec listar ?");
                $query->bindValue(1,$nomtab,PDO::PARAM_STR);
                $query->execute();
                $filas = $query->fetchAll(PDO::FETCH_NUM);

                return array(
                    "ok"       => true,
                    "filas"    => count($filas),
                    "columnas" => count($filas) ? count($filas[0]) : 0,
                    "muestra"  => array_slice(array_map(function($f){
                                      return array_map(array($this,'a_utf8'), $f);
                                  }, $filas), 0, 3)
                );
            } catch (Exception $e) {
                return array("ok" => false, "error" => $e->getMessage());
            }
        }
    }
?>
