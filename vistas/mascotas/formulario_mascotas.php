<?php
/* Fragmento: lo incluye vistas/mascotas/index.php. Pedido directo por URL no
   tiene conexion.php cargado y moriria con un fatal que XAMPP imprime con la
   ruta absoluta del servidor. Mismo control que el resto de los modulos. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

$cat = new Catalogos();

/* Token anti-CSRF, compartido con los otros modulos. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modalmas .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  #modalmas .kpi small { display:block; color:#6b7280; }
  #modalmas .kpi b { font-size:1.05rem; }
  #modalmas .req::after { content:" *"; color:#dc2626; }
  #modalmas #mas_resultados { z-index:5; max-width:34rem; }
  #modalmas .bloque-fallecida { background:#f9fafb; border:1px solid #e5e7eb; border-radius:.5rem; padding:.75rem; }
  /* ====== EL SCROLL DEL MODAL ======

     `modal-dialog-scrollable` deja el cuerpo con scroll propio y el pie
     siempre a la vista, pero funciona solo si el cuerpo y el pie son hijos
     DIRECTOS de .modal-content: Bootstrap lo arma como columna flex y le da
     el scroll al cuerpo. Aca en medio hay un <form> que envuelve a los dos,
     asi que el unico hijo flexible es el form, que no tiene scroll ni limite
     de alto: crecia hasta 894px con la ventana en 694 y el pie -con Guardar-
     terminaba fuera de la pantalla. Al guardar aparecen mas campos abajo y
     quedaban igual de inalcanzables.

     La solucion es que el form se comporte como el contenedor que
     reemplaza: columna flex, sin alto minimo propio, y el scroll en el
     cuerpo. min-height:0 es la parte que no se puede omitir: sin eso un
     hijo flex no baja de su alto de contenido y sigue desbordando. */
  #modalmas .modal-content > form {
      display: flex;
      flex-direction: column;
      flex: 1 1 auto;
      min-height: 0;
      overflow: hidden;
  }
  #modalmas .modal-body { overflow-y: auto; min-height: 0; }
  #modalmas .modal-footer { flex-shrink: 0; }
</style>

<div id="modalmas" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-xl modal-dialog-scrollable">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title" id="mas_titulo">Mascota</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="mas_form" autocomplete="off">
    <div class="modal-body">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

      <!-- Vacio = alta. Con valor = edicion. -->
      <input type="hidden" id="codmasc" value=""/>

      <div id="mas_aviso" class="alert small" style="display:none"></div>

      <!-- ============================================================
           EL DUEÑO
           ============================================================ -->
      <h6 class="mb-2">Dueño</h6>
      <div class="row g-3 mb-3">
        <div class="col-md-8 position-relative">
          <label class="form-label req" for="mas_buscar_dueno">Buscar por nombre, documento o teléfono</label>
          <input type="text" class="form-control" id="mas_buscar_dueno"
                 placeholder="Nombre, documento o teléfono del dueño…">
          <div id="mas_resultados" class="list-group position-absolute"></div>
          <input type="hidden" id="codclie" value=""/>
        </div>
        <div class="col-md-4">
          <label class="form-label">Seleccionado</label>
          <div class="form-control bg-light" id="mas_dueno_elegido" style="min-height:38px">—</div>
        </div>
      </div>

      <!-- ============================================================
           LA MASCOTA
           ============================================================ -->
      <h6 class="mb-2">Datos de la mascota</h6>
      <div class="row g-3">
        <div class="col-md-4">
          <label class="form-label req" for="nommasc">Nombre</label>
          <input type="text" class="form-control" id="nommasc" maxlength="100">
        </div>

        <div class="col-md-4">
          <label class="form-label req" for="codigo_especie">Especie</label>
          <select class="form-select" id="codigo_especie">
            <option value="">Elegí una especie…</option>
            <?php opciones($cat->especies()); ?>
          </select>
        </div>

        <div class="col-md-4">
          <label class="form-label" for="codigo_raza">Raza</label>
          <div class="input-group">
            <select class="form-select" id="codigo_raza" disabled>
              <option value="">Elegí primero la especie</option>
            </select>
            <button type="button" class="btn btn-outline-secondary" id="mas_btn_nueva_raza"
                    title="Agregar una raza que no está en la lista" disabled>+</button>
          </div>
          <div class="form-text">La raza tiene que ser de la especie elegida.</div>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="sexo">Sexo</label>
          <select class="form-select" id="sexo">
            <option value="">—</option>
            <option value="M">Macho</option>
            <option value="H">Hembra</option>
          </select>
        </div>
        <div class="col-md-3">
          <label class="form-label" for="color">Color</label>
          <input type="text" class="form-control" id="color" maxlength="50">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="FechaNacimiento">Fecha de nacimiento</label>
          <input type="date" class="form-control" id="FechaNacimiento">
          <div class="form-text" id="mas_edad"></div>
        </div>
        <div class="col-md-3">
          <label class="form-label" for="peso_actual">Peso actual (kg)</label>
          <input type="number" class="form-control" id="peso_actual" min="0" step="0.001">
          <div class="form-text">Es el último peso, no el historial.</div>
        </div>

        <div class="col-md-4">
          <label class="form-label" for="microchip">Microchip</label>
          <input type="text" class="form-control" id="microchip" maxlength="30">
          <div class="form-text">No se puede repetir.</div>
        </div>
        <div class="col-md-3 d-flex align-items-center">
          <div class="form-check mt-4">
            <input class="form-check-input" type="checkbox" id="castrado">
            <label class="form-check-label" for="castrado">Castrado / esterilizado</label>
          </div>
        </div>

        <div class="col-md-5">
          <div class="bloque-fallecida">
            <div class="form-check">
              <input class="form-check-input" type="checkbox" id="fallecida">
              <label class="form-check-label" for="fallecida"><b>Falleció</b></label>
            </div>
            <div id="mas_bloque_fecha_fall" style="display:none" class="mt-2">
              <label class="form-label small mb-1" for="fecha_fallecimiento">Fecha</label>
              <input type="date" class="form-control form-control-sm" id="fecha_fallecimiento">
            </div>
            <div class="form-text mt-1">
              Marcar como fallecida no es lo mismo que dar de baja: la ficha se sigue viendo,
              con su historia. La baja es para una carga equivocada.
            </div>
          </div>
        </div>

        <div class="col-12">
          <label class="form-label" for="mas_observacion">Observaciones</label>
          <textarea class="form-control" id="mas_observacion" rows="2" maxlength="500"
                    placeholder="Carácter, alergias conocidas, cuidados especiales…"></textarea>
        </div>
      </div>

      <div class="row g-2 mt-3" id="mas_auditoria" style="display:none">
        <div class="col-md-6"><div class="kpi"><small>Alta</small><b id="mas_k_alta">—</b></div></div>
        <div class="col-md-6"><div class="kpi"><small>Última modificación</small><b id="mas_k_mod">—</b></div></div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger"  id="mas_btn_eliminar" style="display:none">Dar de baja</button>
      <button type="button" class="btn btn-primary" id="mas_btn_guardar">Guardar</button>
    </div>
    </form>
  </div>
</div>
</div>
