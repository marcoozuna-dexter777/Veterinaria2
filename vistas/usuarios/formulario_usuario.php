<?php
/* =========================================================================
   FORMULARIO DE USUARIOS

   QUE CAMBIO Y POR QUE

   1. El rol viajaba como TEXTO ("Administrador") y el empleado como nombre y
      apellido pegados ("Juan Perez"). El procedimiento despues buscaba el
      codigo por ese texto:

          set @codemp = (select codemp from empleados
                         where CONCAT(nomemp,' ',apeemp) = @empleado)

      Dos empleados homonimos eran el mismo para el sistema, y renombrar un
      rol rompia todos los usuarios que lo tuvieran. Ahora viajan los
      codigos.

   2. El combo de rol dejaba elegir UNO. La tabla UsuariosRoles siempre
      permitio varios, y de hecho hay usuarios con dos (antcuy es
      Administrador y Jefe de Area). Con un combo simple, editar a antcuy le
      borraba uno de los dos sin avisar. Ahora son casillas.

   3. El campo de contrasena era obligatorio SIEMPRE, tambien al editar: para
      cambiarle el nombre a alguien habia que volver a escribir su
      contrasena, que ademas venia precargada desde el servidor en texto
      plano. Ahora en edicion se deja vacio para no tocarla.

   4. Habia un campo oculto codususe con el usuario de la sesion. Cualquiera
      podia cambiarlo desde el navegador y guardar en nombre de otro. Se
      elimino: el controlador lo toma de la sesion.

   5. Los combos abrian dos conexiones a SQL Server desde el HTML, con
      sqlsrv_query suelto en medio del formulario. Ahora los datos los trae
      el JS de un solo pedido al controlador (op=combos).
   ========================================================================= */

/* Token anti-CSRF, compartido con los otros modulos. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<div id="modalusuario" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true">
    <div class="modal-dialog modal-lg">
        <div class="modal-content">

            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo">Usuario</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="usuario_form" autocomplete="off">
                <div class="modal-body">

                    <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                    <!-- Vacio = alta. Con valor = edicion. -->
                    <input type="hidden" id="codusu" name="codusu" value=""/>

                    <!-- Donde aparecen los errores que devuelve el servidor.
                         Va arriba del todo y con role="alert" para que un
                         lector de pantalla lo anuncie al aparecer. -->
                    <div id="usuario_error" class="alert alert-danger d-none" role="alert"></div>

                    <div class="row gy-3">

                        <div class="col-md-6">
                            <label for="nomusu" class="form-label">Usuario</label>
                            <input type="text" class="form-control" id="nomusu" name="nomusu"
                                   maxlength="100" required autocomplete="off"/>
                            <div class="form-text">Con el que entra al sistema. Al menos 3 letras.</div>
                        </div>

                        <div class="col-md-6">
                            <label for="codemp" class="form-label">Empleado</label>
                            <select class="form-select" id="codemp" name="codemp">
                                <option value="">— sin empleado —</option>
                            </select>
                        </div>

                        <div class="col-md-6">
                            <label for="contrasena" class="form-label">Contraseña</label>
                            <input type="password" class="form-control" id="contrasena" name="contrasena"
                                   minlength="8" autocomplete="new-password"/>
                            <div class="form-text" id="ayuda_contrasena">
                                Al menos 8 caracteres.
                            </div>
                        </div>

                        <div class="col-md-6">
                            <label for="contrasena2" class="form-label">Repetir contraseña</label>
                            <input type="password" class="form-control" id="contrasena2"
                                   autocomplete="new-password"/>
                        </div>

                        <div class="col-12">
                            <fieldset>
                                <legend class="form-label fs-6">Roles</legend>
                                <div class="form-text mb-2">
                                    Un usuario sin ningún rol no puede entrar. Se puede marcar más de uno.
                                </div>
                                <div id="lista_roles" class="row gy-1"></div>
                            </fieldset>
                        </div>

                        <div class="col-md-4">
                            <div class="form-check form-switch">
                                <input class="form-check-input" type="checkbox" id="activo" name="activo"
                                       value="1" checked/>
                                <label class="form-check-label" for="activo">Puede entrar al sistema</label>
                            </div>
                            <div class="form-text">
                                Destildado queda suspendido: sigue existiendo y no puede entrar.
                            </div>
                        </div>

                        <div class="col-md-4">
                            <div class="form-check form-switch">
                                <input class="form-check-input" type="checkbox" id="es_veterinario"
                                       name="es_veterinario" value="1"/>
                                <label class="form-check-label" for="es_veterinario">Es veterinario</label>
                            </div>
                        </div>

                        <div class="col-md-4">
                            <label for="matricula" class="form-label">Matrícula</label>
                            <input type="text" class="form-control" id="matricula" name="matricula"
                                   maxlength="30" disabled/>
                            <div class="form-text">Se imprime en recetas y certificados.</div>
                        </div>

                    </div>
                </div>

                <!-- El pie tiene la baja a la IZQUIERDA, separada de Guardar por
                     todo el ancho del modal: son acciones de distinto peso y
                     una esta al lado de la otra invita al clic equivocado.
                     type="button" a proposito: adentro de un <form>, un boton
                     sin type es submit y daria de baja al apretar Enter en
                     cualquier campo.

                     Arranca escondido. El JS lo muestra solo en una edicion:
                     en un alta no hay nada que dar de baja. -->
                <div class="modal-footer justify-content-between">
                    <div class="d-flex gap-2">
                        <button type="button" class="btn btn-outline-danger d-none" id="btnbaja">
                            Dar de baja este usuario
                        </button>
                        <?php /* Cambiar la contrasena de OTRO. Se puede hacer tambien escribiendo
                                 una arriba, en el campo Contraseña, pero eso manda el registro
                                 entero: nombre, empleado, roles y matricula. Si algo del
                                 formulario quedo mal cargado, se guarda mal tambien. Este boton
                                 toca la contrasena y nada mas.

                                 Igual que el de baja: type="button" a proposito, porque adentro
                                 de un <form> un boton sin type es submit y guardaria el usuario
                                 al apretar Enter en cualquier campo. Y arranca escondido: en un
                                 alta todavia no hay a quien cambiarsela. */ ?>
                        <button type="button" class="btn btn-outline-secondary d-none" id="btncontrasena">
                            Cambiar su contraseña
                        </button>
                    </div>
                    <div>
                        <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                        <button type="submit" class="btn btn-primary" id="btnguardar">Guardar</button>
                    </div>
                </div>
            </form>

        </div>
    </div>
</div>
