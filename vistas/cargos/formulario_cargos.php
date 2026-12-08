<?php
/* =========================================================================
   Token anti-CSRF. random_bytes() es un generador criptografico: el valor no
   se puede adivinar, y una pagina de otro sitio no puede leerlo. El
   controlador rechaza guardar y eliminar sin el.

   Se genera con el mismo nombre en todos los modulos, asi que si ya lo puso
   otra pagina de la sesion se reusa.
   ========================================================================= */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!-- =========================================================================
     ESTILO DEL MODAL - el mismo de Centros de Costo y Unidades de Medida.

     TODO ESTA COLGADO DE #modalcargo A PROPOSITO. Son las mismas clases de
     Bootstrap que usa el resto del sistema (.modal-header, .form-control,
     .btn-primary), asi que una regla suelta cambiaria los veinte modulos de
     golpe. Con el id adelante, esto solo pinta este modal.
     ========================================================================= -->
<style>
  #modalcargo .modal-dialog { max-width: 520px; }
  #modalcargo .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  #modalcargo .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modalcargo .ca-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modalcargo .ca-icono .material-symbols-outlined { font-size: 20px; }
  #modalcargo .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modalcargo .ca-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  #modalcargo .modal-body { padding: 1.5rem; }
  #modalcargo .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modalcargo .form-control { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modalcargo .form-control:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modalcargo .ca-req { color: #b42318; }
  #modalcargo .ca-aviso { font-size: .8125rem; color: #667085; margin: .75rem 0 0; }

  #modalcargo .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modalcargo .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modalcargo .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modalcargo .ca-obligatorio { flex: 1 1 auto; font-size: .75rem; color: #667085;
      margin: 0; text-align: left; }
</style>

<div id="modalcargo" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true" style="display: none;">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <span class="ca-icono" aria-hidden="true">
                    <span class="material-symbols-outlined">badge</span>
                </span>
                <div class="flex-grow-1" style="min-width:0">
                    <h5 class="modal-title" id="lbltitulo"></h5>
                    <p class="ca-ruta">Recursos Humanos · Cargos</p>
                </div>
                <!-- btn-close-white: la X de Bootstrap es negra y sobre el azul
                     no se veria. -->
                <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="ca_form">

                <!-- El token viaja en el formulario. new FormData() lo levanta
                     solo, asi que no hay que acordarse de agregarlo. -->
                <input type="hidden" name="csrf" value="<?php echo htmlspecialchars($_SESSION["csrf"], ENT_QUOTES, 'UTF-8'); ?>">

                <!-- El codigo va FUERA de cualquier grilla de campos: un input
                     escondido que sea hijo directo de un contenedor con
                     display:grid igual ocupa una celda, y deja un hueco al
                     lado del primer campo. -->
                <input type="hidden" id="codcar" name="codcar" value=""/>

                <div class="modal-body">

                    <div>
                        <label class="form-label" for="nomcar">
                            Nombre del cargo <span class="ca-req">*</span>
                        </label>
                        <input type="text" class="form-control" id="nomcar" name="nomcar"
                               maxlength="100" autocomplete="off" required
                               placeholder="Veterinario, Recepción, Caja…">
                    </div>

                    <!-- Lo llena funciones_cargos.js cuando el cargo ya tiene
                         gente: la baja se va a rechazar y conviene decirlo
                         ANTES, no cuando el procedimiento falle. -->
                    <p class="ca-aviso" id="ca_ocupado" style="display:none"></p>

                </div>

                <div class="modal-footer">
                    <!-- type="button" y no submit: adentro de un <form>, un
                         boton sin type es submit, y daria de baja el cargo al
                         apretar Enter en el campo del nombre. -->
                    <button type="button" id="btneliminar" class="btn btn-outline-danger" style="display:none">Dar de baja</button>
                    <p class="ca-obligatorio"><span class="ca-req">*</span> obligatorio</p>
                    <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
                    <button type="submit" class="btn btn-primary">Guardar</button>
                </div>

            </form>

        </div>
    </div>
</div>
