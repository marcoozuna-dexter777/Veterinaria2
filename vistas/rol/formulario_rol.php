<?php
/* =========================================================================
   FORMULARIO DE ROLES

   QUE CAMBIO

   1. Se fue el campo oculto codususe con el usuario de la sesion: cualquiera
      podia cambiarlo desde el navegador y guardar en nombre de otro. El
      controlador lo toma de la sesion.

   2. El combo de estado listaba los VEINTE estados de dbo.Estados, que es un
      cajon de sastre compartido con pedidos y tareas: 'Enviado',
      'Entregado', 'En Progreso', 'Verificación Pendiente'. Ninguno de esos
      significa nada para un rol. De ahi que el rol Administrador figure hoy
      como 'Procesando'. Ahora se ofrecen solo Activo e Inactivo.

   3. La descripcion era obligatoria (required) sin razon. Un rol se entiende
      por el nombre; obligar a escribir algo lleva a que la gente escriba
      cualquier cosa, que es literalmente lo que paso ('gfhfghfghf').
   ========================================================================= */

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<div id="modalrol" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true">
    <div class="modal-dialog">
        <div class="modal-content">

            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo">Rol</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="rol_form" autocomplete="off">
                <div class="modal-body">

                    <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
                    <input type="hidden" id="codrol" name="codrol" value=""/>

                    <div id="rol_error" class="alert alert-danger d-none" role="alert"></div>

                    <div class="row gy-3">

                        <div class="col-12">
                            <label for="nomrol" class="form-label">Nombre del rol</label>
                            <input type="text" class="form-control" id="nomrol" name="nomrol"
                                   maxlength="100" required/>
                        </div>

                        <div class="col-12">
                            <label for="descripcion" class="form-label">Descripción</label>
                            <textarea class="form-control" id="descripcion" name="descripcion"
                                      maxlength="255" rows="2"></textarea>
                            <div class="form-text">
                                Qué puede hacer quien tenga este rol. Opcional.
                            </div>
                        </div>

                        <div class="col-md-6">
                            <label for="codesta" class="form-label">Estado</label>
                            <select class="form-select" id="codesta" name="codesta" required>
                                <option value="">Seleccioná un estado</option>
                            </select>
                        </div>

                        <div class="col-12">
                            <p class="text-muted mb-0" id="rol_en_uso"></p>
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
                    <button type="button" class="btn btn-outline-danger d-none" id="btnbaja">
                        Dar de baja este rol
                    </button>
                    <div>
                        <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                        <button type="submit" class="btn btn-primary" id="btnguardar">Guardar</button>
                    </div>
                </div>
            </form>

        </div>
    </div>
</div>
