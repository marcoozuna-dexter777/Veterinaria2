<?php
/* Fragmento: lo incluye vistas/Inventarios/index.php. Pedido directo por URL
   no tiene conexion.php cargado y moriria con un fatal que XAMPP imprime con
   la ruta absoluta del servidor. Mismo control que el formulario de
   Recepcion de Mercaderias. */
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
  /* El semaforo de la grilla del detalle. Los colores NO son lo unico que
     distingue cada situacion: la columna SITUACIÓN dice la palabra. Con solo
     color, quien no distingue rojo de verde no puede usar la pantalla. */
  #modalinv .sit-FALTANTE   { background:#fee2e2; color:#991b1b; }
  #modalinv .sit-SOBRANTE   { background:#dbeafe; color:#1e40af; }
  #modalinv .sit-NO-CONTADO { background:#fef3c7; color:#92400e; }
  #modalinv .sit-OK         { background:#f3f4f6; color:#374151; }
  /* Conteo ciego sin cerrar: se dice que ya se contó, pero NADA de si
     coincide o no. El color delataría el teórico igual que el número. */
  #modalinv .sit-CONTADO    { background:#e0e7ff; color:#3730a3; }

  #modalinv .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  #modalinv .kpi small { display:block; color:#6b7280; }
  #modalinv .kpi b { font-size:1.15rem; }
  #modalinv .kpi.malo  b { color:#b91c1c; }
  #modalinv .kpi.bueno b { color:#1e40af; }

  #modalinv table td, #modalinv table th { font-size:.85rem; vertical-align:middle; }
  #modalinv #tabla_inv_detalle input.cant { width:6.5rem; text-align:right; }
  #modalinv #tabla_inv_detalle input.obs  { width:100%; min-width:10rem; }
  #modalinv .tapado { color:#9ca3af; font-style:italic; }
  #modalinv .fila-movida { box-shadow: inset 3px 0 0 #f59e0b; }

  #modalinv .tab-inv { padding:.6rem 1rem; border:0; background:none; border-bottom:2px solid transparent; }
  #modalinv .tab-inv.activa { border-bottom-color:#2563eb; font-weight:600; }
</style>

<div id="modalinv" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="inv_titulo">Inventario</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="inv_form" class="tw-h-full" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

      <!-- Vacio = se esta abriendo uno nuevo. Con valor = se esta mirando
           uno que ya existe. -->
      <input type="hidden" id="codigo_inventario" value=""/>
      <input type="hidden" id="inv_numero" value=""/>
      <input type="hidden" id="inv_estado" value=""/>
      <input type="hidden" id="inv_ciego" value="1"/>

      <!-- ============================================================
           PASO 1 - ABRIR: solo se ve cuando el inventario es nuevo
           ============================================================ -->
      <div id="inv_paso_abrir">
        <div class="alert alert-light border small">
          Al abrir el inventario se <b>congela</b> lo que el sistema dice que hay en ese depósito.
          La diferencia se va a calcular contra eso, no contra el saldo del día en que cierres:
          así lo que se venda o se reciba mientras contás no ensucia el resultado.
        </div>

        <div class="row g-3">
          <div class="col-md-4">
            <label class="form-label" for="inv_almacen">Depósito <span class="text-danger">*</span></label>
            <select class="form-select" id="inv_almacen">
              <option value="">Elegí un depósito…</option>
              <?php opciones($cat->almacenes()); ?>
            </select>
          </div>
          <div class="col-md-3">
            <label class="form-label" for="inv_fecha">Fecha del conteo <span class="text-danger">*</span></label>
            <input type="date" class="form-control" id="inv_fecha">
          </div>
          <div class="col-md-5">
            <label class="form-label" for="inv_observacion">Observación</label>
            <input type="text" class="form-control" id="inv_observacion" maxlength="255"
                   placeholder="Por ejemplo: cierre de trimestre">
          </div>
        </div>

        <h6 class="mt-4 mb-2">Qué contar</h6>
        <div class="row g-3">
          <div class="col-md-3">
            <label class="form-label" for="inv_tipo">Solo un tipo de producto</label>
            <select class="form-select" id="inv_tipo">
              <option value="">— todos los tipos —</option>
              <?php opciones($cat->tipos_producto()); ?>
            </select>
            <div class="form-text">
              Sirve para contar por partes: hoy los medicamentos, mañana el resto.
            </div>
          </div>

          <div class="col-md-3">
            <label class="form-label" for="inv_marca">Solo una marca</label>
            <select class="form-select" id="inv_marca">
              <option value="">— todas las marcas —</option>
              <?php opciones($cat->marcas()); ?>
            </select>
            <div class="form-text">
              Los tres filtros se combinan: lo que cumpla todos a la vez.
            </div>
          </div>

          <div class="col-md-3">
            <label class="form-label" for="inv_vence">Solo lo que vence dentro de</label>
            <div class="input-group">
              <input type="number" class="form-control" id="inv_vence" min="1" max="3650" placeholder="—">
              <span class="input-group-text">días</span>
            </div>
            <div class="form-text">
              Vacío = contar todo el depósito. Con un número, solo los lotes que vencen pronto:
              sirve para un control rápido sin parar el negocio.
            </div>
          </div>
          <div class="col-md-9">
            <div class="form-check mt-4">
              <input class="form-check-input" type="checkbox" id="inv_ciego_chk" checked>
              <label class="form-check-label" for="inv_ciego_chk">
                <b>Conteo a ciegas</b> (recomendado)
                <div class="form-text mt-0">
                  La planilla NO muestra lo que el sistema cree que hay. Si el que cuenta ve «12»,
                  escribe 12 y sigue de largo: el conteo a ciegas es el único que detecta algo.
                </div>
              </label>
            </div>
            <div class="form-check">
              <input class="form-check-input" type="checkbox" id="inv_sin_saldo_chk">
              <label class="form-check-label" for="inv_sin_saldo_chk">
                Incluir productos que hoy están en cero en este depósito
                <div class="form-text mt-0">
                  Agranda mucho la planilla. Lo que aparezca de más se puede agregar igual al importar.
                </div>
              </label>
            </div>
          </div>
        </div>
      </div>

      <!-- ============================================================
           PASO 2 EN ADELANTE - el inventario ya existe
           ============================================================ -->
      <div id="inv_paso_detalle" style="display:none">

        <div id="inv_aviso_estado" class="alert small" style="display:none"></div>

        <!-- Cabecera de solo lectura -->
        <div class="row g-2 mb-3">
          <div class="col-6 col-md-2"><div class="kpi"><small>Depósito</small><b id="inv_k_deposito">—</b></div></div>
          <div class="col-6 col-md-2"><div class="kpi"><small>Fecha</small><b id="inv_k_fecha">—</b></div></div>
          <div class="col-6 col-md-2"><div class="kpi"><small>Estado</small><b id="inv_k_estado">—</b></div></div>
          <div class="col-6 col-md-2"><div class="kpi"><small>Contadas / Total</small><b id="inv_k_contadas">—</b></div></div>
          <div class="col-6 col-md-2"><div class="kpi malo"><small>Faltante (<span class="inv_moneda">—</span>)</small><b id="inv_k_faltante">—</b></div></div>
          <div class="col-6 col-md-2"><div class="kpi bueno"><small>Sobrante (<span class="inv_moneda">—</span>)</small><b id="inv_k_sobrante">—</b></div></div>
        </div>

        <!-- Barra de acciones -->
        <div class="d-flex flex-wrap gap-2 align-items-center mb-3">
          <a href="#" id="inv_btn_planilla" class="btn btn-sm btn-soft-primary">
            <i class="ri-file-excel-2-line align-middle me-1"></i> Descargar planilla
          </a>

          <label class="btn btn-sm btn-soft-primary mb-0" id="inv_lbl_importar">
            <i class="ri-upload-2-line align-middle me-1"></i> Importar planilla contada
            <input type="file" id="inv_archivo" accept=".xlsx,.csv" style="display:none">
          </label>

          <button type="button" class="btn btn-sm btn-soft-secondary" id="inv_btn_agregar">
            <i class="ri-add-line align-middle me-1"></i> Agregar producto
          </button>

          <div class="ms-auto d-flex gap-2 align-items-center">
            <div class="form-check mb-0">
              <input class="form-check-input" type="checkbox" id="inv_solo_dif">
              <label class="form-check-label small" for="inv_solo_dif">Solo diferencias</label>
            </div>
            <input type="search" class="form-control form-control-sm" id="inv_buscar"
                   placeholder="Buscar producto…" style="width:14rem">
          </div>
        </div>

        <!-- Agregar un producto que apareció y no estaba en la planilla -->
        <div id="inv_caja_agregar" class="border rounded p-3 mb-3 bg-light" style="display:none">
          <div class="row g-2 align-items-end">
            <div class="col-md-4">
              <label class="form-label small mb-1" for="inv_ag_buscar">Producto</label>
              <input type="text" class="form-control form-control-sm" id="inv_ag_buscar"
                     placeholder="Nombre, código de barras o código">
              <div id="inv_ag_resultados" class="list-group position-absolute" style="z-index:5; max-width:32rem"></div>
              <input type="hidden" id="inv_ag_producto">
            </div>
            <div class="col-md-2">
              <label class="form-label small mb-1" for="inv_ag_lote">Lote</label>
              <input type="text" class="form-control form-control-sm" id="inv_ag_lote" maxlength="50">
            </div>
            <div class="col-md-2">
              <label class="form-label small mb-1" for="inv_ag_venc">Vencimiento</label>
              <input type="date" class="form-control form-control-sm" id="inv_ag_venc">
            </div>
            <div class="col-md-2">
              <label class="form-label small mb-1" for="inv_ag_cant">Cantidad contada</label>
              <input type="number" class="form-control form-control-sm" id="inv_ag_cant" min="0" step="any">
            </div>
            <div class="col-md-2">
              <button type="button" class="btn btn-sm btn-primary w-100" id="inv_ag_confirmar">Agregar</button>
            </div>
          </div>
          <div class="form-text mt-1">
            Para lo que apareció en el depósito y el sistema no tenía. Entra con cantidad de sistema 0,
            así que todo lo que cuentes acá va a figurar como sobrante.
          </div>
        </div>

        <div class="table-responsive">
          <table class="table table-sm table-hover" id="tabla_inv_detalle">
            <thead class="table-light">
              <tr>
                <th>Producto</th>
                <th>Lote</th>
                <th>Vence</th>
                <th>Unidad</th>
                <th class="text-end" id="th_sistema">Sistema</th>
                <th class="text-end">Contado</th>
                <th class="text-end">Diferencia</th>
                <th class="text-end">Valor dif.</th>
                <th>Situación</th>
                <th>Motivo</th>
                <th>Observación</th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="small text-muted mt-1" id="inv_pie_tabla"></div>
      </div>
    </div>

    <div class="modal-footer">
      <div class="me-auto small text-muted" id="inv_pie_ayuda"></div>

      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>

      <button type="button" class="btn btn-danger"  id="inv_btn_anular"  style="display:none">Anular</button>
      <button type="button" class="btn btn-primary" id="inv_btn_abrir"   style="display:none">Abrir inventario</button>
      <button type="button" class="btn btn-primary" id="inv_btn_guardar" style="display:none">Guardar conteo</button>
      <button type="button" class="btn btn-success" id="inv_btn_cerrar"  style="display:none">Cerrar y aplicar ajustes</button>
    </div>
    </form>
  </div>
</div>
</div>


<!-- =========================================================================
     INFORME DE MOVIMIENTOS DEL PERIODO

     Esto NO es el inventario: es el kardex resumido. Sale entero de
     Movimientos_Stock, que ya guarda el tipo de cada movimiento.
     ========================================================================= -->
<div id="modalresumen" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-xl modal-dialog-scrollable">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title">Movimientos del período</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <div class="row g-2 align-items-end mb-3">
        <div class="col-md-4">
          <label class="form-label small mb-1" for="res_almacen">Depósito</label>
          <select class="form-select form-select-sm" id="res_almacen">
            <option value="">Todos</option>
            <?php opciones($cat->almacenes()); ?>
          </select>
        </div>
        <div class="col-md-3">
          <label class="form-label small mb-1" for="res_desde">Desde</label>
          <input type="date" class="form-control form-control-sm" id="res_desde">
        </div>
        <div class="col-md-3">
          <label class="form-label small mb-1" for="res_hasta">Hasta</label>
          <input type="date" class="form-control form-control-sm" id="res_hasta">
        </div>
        <div class="col-md-2">
          <button type="button" class="btn btn-sm btn-primary w-100" id="res_ver">Ver</button>
        </div>
      </div>

      <div class="table-responsive">
        <table class="table table-sm table-striped" id="tabla_resumen">
          <thead class="table-light">
            <tr>
              <th>Producto</th>
              <th>Unidad</th>
              <th class="text-end">Saldo inicial</th>
              <th class="text-end">Entró</th>
              <th class="text-end">Vendido</th>
              <th class="text-end">Consumido</th>
              <th class="text-end">Vencido</th>
              <th class="text-end">Roto</th>
              <th class="text-end">Otras salidas</th>
              <th class="text-end">Saldo final</th>
              <th class="text-end">Valor</th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="form-text">
        «Vencido» y «Roto» salen del motivo que se eligió al hacer el ajuste. Un ajuste sin motivo
        cae en «Otras salidas».
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
    </div>
  </div>
</div>
</div>
