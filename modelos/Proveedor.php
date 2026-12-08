<?php
    class Proveedor extends Conectar{

        /* Los textos llegan de SQL Server en Windows-1252 y la pagina es
           UTF-8. Sin convertir, un proveedor con tilde sale con el caracter
           de reemplazo, y json_encode() directamente devuelve FALSE. Mismo
           helper que en modelos/Marcas.php y modelos/Compras.php. */
        private function a_utf8($v){
            if (!is_string($v)) { return $v; }
            if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
            return $v;
        }

        public function get_prov(){
            $conectar=parent::Conexion();
            $sql="exec listar 'PROVEEDORES'";
            $query=$conectar->prepare($sql);
            $query->execute();
            return $query->fetchAll(PDO::FETCH_ASSOC);
        }

        public function eliminar_prov($UsuarioID,$codprov)
        {
            $conectar=parent::Conexion();
            /* Sin ERRMODE_EXCEPTION, un error del procedimiento -no tenes
               permiso, esta en uso, no existe- se tragaba en silencio:
               execute() devolvia false, el controlador no se enteraba y el
               usuario veia "Registro Eliminado" sobre algo que seguia ahi. */
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            $sql="exec EliminarProveedor ?,?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codprov,PDO::PARAM_INT);
            $query->execute();
        }

        /* =================================================================
           ALTA Y MODIFICACION

           QUE HABIA ACA, Y POR QUE EL GUARDADO PARECIA NO ANDAR

           Este metodo tenia lineas de depuracion que quedaron puestas:

               var_dump($UsuarioID, $codprov, $nomprov, ...);
               ...
               echo "Proveedor guardado correctamente.";
               } catch (PDOException $e) {
                   echo "Error al guardar proveedor: " . $e->getMessage();
               }

           var_dump y echo escriben en la RESPUESTA. El controlador despues
           agrega su JSON, asi que al navegador le llegaba esto:

               string(1) "7" string(4) "1010" ... Proveedor guardado
               correctamente.{"success":true}

           y guardar() pide dataType:"json". Eso no es JSON, asi que jQuery se
           iba por error(): el modal no se cerraba, la grilla no se recargaba
           y no salia ningun cartel. El proveedor SI se guardaba. De ahi que
           pareciera que no anda y que el registro apareciera igual al
           recargar la pagina.

           El catch era peor que el var_dump, porque se comia la excepcion. Si
           el procedimiento tiraba "No tienes permiso para guardar o
           actualizar", esto lo imprimia como texto y volvia normalmente: el
           try/catch del controlador no se enteraba y el sistema contestaba
           success sobre algo que no se guardo. Ahora la excepcion sube y la
           traduce el controlador, que es quien decide que ve el usuario.

           ERRMODE_EXCEPTION se queda: sin el, execute() devuelve false en
           silencio y un fallo del procedimiento pasa por guardado exitoso.

           (Arriba de este metodo habia ademas una copia entera del mismo,
           comentada con //, de antes de que se le agregara el try. Se saco:
           dos versiones del mismo metodo en el mismo archivo solo sirven para
           que la proxima correccion se le haga a la que no corre.)
           ================================================================= */
        public function insert_prov($UsuarioID,$codprov,$nomprov,$contacto,$telefono,$email,
                                    $direccion,$codciu,$CodigoPostal,$pais,$ruc,$sitioWeb,$codesta){
            $conectar = parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql = "exec GuardarActualizarProveedores ?,?,?,?,?,?,?,?,?,?,?,?,?";
            $query = $conectar->prepare($sql);

            $query->bindValue(1,$UsuarioID,PDO::PARAM_INT);
            $query->bindValue(2,$codprov);
            $query->bindValue(3,$nomprov);
            $query->bindValue(4,$contacto);
            $query->bindValue(5,$telefono);
            $query->bindValue(6,$email);
            $query->bindValue(7,$direccion);
            $query->bindValue(8,$codciu);
            $query->bindValue(9,$CodigoPostal);
            $query->bindValue(10,$pais);
            $query->bindValue(11,$ruc);
            $query->bindValue(12,$sitioWeb);
            $query->bindValue(13,$codesta);

            $query->execute();
        }

        /* Un proveedor para el modal.

           Tres cambios chicos, los tres para que un fallo se vea en vez de
           terminar en un modal vacio:

           1. "exec buscar_prov ?" y no "buscar_prov ?". Sin el exec, la
              sentencia depende de que el driver adivine que es una llamada a
              procedimiento. El resto de los modelos ya lo escribe con exec.
           2. ERRMODE_EXCEPTION: sin el, un error del procedimiento devuelve
              false y el modal se abre en blanco sin decir por que.
           3. La conversion a UTF-8: json_encode() devuelve FALSE ante un byte
              que no sea UTF-8 valido, asi que un proveedor con una tilde en
              el nombre o la direccion dejaba el cuerpo de la respuesta VACIO. */
        public function get_prov_x_id($codprov){
            $conectar=parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

            $sql="exec buscar_prov ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$codprov,PDO::PARAM_INT);
            $query->execute();

            $filas=$query->fetchAll(PDO::FETCH_ASSOC);
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

        /* Titulos de la grilla.

           Era la MISMA consulta a dbo.campos escrita a mano en los doce
           modelos. Ahora la hace buscar_cabeceras y aca solo se la llama.

           El ORDER BY vive dentro del procedimiento, igual que en listar: si
           las dos consultas no ordenan por lo mismo, los titulos salen en un
           orden y las celdas en otro. Eso es lo que pasaba en Ciudad.

           a_utf8 sobre cada titulo no es decorativo: vienen en Windows-1252 y
           la pagina es UTF-8. Sin convertir, "CODIGO" con tilde llega roto al
           DOM... y el filtro le manda al procedimiento el texto de la cabecera
           TAL COMO ESTA EN EL DOM, asi que nunca coincide con
           campos.nomcampver y el filtro devuelve cero filas sin dar error. */
        public function get_cabeceras($nombre_tabla){
            $conectar=parent::Conexion();
            $sql="exec buscar_cabeceras ?";
            $query=$conectar->prepare($sql);
            $query->bindValue(1,$nombre_tabla);
            $query->execute();

            $salida=array();
            foreach ($query->fetchAll(PDO::FETCH_ASSOC) as $fila) {
                $salida[] = $this->a_utf8($fila["nomcampver"]);
            }
            return $salida;
        }
    }
?>
