<?php
/* Puerta de entrada del modulo VENTAS (copia del esqueleto de Recepcion
   de Mercaderias).

   Lo que sigue es el comentario original del modulo Compras.

   Hasta ahora esta pagina se servia a cualquiera: no hay un solo isset() de
   sesion ni aca ni en los includes de vistas/html. Sin haber iniciado
   sesion se veia el menu, el listado de compras y el formulario entero con
   los combos ya cargados de proveedores, almacenes y depositos. Encima
   header.php imprime $_SESSION["nomemp"] y compania sin comprobar nada, asi
   que la pagina salia salpicada de warnings de PHP con rutas del servidor.

   Las escrituras ya estaban tapadas (controladores/compras.php devuelve 401
   sin sesion), pero la lectura no, y el formulario en si mismo es
   informacion del negocio: dice quienes son los proveedores.

   Este bloque va ANTES de cualquier salida, porque header() no puede
   redirigir si el navegador ya recibio HTML. Por eso tambien se quito la
   linea en blanco que estaba arriba del <?php: un solo salto de linea antes
   de la etiqueta ya cuenta como salida y rompia la redireccion.

   Nota de alcance: por ahora solo se protege Compras. Los demas modulos
   siguen abiertos; lo natural mas adelante es subir estas cuatro lineas a
   conexion/conexion.php o a un vistas/html/guard.php e incluirlo en todos. */
require_once("../../conexion/conexion.php");   // esto ya inicia la sesion

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");   // el login vive en la raiz
    exit;
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">


 
<head>
<title>Veterinaria | Punto de venta</title>
 <?php require_once("../html/head.php"); ?>
    <!-- jsvectormap css -->
    <link href="../../assets/libs/jsvectormap/css/jsvectormap.min.css" rel="stylesheet" type="text/css" />

    <!--Swiper slider css-->
    <link href="../../assets/libs/swiper/swiper-bundle.min.css" rel="stylesheet" type="text/css" />
     <link rel="stylesheet" href="https://cdn.datatables.net/fixedcolumns/4.3.0/css/fixedColumns.dataTables.min.css">
<script src="https://cdn.datatables.net/fixedcolumns/4.3.0/js/dataTables.fixedColumns.min.js"></script>

    <!-- ============ Compras: Tailwind, fuentes y hoja propia ============
         Antes las cuatro cosas se cargaban desde formulario_compras.php, o
         sea desde el medio del <body>: el navegador se topaba con la
         libreria y con dos bloques <style> cuando ya habia empezado a
         pintar, y tenia que rehacer el calculo de estilos. Ademas
         formulario_compras.php es un fragmento que se incluye dentro de
         este archivo; cargar librerias no es su tarea.

         El orden de estas dos etiquetas importa:
           1) el <script> del CDN, que crea el objeto global `tailwind`;
           2) recien despues la config, que le asigna `tailwind.config`.
         Al reves, la config corre contra un `tailwind` que todavia no
         existe: ReferenceError, se pierden el prefijo tw-, el color
         "primary" y el resto del tema, y el modal aparece sin estilos.

         La version va fijada (3.4.16) a proposito. Sin numero la URL
         devuelve "la ultima", y el dia que Tailwind publique un cambio de
         comportamiento este formulario cambiaria solo, sin que nadie haya
         tocado el proyecto.

         PENDIENTE (deuda conocida): este CDN compila Tailwind en el
         navegador en CADA carga de pagina, leyendo el HTML y generando el
         CSS al vuelo. Sirve para desarrollar. Lo correcto para produccion
         es generar el CSS una sola vez con la CLI de Tailwind y servir ese
         archivo, sin script ni compilacion del lado del cliente.
         ================================================================= -->
    <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800;900&amp;display=swap" rel="stylesheet"/>
    <link href="https://fonts.googleapis.com/css2?family=Material+Symbols+Outlined:wght,FILL@100..700,0..1&amp;display=swap" rel="stylesheet"/>
    <script src="https://cdn.tailwindcss.com/3.4.16?plugins=forms,container-queries"></script>
    <script id="tailwind-config">
      tailwind.config = {
        prefix: 'tw-',
        darkMode: "class",
        theme: {
          extend: {
            colors: {
              "primary": "#197fe6",
              "background-light": "#f6f7f8",
              "background-dark": "#111921",
            },
            fontFamily: {
              "display": ["Inter", "sans-serif"]
            },
            borderRadius: {"DEFAULT": "0.25rem", "lg": "0.5rem", "xl": "0.75rem", "full": "9999px"},
          },
        },
      }
    </script>

    <!-- Hoja propia de Compras. Va al final del <head>, despues de
         Bootstrap, para que las reglas de igual especificidad ganen por
         orden (.modal-dialog es el caso). ?v=filemtime es el mismo cache
         busting que ya usan los .js del final del archivo. -->
    <link rel="stylesheet" href="../../assets/css/compras.css?v=<?php echo @filemtime(__DIR__ . "/../../assets/css/compras.css"); ?>"/>

<body>

    <div id="layout-wrapper">

 <?php require_once("../html/header.php"); ?>


        <!-- ========== App Menu ========== -->
  
<?php require_once("../html/menu.php"); ?>
        <!-- ============================================================== -->
        <!-- Start right Content here -->
        <!-- ============================================================== -->
     

        
        <div class="main-content">

<style>
  /* ---------------------------------------------------------------------
     PUNTO DE VENTA

     La pantalla se usa parada, de apuro y mirando de lejos. Por eso el
     campo de codigo y el total son mucho mas grandes que el resto: son las
     dos unicas cosas que el vendedor mira mientras atiende.
     --------------------------------------------------------------------- */
  .req::after { content:" *"; color:#dc2626; }
  .pista { font-size:.78rem; color:#64748b; }

  .pos-rotulo { font-size:1.6rem; font-weight:700; letter-spacing:.02em; line-height:1; }
  .pos-codigo { height:3.2rem; font-size:1.5rem; font-weight:600; background:#ffedd5; }
  .pos-codigo:disabled { background:#f1f5f9; font-size:1rem; font-weight:400; }
  .pos-cantidad { height:3.2rem; font-size:1.4rem; text-align:right; }
  .pos-registrar { height:3.2rem; font-size:1.1rem; font-weight:700; letter-spacing:.05em; }

  #pos_resultados, #pos_cli_resultados { z-index:6; width:100%; max-height:22rem; overflow:auto; }

  .pos-scroll { max-height:38vh; overflow:auto; }
  #tabla_lineas td, #tabla_lineas th { font-size:.88rem; vertical-align:middle; }
  #tabla_lineas input { text-align:right; }
  #tabla_lineas tr.marcada { background:#dbeafe; }
  #tabla_lineas tr.sin-stock { background:#fee2e2; }

  /* La barra de totales queda pegada abajo de la ventana. Padding extra en
     el contenedor para que la ultima fila de la tabla no quede tapada. */
  .pos-barra {
    position:sticky; bottom:0; z-index:5;
    background:#fff; border-top:2px solid #e5e7eb;
    padding:.6rem 1rem; margin-top:1rem;
    box-shadow:0 -4px 12px rgba(0,0,0,.06);
  }
  .pos-bloque { display:flex; align-items:center; gap:.6rem; }
  .pos-rotulo-chico { font-size:1.1rem; font-weight:700; color:#334155; }
  .pos-valor { font-weight:700; padding:.2rem .8rem; border-radius:.4rem; line-height:1.2; }
  .pos-items { font-size:1.6rem; background:#ffedd5; }
  .pos-total { font-size:2.1rem; background:#fed7aa; }
  .pos-bloque-chico { font-size:.8rem; line-height:1.3; }

  /* Fondo de los resultados de busqueda. El color NO es lo unico que
     distingue: cada resultado dice con palabras si no tiene stock o no
     tiene precio. */
  .sin-stock-item  { background:#fee2e2; }
  .sin-precio-item { background:#fef3c7; }
  .badge-origen { font-size:.65rem; }

  #modalcobro .falta  { color:#b91c1c; }
  #modalcobro .sobra  { color:#b45309; }
  #modalcobro .exacto { color:#166534; }
  #modalcobro .total-grande { font-size:2rem; font-weight:700; line-height:1.1; }
  #modalcobro .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  #modalcobro .kpi small { display:block; color:#6b7280; }
</style>
                <div class="container-fluid">

                    <!-- start page title -->
                    <div class="row">
                        <div class="col-12">
                            <div class="page-title-box d-sm-flex align-items-center justify-content-between bg-galaxy-transparent">
                                <h4 class="mb-sm-0">PUNTO DE VENTA</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">PUNTO DE VENTA</li>
                                    </ol>
                                </div>

                            </div>
                        </div>
                    </div>
                    <!-- end page title -->

<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
<script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>

<?php
/* El token anti-CSRF es el MISMO de todo el sistema: esta pantalla escribe
   en dos controladores -ventas.php y clientes.php, para el alta rapida de
   cliente- y los dos comparan contra $_SESSION["csrf"]. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
$cat = new Catalogos();
?>
<input type="hidden" id="pos_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

<div class="row g-3">

  <!-- ====================================================================
       COLUMNA IZQUIERDA: la venta
       ==================================================================== -->
  <div class="col-xxl-9 col-lg-8">

    <!-- ---------- CABECERA: deposito, cliente, mascota, fecha ---------- -->
    <div class="card">
      <div class="card-body pb-2">
        <div class="row g-2">

          <div class="col-md-3">
            <label class="form-label small mb-1 req" for="pos_almacen">Depósito</label>
            <select class="form-select" id="pos_almacen">
              <option value="">Elegí…</option>
              <?php opciones($cat->almacenes()); ?>
            </select>
            <div class="pista" id="pos_lista_vigente">De él salen el precio y el stock.</div>
          </div>

          <div class="col-md-5 position-relative">
            <label class="form-label small mb-1 req" for="pos_cli_buscar">Cliente</label>
            <div class="input-group">
              <input type="text" class="form-control" id="pos_cli_buscar"
                     placeholder="Nombre, documento o teléfono…" autocomplete="off">
              <button class="btn btn-soft-primary" type="button" id="pos_btn_cli_nuevo" title="Cargar un cliente nuevo">
                <i class="ri-user-add-line"></i> Nuevo
              </button>
            </div>
            <div id="pos_cli_resultados" class="list-group position-absolute"></div>
            <input type="hidden" id="pos_codclie" value=""/>
            <div class="pista" id="pos_cliente_elegido">—</div>
          </div>

          <div class="col-md-2">
            <label class="form-label small mb-1" for="pos_codmasc">Mascota</label>
            <select class="form-select" id="pos_codmasc" disabled>
              <option value="">—</option>
            </select>
            <div class="pista">Opcional.</div>
          </div>

          <div class="col-md-2">
            <label class="form-label small mb-1" for="pos_fecha">Fecha</label>
            <input type="date" class="form-control" id="pos_fecha">
            <div class="pista">Nº: se asigna al cobrar.</div>
          </div>
        </div>
      </div>
    </div>

    <!-- ---------- EL CAMPO GRANDE: codigo / lector de barras ---------- -->
    <div class="card">
      <div class="card-body">
        <div class="row g-2 align-items-end">

          <div class="col-md-7 position-relative">
            <label class="form-label mb-1 pos-rotulo" for="pos_codigo">CÓDIGO</label>
            <input type="text" class="form-control pos-codigo" id="pos_codigo" autocomplete="off" disabled
                   placeholder="Pasá el código de barras o escribí el nombre…">
            <div id="pos_resultados" class="list-group position-absolute"></div>
          </div>

          <div class="col-md-2">
            <label class="form-label small mb-1" for="pos_cantidad">Cantidad</label>
            <input type="number" class="form-control pos-cantidad" id="pos_cantidad" value="1" min="0" step="any">
          </div>

          <div class="col-md-3">
            <button type="button" class="btn btn-dark w-100 pos-registrar" id="pos_btn_agregar" disabled>
              REGISTRAR
            </button>
          </div>
        </div>

        <div class="pista mt-2">
          Podés pasar el producto con lector de código de barras o escribirlo a mano.
          <b>Enter</b> agrega lo que esté escrito; si hay un solo resultado, lo agrega directo.
          Repetir un producto <b>suma la cantidad</b> en la línea que ya está.
        </div>
      </div>
    </div>

    <!-- ---------- LAS LINEAS ---------- -->
    <div class="card">
      <div class="card-body pt-2">
        <div class="table-responsive pos-scroll">
          <table class="table table-sm table-hover mb-0" id="tabla_lineas">
            <thead class="table-light">
              <tr>
                <th style="width:6rem">CÓDIGO</th>
                <th>DESCRIPCIÓN</th>
                <th class="text-end" style="width:7rem">CANTIDAD</th>
                <th class="text-end" style="width:9rem">P. UNITARIO</th>
                <th class="text-end" style="width:8rem">DESCUENTO</th>
                <th class="text-end" style="width:7rem">IVA</th>
                <th class="text-end" style="width:9rem">TOTAL</th>
                <th style="width:3rem"></th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
      </div>
    </div>
  </div>

  <!-- ====================================================================
       COLUMNA DERECHA: acciones
       ==================================================================== -->
  <div class="col-xxl-3 col-lg-4">
    <div class="card">
      <div class="card-header py-2"><h6 class="mb-0">Acciones</h6></div>
      <div class="card-body d-grid gap-2">

        <button type="button" class="btn btn-soft-danger" id="pos_btn_quitar" disabled>
          <i class="ri-delete-bin-line align-middle me-1"></i> Eliminar la línea marcada
        </button>

        <button type="button" class="btn btn-soft-secondary" id="pos_btn_vaciar">
          <i class="ri-eraser-line align-middle me-1"></i> Vaciar la venta
        </button>

        <hr class="my-1">

        <label class="form-label small mb-1" for="pos_observacion">Observación</label>
        <input type="text" class="form-control form-control-sm" id="pos_observacion" maxlength="255">

        <hr class="my-1">

        <a href="./listado.php" class="btn btn-light">
          <i class="ri-list-check align-middle me-1"></i> Ventas registradas
        </a>

        <div class="pista mt-2">
          El precio sale de la lista del depósito. Si un producto no tiene precio en ninguna
          lista, se puede escribir a mano en la línea.
        </div>
      </div>
    </div>
  </div>
</div>

<!-- ======================================================================
     BARRA DE TOTALES

     Pegada abajo: es el numero que el vendedor canta en voz alta y tiene
     que estar siempre a la vista, aunque la lista de productos sea larga.
     ====================================================================== -->
<div class="pos-barra">
  <div class="d-flex align-items-center flex-wrap gap-3">

    <div class="pos-bloque">
      <span class="pos-rotulo-chico">ARTÍCULOS</span>
      <span class="pos-valor pos-items" id="pos_k_items">0</span>
    </div>

    <div class="pos-bloque">
      <span class="pos-rotulo-chico">TOTAL</span>
      <span class="pos-valor pos-total" id="pos_k_total">0</span>
    </div>

    <div class="pos-bloque-chico">
      <div><small class="text-muted">Exentas</small> <b id="pos_k_exento">0</b></div>
      <div><small class="text-muted">IVA</small> <b id="pos_k_iva">0</b></div>
      <div><small class="text-muted">Descuentos</small> <b id="pos_k_desc">0</b></div>
    </div>

    <div class="ms-auto d-flex gap-2">
      <button type="button" class="btn btn-light btn-lg" id="pos_btn_cancelar">CANCELAR</button>
      <button type="button" class="btn btn-success btn-lg" id="pos_btn_cobrar">COBRAR</button>
    </div>
  </div>
</div>

                </div><!-- container-fluid -->

            </div><!-- page-content -->
        </div><!-- main-content -->

        </div>
<?php require_once("../html/footer.php"); ?>
    </div>
    <?php require_once("../html/js.php"); ?>
    <?php require_once("./formulario_pos.php"); ?>
    <?php
        /* Cache busting en desarrollo: sin esto el navegador sigue sirviendo
           la version vieja del .js aunque el archivo ya este modificado en
           disco, y los cambios "no funcionan". */
        $v_pos = @filemtime(__DIR__ . "/funciones_pos.js");
    ?>
    <script src="funciones_pos.js?v=<?php echo $v_pos; ?>"></script>
    <!-- boton.js y modulos.js NO se cargan aca: son del listado (columna de
         seleccion, "Insertar campos", filtros de la grilla) y en esta
         pantalla no hay grilla. Cargarlos solo agrega scripts que buscan un
         #tabla_datos que no existe. -->


<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>

</html>
