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
     ESTILO DEL MODAL - el mismo de Unidades de Medida.

     TODO ESTA COLGADO DE #modalcc A PROPOSITO. Son las mismas clases de
     Bootstrap que usa el resto del sistema (.modal-header, .form-control,
     .btn-primary), asi que una regla suelta cambiaria los veinte modulos de
     golpe. Con el id adelante, esto solo pinta este modal.
     ========================================================================= -->
<style>
  #modalcc .modal-dialog { max-width: 560px; }
  #modalcc .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  /* ---- Encabezado: franja del azul que ya usa el sistema ---- */
  #modalcc .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modalcc .cc-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modalcc .cc-icono .material-symbols-outlined { font-size: 20px; }
  #modalcc .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modalcc .cc-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  /* ---- Cuerpo ---- */
  #modalcc .modal-body { padding: .75rem 1.5rem 1.5rem; }
  #modalcc .nav-compras { margin-bottom: 0; }
  #modalcc .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modalcc .form-control,
  #modalcc .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modalcc textarea.form-control { height: auto; padding: .625rem .875rem; }
  #modalcc .form-control:focus,
  #modalcc .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modalcc .form-control:disabled { background-color: #f2f4f7; color: #667085; }
  #modalcc .cc-req { color: #b42318; }

  /* ---- El pie ---- */
  #modalcc .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modalcc .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modalcc .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modalcc .cc-obligatorio { flex: 1 1 auto; font-size: .75rem; color: #667085;
      margin: 0; text-align: left; }
</style>

<div id="modalcc" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true" style="display: none;">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <span class="cc-icono" aria-hidden="true">
                    <span class="material-symbols-outlined">donut_small</span>
                </span>
                <div class="flex-grow-1" style="min-width:0">
                    <h5 class="modal-title" id="lbltitulo"></h5>
                    <p class="cc-ruta">Mantenimiento · Centros de costo</p>
                </div>
                <!-- btn-close-white: la X de Bootstrap es negra y sobre el azul
                     no se veria. -->
                <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="cc_form">

                <!-- EL CODIGO VA OCULTO, Y VA FUERA DE LA GRILLA DE CAMPOS.

                     Lo pone la base sola y nadie busca un centro de costo por
                     numero. Adentro del .row ocuparia una celda igual -un
                     hidden no se ve, pero el contenedor cuenta- y dejaria un
                     hueco antes del primer campo.

                     PERO EL CAMPO EXISTE: es lo que le dice al controlador si
                     esto es un alta o una edicion. No lo pongas visible. -->
                <input type="hidden" name="csrf" value="<?php echo $_SESSION['csrf']; ?>"/>
                <input type="hidden" name="codigo_centro_costo" id="codigo_centro_costo"/>

                <div class="modal-body">

                <nav class="nav-compras tw-flex tw-space-x-4 -tw-mb-px" id="nav_cc">

                    <button type="button"
                            class="tab-compras activa"
                            data-panel="cc-general">
                        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">description</span>
                        <span>Información General</span>
                    </button>

                    <button type="button"
                            class="tab-compras"
                            data-panel="cc-auditoria">
                        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
                        <span>Auditoría</span>
                    </button>

                </nav>

                <div id="cc-general" class="pt-4">

                    <div class="row gy-3">

                        <div class="col-12">
                            <label class="form-label" for="nombre_centro_costo">
                                Nombre del Centro de Costo <span class="cc-req">*</span>
                            </label>
                            <input type="text" class="form-control" id="nombre_centro_costo"
                                   name="nombre_centro_costo" maxlength="100" required/>
                        </div>

                        <div class="col-12">
                            <label class="form-label" for="descripcion">Descripción</label>
                            <textarea class="form-control" id="descripcion" name="descripcion"
                                      rows="2" maxlength="255"
                                      placeholder="Qué entra en este centro. Opcional."></textarea>
                        </div>

                        <div class="col-12">
                            <label class="form-label" for="codesta">Estado</label>
                            <select class="form-select" id="codesta" name="codesta" required>
                                <option disabled value="">Seleccione estado</option>
                                <?php
                                /* Catalogos::estados() y no una consulta propia: esa misma
                                   consulta estaba repetida a mano en 15 archivos, cada una
                                   abriendo SU PROPIA conexion, y ninguna convertia el texto
                                   -los nombres vienen en Windows-1252 y la pagina es UTF-8,
                                   asi que se leia "En Evaluaci?n"-. */
                                if (!isset($cat_estados)) { $cat_estados = new Catalogos(); }
                                opciones($cat_estados->estados());
                                ?>
                            </select>
                            <div class="invalid-feedback">Por favor seleccione un estado válido.</div>
                        </div>

                    </div>

                </div><!-- /cc-general -->

                <!-- =========================================================
                     AUDITORIA

                     Los cinco campos son de SOLO LECTURA y los llena el
                     servidor: son el registro de lo que paso, no datos que
                     alguien cargue. No llevan name=, asi que no viajan en el
                     POST ni aunque alguien les saque el disabled desde el
                     navegador.

                     Arranca oculta porque la pestana activa es "Informacion
                     General". Y la pestana entera solo aparece cuando hay algo
                     que auditar: en un alta los cinco saldrian vacios.
                     ========================================================= -->
                <div id="cc-auditoria" class="pt-4" style="display:none">
                    <div class="row gy-3">
                        <div class="col-md-6">
                            <label class="form-label" for="aud_fecha_alta">Fecha de Alta</label>
                            <input type="text" class="form-control" id="aud_fecha_alta" disabled/>
                        </div>
                        <div class="col-md-6">
                            <label class="form-label" for="aud_creada_por">Creado por</label>
                            <input type="text" class="form-control" id="aud_creada_por" disabled/>
                        </div>
                        <div class="col-md-6">
                            <label class="form-label" for="aud_fecha_modificacion">Última Modificación</label>
                            <input type="text" class="form-control" id="aud_fecha_modificacion" disabled/>
                        </div>
                        <div class="col-md-6">
                            <label class="form-label" for="aud_modificada_por">Modificado por</label>
                            <input type="text" class="form-control" id="aud_modificada_por" disabled/>
                        </div>
                        <div class="col-md-6">
                            <label class="form-label" for="aud_fecha_baja">Fecha de Baja</label>
                            <input type="text" class="form-control" id="aud_fecha_baja" disabled/>
                        </div>
                    </div>
                </div><!-- /cc-auditoria -->

                </div><!-- /modal-body -->

                <!-- =============================================================
                     PIE

                     FUERA de #cc-general a proposito: adentro, al pasar a la
                     pestana Auditoria el js esconde el panel y se llevaria
                     puestos Guardar, Cerrar y Eliminar. El pie es del modal, no
                     de una pestana.

                     ELIMINAR lleva type="button" y NO submit: dentro de un
                     <form>, un <button> sin type envia el formulario, y un
                     boton de borrar que ademas guarda seria lo peor de los dos
                     mundos. Arranca oculto porque en un alta no hay nada que
                     borrar, y queda a la izquierda, lejos de Guardar: es la
                     unica accion irreversible del formulario.
                     ============================================================= -->
                <div class="modal-footer">
                    <button type="button" id="btneliminar" class="btn btn-danger" style="display:none">Eliminar</button>

                    <p class="cc-obligatorio"><span class="cc-req">*</span> Campo obligatorio</p>

                    <button type="reset" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                    <button type="submit" name="action" value="add" class="btn btn-primary">Guardar</button>
                </div>

            </form>

        </div><!-- /modal-content -->
    </div><!-- /modal-dialog -->
</div><!-- /modalcc -->
