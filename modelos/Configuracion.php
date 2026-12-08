<?php
    /* =====================================================================
       CONFIGURACION DEL SISTEMA - dbo.Configuracion

       Una tabla de clave y valor. La leen muchos lugares a traves de
       dbo.ObtenerConfiguracion(clave, default): los dias de aviso de
       vencimiento, la politica de lote de salida, la moneda base, los dias
       de consumo y de cobertura de la reposicion, y los datos de la
       veterinaria que salen impresos en recetas y certificados.

       Hasta ahora no habia pantalla: todo eso se cambiaba por SQL. Por eso
       el encabezado de los documentos salia casi vacio en una instalacion
       nueva.

       ESTA PANTALLA SOLO CAMBIA EL VALOR DE UNA CLAVE QUE YA EXISTE. No crea
       ni borra claves: una clave nueva la crea el codigo que la va a leer,
       con su valor por omision. Si la pantalla pudiera inventar claves, se
       llenaria de nombres mal escritos que nadie lee.
       ===================================================================== */
    class Configuracion extends Conectar{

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

        /* SELECT * y no una lista de columnas: la tabla puede tener
           descripcion, fecha_modificacion o lo que se le haya agregado, y la
           pantalla muestra lo que encuentre en vez de romperse. */
        public function get_listado(){
            $query=$this->db()->prepare(
                "SELECT * FROM dbo.Configuracion ORDER BY clave");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_valor($clave){
            $query=$this->db()->prepare(
                "SELECT valor FROM dbo.Configuracion WHERE clave = ?");
            $query->bindValue(1,$clave,PDO::PARAM_STR);
            $query->execute();
            $fila=$query->fetch(PDO::FETCH_ASSOC);
            return $fila ? $fila["valor"] : null;
        }

        /* Devuelve cuantas filas toco: 0 significa que la clave no existe, y
           el controlador lo contesta como tal en vez de decir que guardo. */
        public function guardar($clave,$valor){
            $query=$this->db()->prepare(
                "UPDATE dbo.Configuracion SET valor = ? WHERE clave = ?");
            $query->bindValue(1,$valor,PDO::PARAM_STR);
            $query->bindValue(2,$clave,PDO::PARAM_STR);
            $query->execute();
            return $query->rowCount();
        }
    }
?>
