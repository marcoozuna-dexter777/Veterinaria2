<?php
/* Fragmento: lo incluye vistas/Stock/index.php. El modal del KARDEX de un
   producto. Solo lectura: nada de lo que hay aca escribe. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
$cat = new Catalogos();
?>
<style>
  #modalstock .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  #modalstock .kpi small { display:block; color:#6b7280; }
  #modalstock .kpi b { font-size:1.15rem; }
  #modalstock table td, #modalstock table th { white-space:nowrap; font-size:.85rem; }
  #modalstock .sit-VENCIDO      { background:#fee2e2; color:#991b1b; }
  #modalstock .sit-POR-VENCER   { background:#fef3c7; color:#92400e; }
  #modalstock .sit-BAJO-MINIMO  { background:#e0e7ff; color:#3730a3; }
  #modalstock .entrada { color:#047857; }
  #modalstock .salida  { color:#b91c1c; }
</style>

<div id="modalstock" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-xl modal-dialog-scrollable">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title" id="stk_titulo">Kardex</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <input type="hidden" id="stk_producto" value=""/>

      <!-- Totales del producto -->
      <div class="row g-2 mb-3">
        <div class="col-6 col-md-3"><div class="kpi"><small>Stock total</small><b id="stk_total">—</b></div></div>
        <div class="col-6 col-md-3"><div class="kpi"><small>Costo promedio (<span id="stk_moneda">—</span>)</small><b id="stk_promedio">—</b></div></div>
        <div class="col-6 col-md-3"><div class="kpi"><small>Valor del stock</small><b id="stk_valor">—</b></div></div>
        <div class="col-6 col-md-3"><div class="kpi"><small>Mínimo / Reorden / Máximo</small><b id="stk_limites">—</b></div></div>
      </div>

      <!-- Promedio por moneda: solo aparece si hay mas de una (POR_MONEDA). -->
      <div id="stk_promedios_moneda" class="small text-muted mb-2" style="display:none"></div>

      <h6 class="mt-2">Dónde está</h6>
      <div class="table-responsive mb-3">
        <table class="table table-sm table-bordered" id="stk_ubicaciones">
          <thead><tr>
            <th>Depósito</th><th>Lote</th><th>Vencimiento</th>
            <th class="text-end">Cantidad</th><th class="text-end">Valor</th><th>Situación</th>
          </tr></thead>
          <tbody></tbody>
        </table>
      </div>

      <h6>Movimientos</h6>
      <div class="row g-2 align-items-end mb-2">
        <div class="col-md-4">
          <label class="form-label small mb-1" for="stk_almacen">Depósito</label>
          <select class="form-select form-select-sm" id="stk_almacen">
            <option value="">Todos</option>
            <?php opciones($cat->almacenes()); ?>
          </select>
        </div>
        <div class="col-md-3">
          <label class="form-label small mb-1" for="stk_desde">Desde</label>
          <input type="date" class="form-control form-control-sm" id="stk_desde">
        </div>
        <div class="col-md-3">
          <label class="form-label small mb-1" for="stk_hasta">Hasta</label>
          <input type="date" class="form-control form-control-sm" id="stk_hasta">
        </div>
        <div class="col-md-2">
          <button type="button" class="btn btn-sm btn-primary w-100" id="stk_filtrar">Ver</button>
        </div>
      </div>

      <div class="table-responsive">
        <table class="table table-sm table-striped" id="stk_kardex">
          <thead><tr>
            <th>Fecha</th><th>Tipo</th><th>Documento</th><th>Depósito</th><th>Lote</th>
            <th class="text-end">Entrada</th><th class="text-end">Salida</th><th class="text-end">Saldo</th>
            <th class="text-end">Costo unit.</th><th>Origen</th><th class="text-end">Promedio</th><th>Usuario</th>
          </tr></thead>
          <tbody></tbody>
        </table>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
    </div>
  </div>
</div>
</div>
