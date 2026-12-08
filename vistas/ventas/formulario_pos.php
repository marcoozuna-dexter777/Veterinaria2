<?php
/* Fragmento: lo incluye vistas/ventas/index.php (el punto de venta). Pedido
   directo por URL no tiene conexion.php cargado y moriria con un fatal que
   XAMPP imprime con la ruta absoluta del servidor. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

$cat_pos = new Catalogos();
?>

<!-- =========================================================================
     COBRO

     El reparto del total entre formas de cobro sale de la pantalla principal
     a proposito: en el mostrador lo unico que importa mientras se cargan
     productos es el codigo y el total. El como se paga recien aparece al
     final, que es cuando el cliente lo dice.
     ========================================================================= -->
<div id="modalcobro" class="modal fade" tabindex="-1" data-bs-backdrop="static">
<div class="modal-dialog modal-lg">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title">Cobrar</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">

      <div class="row g-2 mb-3">
        <div class="col-md-5">
          <div class="kpi">
            <small>TOTAL A COBRAR</small>
            <div class="total-grande" id="cob_total">0</div>
          </div>
        </div>
        <div class="col-md-7">
          <div class="row g-2">
            <div class="col-4"><div class="kpi"><small>Ítems</small><b id="cob_items">0</b></div></div>
            <div class="col-4"><div class="kpi"><small>IVA</small><b id="cob_iva">0</b></div></div>
            <div class="col-4"><div class="kpi"><small>Exentas</small><b id="cob_exento">0</b></div></div>
          </div>
        </div>
      </div>

      <div class="d-flex align-items-center mb-2">
        <h6 class="mb-0">Cómo se cobra</h6>
        <button type="button" class="btn btn-sm btn-link ms-auto p-0" id="cob_btn_agregar">
          + otra forma de pago
        </button>
      </div>

      <div class="table-responsive">
        <table class="table table-sm" id="tabla_pagos">
          <thead class="table-light">
            <tr>
              <th>Forma</th>
              <th class="text-end">Importe</th>
              <th>Referencia</th>
              <th></th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>

      <div class="d-flex align-items-center">
        <div id="cob_estado" class="fw-semibold"></div>
        <button type="button" class="btn btn-sm btn-soft-primary ms-auto" id="cob_btn_completar">
          Completar con el faltante
        </button>
      </div>

      <!-- Calculadora de vuelto: NO se guarda. El vuelto es plata física; lo
           que se registra es lo que se cobró. -->
      <div class="row g-2 mt-3 align-items-end">
        <div class="col-6">
          <label class="form-label small mb-1" for="cob_recibido">Recibí en efectivo</label>
          <input type="number" class="form-control" id="cob_recibido" min="0" step="any">
        </div>
        <div class="col-6">
          <div class="kpi"><small>Vuelto</small><b id="cob_vuelto">—</b></div>
        </div>
      </div>
      <div class="pista">Solo para contar el vuelto. No se guarda.</div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Volver</button>
      <button type="button" class="btn btn-success btn-lg" id="cob_btn_guardar">COBRAR Y GUARDAR</button>
    </div>
  </div>
</div>
</div>


<!-- =========================================================================
     ALTA RAPIDA DE CLIENTE

     Es el mismo controlador que la pantalla de Clientes: no hay un alta
     "de mostrador" aparte que despues quede distinta. Solo se piden los
     campos que se pueden preguntar con el cliente enfrente; el resto se
     completa despues desde Clientes.
     ========================================================================= -->
<div id="modalclienuevo" class="modal fade" tabindex="-1">
<div class="modal-dialog">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title">Cliente nuevo</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <div class="row g-2">

        <div class="col-md-12">
          <label class="form-label small mb-1 req" for="cli_nomclie">Nombre</label>
          <input type="text" class="form-control" id="cli_nomclie" maxlength="100">
        </div>

        <div class="col-md-6">
          <label class="form-label small mb-1" for="cli_documento">Documento (CI / RUC)</label>
          <input type="text" class="form-control" id="cli_documento" maxlength="20">
        </div>

        <div class="col-md-6">
          <label class="form-label small mb-1" for="cli_telclie">Teléfono</label>
          <input type="text" class="form-control" id="cli_telclie" maxlength="25">
        </div>

        <div class="col-md-6">
          <label class="form-label small mb-1" for="cli_mailclie">Correo</label>
          <input type="email" class="form-control" id="cli_mailclie" maxlength="100">
        </div>

        <div class="col-md-6">
          <label class="form-label small mb-1" for="cli_codciu">Ciudad</label>
          <select class="form-select" id="cli_codciu">
            <option value="">—</option>
            <?php opciones($cat_pos->ciudades()); ?>
          </select>
        </div>

        <div class="col-md-12">
          <label class="form-label small mb-1" for="cli_direclie">Dirección</label>
          <input type="text" class="form-control" id="cli_direclie" maxlength="200">
        </div>
      </div>

      <div class="pista mt-2">
        Al guardarlo queda elegido en la venta. Lo que falte se completa después desde Clientes.
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
      <button type="button" class="btn btn-primary" id="cli_btn_guardar">Guardar y usar</button>
    </div>
  </div>
</div>
</div>
