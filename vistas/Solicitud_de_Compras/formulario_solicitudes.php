<?php
/* Este archivo es un fragmento: lo incluye vistas/Solicitudes/index.php. No se
   sirve solo, y pedido por URL no tiene conexion.php cargado: moriria con un
   fatal "Class Catalogos not found" que XAMPP imprime en pantalla con la ruta
   absoluta del archivo, regalando la estructura de carpetas del servidor. Y el
   dia que ese require exista por otro camino, la respuesta serian los combos
   completos servidos a alguien sin sesion.

   SCRIPT_FILENAME es el archivo que el servidor eligio ejecutar: si coincide
   con este, lo pidieron directo. realpath() en las dos puntas porque en
   Windows la misma ruta puede llegar con \ o / y con distinta caja. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

/* Segunda barrera, por si lo incluye una pagina que no exige login. index.php
   ya lo hace, pero el fragmento no deberia depender de que quien lo incluya se
   acuerde. */
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

/* Los <select> se llenan desde modelos/Catalogos.php, que conexion.php ya dejo
   cargado. Una sola instancia para todos los combos: Conectar reusa su PDO,
   asi que es una sola conexion por request. */
$cat = new Catalogos();

/* Token anti-CSRF. random_bytes() es un generador criptografico: el valor no
   se puede adivinar ni deducir, una pagina de otro sitio no puede leerlo, y
   sin el las escrituras se rechazan.

   Se comparte con Compras: si ya hay uno en la sesion, se usa ese. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!-- Las unidades de medida, para el combo de cada linea del detalle.

     Van como variable y no como HTML: las filas del detalle las arma
     funciones_solicitudes.js cuando se agrega una, asi que necesita la lista
     del lado del navegador. Es el unico catalogo que se imprime asi; los de la
     cabecera son <select> normales. -->
<script>
  var UNIDADES_SC = <?php echo json_encode($cat->unidades()); ?>;
</script>

<!-- Firmas de los catalogos en el momento en que se armo esta pagina.

     Al abrir el modal, funciones_solicitudes.js le pregunta al servidor las
     firmas actuales y las compara con estas. Solo vuelve a pedir el catalogo
     cuya firma cambio, asi que en el uso normal el costo es una sola consulta.

     Va como JSON dentro de un data-, no como <script>, para no depender del
     orden de carga: cuando el JS corre, el atributo ya esta en el DOM. -->
<div id="modalsol" class="modal fade" tabindex="-1"
     data-firmas-catalogos='<?php echo htmlspecialchars(json_encode($cat->firmas()), ENT_QUOTES, "UTF-8"); ?>'>
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
    <div class="modal-content tw-h-full">

            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo"></h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"> </button>
            </div>

         <!-- autocomplete="off": el navegador ofrece valores de otros
              formularios en campos como fecha, que aca no tienen sentido. -->
         <form method="post" id="sol_form" class="tw-h-full" autocomplete="off">
       <div class="modal-body tw-h-[calc(95vh-100px)] tw-overflow-y-auto">
                <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
                    <div>
<div class="tw-flex tw-flex-col tw-flex-grow tw-overflow-hidden">
  <div class="tw-border-b tw-px-6 tw-shrink-0">
    <div class="tw-flex tw-flex-col">
      <h2 class="tw-text-xl tw-font-bold tw-text-black dark:tw-text-white">
        Detalle de la Solicitud
      </h2>
      <p class="tw-text-sm tw-text-black dark:tw-text-[#9da9b5]">
        Complete la cabecera y cargue los productos solicitados.
      </p>
    </div>

    <nav class="tw-flex tw-space-x-4 -tw-mb-px" id="nav_solicitudes">

      <button type="button" class="tab-solicitudes activa" data-panel="informacion-general">
        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">description</span>
        <span>Información General</span>
      </button>

      <button type="button" class="tab-solicitudes" data-panel="bloque_aprobaciones">
        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">approval</span>
        <span>Aprobaciones</span>
      </button>

      <button type="button" class="tab-solicitudes" data-panel="bloque_auditoria">
        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
        <span>Auditoría</span>
      </button>

    </nav>
  </div>
</div>

  <div class="tw-p-6">

    <div class="tw-space-y-6" id="informacion-general">
      <header>
              <!-- El <h3> que decia "Información General" se saco: la pestana de
                   arriba ya lo dice. Dos veces el mismo titulo a diez pixeles
                   de distancia no agrega nada y empuja los campos hacia abajo. -->
        <p class="tw-text-sm tw-text-gray-500 dark:tw-text-gray-400">
          Datos de la cabecera: solicitante, sector, fechas, prioridad y motivo.
        </p>
      </header>

<!-- tw-grid-cols-2 lg:tw-grid-cols-4: de 1024px para arriba son 4 columnas;
     por debajo pasan a 2 en vez de espicharse. -->
<div class="tw-grid tw-grid-cols-2 lg:tw-grid-cols-4 tw-gap-4">

        <!-- El codigo interno no se muestra: la solicitud se identifica por su
             numero. Viaja en un hidden porque es lo que el controlador usa
             para saber si es alta o edicion. -->
        <input type="hidden" id="codigo_solicitud" name="codigo_solicitud"/>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black tw-pb-2" for="numero_sc">
            Número de Solicitud
          </label>
          <!-- Lo asigna la base al guardar ('SC-000001'), por eso es de solo
               lectura y en un alta se ve vacio. -->
          <input
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            readonly
            id="numero_sc"
            type="text"
          />
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="fecha">
            Fecha
          </label>
          <!-- required: el servidor ya la exige; esto hace que el navegador
               avise antes de mandar. min/max son tope de cordura contra
               errores de tipeo: un año de 3 o 5 digitos, o el 1900-01-01 que
               queda cuando la fecha llega vacia. -->
          <input
            type="date"
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="fecha"
            name="fecha"
            min="2000-01-01"
            max="2100-12-31"
            required
          />
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Indique una fecha valida.</div>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="fecha_requerida">
            Fecha Requerida
          </label>
          <!-- Para cuando se necesita lo pedido. El servidor comprueba ademas
               que no sea anterior a la fecha de la solicitud. -->
          <input
            type="date"
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="fecha_requerida"
            name="fecha_requerida"
            min="2000-01-01"
            max="2100-12-31"
            required
          />
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Indique una fecha valida.</div>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="prioridad">
            Prioridad <span class="tw-text-red-500">*</span>
          </label>
          <!-- Lista cerrada: el controlador rechaza cualquier otro valor. -->
          <select
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="prioridad"
            name="prioridad"
            required
>
            <option selected disabled value="">Seleccione una prioridad</option>
            <option value="Alta">Alta</option>
            <option value="Media">Media</option>
            <option value="Baja">Baja</option>
          </select>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Seleccione una prioridad.</div>
        </div>

      </div>

<div class="tw-grid tw-grid-cols-2 lg:tw-grid-cols-4 tw-gap-4">

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codigo_almacen">
            Sector <span class="tw-text-red-500">*</span>
          </label>
          <select
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="codigo_almacen"
            name="codigo_almacen"
            required
>
            <option selected disabled value="">Seleccione un sector</option>
            <?php opciones($cat->almacenes()); ?>
          </select>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Seleccione un sector.</div>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="estado_txt">
            Estado
          </label>
          <!-- 2026-09-20: era un <select>. El estado NO se elige: lo escribe el
               circuito de aprobacion (Borrador -> En aprobacion -> Aprobado o
               Rechazado). Dejarlo elegible permitia poner "Aprobado" a mano y
               saltarse los niveles enteros.

               Sigue siendo un codesta de dbo.estados; lo que se muestra es su
               nombre. Como el <input> es disabled y NO tiene name, no viaja en
               el POST, asi que tampoco se puede falsear desde el navegador. El
               controlador ya no lo pide y el procedimiento lo ignora. -->
          <input type="text" id="estado_txt" disabled value="Borrador"
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="solicitante">
            Solicitante
          </label>
          <!-- Quien crea la solicitud lo pone el SERVIDOR con el usuario de la
               sesion. Este campo es informativo: no tiene name, asi que no
               viaja en el POST y no se puede falsear desde el navegador. -->
          <input type="text" id="solicitante" disabled
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="motivo">
            Motivo
          </label>
          <input
            type="text"
            maxlength="255"
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="motivo"
            name="motivo"
          />
        </div>

         </div>

<div>

<!-- El detalle. Las cabeceras y las filas las arma funciones_solicitudes.js:
     el <thead> tiene que existir igual porque DataTables cuenta las columnas
     por ahi. -->
<table id="tabla_datos_solicitudes" class="table table-bordered">

    <thead>
        <tr>
        </tr>
    </thead>

</table>
</div>

        </div>

<!-- =====================================================================
     APROBACIONES

     Muestra en que punto del circuito esta la solicitud y por donde paso.
     Se llena por ajax con lo que devuelve op=buscar_2: los niveles no estan
     escritos aca porque los configura la empresa y cambian.

     En un alta esta pestana se esconde entera, igual que Auditoria: no hay
     circuito hasta que la solicitud existe.
     ===================================================================== -->
<div id="bloque_aprobaciones" class="tw-mt-8" style="display:none">

  <div class="tw-space-y-6">
    <header>
      <!-- El titulo "Aprobaciones" se saco: la pestana de arriba ya lo dice.
           Dos veces el mismo texto a diez pixeles de distancia no agrega
           nada y empuja los campos hacia abajo. -->
      <p class="tw-text-sm tw-text-gray-500 dark:tw-text-gray-400">
        Por dónde pasó la solicitud y quién respondió en cada nivel.
      </p>
    </header>

    <div id="aprob_estado" class="tw-text-sm"></div>

    <div class="tw-overflow-x-auto">
      <table class="table table-sm" id="tabla_aprobaciones">
        <thead>
          <tr>
            <th>Nivel</th>
            <th>Rol</th>
            <th>Resultado</th>
            <th>Respondió</th>
            <th>Fecha</th>
            <th>Comentario</th>
          </tr>
        </thead>
        <tbody></tbody>
      </table>
    </div>
  </div>
</div>

<!-- =====================================================================
     AUDITORIA

     Los cinco campos son de SOLO LECTURA y los llena el servidor: son el
     registro de lo que paso, no datos que alguien cargue. Por eso no llevan
     name= -no viajan en el POST- y van deshabilitados.

     Arranca oculta porque la pestana activa es "Informacion General"; el JS
     la muestra al cambiar de pestana, y esconde la pestana entera en un alta,
     donde todavia no hay nada que auditar.
     ===================================================================== -->
<div id="bloque_auditoria" class="tw-mt-8" style="display:none">

  <div class="tw-space-y-6" id="auditoria">
    <header>
      <!-- El titulo "Auditoría" se saco: la pestana de arriba ya lo dice.
           Dos veces el mismo texto a diez pixeles de distancia no agrega
           nada y empuja los campos hacia abajo. -->
      <p class="tw-text-sm tw-text-gray-500 dark:tw-text-gray-400">
        Historial de creación y modificaciones de la solicitud.
      </p>
    </header>

    <div class="tw-grid tw-grid-cols-1 md:tw-grid-cols-2 lg:tw-grid-cols-4 tw-gap-6">

      <div class="tw-flex tw-flex-col">
        <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_alta">
          Fecha de Alta
        </label>
        <input type="text" id="aud_fecha_alta" disabled
          class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
      </div>

      <div class="tw-flex tw-flex-col">
        <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_creada_por">
          Creado por
        </label>
        <input type="text" id="aud_creada_por" disabled
          class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
      </div>

      <div class="tw-flex tw-flex-col">
        <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_modificacion">
          Última Modificación
        </label>
        <input type="text" id="aud_fecha_modificacion" disabled
          class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
      </div>

      <div class="tw-flex tw-flex-col">
        <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_modificada_por">
          Modificado por
        </label>
        <input type="text" id="aud_modificada_por" disabled
          class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
      </div>

      <div class="tw-flex tw-flex-col">
        <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_baja">
          Fecha de Baja
        </label>
        <input type="text" id="aud_fecha_baja" disabled
          class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
      </div>

    </div>
  </div>
</div>

      </div>
<!-- Footer -->
<div class="tw-flex tw-items-center tw-justify-end tw-px-6 tw-py-4 tw-border-t tw-border-white dark:tw-border-white tw-space-x-3 tw-shrink-0">

  <!-- Eliminar: type="button" y NO submit. Dentro de un <form>, un <button>
       sin type envia el formulario, y un boton de borrar que ademas guarda
       seria lo peor de los dos mundos.

       Arranca oculto: en un alta no hay nada que borrar. Lo muestra
       actualizarBotonEliminarSol() cuando #codigo_solicitud tiene valor.

       tw-mr-auto lo deja a la IZQUIERDA del pie, lejos de Cancelar y Guardar:
       es la unica accion irreversible y no tiene que estar pegada a la que se
       aprieta siempre. -->
  <button type="button" id="btneliminar" style="display:none"
    class="tw-mr-auto tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-red-600 hover:tw-bg-red-700">
    Eliminar
  </button>

  <!-- Los tres botones del circuito. Arrancan ocultos y los muestra
       actualizarBotonesAprobacion() segun lo que devuelve el servidor:
       "Enviar" solo al dueño de una solicitud en borrador o rechazada, y
       "Aprobar"/"Rechazar" solo a quien tiene el rol del nivel en el que
       esta parada. Que esten escondidos no es la seguridad: el
       procedimiento vuelve a comprobar todo antes de escribir. -->
  <button type="button" id="btnenviar" style="display:none"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-blue-600 hover:tw-bg-blue-700">
    Enviar a aprobación
  </button>

  <button type="button" id="btnrechazar" style="display:none"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-amber-600 hover:tw-bg-amber-700">
    Rechazar
  </button>

  <button type="button" id="btnaprobar" style="display:none"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-green-600 hover:tw-bg-green-700">
    Aprobar
  </button>

  <!-- Solo aparece con la solicitud APROBADA y sin orden generada todavia.
       Lleva al formulario de Compras ya cargado con los productos y las
       cantidades; el proveedor y los precios los pone el comprador. Que el
       boton este escondido no es la garantia: el procedimiento comprueba el
       estado y que no exista otra orden, y hay un indice unico que lo
       asegura aunque dos personas lo aprieten a la vez. -->
  <button type="button" id="btngenerarOC" style="display:none"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-indigo-600 hover:tw-bg-indigo-700">
    Generar orden de compra
  </button>

  <button type="button" id="btncancelar" data-bs-dismiss="modal"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-gray-700 dark:tw-text-gray-300 tw-bg-white dark:tw-bg-transparent tw-border hover:tw-bg-gray-50 dark:hover:tw-bg-gray-700">
    Cancelar
  </button>
  <button type="submit" id="btnguardar"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-primary hover:tw-bg-primary/90">
    Guardar Cambios
  </button>
</div>

</div>
</div>

                        </div>
                    </div>
                </div>
