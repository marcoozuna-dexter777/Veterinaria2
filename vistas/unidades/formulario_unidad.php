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
     ESTILO DEL MODAL - encabezado con color.

     TODO ESTA COLGADO DE #modaluni A PROPOSITO. Son las mismas clases de
     Bootstrap que usa el resto del sistema (.modal-header, .form-control,
     .btn-primary), asi que una regla suelta cambiaria los veinte modulos de
     golpe. Con el id adelante, esto solo pinta este modal.

     Nada de lo de aca abajo cambia que hace el formulario: ni un id, ni un
     name, ni un data-panel, ni el type de un boton.
     ========================================================================= -->
<style>
  #modaluni .modal-dialog { max-width: 560px; }
  #modaluni .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  /* ---- Encabezado: franja del azul que ya usa el sistema ---- */
  #modaluni .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modaluni .uni-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modaluni .uni-icono .material-symbols-outlined { font-size: 20px; }
  #modaluni .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modaluni .uni-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  /* ---- Cuerpo ---- */
  #modaluni .modal-body { padding: .75rem 1.5rem 1.5rem; }
  #modaluni .nav-compras { margin-bottom: 0; }
  #modaluni .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modaluni .form-control,
  #modaluni .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modaluni .form-control:focus,
  #modaluni .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modaluni .form-control:disabled { background-color: #f2f4f7; color: #667085; }
  #modaluni .uni-req { color: #b42318; }

  /* ---- El pie ---- */
  #modaluni .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modaluni .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modaluni .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modaluni .uni-obligatorio { flex: 1 1 auto; font-size: .75rem; color: #667085;
      margin: 0; text-align: left; }
</style>

<div id="modaluni" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true" style="display: none;">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <span class="uni-icono" aria-hidden="true">
                    <span class="material-symbols-outlined">straighten</span>
                </span>
                <div class="flex-grow-1" style="min-width:0">
                    <h5 class="modal-title" id="lbltitulo"></h5>
                    <p class="uni-ruta">Mantenimiento · Unidades de medida</p>
                </div>
                <!-- btn-close-white: la X de Bootstrap es negra y sobre el azul
                     no se veria. Es la unica clase agregada; data-bs-dismiss
                     queda igual. -->
                <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <!-- TODO:Formulario de Mantenimiento -->
            <form method="post" id="uni_form">
                <div class="modal-body">

                <!-- =========================================================
                     PESTANAS

                     Los data-panel tienen que ser EXACTAMENTE los id de los
                     paneles de abajo. Decian "informacion-general" y
                     "bloque-auditoria", que no existen en esta pagina: el js
                     hace $('#' + data-panel).show(), no encontraba nada, y la
                     pestana Auditoria no abria nada al tocarla. Por el mismo
                     motivo actualizarPestanaAuditoria() tampoco podia
                     esconderla en un alta, donde los cinco campos estan
                     vacios.
                     ========================================================= -->
                <nav class="nav-compras tw-flex tw-space-x-4 -tw-mb-px" id="nav_unidades">

    <button type="button"
            class="tab-compras activa"
            data-panel="unidades-general">

        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">
            description
        </span>

        <span>Información General</span>
    </button>

    <button type="button"
            class="tab-compras"
            data-panel="unidades-auditoria">

        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">
            history
        </span>

        <span>Auditoría</span>
    </button>

</nav>

                <div id="unidades-general" class="pt-4">

                    <input type="hidden" name="csrf" value="<?php echo $_SESSION['csrf']; ?>"/>
                    <input type="hidden" name="codigo_unidad" id="codigo_unidad"/>

                    <div class="row gy-3">

                        <div class="col-12">
                            <label class="form-label" for="nombre_unidad">
                                Nombre de la Unidad <span class="uni-req">*</span>
                            </label>
                            <input type="text" class="form-control" id="nombre_unidad" name="nombre_unidad" required/>
                        </div>

                        <div class="col-12">
                            <label class="form-label" for="codesta">Estado</label>
                            <select class="form-select" id="codesta" name="codesta" required>
                                <option selected disabled value="">Seleccione estado</option>
                                <?php
                                /* Este combo abria SU PROPIA conexion con sqlsrv_connect() y escribia
                                   "SELECT codesta, nomesta FROM estados" a mano. Esa misma consulta estaba
                                   repetida en 15 archivos del proyecto.

                                   Y no convertia el texto: los nombres vienen de SQL Server en
                                   Windows-1252 y la pagina es UTF-8, asi que en pantalla se leia
                                   "En Evaluaci?n", "En Negociaci?n", "Pendiente de Documentaci?n".
                                   Catalogos::estados() convierte, ademas de reusar la conexion. */
                                if (!isset($cat_estados)) { $cat_estados = new Catalogos(); }
                                opciones($cat_estados->estados());
                                ?>
                            </select>
                            <div class="invalid-feedback">Por favor seleccione un estado válido.</div>
                        </div>

                    </div>

                </div><!-- /unidades-general -->

                <!-- =========================================================
                     AUDITORIA

                     Los cinco campos son de SOLO LECTURA y los llena el
                     servidor: son el registro de lo que paso, no datos que
                     alguien cargue. No llevan name=, asi que no viajan en el
                     POST ni aunque alguien les saque el disabled desde el
                     navegador.

                     El orden es el que pediste: alta y quien creo juntos,
                     despues modificacion y quien modifico, y la baja al final.

                     Arranca oculta porque la pestana activa es "Informacion
                     General". Y la pestana entera solo aparece cuando hay algo
                     que auditar: actualizarPestanaAuditoria() en el js la
                     esconde en un alta, donde los cinco campos saldrian
                     vacios.
                     ========================================================= -->
                <div id="unidades-auditoria" class="pt-4" style="display:none">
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
                </div><!-- /unidades-auditoria -->

                </div><!-- /modal-body -->

                <!-- =============================================================
                     PIE

                     AHORA ESTA FUERA DE #unidades-general. Antes estaba adentro,
                     asi que al pasar a la pestana Auditoria el js escondia el
                     panel y se llevaba puestos Guardar, Cerrar y Eliminar: no
                     habia forma de guardar desde esa pestana. El pie es del
                     modal, no de una pestana.

                     ELIMINAR

                     type="button" y NO submit: dentro de un <form>, un <button>
                     sin type -o con type="submit"- envia el formulario. Un boton
                     de borrar que ademas guarda seria lo peor de los dos mundos.

                     Arranca oculto: en un alta no hay nada que borrar. Lo muestra
                     actualizarBotonEliminar() en el js del modulo, cuando
                     #codigo_unidad tiene valor.

                     Queda a la IZQUIERDA del pie, lejos de Cerrar y Guardar: es
                     la unica accion irreversible del formulario y no tiene que
                     estar pegada a la que se aprieta siempre. Antes eso lo hacia
                     me-auto; ahora lo hace el flex-grow del aviso que sigue, que
                     ademas aprovecha ese hueco para decir algo util.
                     ============================================================= -->
                <div class="modal-footer">
                    <button type="button" id="btneliminar" class="btn btn-danger" style="display:none">Eliminar</button>

                    <p class="uni-obligatorio"><span class="uni-req">*</span> Campo obligatorio</p>

                    <button type="reset" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                    <button type="submit" name="action" value="add" class="btn btn-primary">Guardar</button>
                </div>

            </form>

        </div><!-- /modal-content -->
    </div><!-- /modal-dialog -->
</div><!-- /modaluni -->
