<?php
/* Fragmento: lo incluye vistas/notas_venta/index.php. Pedido directo por URL
   no tiene conexion.php cargado y moriria con un fatal que XAMPP imprime con
   la ruta absoluta del servidor. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

$cat_nv = new Catalogos();

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modalnv .req::after { content:" *"; color:#dc2626; }
  #nv_venta_resultados { z-index:6; width:100%; max-height:22rem; overflow:auto; }
  #modalnv table td, #modalnv table th { font-size:.85rem; vertical-align:middle; }
  #modalnv input.num { text-align:right; }

  .ficha { background:#f8fafc; border:1px solid #e2e8f0; border-radius:.5rem; padding:.8rem 1rem; }
  .ficha .dato { display:inline-block; margin-right:1.4rem; }
  .ficha .dato small { display:block; color:#6b7280; font-size:.72rem; }

  .totales { background:#f8fafc; border:1px solid #e2e8f0; border-radius:.5rem; padding:.7rem 1rem; }
  .totales .linea { display:flex; justify-content:space-between; font-size:.9rem; }
  .totales .grande { font-size:1.25rem; font-weight:700; border-top:1px solid #cbd5e1;
                     margin-top:.4rem; padding-top:.4rem; }
</style>

<div id="modalnv" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="nv_titulo">Emitir nota</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="nv_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="nv_codigo_venta" value=""/>
      <input type="hidden" id="nv_codclie" value=""/>

      <div id="nv_aviso" class="alert small" style="display:none"></div>

      <div class="row g-3 mb-3">
        <div class="col-md-2">
          <label class="form-label req" for="nv_f_clase">Clase</label>
          <select class="form-select" id="nv_f_clase">
            <option value="CREDITO">De crédito</option>
            <option value="DEBITO">De débito</option>
          </select>
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="nv_f_motivo">Motivo</label>
          <select class="form-select" id="nv_f_motivo"></select>
        </div>

        <div class="col-md-4 position-relative">
          <label class="form-label" for="nv_venta_buscar">Venta que corrige</label>
          <input type="text" class="form-control" id="nv_venta_buscar"
                 placeholder="Nº de venta, cliente o documento…">
          <div id="nv_venta_resultados" class="list-group position-absolute"></div>
          <div class="pista">Obligatoria si es una devolución.</div>
        </div>

        <div class="col-md-2">
          <label class="form-label" for="nv_f_fecha">Fecha</label>
          <input type="date" class="form-control" id="nv_f_fecha">
        </div>

        <div class="col-md-1">
          <label class="form-label" for="nv_timbrado">Punto</label>
          <select class="form-select" id="nv_timbrado"><option value="">—</option></select>
        </div>
      </div>

      <div class="ficha mb-3" id="nv_ficha" style="display:none"></div>

      <!-- ============================================================
           LO QUE SE DEVUELVE  -  solo para motivo DEVOLUCION
           ============================================================ -->
      <div id="nv_bloque_devolucion" style="display:none">
        <div class="row g-2 mb-2">
          <div class="col-md-4">
            <label class="form-label small mb-1" for="nv_almacen">Vuelve al depósito</label>
            <select class="form-select form-select-sm" id="nv_almacen">
              <option value="">El de la venta</option>
              <?php opciones($cat_nv->almacenes()); ?>
            </select>
          </div>
          <div class="col-md-8 d-flex align-items-end">
            <div class="pista">
              La mercadería vuelve al <b>mismo lote del que salió</b>: con FEFO una línea puede haber
              salido de varios.
            </div>
          </div>
        </div>

        <h6 class="mb-2">Qué se devuelve</h6>
        <div class="table-responsive">
          <table class="table table-sm" id="tabla_nv_dev">
            <thead class="table-light">
              <tr>
                <th style="width:2.5rem"></th>
                <th>Producto</th>
                <th class="text-end">Vendido</th>
                <th class="text-end">Se puede devolver</th>
                <th class="text-end">Precio</th>
                <th class="text-end" style="width:8rem">Devuelve</th>
                <th class="text-end">Importe</th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="pista" id="nv_pie_dev">Buscá la venta para ver sus líneas.</div>
      </div>

      <!-- ============================================================
           CONCEPTOS  -  para todo lo que no es devolucion
           ============================================================ -->
      <div id="nv_bloque_conceptos" style="display:none">
        <div class="d-flex align-items-center mb-2">
          <h6 class="mb-0">Conceptos</h6>
          <button type="button" class="btn btn-sm btn-soft-primary ms-auto" id="nv_btn_concepto">
            + agregar concepto
          </button>
        </div>
        <div class="table-responsive">
          <table class="table table-sm" id="tabla_nv_con">
            <thead class="table-light">
              <tr>
                <th style="min-width:18rem">Concepto</th>
                <th class="text-end" style="width:10rem">Importe</th>
                <th style="width:8rem">IVA</th>
                <th style="width:3rem"></th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="pista" id="nv_pie_con">Todavía no cargaste nada.</div>
      </div>

      <hr>

      <div class="row g-3">
        <div class="col-md-8">
          <label class="form-label" for="nv_observacion">Observación</label>
          <textarea class="form-control" id="nv_observacion" maxlength="255" style="min-height:4.5rem"></textarea>
        </div>
        <div class="col-md-4">
          <div class="totales">
            <div class="linea"><span>Exento</span><b id="nv_t_exento">0</b></div>
            <div class="linea"><span>IVA</span><b id="nv_t_iva">0</b></div>
            <div class="linea grande"><span>Total</span><b id="nv_t_total">0</b></div>
          </div>
          <div class="pista mt-1">
            Los totales que valen los calcula la base, no esta pantalla: acá es una vista previa.
          </div>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-success btn-lg" id="nv_btn_guardar">Emitir e imprimir</button>
    </div>
    </form>
  </div>
</div>
</div>
