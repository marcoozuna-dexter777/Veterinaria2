<?php
/* Fragmento: lo incluye vistas/ventas/listado.php. Pedido directo por URL no
   tiene conexion.php cargado y moriria con un fatal que XAMPP imprime con
   la ruta absoluta del servidor. Mismo control que el resto de los modulos.

   Esto es SOLO PARA MIRAR una venta ya registrada. Cargar una venta se hace
   en el punto de venta (index.php), no aca: una venta no se edita, se anula
   y se hace otra. Por eso ningun campo de esta pantalla es editable. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modalven .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  #modalven .kpi small { display:block; color:#6b7280; }
  #modalven .kpi b { font-size:1.05rem; }
  #modalven .pista { font-size:.8rem; color:#64748b; }
  #modalven table td, #modalven table th { font-size:.85rem; vertical-align:middle; }
  #modalven .total-grande { font-size:2rem; font-weight:700; line-height:1.1; }
  #modalven .dato { border-bottom:1px solid #f1f5f9; padding:.25rem 0; }
  #modalven .dato small { display:block; color:#6b7280; }
</style>

<div id="modalven" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-xl">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title" id="ven_titulo">Venta</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <input type="hidden" name="csrf" id="ven_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="codigo_venta" value=""/>
      <input type="hidden" id="ven_numero" value=""/>

      <div id="ven_aviso" class="alert small" style="display:none"></div>

      <!-- ---------- CABECERA ---------- -->
      <div class="row g-3 mb-3">
        <div class="col-md-3"><div class="dato"><small>Depósito</small><b id="ven_d_almacen">—</b></div></div>
        <div class="col-md-4"><div class="dato"><small>Cliente</small><b id="ven_d_cliente">—</b></div></div>
        <div class="col-md-2"><div class="dato"><small>Mascota</small><b id="ven_d_mascota">—</b></div></div>
        <div class="col-md-3"><div class="dato"><small>Fecha</small><b id="ven_d_fecha">—</b></div></div>
        <div class="col-md-12"><div class="dato"><small>Observación</small><b id="ven_d_obs">—</b></div></div>
      </div>

      <!-- ---------- DETALLE ---------- -->
      <div class="table-responsive">
        <table class="table table-sm" id="tabla_lineas">
          <thead class="table-light">
            <tr>
              <th>Producto</th>
              <th>Unidad</th>
              <th class="text-end">Cantidad</th>
              <th class="text-end">Precio</th>
              <th class="text-end">Descuento</th>
              <th class="text-end">IVA</th>
              <th class="text-end">Total</th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>

      <div class="row g-3 mt-2">

        <!-- ---------- TOTALES ---------- -->
        <div class="col-md-5">
          <h6 class="mb-2">Totales</h6>
          <div class="row g-2">
            <div class="col-6"><div class="kpi"><small>Exentas</small><b id="ven_k_exento">0</b></div></div>
            <div class="col-6"><div class="kpi"><small>IVA</small><b id="ven_k_iva">0</b></div></div>
            <div class="col-6"><div class="kpi"><small>Descuentos</small><b id="ven_k_desc">0</b></div></div>
            <div class="col-6"><div class="kpi"><small>Ítems</small><b id="ven_k_items">0</b></div></div>
          </div>
          <div class="kpi mt-2">
            <small>TOTAL COBRADO</small>
            <div class="total-grande" id="ven_k_total">0</div>
          </div>
        </div>

        <!-- ---------- COBRO ---------- -->
        <div class="col-md-7">
          <h6 class="mb-2">Cómo se cobró</h6>
          <div class="table-responsive">
            <table class="table table-sm" id="tabla_pagos">
              <thead class="table-light">
                <tr><th>Forma</th><th class="text-end">Importe</th><th>Referencia</th></tr>
              </thead>
              <tbody></tbody>
            </table>
          </div>

          <h6 class="mb-2 mt-3">Desglose de IVA</h6>
          <div class="table-responsive">
            <table class="table table-sm table-bordered" id="tabla_iva">
              <thead class="table-light">
                <tr><th>Tasa</th><th class="text-end">Gravado</th><th class="text-end">IVA</th><th class="text-end">Total</th></tr>
              </thead>
              <tbody></tbody>
            </table>
          </div>

          <div class="row g-2">
            <div class="col-md-6"><div class="kpi"><small>Vendió</small><b id="ven_k_vendio">—</b></div></div>
            <div class="col-md-6"><div class="kpi"><small>Registrada</small><b id="ven_k_alta">—</b></div></div>
          </div>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger" id="ven_btn_anular" style="display:none">Anular</button>
    </div>
  </div>
</div>
</div>


<!-- =========================================================================
     CIERRE DE CAJA

     Sale de Ventas_Pagos, que es donde vive el reparto del total entre las
     formas de cobro. No hay apertura ni cierre de turno: es una consulta.
     ========================================================================= -->
<div id="modalcaja" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-lg">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title">Cierre de caja</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <div class="row g-2 align-items-end mb-3">
        <div class="col-md-4">
          <label class="form-label small mb-1" for="caja_desde">Desde</label>
          <input type="date" class="form-control form-control-sm" id="caja_desde">
        </div>
        <div class="col-md-4">
          <label class="form-label small mb-1" for="caja_hasta">Hasta</label>
          <input type="date" class="form-control form-control-sm" id="caja_hasta">
        </div>
        <div class="col-md-4">
          <div class="form-check mb-2">
            <input class="form-check-input" type="checkbox" id="caja_solo_mio" checked>
            <label class="form-check-label small" for="caja_solo_mio">Solo mis ventas</label>
          </div>
          <button type="button" class="btn btn-sm btn-primary w-100" id="caja_ver">Ver</button>
        </div>
      </div>

      <div class="table-responsive">
        <table class="table table-sm" id="tabla_caja">
          <thead class="table-light">
            <tr><th>Forma de cobro</th><th class="text-end">Ventas</th><th class="text-end">Importe</th></tr>
          </thead>
          <tbody></tbody>
          <tfoot><tr class="table-light fw-semibold">
            <td>TOTAL</td><td class="text-end" id="caja_t_ventas">—</td><td class="text-end" id="caja_t_importe">—</td>
          </tr></tfoot>
        </table>
      </div>
      <div class="form-text">Las ventas anuladas no cuentan.</div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
    </div>
  </div>
</div>
</div>
