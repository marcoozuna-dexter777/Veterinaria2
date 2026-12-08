<?php
/* Fragmento: lo incluye vistas/listas_precio/index.php. Pedido directo por URL
   no tiene conexion.php cargado y moriria con un fatal que XAMPP imprime con
   la ruta absoluta del servidor. Mismo control que el resto de los modulos. */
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
  #modallp .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  #modallp .kpi small { display:block; color:#6b7280; }
  #modallp .kpi b { font-size:1.05rem; }
  #modallp .req::after { content:" *"; color:#dc2626; }
  #modallp .pista { font-size:.8rem; color:#64748b; }

  #modallp table td, #modallp table th { font-size:.85rem; vertical-align:middle; }

  /* La planilla de precios. Alta fija con la cabecera pegada arriba: son
     cientos de filas y sin esto se pierde de vista que columna es cual. */
  #lp_scroll { max-height:52vh; overflow:auto; border:1px solid #e5e7eb; border-radius:.5rem; }
  #lp_scroll thead th { position:sticky; top:0; z-index:2; background:#f8f9fa; }

  #tabla_precios input.precio { width:9rem; text-align:right; }

  /* Amarillo = esa fila la toco el usuario y todavia no se guardo. Ademas
     del color, la columna ESTADO dice la palabra: con solo color, quien no
     distingue amarillo de blanco no se entera de nada. */
  #tabla_precios tr.tocada { background:#fef9c3; }
  #tabla_precios .heredado { color:#64748b; }
  #tabla_precios .propio   { color:#166534; font-weight:600; }
  #tabla_precios .sinprecio{ color:#b91c1c; }
</style>

<div id="modallp" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="lp_titulo">Lista de precios</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="lp_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

      <!-- Vacio = lista nueva. -->
      <input type="hidden" id="codigo_lista" value=""/>

      <div id="lp_aviso" class="alert small" style="display:none"></div>

      <!-- ============================================================
           CABECERA DE LA LISTA
           ============================================================ -->
      <div class="row g-3 mb-3">
        <div class="col-md-4">
          <label class="form-label req" for="nombre_lista">Nombre de la lista</label>
          <input type="text" class="form-control" id="nombre_lista" maxlength="60"
                 placeholder="Ej.: Lista Ñemby 2026">
        </div>

        <div class="col-md-3">
          <label class="form-label" for="lp_almacen">Depósito</label>
          <select class="form-select" id="lp_almacen">
            <option value="">Todos (lista general)</option>
            <?php opciones($cat->almacenes()); ?>
          </select>
          <div class="pista">Sin depósito es la lista que se usa cuando el depósito no tiene la suya.</div>
        </div>

        <div class="col-md-2">
          <label class="form-label" for="vigencia_desde">Vigente desde</label>
          <input type="date" class="form-control" id="vigencia_desde">
        </div>

        <div class="col-md-3">
          <label class="form-label d-block">Estado</label>
          <div class="form-check form-switch mt-2">
            <input class="form-check-input" type="checkbox" id="activa" checked>
            <label class="form-check-label" for="activa">Activa</label>
          </div>
          <div class="pista">Solo una lista activa por depósito.</div>
        </div>

        <div class="col-md-12">
          <label class="form-label" for="lp_observacion">Observación</label>
          <input type="text" class="form-control" id="lp_observacion" maxlength="255">
        </div>
      </div>

      <div class="d-flex align-items-center mb-3">
        <button type="button" class="btn btn-sm btn-primary" id="lp_btn_guardar_cab">
          Guardar los datos de la lista
        </button>
        <span class="pista ms-3" id="lp_pista_cab">
          Guardá primero la lista y después se habilita la planilla de precios.
        </span>
      </div>

      <hr>

      <!-- ============================================================
           LA PLANILLA DE PRECIOS

           Vienen TODOS los productos vivos, con precio y sin precio: asi
           esto es una planilla que se completa, en vez de tener que ir
           agregando producto por producto.
           ============================================================ -->
      <div id="lp_bloque_precios" style="display:none">

        <div class="row g-2 align-items-end mb-2">
          <div class="col-md-4">
            <label class="form-label small mb-1" for="lp_filtro">Buscar producto</label>
            <input type="text" class="form-control form-control-sm" id="lp_filtro"
                   placeholder="Nombre o código de barras…">
          </div>
          <div class="col-md-3">
            <div class="form-check">
              <input class="form-check-input" type="checkbox" id="lp_solo_con_precio">
              <label class="form-check-label small" for="lp_solo_con_precio">
                Solo los que ya tienen precio en esta lista
              </label>
            </div>
            <div class="form-check">
              <input class="form-check-input" type="checkbox" id="lp_solo_sin_precio">
              <label class="form-check-label small" for="lp_solo_sin_precio">
                Solo los que todavía no tienen precio
              </label>
            </div>
          </div>
          <div class="col-md-5 text-md-end">
            <button type="button" class="btn btn-sm btn-soft-secondary" id="lp_btn_sugerir">
              Poner el sugerido a los vacíos que se ven
            </button>
            <button type="button" class="btn btn-sm btn-soft-secondary" id="lp_btn_copiar">
              Copiar de otra lista…
            </button>
          </div>
        </div>

        <div id="lp_scroll">
          <table class="table table-sm table-hover mb-0" id="tabla_precios">
            <thead>
              <tr>
                <th>Producto</th>
                <th>Cód. barras</th>
                <th>Unidad</th>
                <th class="text-end">IVA</th>
                <th class="text-end">Costo</th>
                <th class="text-end">Sugerido</th>
                <th class="text-end">Hoy se cobra</th>
                <th class="text-end">Precio en esta lista</th>
                <th>Estado</th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>

        <div class="row g-2 mt-2">
          <div class="col-md-3"><div class="kpi"><small>Productos</small><b id="lp_k_prod">0</b></div></div>
          <div class="col-md-3"><div class="kpi"><small>Con precio propio</small><b id="lp_k_propio">0</b></div></div>
          <div class="col-md-3"><div class="kpi"><small>Sin precio en ningún lado</small><b id="lp_k_sin">0</b></div></div>
          <div class="col-md-3"><div class="kpi"><small>Sin guardar</small><b id="lp_k_toca">0</b></div></div>
        </div>

        <div class="pista mt-2">
          Dejar el precio <b>vacío o en cero</b> saca el producto de esta lista: vuelve a cobrarse
          el de la lista general, o el costo más el margen del producto. Los precios son
          <b>con IVA incluido</b>.
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger"  id="lp_btn_eliminar" style="display:none">Dar de baja</button>
      <button type="button" class="btn btn-success" id="lp_btn_guardar_det" style="display:none">
        Guardar los precios
      </button>
    </div>
    </form>
  </div>
</div>
</div>


<!-- =========================================================================
     COPIAR UNA LISTA A OTRA

     Es como se arma la lista de un deposito nuevo, y como se hace un aumento
     general: se copia la lista sobre si misma no se puede, pero se copia la
     general a la del deposito con un +10%.
     ========================================================================= -->
<div id="modalcopiar" class="modal fade" tabindex="-1">
<div class="modal-dialog">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title">Copiar precios de otra lista</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <div id="cop_aviso" class="alert small" style="display:none"></div>

      <div class="mb-3">
        <label class="form-label" for="cop_desde">Copiar desde</label>
        <select class="form-select" id="cop_desde"><option value="">…</option></select>
      </div>

      <div class="mb-3">
        <label class="form-label" for="cop_ajuste">Ajuste en %</label>
        <input type="number" class="form-control" id="cop_ajuste" step="any" value="0">
        <div class="form-text">
          0 copia tal cual. 10 sube un 10%. -5 baja un 5%.
        </div>
      </div>

      <div class="form-check mb-2">
        <input class="form-check-input" type="checkbox" id="cop_pisar">
        <label class="form-check-label" for="cop_pisar">
          Pisar los precios que esta lista ya tiene
        </label>
      </div>
      <div class="form-text">
        Sin tildar, solo se agregan los productos que todavía no tienen precio acá.
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
      <button type="button" class="btn btn-primary" id="cop_btn">Copiar</button>
    </div>
  </div>
</div>
</div>
