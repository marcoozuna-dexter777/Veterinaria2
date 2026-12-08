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
     ESTILO DEL MODAL - el mismo que Unidades de Medida y Marcas.

     TODO ESTA COLGADO DE #modalalma A PROPOSITO. Son las mismas clases de
     Bootstrap que usa el resto del sistema (.modal-header, .form-control,
     .btn-primary), asi que una regla suelta cambiaria los veinte modulos de
     golpe. Con el id adelante, esto solo pinta este modal.

     YA VAN CUATRO COPIAS DE ESTE BLOQUE. La proxima pantalla que lleve este
     diseno conviene que no lo copie: esto tiene que irse a
     assets/css/compras.css bajo una clase propia -.modal-mant-, que los
     cuatro index.php ya cargan, y cada modal queda con
     class="modal fade modal-mant". Mientras tanto, un cambio de color hay
     que hacerlo en cuatro archivos.
     ========================================================================= -->
<style>
  #modalalma .modal-dialog { max-width: 560px; }
  #modalalma .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  /* ---- Encabezado: franja del azul que ya usa el sistema ---- */
  #modalalma .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modalalma .alm-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modalalma .alm-icono .material-symbols-outlined { font-size: 20px; }
  #modalalma .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modalalma .alm-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  /* ---- Cuerpo ---- */
  #modalalma .modal-body { padding: .75rem 1.5rem 1.5rem; }
  #modalalma .nav-compras { margin-bottom: 0; }
  #modalalma .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modalalma .form-control,
  #modalalma .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modalalma .form-control:focus,
  #modalalma .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modalalma .form-control:disabled { background-color: #f2f4f7; color: #667085; }
  #modalalma .alm-req { color: #b42318; }

  /* ---- El pie ---- */
  #modalalma .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modalalma .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modalalma .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modalalma .alm-obligatorio { flex: 1 1 auto; font-size: .75rem; color: #667085;
      margin: 0; text-align: left; }
</style>

<div id="modalalma" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true" style="display: none;">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <span class="alm-icono" aria-hidden="true">
                    <span class="material-symbols-outlined">warehouse</span>
                </span>
                <div class="flex-grow-1" style="min-width:0">
                    <h5 class="modal-title" id="lbltitulo"></h5>
                    <p class="alm-ruta">Mantenimiento · Almacenes</p>
                </div>
                <!-- btn-close-white: la X de Bootstrap es negra y sobre el azul
                     no se veria. Es la unica clase agregada; data-bs-dismiss
                     queda igual. -->
                <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <!-- TODO:Formulario de Mantenimiento -->
            <form method="post" id="alma_form">
                <div class="modal-body">

                <!-- =========================================================
                     PESTANAS

                     <button type="button">, no <a href="#seccion">: dentro de
                     un <form> un boton sin type es SUBMIT, o sea que cambiar
                     de pestana guardaria el registro. Y con <a href> el
                     navegador escribe "#auditoria" en la URL y deja la barra
                     de direcciones sucia.

                     La clase .tab-compras sale de assets/css/compras.css, que
                     ya no es solo de Compras. Cual esta activa lo decide el js
                     del modulo con la clase 'activa'.
                     ========================================================= -->
                <nav class="nav-compras tw-flex tw-space-x-4 -tw-mb-px" id="nav_almacenes">
                    <button type="button" class="tab-compras activa" data-panel="almacenes-general">
                        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">description</span>
                        <span>Información General</span>
                    </button>
                    <button type="button" class="tab-compras" data-panel="almacenes-auditoria">
                        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
                        <span>Auditoría</span>
                    </button>
                </nav>

                <div id="almacenes-general" class="pt-4">

                    <input type="hidden" name="csrf" value="<?php echo $_SESSION['csrf']; ?>"/>
                    <input type="hidden" name="codigo_almacen" id="codigo_almacen"/>
                    <!-- Aca iba un hidden "codususe" con el id de sesion. Se quito:
                         el controlador toma el usuario de $_SESSION, porque un campo
                         del formulario es editable desde el navegador y permitia
                         guardar a nombre de otra persona. -->

                    <div class="row gy-3">

                        <div class="col-12">
                            <label class="form-label" for="nombre_almacen">
                                Nombre del Almacén <span class="alm-req">*</span>
                            </label>
                            <input type="text" class="form-control" id="nombre_almacen" name="nombre_almacen" required/>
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

                </div><!-- /almacenes-general -->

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

                     El titulo y la explicacion que antes estaban aca arriba
                     -el <h6>Auditoria</h6> y el parrafo gris- se sacaron: la
                     pestana ya dice que esto es la auditoria.
                     ========================================================= -->
                <div id="almacenes-auditoria" class="pt-4" style="display:none">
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
                </div><!-- /almacenes-auditoria -->

                </div><!-- /modal-body -->

                <!-- =============================================================
                     PIE

                     AHORA ESTA FUERA DE #almacenes-general. Antes estaba adentro,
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
                     #codigo_almacen tiene valor.

                     Queda a la IZQUIERDA del pie, lejos de Cerrar y Guardar: es
                     la unica accion irreversible del formulario y no tiene que
                     estar pegada a la que se aprieta siempre. Antes eso lo hacia
                     me-auto; ahora lo hace el flex-grow del aviso que sigue, que
                     ademas aprovecha ese hueco para decir algo util.
                     ============================================================= -->
                <div class="modal-footer">
                    <button type="button" id="btneliminar" class="btn btn-danger" style="display:none">Eliminar</button>

                    <p class="alm-obligatorio"><span class="alm-req">*</span> Campo obligatorio</p>

                    <button type="reset" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                    <button type="submit" name="action" value="add" class="btn btn-primary">Guardar</button>
                </div>

            </form>

        </div><!-- /modal-content -->
    </div><!-- /modal-dialog -->
</div><!-- /modalalma -->
