<?php
/* Fragmento: lo incluye vistas/facturas_proveedor/index.php. Pedido directo
   por URL no tiene conexion.php cargado y moriria con un fatal que XAMPP
   imprime con la ruta absoluta del servidor. */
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
  #modalfac .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  #modalfac .kpi small { display:block; color:#6b7280; }
  #modalfac .kpi b { font-size:1.05rem; }
  #modalfac .req::after { content:" *"; color:#dc2626; }
  .pista { font-size:.8rem; color:#64748b; }

  #modalfac table td, #modalfac table th,
  #modalsaldos table td, #modalsaldos table th,
  #modalrec table td, #modalrec table th { font-size:.85rem; vertical-align:middle; }

  #fac_prov_resultados { z-index:6; width:100%; max-height:20rem; overflow:auto; }
  #modalfac .total-grande { font-size:1.8rem; font-weight:700; line-height:1.1; }

  /* La situacion se dice con PALABRAS ademas del color: con solo color,
     quien no distingue rojo de verde no puede usar la pantalla. */
  .sit-VENCIDA  { color:#b91c1c; font-weight:600; }
  .sit-PAGADA   { color:#166534; }
  .sit-AL       { color:#1d4ed8; }
  .fila-vencida { background:#fee2e2; }
</style>

<div id="modalfac" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-xl">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title" id="fac_titulo">Factura de proveedor</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="fac_form" autocomplete="off">
    <div class="modal-body">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="codigo_factura" value=""/>

      <div id="fac_aviso" class="alert small" style="display:none"></div>

      <!-- ============================================================
           CABECERA
           ============================================================ -->
      <div class="row g-3 mb-3">

        <div class="col-md-5 position-relative">
          <label class="form-label req" for="fac_prov_buscar">Proveedor</label>
          <input type="text" class="form-control" id="fac_prov_buscar"
                 placeholder="Nombre, RUC o teléfono…">
          <div id="fac_prov_resultados" class="list-group position-absolute"></div>
          <input type="hidden" id="codprov" value=""/>
          <div class="pista" id="fac_prov_elegido">—</div>
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="numero_factura">Nº de factura</label>
          <input type="text" class="form-control" id="numero_factura" maxlength="30"
                 placeholder="001-001-0001234">
          <div class="pista">El que viene impreso en el papel.</div>
        </div>

        <div class="col-md-2">
          <label class="form-label" for="timbrado">Timbrado</label>
          <input type="text" class="form-control" id="timbrado" maxlength="20">
        </div>

        <div class="col-md-2">
          <label class="form-label" for="codigo_moneda">Moneda</label>
          <select class="form-select" id="codigo_moneda"></select>
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="fac_fecha">Fecha de la factura</label>
          <input type="date" class="form-control" id="fac_fecha">
        </div>

        <div class="col-md-3">
          <label class="form-label" for="fecha_vencimiento">Vence</label>
          <input type="date" class="form-control" id="fecha_vencimiento">
          <div class="pista">Vacío = contado.</div>
        </div>

        <div class="col-md-6">
          <label class="form-label" for="fac_observacion">Observación</label>
          <input type="text" class="form-control" id="fac_observacion" maxlength="255">
        </div>
      </div>

      <!-- ============================================================
           IMPORTES
           ============================================================ -->
      <div class="row g-3 mb-3">
        <div class="col-md-3">
          <label class="form-label req" for="fac_total">TOTAL de la factura</label>
          <input type="number" class="form-control form-control-lg text-end" id="fac_total"
                 min="0" step="any">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="total_iva">IVA incluido</label>
          <input type="number" class="form-control text-end" id="total_iva" min="0" step="any">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="total_exento">Exento</label>
          <input type="number" class="form-control text-end" id="total_exento" min="0" step="any">
        </div>
        <div class="col-md-3">
          <div class="kpi mt-4">
            <small>SALDO</small>
            <div class="total-grande" id="fac_k_saldo">—</div>
          </div>
        </div>
      </div>

      <!-- ============================================================
           EL DESGLOSE POR TASA DE IVA

           Hace falta para el libro de compras y para el Formulario 120, que
           piden gravadas al 10% y al 5% SEPARADAS con su IVA cada una. La
           factura guardaba un solo total_iva, y de un numero solo no hay
           forma de deducir el reparto.

           Es OPCIONAL: una factura sin desglosar se guarda igual y queda
           marcada como tal en dbo.vw_libro_compras (desglosado = 0). Mejor
           una factura cargada sin desglose que una factura sin cargar.
           ============================================================ -->
      <div class="row g-3 mb-3">
        <div class="col-12">
          <div class="d-flex align-items-center">
            <h6 class="mb-0">Desglose por tasa de IVA</h6>
            <button type="button" class="btn btn-sm btn-light ms-3" id="fac_btn_todo10">
              Todo al 10%
            </button>
            <span class="form-text ms-3 mb-0">Para el libro de compras. Se puede dejar vacío.</span>
          </div>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="gravado_10">Gravadas 10%</label>
          <input type="number" class="form-control text-end" id="gravado_10" min="0" step="any">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="iva_10">IVA 10%</label>
          <input type="number" class="form-control text-end" id="iva_10" min="0" step="any">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="gravado_5">Gravadas 5%</label>
          <input type="number" class="form-control text-end" id="gravado_5" min="0" step="any">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="iva_5">IVA 5%</label>
          <input type="number" class="form-control text-end" id="iva_5" min="0" step="any">
        </div>

        <div class="col-12">
          <div class="alert small mb-0" id="fac_desglose_aviso" style="display:none"></div>
        </div>
      </div>

      <!-- ============================================================
           RECEPCIONES QUE CUBRE

           El vinculo es informativo: sirve para rastrear y para saber que
           falta facturar. El monto que manda es el del papel, no el de la
           recepcion.
           ============================================================ -->
      <div class="d-flex align-items-center mb-2">
        <h6 class="mb-0">Recepciones que cubre</h6>
        <button type="button" class="btn btn-sm btn-soft-primary ms-auto" id="fac_btn_traer">
          <i class="ri-download-2-line align-middle me-1"></i> Traer de una recepción
        </button>
      </div>

      <div class="table-responsive">
        <table class="table table-sm" id="tabla_fac_rec">
          <thead class="table-light">
            <tr>
              <th>Nº RM</th><th>Fecha</th><th>Remito</th><th>Nº OC</th>
              <th class="text-end">Valor recibido</th><th></th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista" id="fac_pie_rec">
        Opcional. Sirve para rastrear qué entrega cubre esta factura y para saber qué falta facturar.
      </div>

      <!-- ============================================================
           ORDENES DE COMPRA QUE CUBRE

           La OC NO es obligatoria: hay compras que no pasan por una
           orden. Cuando la hay, sirve para traer el total y para
           rastrear.
           ============================================================ -->
      <div class="d-flex align-items-center mb-2 mt-3">
        <h6 class="mb-0">Órdenes de compra que cubre</h6>
        <button type="button" class="btn btn-sm btn-soft-primary ms-auto" id="fac_btn_traer_oc">
          <i class="ri-file-list-3-line align-middle me-1"></i> Traer de una OC
        </button>
      </div>

      <div class="table-responsive">
        <table class="table table-sm" id="tabla_fac_oc">
          <thead class="table-light">
            <tr>
              <th>Nº OC</th><th>Fecha</th><th>Recepción</th>
              <th class="text-end">Total de la OC</th><th></th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista" id="fac_pie_oc">
        Opcional. Si la compra no pasó por una orden, dejalo vacío.
      </div>

      <!-- ============================================================
           PAGOS RECIBIDOS - solo al mirar una factura guardada
           ============================================================ -->
      <div id="fac_bloque_pagos" class="mt-3" style="display:none">
        <h6 class="mb-2">Pagos aplicados</h6>
        <div class="table-responsive">
          <table class="table table-sm table-bordered" id="tabla_fac_pagos">
            <thead class="table-light">
              <tr><th>Nº pago</th><th>Fecha</th><th>Forma</th><th>Referencia</th>
                  <th class="text-end">Aplicado</th><th>Estado</th></tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="row g-2">
          <div class="col-md-6"><div class="kpi"><small>Cargó</small><b id="fac_k_cargo">—</b></div></div>
          <div class="col-md-6"><div class="kpi"><small>Registrada</small><b id="fac_k_alta">—</b></div></div>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger"  id="fac_btn_anular" style="display:none">Anular</button>
      <button type="button" class="btn btn-success" id="fac_btn_guardar">Guardar</button>
    </div>
    </form>
  </div>
</div>
</div>


<!-- =========================================================================
     TRAER DE UNA RECEPCION

     Lista las recepciones de ese proveedor que todavia no estan en ninguna
     factura, con su valor calculado (cantidad recibida por el precio de la
     orden de compra: Detalles_Recepcion no guarda precio).
     ========================================================================= -->
<div id="modaltraer" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-lg">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title">Recepciones sin facturar de este proveedor</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <div class="table-responsive">
        <table class="table table-sm table-hover" id="tabla_traer">
          <thead class="table-light">
            <tr>
              <th style="width:3rem"></th>
              <th>Nº RM</th><th>Fecha</th><th>Remito</th><th>Nº OC</th>
              <th class="text-end">Valor</th><th class="text-end">Días</th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista">
        Marcá las que cubre esta factura. El total se propone sumando lo marcado, pero
        <b>podés cambiarlo</b>: el monto que vale es el del papel.
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
      <button type="button" class="btn btn-primary" id="traer_btn">Agregar las marcadas</button>
    </div>
  </div>
</div>
</div>


<!-- =========================================================================
     TRAER DE UNA ORDEN DE COMPRA

     Solo las OC aprobadas de ese proveedor que todavia no estan en ninguna
     factura. Muestra el total de la orden y cuanto de eso entro de verdad
     al deposito: si la factura llega por la OC entera pero solo se recibio
     la mitad, queda a la vista antes de aceptar la deuda.
     ========================================================================= -->
<div id="modaltraeroc" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-lg">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title">Órdenes de compra sin facturar de este proveedor</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <div class="table-responsive">
        <table class="table table-sm table-hover" id="tabla_traer_oc">
          <thead class="table-light">
            <tr>
              <th style="width:3rem"></th>
              <th>Nº OC</th><th>Fecha</th><th>Recepción</th>
              <th class="text-end">Total OC</th><th class="text-end">Recibido</th><th class="text-end">Días</th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista">
        <b>Recibido</b> es cuánto de esa orden entró realmente al depósito. Si es menor que el total,
        la factura puede estar adelantando mercadería que todavía no llegó.
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
      <button type="button" class="btn btn-primary" id="traer_oc_btn">Agregar las marcadas</button>
    </div>
  </div>
</div>
</div>


<!-- =========================================================================
     DEUDA POR PROVEEDOR
     ========================================================================= -->
<div id="modalsaldos" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-lg">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title">Deuda por proveedor</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <div class="table-responsive">
        <table class="table table-sm" id="tabla_saldos">
          <thead class="table-light">
            <tr>
              <th>Proveedor</th><th>RUC</th><th>Moneda</th>
              <th class="text-end">Facturas</th><th class="text-end">Deuda</th>
              <th class="text-end">Vencido</th><th>Vence primero</th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista">
        Agrupado también por moneda: sumar guaraníes con dólares daría un número que no significa nada.
        <b>Tocá un proveedor</b> para ver factura por factura.
      </div>

      <!-- El detalle de UN proveedor. No puede salir de la grilla
           principal: el saldo es una función escalar y el SELECT que arma
           `listar` no tiene lugar para una llamada por fila. -->
      <div id="saldos_detalle" class="mt-3" style="display:none">
        <h6 class="mb-2" id="saldos_detalle_titulo">Facturas pendientes</h6>
        <div class="table-responsive">
          <table class="table table-sm table-hover" id="tabla_saldos_det">
            <thead class="table-light">
              <tr>
                <th>Nº factura</th><th>Fecha</th><th>Vence</th><th>Situación</th>
                <th class="text-end">Total</th><th class="text-end">Saldo</th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="pista">Tocá una factura para abrirla.</div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
    </div>
  </div>
</div>
</div>


<!-- =========================================================================
     RECEPCIONES SIN FACTURAR (todas)

     Es mercaderia que ya esta adentro y que nadie facturo: plata que el
     proveedor va a reclamar tarde o temprano.
     ========================================================================= -->
<div id="modalrec" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-xl">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title">Recepciones sin facturar</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <div class="table-responsive">
        <table class="table table-sm" id="tabla_rec">
          <thead class="table-light">
            <tr>
              <th>Nº RM</th><th>Fecha</th><th>Proveedor</th><th>Remito</th><th>Nº OC</th>
              <th>Moneda</th><th class="text-end">Valor</th><th class="text-end">Días sin facturar</th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista">
        Mercadería que ya entró y que todavía no está en ninguna factura.
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
    </div>
  </div>
</div>
</div>
