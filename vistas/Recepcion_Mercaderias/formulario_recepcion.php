<?php
/* Fragmento: lo incluye vistas/Recepcion_Mercaderias/index.php. Pedido
   directo por URL no tiene conexion.php cargado y moriria con un fatal que
   XAMPP imprime con la ruta absoluta del servidor. Mismo control que el
   formulario de Solicitud de Compra. */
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
<div id="modalrec" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
    <div class="modal-content tw-h-full">

        <div class="modal-header">
            <h5 class="modal-title" id="lbltitulo"></h5>
            <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
        </div>

        <form method="post" id="rec_form" class="tw-h-full" autocomplete="off">
        <div class="modal-body tw-h-[calc(95vh-100px)] tw-overflow-y-auto">
            <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

            <!-- El codigo interno. Vacio = alta; con valor = se esta mirando
                 una recepcion que ya existe, y el formulario queda de solo
                 lectura: una recepcion no se edita, se anula. -->
            <input type="hidden" id="codigo_recepcion" value=""/>

<div class="tw-flex tw-flex-col tw-flex-grow tw-overflow-hidden">
  <div class="tw-border-b tw-px-6 tw-shrink-0">
    <div class="tw-flex tw-flex-col">
      <h2 class="tw-text-xl tw-font-bold tw-text-black dark:tw-text-white">
        Recepción de Mercaderías
      </h2>
      <p class="tw-text-sm tw-text-black dark:tw-text-[#9da9b5]">
        Lo que llegó de una orden de compra aprobada, y en qué depósito entró.
      </p>
    </div>

    <nav class="tw-flex tw-space-x-4 -tw-mb-px" id="nav_recepcion">
      <button type="button" class="tab-recepcion activa" data-panel="rec_general">
        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">inventory_2</span>
        <span>Información General</span>
      </button>
      <button type="button" class="tab-recepcion" data-panel="rec_auditoria" style="display:none">
        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
        <span>Auditoría</span>
      </button>
    </nav>
  </div>
</div>

  <div class="tw-p-6">

    <div class="tw-space-y-6" id="rec_general">

      <!-- Aviso de anulada. Una recepcion anulada se sigue pudiendo mirar,
           pero no cuenta para lo recibido de la OC. -->
      <div id="aviso_anulada" style="display:none"
           class="tw-rounded-lg tw-border tw-border-red-300 tw-bg-red-50 dark:tw-bg-red-950 tw-px-4 tw-py-2 tw-text-sm tw-text-red-800 dark:tw-text-red-200">
        Esta recepción está ANULADA: no cuenta para lo recibido de la orden.
      </div>

<div class="tw-grid tw-grid-cols-2 lg:tw-grid-cols-4 tw-gap-4">

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black tw-pb-2" for="numero_rm">
            Número de Recepción
          </label>
          <!-- Lo asigna la base al guardar ('RM-000001'). -->
          <input id="numero_rm" type="text" readonly
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codigo_compras">
            Orden de Compra <span class="tw-text-red-500">*</span>
          </label>
          <!-- Solo las OC APROBADAS a las que todavia les falta algo por
               llegar. Lo llena funciones_recepcion.js al abrir el modal,
               porque la lista cambia con cada recepcion. Al elegir una se
               cargan sus renglones pendientes. -->
          <select id="codigo_compras" name="codigo_compras" required
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm">
            <option selected disabled value="">Seleccione una orden</option>
          </select>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Seleccione la orden de compra.</div>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="proveedor_txt">
            Proveedor
          </label>
          <!-- Informativo: sale de la OC. Sin name, no viaja. -->
          <input id="proveedor_txt" type="text" disabled
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="fecha">
            Fecha de Recepción <span class="tw-text-red-500">*</span>
          </label>
          <!-- max = hoy: no se recibe mercaderia en el futuro. El
               procedimiento lo vuelve a comprobar. -->
          <input type="date" id="fecha" name="fecha" required
            min="2000-01-01" max="<?php echo date('Y-m-d'); ?>"
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Indique una fecha válida, que no sea futura.</div>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codigo_almacen">
            Depósito <span class="tw-text-red-500">*</span>
          </label>
          <!-- Arranca con el almacen de la OC; se puede cambiar si la
               mercaderia entro por otro lado. -->
          <select id="codigo_almacen" name="codigo_almacen" required
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm">
            <option selected disabled value="">Seleccione un depósito</option>
            <?php opciones($cat->almacenes()); ?>
          </select>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Seleccione el depósito.</div>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="numero_remito">
            Remito / Factura del proveedor
          </label>
          <input id="numero_remito" name="numero_remito" type="text" maxlength="30"
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>

        <div class="tw-flex tw-flex-col lg:tw-col-span-2">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="observacion">
            Observación
          </label>
          <input id="observacion" name="observacion" type="text" maxlength="255"
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>

</div>

      <!-- LOS RENGLONES. Una tabla comun y no un DataTable: las filas no se
           agregan ni se sacan, vienen de la OC. Lo unico que se escribe es
           cuanto llego y, si el producto lo pide, lote y vencimiento.

           En un alta la columna "Recibir ahora" arranca con TODO lo pendiente:
           lo normal es que llegue completo, y se corrige lo que no. -->
      <div class="tw-overflow-x-auto">
        <table class="table table-sm table-bordered" id="tabla_lineas_rec">
          <thead>
            <tr>
              <th>Producto</th>
              <th class="text-end">Pedido</th>
              <th class="text-end" data-solo-alta>Ya recibido</th>
              <th class="text-end" data-solo-alta>Pendiente</th>
              <th class="text-end">Recibido</th>
              <th>Lote</th>
              <th>Vencimiento</th>
            </tr>
          </thead>
          <tbody>
            <tr><td colspan="7" class="text-muted">Elegí una orden de compra para ver sus productos.</td></tr>
          </tbody>
        </table>
      </div>

    </div>

    <!-- AUDITORIA: solo al mirar una recepcion que ya existe. -->
    <div id="rec_auditoria" class="tw-mt-2" style="display:none">
      <div class="tw-grid tw-grid-cols-1 md:tw-grid-cols-2 lg:tw-grid-cols-4 tw-gap-6">
        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_recibido_por">Recibida por</label>
          <input type="text" id="aud_recibido_por" disabled class="tw-w-full tw-rounded-lg tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>
        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_alta">Fecha de Alta</label>
          <input type="text" id="aud_fecha_alta" disabled class="tw-w-full tw-rounded-lg tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>
        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_baja">Anulada el</label>
          <input type="text" id="aud_fecha_baja" disabled class="tw-w-full tw-rounded-lg tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>
        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_modificado_por">Anulada por</label>
          <input type="text" id="aud_modificado_por" disabled class="tw-w-full tw-rounded-lg tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>
      </div>
    </div>

  </div>
        </div>

<div class="tw-flex tw-items-center tw-justify-end tw-px-6 tw-py-4 tw-border-t tw-border-white tw-space-x-3 tw-shrink-0">

  <!-- Anular: solo sobre una recepcion que existe y no esta anulada. A la
       izquierda y lejos de Guardar: es la accion que no se deshace. -->
  <button type="button" id="btnanular" style="display:none"
    class="tw-mr-auto tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-red-600 hover:tw-bg-red-700">
    Anular recepción
  </button>

  <button type="button" id="btncancelar" data-bs-dismiss="modal"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-gray-700 dark:tw-text-gray-300 tw-bg-white dark:tw-bg-transparent tw-border hover:tw-bg-gray-50">
    Cerrar
  </button>

  <button type="submit" id="btnguardar"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-primary hover:tw-bg-primary/90">
    Registrar recepción
  </button>
</div>

        </form>
    </div>
</div>
</div>
