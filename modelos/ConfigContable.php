<?php
    /* =====================================================================
       CORRESPONDENCIAS CONTABLES

       Contra que cuenta se imputa cada cosa del sistema. Es lo que hace
       posible que los asientos se carguen solos: sin esto el generador no
       tiene donde imputar.

       Dos tablas porque hay dos clases de correspondencia:
         dbo.Config_Contable   las cuentas fijas (clientes, IVA debito 10%...)
         dbo.Cuentas_Catalogo  una cuenta por fila de un catalogo

       TODOS LOS exec VAN CON PARAMETROS CON NOMBRE: una lista posicional se
       corre en silencio si alguien agrega un parametro al procedimiento.

       buscar_config_contable DEVUELVE TRES CONJUNTOS DE RESULTADOS -las
       claves, las filas de catalogo y las cuentas elegibles- y hay que
       avanzar con nextRowset() para llegar al segundo y al tercero. Sin
       eso llega solo el primero y la pantalla sale a medias SIN NINGUN
       ERROR, que es la peor forma de fallar.
       ===================================================================== */
    class ConfigContable extends Conectar{

        private function db(){
            $conectar = parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        private function utf8($filas){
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

        /* Junta todos los conjuntos que devuelva el procedimiento, salteando
           los vacios que deja un SET NOCOUNT o un INSERT. */
        private function conjuntos($query, $cuantos){
            $r = array();
            do {
                if ($query->columnCount() > 0) {
                    $r[] = $this->utf8($query->fetchAll(PDO::FETCH_ASSOC));
                    if (count($r) >= $cuantos) { break; }
                }
            } while ($query->nextRowset());

            while (count($r) < $cuantos) { $r[] = array(); }
            return $r;
        }

        public function get_todo(){
            $query = $this->db()->prepare("exec buscar_config_contable");
            $query->execute();
            $c = $this->conjuntos($query, 3);
            return array("sistema" => $c[0], "catalogo" => $c[1], "cuentas" => $c[2]);
        }

        /* Que falta para poder generar asientos: la lista y el resumen. */
        public function get_estado(){
            $query = $this->db()->prepare("exec estado_config_contable");
            $query->execute();
            $c = $this->conjuntos($query, 2);
            return array("items" => $c[0],
                         "resumen" => isset($c[1][0]) ? $c[1][0] : array());
        }

        public function guardar($tipo, $clave, $codigo_mapeo, $codigo_cuenta, $codusu){
            $query = $this->db()->prepare(
                "exec GuardarConfigContable @tipo = :t, @clave = :cl, @codigo_mapeo = :cm,
                                            @codigo_cuenta = :cc, @codusu = :u");
            $query->bindValue(':t', $tipo, PDO::PARAM_STR);

            if ($clave === null || $clave === '') { $query->bindValue(':cl', null, PDO::PARAM_NULL); }
            else { $query->bindValue(':cl', $clave, PDO::PARAM_STR); }

            if ($codigo_mapeo === null || $codigo_mapeo === '') { $query->bindValue(':cm', null, PDO::PARAM_NULL); }
            else { $query->bindValue(':cm', (int)$codigo_mapeo, PDO::PARAM_INT); }

            /* Vacio = dejarla sin mapear. No es lo mismo que cero. */
            if ($codigo_cuenta === null || $codigo_cuenta === '' || (int)$codigo_cuenta === 0) {
                $query->bindValue(':cc', null, PDO::PARAM_NULL);
            } else {
                $query->bindValue(':cc', (int)$codigo_cuenta, PDO::PARAM_INT);
            }

            $query->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $query->execute();
            $c = $this->conjuntos($query, 1);
            return isset($c[0][0]["filas"]) ? (int)$c[0][0]["filas"] : 0;
        }

        public function confirmar_todo($codusu){
            $query = $this->db()->prepare("exec ConfirmarTodoConfigContable @codusu = :u");
            $query->bindValue(':u', (int)$codusu, PDO::PARAM_INT);
            $query->execute();
            $c = $this->conjuntos($query, 1);
            return isset($c[0][0]["filas"]) ? (int)$c[0][0]["filas"] : 0;
        }
    }
?>
