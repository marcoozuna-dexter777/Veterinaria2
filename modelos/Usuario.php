<?php
    /* =====================================================================
       USUARIOS

       Las reglas -nombre unico, al menos un rol, no quedarse sin
       administrador, baja logica- estan en los procedimientos de
       conexion/mantenimiento.sql, no aca.

       LO QUE SI VIVE EN ESTE ARCHIVO Y NO PUEDE VIVIR EN LA BASE: el manejo
       de la contrasena.

       Antes se guardaba en texto plano y login_usuario la comparaba dentro
       de la consulta ("... AND contraseña = @pass"). Ahora se guarda el
       hash. Un hash lleva su propia sal adentro, asi que dos hashes de la
       MISMA contrasena son distintos: no se puede comparar con un "=", hay
       que usar password_verify(), y eso obliga a que la comparacion sea en
       PHP.

       LA MIGRACION NO NECESITA QUE NADIE HAGA NADA. La primera vez que cada
       uno entra con su contrasena de siempre, se detecta que lo guardado es
       texto plano, se acepta, y en el mismo momento se reemplaza por el
       hash. Nadie queda afuera y no hay que resetear contrasenas.

       Se usa PASSWORD_BCRYPT y no PASSWORD_DEFAULT a proposito: DEFAULT
       puede cambiar de algoritmo entre versiones de PHP, y el script SQL
       cuenta los que faltan migrar buscando los que NO empiezan con '$2y$'.
       Si el algoritmo cambiara sin avisar, ese conteo mentiria.
       ===================================================================== */
    class Usuario extends Conectar{

        private function db(){
            $conectar = parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        /* La conexion no fija CharacterSet=UTF-8: los textos llegan en
           Windows-1252 y sin convertir un apellido con tilde sale roto. */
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

        /* =================================================================
           LA GRILLA

           FETCH_NUM y no FETCH_ASSOC: `listar` arma el SELECT pegando los
           nomcamp de dbo.campos, y dos columnas pueden llamarse igual. El
           controlador arma las filas por posicion.

           Esta consulta NO DEVOLVIA NADA hasta ahora: los seis camposjoin de
           USUARIOS en dbo.campos eran la palabra 'null', asi que `listar`
           armaba un SELECT sin FROM. El lote 5 de mantenimiento.sql lo
           arregla.
           ================================================================= */
        public function get_usuario(){
            $query = $this->db()->prepare("exec listar 'USUARIOS'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        /* Un usuario y sus roles. Ya NO devuelve la contrasena. */
        public function get_usuario_x_id($codusu){
            $query = $this->db()->prepare("exec buscar_usuario ?");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->execute();

            $usuario = $query->fetchAll(PDO::FETCH_ASSOC);
            $query->nextRowset();
            $roles = $query->fetchAll(PDO::FETCH_ASSOC);

            return array(
                "usuario" => $usuario ? $this->filas_utf8($usuario)[0] : null,
                "roles"   => $this->filas_utf8($roles)
            );
        }

        /* $roles llega como "1,5006". La contrasena llega ya cifrada, o
           vacia en una edicion que no la cambia. */
        public function guardar($UsuarioID, $codusu, $nomusu, $hash, $codemp,
                                $roles, $activo, $es_veterinario, $matricula){
            $query = $this->db()->prepare("exec GuardarActualizarUsuario ?,?,?,?,?,?,?,?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codusu, $codusu === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3, $nomusu, PDO::PARAM_STR);
            $query->bindValue(4, ($hash === null || $hash === '') ? null : $hash);
            $query->bindValue(5, $codemp, $codemp === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(6, $roles, PDO::PARAM_STR);
            $query->bindValue(7, $activo ? 1 : 0, PDO::PARAM_INT);
            $query->bindValue(8, $es_veterinario ? 1 : 0, PDO::PARAM_INT);
            $query->bindValue(9, ($matricula === null || $matricula === '') ? null : $matricula);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Baja LOGICA. El procedimiento no deja darse de baja a uno mismo ni
           dejar el sistema sin administradores. */
        public function eliminar($UsuarioID, $codusu){
            $query = $this->db()->prepare("exec EliminarUsuario ?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codusu, PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function reactivar($UsuarioID, $codusu){
            $query = $this->db()->prepare("exec ReactivarUsuario ?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codusu, PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Recibe la contrasena EN CLARO y la cifra aca. Es el unico lugar
           del sistema que llama a password_hash. */
        public function cambiar_contrasena($UsuarioID, $codusu, $contrasena_en_claro){
            $query = $this->db()->prepare("exec CambiarContrasenaUsuario ?,?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codusu, PDO::PARAM_INT);
            $query->bindValue(3, password_hash($contrasena_en_claro, PASSWORD_BCRYPT), PDO::PARAM_STR);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function hash_de($contrasena_en_claro){
            return password_hash($contrasena_en_claro, PASSWORD_BCRYPT);
        }

        /* Para cuando alguien cambia SU PROPIA contrasena: hay que exigirle
           la actual. Sin eso, cualquiera que se encuentre una sesion abierta
           -una computadora del mostrador sin bloquear- se queda con la
           cuenta cambiandole la contrasena.

           OJO CON EL NOMBRE DE LA COLUMNA. Se llama "contraseña", con ñ, y la
           conexion no fija CharacterSet=UTF-8: el driver traduce el texto de
           la consulta desde la pagina de codigos de Windows, y la ñ escrita
           en UTF-8 son dos bytes que ahi no significan ñ. Nombrarla en el
           SELECT devuelve

               An error occurred translating the query string to UTF-16

           que no se parece en nada a "esa columna no existe" y manda a buscar
           el problema a cualquier otro lado. Por eso va SELECT * y despues se
           busca la columna por el prefijo, que no tiene ñ: asi el nombre
           problematico nunca viaja adentro de la consulta. */
        public function contrasena_es_la_de($codusu, $en_claro){
            $query = $this->db()->prepare(
                "SELECT TOP 1 * FROM dbo.Usuarios WHERE codusu = ?");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->execute();
            $fila = $query->fetch(PDO::FETCH_ASSOC);

            if (!$fila) { return false; }

            $guardado = null;
            foreach ($fila as $columna => $valor) {
                if (strncmp($columna, 'contrase', 8) === 0) { $guardado = $valor; break; }
            }

            return $guardado === null ? false : $this->contrasena_coincide($en_claro, $guardado);
        }

        /* Los empleados, para el combo del formulario. Con el CODIGO, no con
           el nombre concatenado: antes el procedimiento buscaba

               where CONCAT(nomemp,' ',apeemp) = @empleado

           y dos empleados homonimos eran el mismo para el sistema. */
        public function get_empleados(){
            $query = $this->db()->prepare(
                "SELECT codemp, LTRIM(RTRIM(ISNULL(nomemp,'') + ' ' + ISNULL(apeemp,''))) AS nombre
                 FROM dbo.Empleados
                 ORDER BY nomemp, apeemp");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* Los roles vivos, para las casillas del formulario. */
        public function get_roles(){
            $query = $this->db()->prepare(
                "SELECT codrol, nomrol, descripcion
                 FROM dbo.Roles
                 WHERE fecha_baja IS NULL
                 ORDER BY nomrol");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* =================================================================
           PERMISOS POR USUARIO

           Ademas de los del rol. El individual gana sobre el del rol en los
           dos sentidos: se lo puede dar aunque el rol no lo de, y se lo
           puede quitar aunque el rol si lo de. Sin fila individual manda el
           rol. La regla vive en dbo.PuedeEnPantalla, no aca.

           Ver conexion/permisos_usuario.sql.
           ================================================================= */
        public function get_permisos($codusu){
            $query = $this->db()->prepare("exec PermisosDeUsuario ?");
            $query->bindValue(1, $codusu, PDO::PARAM_INT);
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }

        /* $modo es 'SI', 'NO' o 'ROL'. 'ROL' borra la fila individual para
           que vuelva a decidir el rol, que NO es lo mismo que 'NO'. */
        public function cambiar_permiso($UsuarioID, $codusu, $codsubmod, $nomper, $modo){
            $query = $this->db()->prepare("exec CambiarPermisoUsuario ?,?,?,?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codusu,    PDO::PARAM_INT);
            $query->bindValue(3, $codsubmod, PDO::PARAM_INT);
            $query->bindValue(4, $nomper,    PDO::PARAM_STR);
            $query->bindValue(5, $modo,      PDO::PARAM_STR);
            $query->execute();
            $f = $query->fetch(PDO::FETCH_ASSOC);
            return $f === false ? null : $f;
        }

        /* Las cabeceras de la grilla. */
        public function get_cabeceras($nomtab){
            $query = $this->db()->prepare(
                "SELECT c.nomcampver, c.nomcamp1
                 FROM dbo.campos c
                 INNER JOIN dbo.tabla t ON c.codtab = t.codtab
                 WHERE t.nomtab = ? AND c.estado = 'SI'
                 ORDER BY c.orden");
            $query->execute(array($nomtab));
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }


        /* =================================================================
           ENTRAR AL SISTEMA

           Devuelve el mensaje de error, o null si no habia nada que hacer.
           Si entro bien, redirige y corta.

           2026-09-20: antes esto hacia exit() en los tres caminos de fallo, y
           exit() corta la pagina ANTES de imprimir el formulario: se veia una
           PANTALLA EN BLANCO. Paso con el usuario 'manu', que se habia creado
           bien pero sin rol, y login_usuario hacia INNER JOIN con
           UsuariosRoles: cero filas, exit(), pantalla en blanco.

           2026-09-28: ahora la contrasena se verifica aca y el procedimiento
           devuelve por separado si tiene rol. Eso permite distinguir tres
           casos que antes se veian todos iguales:

             - contrasena mal          -> mensaje generico, a proposito;
             - usuario suspendido      -> se lo decimos, porque ya probo que
                                          sabe la contrasena;
             - usuario sin rol         -> idem. Es el caso de 'manu'.

           El mensaje de contrasena incorrecta NO dice cual de los dos fallo:
           decirlo le confirma a cualquiera que un nombre de usuario existe.
           ================================================================= */
        public function login(){

            if (!isset($_POST["enviar"])) { return null; }

            $usuario = isset($_POST["usuario"]) ? trim($_POST["usuario"]) : '';
            $pass    = isset($_POST["pass"])    ? $_POST["pass"]          : '';

            if ($usuario === '' || $pass === '') {
                return "Escribi el usuario y la contraseña.";
            }

            try {
                $query = $this->db()->prepare("exec login_usuario ?");
                $query->bindValue(1, $usuario, PDO::PARAM_STR);
                $query->execute();
                $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            } catch (Exception $e) {
                error_log('[login] ' . $e->getMessage());
                return "No se pudo conectar con el sistema. Intentá de nuevo en un momento.";
            }

            /* Hay nombres de usuario repetidos (hhhh, oeoe, ppppp), todos de
               pruebas viejas. Se prueba la contrasena contra cada uno hasta
               que alguna coincida. */
            $encontrado = null;
            foreach ($filas as $fila) {
                if ($this->contrasena_coincide($pass, $fila["guardado"])) {
                    $encontrado = $fila;
                    break;
                }
            }

            if ($encontrado === null) {
                error_log('[login] sin coincidencia para "' . $usuario . '": '
                        . count($filas) . ' usuario(s) con ese nombre.');
                return "Usuario o contraseña incorrectos.";
            }

            /* Si lo guardado era texto plano -o un hash con parametros
               viejos- se reemplaza ahora, aprovechando que en este instante
               tenemos la contrasena en claro y sabemos que es la correcta.
               Es el unico momento en que se puede hacer sin molestar a nadie.

               Si falla, se entra igual: no poder guardar el hash no es razon
               para dejar a alguien afuera. Queda en el log y se reintenta en
               el proximo login. */
            if ($this->necesita_recifrado($encontrado["guardado"])) {
                try {
                    $this->cambiar_contrasena($encontrado["codusu"], $encontrado["codusu"], $pass);
                } catch (Exception $e) {
                    error_log('[login] no se pudo cifrar la contrasena de '
                            . $encontrado["codusu"] . ': ' . $e->getMessage());
                }
            }

            if ((int)$encontrado["activo"] !== 1) {
                return "Tu usuario está suspendido. Pedile al administrador que lo reactive.";
            }

            if ((int)$encontrado["tiene_rol"] !== 1) {
                error_log('[login] "' . $usuario . '" entro bien pero no tiene ningun rol.');
                return "Tu usuario todavía no tiene ningún rol asignado, así que no puede entrar. "
                     . "Pedile al administrador que te asigne uno.";
            }

            $_SESSION["codusu"]  = $encontrado["codusu"];
            $_SESSION["usuario"] = $encontrado["nomusu"];
            $_SESSION["nomemp"]  = $encontrado["nomemp"];
            $_SESSION["apeemp"]  = $encontrado["apeemp"];
            $_SESSION["nomrol"]  = $encontrado["roles"];

            /* El token contra CSRF. Se genera al entrar y vive lo que vive la
               sesion: los controladores que escriben lo exigen en cada POST. */
            if (!isset($_SESSION["csrf"])) {
                $_SESSION["csrf"] = bin2hex(random_bytes(32));
            }

            /* Nuevo identificador de sesion despues de autenticar: si alguien
               le hizo abrir la pagina con un id de sesion conocido, ese id
               deja de servir en el momento en que la sesion pasa a valer. */
            session_regenerate_id(true);

            header("Location:" . Conectar::ruta() . "vistas/home/");
            exit();
        }

        /* password_get_info() devuelve algo distinto de 0 cuando lo guardado
           tiene forma de hash conocido. Si no la tiene, es una contrasena en
           texto plano de las de antes.

           La comparacion del texto plano usa hash_equals y no "==" : "=="
           tarda distinto segun cuantos caracteres coincidan, y esa diferencia
           de tiempo se puede medir para ir adivinando la contrasena letra por
           letra. hash_equals siempre tarda lo mismo.

           Se prueba tambien contra el valor recortado: el "=" de SQL Server
           ignora los espacios del final, asi que una contrasena guardada con
           espacios de mas entraba igual hasta ahora. */
        private function contrasena_coincide($en_claro, $guardado){
            if (!is_string($guardado) || $guardado === '') { return false; }

            $info = password_get_info($guardado);
            if (!empty($info['algo'])) {
                return password_verify($en_claro, $guardado);
            }

            return hash_equals($guardado, $en_claro)
                || hash_equals(rtrim($guardado), $en_claro);
        }

        private function necesita_recifrado($guardado){
            if (!is_string($guardado) || $guardado === '') { return true; }

            $info = password_get_info($guardado);
            if (empty($info['algo'])) { return true; }          /* texto plano */

            return password_needs_rehash($guardado, PASSWORD_BCRYPT);
        }
    }
?>
