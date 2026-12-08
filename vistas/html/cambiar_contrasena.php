<?php
/* =========================================================================
   MODAL PARA CAMBIAR LA CONTRASEÑA

   UNO SOLO PARA LOS DOS CASOS:

     a) CADA UNO LA SUYA. Se abre desde el menu del usuario, arriba a la
        derecha. Pide la contrasena ACTUAL ademas de la nueva.

     b) UN ADMINISTRADOR LA DE OTRO. Se abre desde la pantalla Usuarios,
        con el registro de esa persona abierto. No pide la actual -el
        administrador no la sabe, esa es justamente la situacion-, pero
        avisa en pantalla de quien es la cuenta que se esta tocando.

   POR QUE PIDE LA ACTUAL CUANDO ES LA PROPIA: sin eso, cualquiera que se
   encuentre una sesion abierta -la computadora del mostrador sin bloquear-
   se queda con la cuenta cambiandole la contrasena. Quien decide esto NO es
   esta pantalla: lo exige el controlador. Aca solo se muestra el campo.

   DONDE VIVE: lo incluye vistas/html/header.php, que esta en las 49
   pantallas, asi que el modal existe en todas sin tocar ninguna. Va
   DESPUES de </header> a proposito: un modal de Bootstrap adentro de la
   barra superior, que esta posicionada, se recorta.

   LO QUE ESTE ARCHIVO NO HACE: no cifra nada ni decide si la contrasena
   sirve. Eso pasa en el servidor (controladores/usuario.php, caso
   cambiar_contrasena, y modelos/Usuario.php, que es el unico lugar que
   llama a password_hash). Las comprobaciones del navegador son para avisar
   rapido, no son la seguridad.
   ========================================================================= */

/* Token anti-CSRF, el mismo que usan los demas modulos. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<div id="modalcontrasena" class="modal fade" tabindex="-1"
     aria-labelledby="lblcontrasena" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <h5 class="modal-title" id="lblcontrasena">Cambiar mi contraseña</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="contrasena_form" autocomplete="off">
                <div class="modal-body">

                    <input type="hidden" name="csrf" id="pwd_csrf"
                           value="<?php echo $_SESSION["csrf"]; ?>"/>

                    <!-- A quien se le cambia. Arranca en el usuario de la
                         sesion; la pantalla Usuarios lo pisa con otro. -->
                    <input type="hidden" name="codusu" id="pwd_codusu"
                           value="<?php echo (int)$_SESSION["codusu"]; ?>"/>

                    <!-- El de la sesion, aparte y de solo lectura para el JS:
                         es con lo que compara para saber si la cuenta es
                         propia o ajena, y asi mostrar o no la actual. -->
                    <input type="hidden" id="pwd_yo"
                           value="<?php echo (int)$_SESSION["codusu"]; ?>"/>

                    <!-- role="alert" para que un lector de pantalla lo
                         anuncie solo al aparecer. -->
                    <div id="pwd_error" class="alert alert-danger d-none" role="alert"></div>

                    <!-- Solo cuando la cuenta es de otra persona. -->
                    <div id="pwd_ajeno" class="alert alert-warning d-none" role="alert"></div>

                    <div class="mb-3" id="pwd_bloque_actual">
                        <label for="pwd_actual" class="form-label">Contraseña actual</label>
                        <input type="password" class="form-control" id="pwd_actual" name="actual"
                               autocomplete="current-password"/>
                    </div>

                    <div class="mb-3">
                        <label for="pwd_nueva" class="form-label">Contraseña nueva</label>
                        <input type="password" class="form-control" id="pwd_nueva" name="nueva"
                               minlength="8" autocomplete="new-password"/>
                        <div class="form-text">Al menos 8 caracteres.</div>
                    </div>

                    <div class="mb-0">
                        <label for="pwd_nueva2" class="form-label">Repetir la contraseña nueva</label>
                        <input type="password" class="form-control" id="pwd_nueva2"
                               minlength="8" autocomplete="new-password"/>
                        <!-- Sin name: esta repeticion no viaja al servidor,
                             es solo para no guardar un error de tipeo. -->
                    </div>

                </div>

                <div class="modal-footer">
                    <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
                    <button type="submit" class="btn btn-primary" id="pwd_guardar">Guardar</button>
                </div>
            </form>

        </div>
    </div>
</div>
