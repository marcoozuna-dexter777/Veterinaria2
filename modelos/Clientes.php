<?php
    /* =====================================================================
       CLIENTES - los duenos de las mascotas

       Las reglas -documento unico entre clientes vivos, no dar de baja un
       cliente con mascotas activas, baja logica- estan en los
       procedimientos de conexion/clientes_mascotas.sql, no aca: este modelo
       solo los llama.

       Todo usa ERRMODE_EXCEPTION: un THROW del procedimiento tiene que
       llegar al controlador como excepcion. Sin eso execute() devuelve
       false en silencio y el usuario ve "guardado" sobre algo que no se
       guardo (ver compras_guardar_roto).
       ===================================================================== */
    class Clientes extends Conectar{

        private function db(){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* La conexion no fija CharacterSet=UTF-8: los textos llegan en
           Windows-1252 y sin convertir un nombre con tilde sale con el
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
            $query=$this->db()->prepare("exec listar 'CLIENTES'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* La cabecera + las mascotas del cliente: dos conjuntos de
           resultados en un solo viaje. */
        public function get_x_id($codclie){
            $query=$this->db()->prepare("exec buscar_cliente ?");
            $query->bindValue(1,$codclie,PDO::PARAM_INT);
            $query->execute();

            $cliente  = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $mascotas = $query->fetchAll(PDO::FETCH_ASSOC);

            return array(
                "cliente"  => $cliente ? $this->filas_utf8($cliente)[0] : null,
                "mascotas" => $this->filas_utf8($mascotas)
            );
        }

        /* Alta y edicion en el mismo procedimiento: $codclie en 0 o null es
           alta. Devuelve el codigo, que el alta necesita para seguir. */
        /* POR NOMBRE Y NO POR POSICION.

           Antes esto era "exec GuardarCliente ?,?,?,?,?,?,?,?,?,?,?" con once
           signos de pregunta. Con los cinco campos fiscales el procedimiento
           pasa a dieciseis parametros, y una lista posicional de dieciseis es
           como se corren los valores sin que nadie se entere: el error que
           devuelve SQL Server es "Error al convertir el tipo de datos
           nvarchar a int" y no dice cual se corrio. Ya paso varias veces en
           este proyecto -vacunas, turnos, atenciones- y la regla que se
           adopto es que todo exec va por nombre.

           @documento NO se manda: el procedimiento lo arma solo a partir de
           @ruc y @dv, para que la columna vieja -que usan el control de
           repetidos y el buscador de duenos de Mascotas- quede siempre al dia
           con un unico dato de verdad. */
        public function guardar($UsuarioID,$codclie,$nomclie,$direclie,
                                $telclie,$telclie2,$mailclie,$codciu,$codesta,$observacion,
                                $tipo_documento,$ruc,$dv,$razon_social,$condicion_iva){

            $query=$this->db()->prepare(
                "exec GuardarCliente @UsuarioID=:usuario, @codclie=:codclie,
                                     @nomclie=:nomclie, @direclie=:direclie,
                                     @telclie=:telclie, @telclie2=:telclie2,
                                     @mailclie=:mailclie, @codciu=:codciu,
                                     @codesta=:codesta, @observacion=:observacion,
                                     @tipo_documento=:tipo_documento, @ruc=:ruc,
                                     @dv=:dv, @razon_social=:razon_social,
                                     @condicion_iva=:condicion_iva");

            $query->bindValue(':usuario', $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(':codclie', $codclie, $codclie === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(':nomclie', $nomclie, PDO::PARAM_STR);
            $query->bindValue(':direclie',    $direclie    === '' ? null : $direclie);
            $query->bindValue(':telclie',     $telclie     === '' ? null : $telclie);
            $query->bindValue(':telclie2',    $telclie2    === '' ? null : $telclie2);
            $query->bindValue(':mailclie',    $mailclie    === '' ? null : $mailclie);
            $query->bindValue(':codciu',  $codciu,  $codciu  === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(':codesta', $codesta, $codesta === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(':observacion', $observacion === '' ? null : $observacion);

            $query->bindValue(':tipo_documento', $tipo_documento === '' ? null : $tipo_documento);
            $query->bindValue(':ruc',            $ruc            === '' ? null : $ruc);
            /* El DV se manda como entero o como NULL, nunca como cadena vacia:
               un '' en un TINYINT entra como 0, y 0 ES un digito verificador
               valido. Mandarlo por descuido haria fallar el control del
               procedimiento con un mensaje que no se entiende. */
            $query->bindValue(':dv', $dv, $dv === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(':razon_social',  $razon_social  === '' ? null : $razon_social);
            $query->bindValue(':condicion_iva', $condicion_iva === '' ? null : $condicion_iva);

            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Baja LOGICA. El procedimiento no deja si tiene mascotas activas. */
        public function eliminar($UsuarioID,$codclie){
            $query=$this->db()->prepare("exec EliminarCliente ?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codclie,PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Buscador para el combo de dueno del formulario de mascotas: busca
           por nombre, documento o telefono, que es por lo que se pregunta
           en el mostrador. */
        public function buscar_texto($texto){
            $query=$this->db()->prepare("exec buscar_clientes_texto ?");
            $query->bindValue(1,$texto,PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
