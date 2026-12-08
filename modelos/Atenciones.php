<?php
    /* =====================================================================
       HISTORIA CLINICA

       Una atencion es una visita: fecha, veterinario, motivo, peso,
       temperatura, diagnostico, tratamiento. Alrededor cuelgan dos cosas:
       el CONSUMO INTERNO -lo que se uso y sale del deposito- y las
       APLICACIONES -vacunas y desparasitaciones-.

       EL CONSUMO SALE DEL STOCK DENTRO DE LA MISMA TRANSACCION QUE LA
       ATENCION. Si una ampolla no puede salir, no se guarda la atencion
       tampoco: una historia clinica que dice que se aplico algo que nunca
       salio del deposito es peor que no tener historia.

       Una atencion guardada se puede CORREGIR EN EL TEXTO, pero no se le
       puede agregar consumo ni aplicaciones: eso obligaria a deshacer
       movimientos de stock ya hechos. Si esta mal, se anula.
       ===================================================================== */
    class Atenciones extends Conectar{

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

        /* La grilla generica. FETCH_NUM: `listar` arma el SELECT pegando
           los nomcamp y el controlador arma las filas por posicion. */
        public function get_listado(){
            $query=$this->db()->prepare("exec listar 'atenciones'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        public function get_atenciones($codmasc,$codclie,$vet,$desde,$hasta){
            $query=$this->db()->prepare("exec buscar_atenciones ?,?,?,?,?");
            $query->bindValue(1,$codmasc, $codmasc === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(2,$codclie, $codclie === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3,$vet,     $vet     === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            /* desde y hasta son DATE: 'aaaa-mm-dd' es el formato ANSI y no
               depende del idioma de la conexion. */
            $query->bindValue(4,$desde === '' ? null : $desde);
            $query->bindValue(5,$hasta === '' ? null : $hasta);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* EL NUMERO A PARTIR DEL CODIGO

           El enlace de la grilla manda lo que haya en la primera columna, y
           eso lo decide dbo.campos: hoy es CODIGO ATENCION (4), no NUMERO
           ATENCION (ATN-000004). buscar_atencion busca por numero, asi que
           hace falta traducir. Es un SELECT de una columna por clave
           primaria, no un procedimiento nuevo.

           Mismo caso que en Solicitud de Compra, Compras y Recepcion de
           Mercaderias: ver claude/arreglos-2026-10-17.md. */
        public function get_numero_x_codigo($codigo_atencion){
            $query=$this->db()->prepare("SELECT numero_atencion FROM dbo.Atenciones
                                         WHERE codigo_atencion = ?");
            $query->bindValue(1,$codigo_atencion,PDO::PARAM_INT);
            $query->execute();
            $fila = $query->fetch(PDO::FETCH_ASSOC);
            return $fila === false ? null : $fila["numero_atencion"];
        }

        /* Una atencion entera: cabecera, consumo y aplicaciones. */
        public function get_x_numero($numero){
            $query=$this->db()->prepare("exec buscar_atencion ?");
            $query->bindValue(1,$numero,PDO::PARAM_STR);
            $query->execute();

            $cab = $query->fetch(PDO::FETCH_ASSOC);
            $cab = $cab === false ? null : $this->filas_utf8(array($cab))[0];

            $query->nextRowset();
            $con = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            $query->nextRowset();
            $apl = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            return array("atencion" => $cab, "consumo" => $con, "aplicaciones" => $apl);
        }

        /* LA HISTORIA DE UNA MASCOTA: ficha, atenciones, aplicaciones y la
           curva de peso. Es la pantalla que el veterinario mira antes de
           tocar al animal. */
        public function get_historia($codmasc){
            $query=$this->db()->prepare("exec buscar_historia_mascota ?");
            $query->bindValue(1,$codmasc,PDO::PARAM_INT);
            $query->execute();

            $ficha = $query->fetch(PDO::FETCH_ASSOC);
            $ficha = $ficha === false ? null : $this->filas_utf8(array($ficha))[0];

            $query->nextRowset();
            $at = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            $query->nextRowset();
            $ap = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            $query->nextRowset();
            $pesos = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));

            return array("ficha" => $ficha, "atenciones" => $at,
                         "aplicaciones" => $ap, "pesos" => $pesos);
        }

        public function guardar($UsuarioID,$codigo_atencion,$codmasc,$vet,$almacen,$fecha,$turno,
                                $motivo,$anamnesis,$peso,$temperatura,$diagnostico,$tratamiento,
                                $indicaciones,$proximo_control,$observacion,$consumo,$aplicaciones){
            $query=$this->db()->prepare("exec GuardarAtencion ?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?");
            $query->bindValue(1, $UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2, $codigo_atencion, $codigo_atencion === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3, $codmasc,PDO::PARAM_INT);
            $query->bindValue(4, $vet,     $vet     === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(5, $almacen, $almacen === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            /* Atenciones.fecha es DATETIME: el formato tiene que ser ISO
               8601 CON LA T -'aaaa-mm-ddTHH:MM:SS'-, que es el unico que
               SQL Server lee igual en cualquier idioma. Ver
               claude/fechas-datetime-sqlserver.md. */
            $query->bindValue(6, $fecha === null || $fecha === '' ? null : $fecha);
            $query->bindValue(7, $turno,   $turno   === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(8, $motivo === '' ? null : $motivo);
            $query->bindValue(9, $anamnesis === '' ? null : $anamnesis);
            /* Los numeros van como texto: casteados a float, la
               configuracion regional puede meterles una coma decimal. */
            $query->bindValue(10,$peso        === null ? null : (string)$peso);
            $query->bindValue(11,$temperatura === null ? null : (string)$temperatura);
            $query->bindValue(12,$diagnostico  === '' ? null : $diagnostico);
            $query->bindValue(13,$tratamiento  === '' ? null : $tratamiento);
            $query->bindValue(14,$indicaciones === '' ? null : $indicaciones);
            $query->bindValue(15,$proximo_control === '' ? null : $proximo_control);
            $query->bindValue(16,$observacion === '' ? null : $observacion);
            $query->bindValue(17,json_encode($consumo),PDO::PARAM_STR);
            $query->bindValue(18,json_encode($aplicaciones),PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Anular devuelve el consumo al deposito leyendo los movimientos
           originales, y da de baja las aplicaciones de esa atencion: si la
           consulta no existio, la vacuna tampoco. */
        public function anular($UsuarioID,$codigo_atencion,$motivo){
            $query=$this->db()->prepare("exec AnularAtencion ?,?,?");
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codigo_atencion,PDO::PARAM_INT);
            $query->bindValue(3,$motivo === '' ? null : $motivo);
            $query->execute();

            /* El procedimiento llama por dentro a AnularConsumoAtencion una
               vez por linea, y cada una de esas llamadas deja su propio
               resultado antes del nuestro. Con un solo fetch se leia el
               primero, que no trae la columna devueltos: por eso el cartel
               decia "volvieron 0 movimiento(s)" aunque el stock si volvia.
               Se avanza hasta el resultado que trae la columna. */
            do {
                $fila = $query->fetch(PDO::FETCH_ASSOC);
                if (is_array($fila) && array_key_exists('devueltos', $fila)) { return $fila; }
            } while ($this->siguiente_resultado($query));

            return array();
        }

        /* nextRowset() tira excepcion cuando ya no queda nada por leer, asi
           que se lo encierra para poder usarlo como corte del while. */
        private function siguiente_resultado($query){
            try { return $query->nextRowset(); }
            catch (PDOException $e) { return false; }
        }

        public function buscar_mascotas($texto){
            $query=$this->db()->prepare("exec buscar_mascotas_texto ?");
            $query->bindValue(1,$texto,PDO::PARAM_STR);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function buscar_productos($texto,$codigo_almacen){
            $query=$this->db()->prepare("exec buscar_productos_consumo ?,?");
            $query->bindValue(1,$texto,PDO::PARAM_STR);
            $query->bindValue(2,$codigo_almacen,PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_veterinarios(){
            $query=$this->db()->prepare("exec buscar_veterinarios");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        public function get_tipos_aplicacion(){
            $query=$this->db()->prepare("exec buscar_tipos_aplicacion");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
