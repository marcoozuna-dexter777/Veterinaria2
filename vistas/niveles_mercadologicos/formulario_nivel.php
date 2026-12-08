<?php
/* =========================================================================
   Fragmento: lo incluye vistas/niveles_mercadologicos/index.php.

   Pedido directo por URL no tiene conexion.php cargado y moriria con un
   fatal que XAMPP imprime CON LA RUTA ABSOLUTA del archivo, regalandole a
   cualquiera la estructura de carpetas del servidor.
   ========================================================================= */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

if (!isset($cat_niv)) { $cat_niv = new Catalogos(); }
?>
<!-- =========================================================================
     ESTILO DEL MODAL - el mismo que Unidades, Marcas, Almacenes, Tipos y
     Productos.

     SEXTA COPIA. Esto ya tiene que salir a assets/css/compras.css bajo una
     clase propia -.modal-mant-. Lo dejo repetido para no mezclar el
     refactor con el modulo nuevo, pero es lo primero que haria despues.
     ========================================================================= -->
<style>
  #modalnivel .modal-dialog { max-width: 560px; }
  #modalnivel .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  #modalnivel .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modalnivel .nv-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modalnivel .nv-icono .material-symbols-outlined { font-size: 20px; }
  #modalnivel .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modalnivel .nv-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  #modalnivel .modal-body { padding: .75rem 1.5rem 1.5rem; }
  #modalnivel .nav-compras { margin-bottom: 0; }
  #modalnivel .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modalnivel .form-control,
  #modalnivel .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modalnivel .form-control:focus,
  #modalnivel .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modalnivel .form-control:disabled,
  #modalnivel .form-select:disabled { background-color: #f2f4f7; color: #667085; }
  #modalnivel .nv-ayuda { display: block; margin-top: .375rem; font-size: .75rem;
      color: #667085; }
  #modalnivel .nv-req { color: #b42318; }

  #modalnivel .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modalnivel .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modalnivel .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modalnivel .nv-obligatorio { flex: 1 1 auto; font-size: .75rem; color: #667085;
      margin: 0; text-align: left; }
</style>

<div id="modalnivel" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true">
  <div class="modal-dialog modal-dialog-centered">
    <div class="modal-content">

      <div class="modal-header">
        <span class="nv-icono" aria-hidden="true">
          <span class="material-symbols-outlined">account_tree</span>
        </span>
        <div class="flex-grow-1" style="min-width:0">
          <h5 class="modal-title" id="lbltitulo"></h5>
          <p class="nv-ruta">Mantenimiento · Niveles Mercadológicos</p>
        </div>
        <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
      </div>

      <form method="post" id="nivel_form" autocomplete="off">
        <div class="modal-body">

          <input type="hidden" name="csrf" id="nv_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

          <!-- El codigo va oculto, como en Unidades y Marcas: lo pone la
               base y nadie busca un nivel por numero. Pero sigue existiendo,
               porque es lo que le dice al controlador si esto es un alta o
               una edicion. -->
          <input type="hidden" name="codigo" id="nv_codigo"/>

          <nav class="nav-compras tw-flex tw-space-x-4 -tw-mb-px" id="nav_nivel">
            <button type="button" class="tab-compras activa" data-panel="nivel-general">
              <span class="material-symbols-outlined tw-mr-2 tw-text-lg">description</span>
              <span>Información General</span>
            </button>
            <button type="button" class="tab-compras" data-panel="nivel-auditoria">
              <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
              <span>Auditoría</span>
            </button>
          </nav>

          <div id="nivel-general" class="pt-4">
            <div class="row gy-3">

              <!-- EL NIVEL NO SE PUEDE CAMBIAR DESPUES DEL ALTA.

                   Mover una categoria a "familia" la dejaria sin su rama
                   entera, y sus conjuntos colgando de algo que ya no es su
                   padre. El js lo deshabilita al editar. Un <select>
                   deshabilitado NO viaja en el POST, asi que el valor lo
                   manda un hidden.

                   EL name="nivel" ESTA EN EL HIDDEN Y NO EN EL SELECT, a
                   proposito. Si los dos lo tuvieran, el POST llevaria el
                   campo dos veces y PHP se queda con el ULTIMO: bastaria
                   que el hidden quedara desincronizado un instante para
                   guardar el nivel equivocado sin que nada avise. Con el
                   name en un solo lugar no hay forma de que eso pase; el js
                   copia select -> hidden en cada cambio. -->
              <div class="col-md-6">
                <label class="form-label" for="nv_nivel">Nivel <span class="nv-req">*</span></label>
                <select class="form-select" id="nv_nivel" required>
                  <option selected disabled value="">Seleccione el nivel</option>
                  <option value="1">1 · Familia</option>
                  <option value="2">2 · Categoría</option>
                  <option value="3">3 · Conjunto</option>
                  <option value="4">4 · Grupo</option>
                  <option value="5">5 · Sub</option>
                </select>
                <input type="hidden" name="nivel" id="nv_nivel_oculto"/>
                <span class="nv-ayuda">No se puede cambiar después de creado.</span>
              </div>

              <div class="col-md-6">
                <label class="form-label" for="nv_codesta">Estado</label>
                <select class="form-select" id="nv_codesta" name="codesta">
                  <option selected disabled value="">Seleccione estado</option>
                  <?php opciones($cat_niv->estados()); ?>
                </select>
              </div>

              <div class="col-12">
                <label class="form-label" for="nv_nombre">Nombre <span class="nv-req">*</span></label>
                <input type="text" class="form-control" id="nv_nombre" name="nombre"
                       maxlength="50" required/>
              </div>

              <!-- DEPENDE DE: se llena por ajax con los niveles del escalon
                   de arriba. Para Familia queda oculto, porque no cuelga de
                   nada. -->
              <div class="col-12" id="nv_padre_caja">
                <label class="form-label" for="nv_padre">
                  Depende de <span class="nv-req">*</span>
                </label>
                <select class="form-select" id="nv_padre" name="codigo_padre">
                  <option selected disabled value="">Primero elegí el nivel</option>
                </select>
                <span class="nv-ayuda" id="nv_padre_ayuda"></span>
              </div>

            </div>
          </div><!-- /nivel-general -->

          <div id="nivel-auditoria" class="pt-4" style="display:none">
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
          </div><!-- /nivel-auditoria -->

        </div><!-- /modal-body -->

        <!-- =================================================================
             PIE

             Dos botones de baja, no uno:

             ELIMINAR aparece cuando el nivel esta vivo. type="button" y no
             submit: dentro de un <form>, un boton sin type envia el
             formulario, y un boton de borrar que ademas guarda seria lo peor
             de los dos mundos.

             REACTIVAR aparece cuando esta dado de baja. Lo que se anula se
             tiene que poder ver y volver atras, que es la regla que vale
             para todas las pantallas.

             Los dos arrancan ocultos: en un alta no hay nada que dar de baja
             ni que reactivar.
             ================================================================= -->
        <div class="modal-footer">
          <button type="button" id="btneliminar"  class="btn btn-danger"  style="display:none">Dar de baja</button>
          <button type="button" id="btnreactivar" class="btn btn-success" style="display:none">Reactivar</button>

          <p class="nv-obligatorio"><span class="nv-req">*</span> Campo obligatorio</p>

          <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
          <button type="submit" id="btnguardar" class="btn btn-primary">Guardar</button>
        </div>

      </form>
    </div><!-- /modal-content -->
  </div><!-- /modal-dialog -->
</div><!-- /modalnivel -->
