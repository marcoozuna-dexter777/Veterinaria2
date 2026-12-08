<style type="text/tailwindcss">
  .material-symbols-outlined {
    font-variation-settings:
    'FILL' 0,
    'wght' 400,
    'GRAD' 0,
    'opsz' 24;
  }

  input:disabled, textarea:disabled, select:disabled {
    background-color: #f6f7f8;
    cursor: not-allowed;
    color: #637588;
  }

  .dark input:disabled, .dark textarea:disabled, .dark select:disabled {
    background-color: #1a252f;
    color: #9da9b5;
  }


.modal-dialog {
  overflow: hidden;
}
/*.sticky-header {
  background-color: #f6f7f8;
}
.dark .sticky-header {
  background-color: #111921;
}*/




</style>
  <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800;900&amp;display=swap" rel="stylesheet"/>
<link href="https://fonts.googleapis.com/css2?family=Material+Symbols+Outlined:wght,FILL@100..700,0..1&amp;display=swap" rel="stylesheet"/>
<!--<script src="https://cdn.tailwindcss.com?plugins=forms,container-queries"></script>-->

<div id="modalprod" class="modal fade" tabindex="-1">
    
<!--<div class="modal-dialog modal-fullscreen">

  <div class="modal-content h-full">-->

<div class="modal-dialog max-w-[calc(100vw-50px)] max-h-[calc(100vh-0px)] m-auto">
  <div class="modal-content h-full">


            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo"></h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"> </button>
            </div>
            <!-- TODO:Formulario de Mantenimiento -->
            <form method="post" id="prod_form">
                <div class="modal-body relative overflow-y-auto">
                
                <input type="hidden" name="codususe" id="codususe" value="<?php echo $_SESSION["codusu"]?>"/>
                <input type="hidden" name="codusu" id="codusu" value="<?php echo $_SESSION["codusu"]?>"/>
                <input type="hidden" name="nivel" id="nivel" value=""/>
                <input type="hidden" name="codigo" id="codigo" value=""/>


                    <div class="row gy-2">
                        <div class="col-md-20">
  

<script id="tailwind-config">
      tailwind.config = {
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
<!--   <h2 class="text-lg font-display font-semibold text-gray-900 dark:text-gray-100">
          Detalles del Producto
        </h2>-->
<!--<div class="relative flex min-h-screen w-full flex-col items-center justify-center p-4">-->
<div class="relative flex w-full flex-col items-center justify-center p-4">


<div class="relative flex flex-col w-full max-w-7xl h-[95vh] bg-white dark:bg-[#1a252f] rounded-xl shadow-2xl z-50 overflow-hidden">
<div class="flex items-center justify-between p-6 border-b border-gray dark:border-gray shrink-0">
<!--<div class="flex flex-col">
<h2 class="text-xl font-bold text-black dark:text-white">Detalles del Producto</h2>
<p class="text-sm text-black dark:text-[#9da9b5]">Edita la información del producto a continuación.</p>
</div>-->

</div>
    
<div class="flex flex-col flex-grow overflow-hidden">
<div class="border-b border-gray dark:border-gray px-6 shrink-0">
 <div class="flex flex-col">
<h2 class="text-xl font-bold text-black dark:text-white">Detalles del Producto</h2>
<p class="text-sm text-black dark:text-[#9da9b5]">Edita la información del producto a continuación.</p>
</div>
<nav class="flex space-x-4 -mb-px">
<a class="flex items-center px-1 py-4 text-sm font-semibold text-primary border-b-2 border-primary" href="#informacion-general">
<span class="material-symbols-outlined mr-2 text-lg">description</span>
<span>Información General</span>
</a>
<a class="flex items-center px-1 py-4 text-sm font-medium text-gray-600 dark:text-gray-400 hover:text-gray-800 dark:hover:text-gray-200 border-b-2 border-transparent hover:border-black-300 dark:hover:border-black-600" href="#clasificacion-atributos">
<span class="material-symbols-outlined mr-2 text-lg">category</span>
<span>Clasificación y Atributos</span>
</a>
<a class="flex items-center px-1 py-4 text-sm font-medium text-gray-600 dark:text-gray-400 hover:text-gray-800 dark:hover:text-gray-200 border-b-2 border-transparent hover:border-black-300 dark:hover:border-black-600" href="#precios-stock">
<span class="material-symbols-outlined mr-2 text-lg">inventory</span>
<span>Costos y Stock</span>
</a>
<a class="flex items-center px-1 py-4 text-sm font-medium text-gray-600 dark:text-gray-400 hover:text-gray-800 dark:hover:text-gray-200 border-b-2 border-transparent hover:border-black-300 dark:hover:border-black-600" href="#logistica-dimensiones">
<span class="material-symbols-outlined mr-2 text-lg">local_shipping</span>
<span>Logística y Dimensiones</span>
</a>
<a class="flex items-center px-1 py-4 text-sm font-medium text-gray-600 dark:text-gray-400 hover:text-gray-800 dark:hover:text-gray-200 border-b-2 border-transparent hover:border-black-300 dark:hover:border-black-600" href="#auditoria">
<span class="material-symbols-outlined mr-2 text-lg">history</span>
<span>Auditoría</span>
</a>
</nav>
</div>
<div class="flex-grow overflow-y-auto">
<div class="p-8">

<div class="space-y-6" id="informacion-general">
<header>
<h3 class="text-lg font-semibold text-gray-800 dark:text-gray-200 mb-1">Información General</h3>
<p class="text-sm text-gray-500 dark:text-gray-400">Datos básicos y de identificación del producto.</p>
</header>
<div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">

     
<div class="flex flex-col">
    
  <label class="text-sm font-medium text-black dark:text-black-300 pb-2" for="codigoproducto">Código de Producto</label>
  <input
    class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm"
    readonly
    id="codigo_producto"
    name="codigo_producto"
    type="text"
  />
</div>


<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="nombre">Nombre <span class="text-red-500">*</span></label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="nombre" name="nombre"   required="" type="text"/>
<p class="text-xs text-red-500 mt-1">El nombre del producto es obligatorio.</p>
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="sku">SKU </label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="sku"  name="sku" readonly type="text"/>
</div>
    
 <div class="flex flex-col">
  <label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="status">
    Estado <span class="text-red-500">*</span>
  </label>
  <select class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm"
          id="codesta" name="codesta" required>
    <option selected disabled value="">Seleccione estado</option>
    <?php
    // Conexión a SQL Server
    $serverName = "localhost";
    $connectionOptions = array(
      "Database" => "Veterinaria",
      "Uid" => "sa",
      "PWD" => "16993845"
    );
    $conn = sqlsrv_connect($serverName, $connectionOptions);
    if ($conn === false) {
      die(print_r(sqlsrv_errors(), true));
    }

    // Consulta de estados
    $sql = "SELECT codesta, nomesta FROM estados";
    $stmt = sqlsrv_query($conn, $sql);

    while ($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
      echo '<option value="' . htmlspecialchars($row['codesta']) . '">' . htmlspecialchars($row['nomesta']) . '</option>';
    }

    sqlsrv_free_stmt($stmt);
    sqlsrv_close($conn);
    ?>
  </select>
  <div class="text-red-500 text-xs mt-1 hidden peer-invalid:block">
    Por favor seleccione un estado válido.
  </div>
</div>   
    
    
 <div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="codigo_barras">Codigo de Barras</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="codigo_barras" name="codigo_barras" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>    
  
  <div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="codigo_externo">Codigo de Externo</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="codigo_externo" name="codigo_externo" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>       
    

<div class="flex flex-col lg:col-span-4">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="descripcion_corta">Descripción Corta</label>
<textarea class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="descripcion_corta" name="descripcion_corta" placeholder="Añade una descripción breve" rows="2"></textarea>
</div>
<div class="flex flex-col lg:col-span-4">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="descripcion_larga">Descripción Larga</label>
<textarea class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="descripcion_larga" name="descripcion_larga" placeholder="Describe detalladamente el producto" rows="4"></textarea>
</div>
</div>
</div>
<div class="space-y-6" id="clasificacion-atributos">
<header>
<h3 class="text-lg font-semibold text-gray-800 dark:text-gray-200 mb-1">Clasificación y Atributos</h3>
<p class="text-sm text-gray-500 dark:text-gray-400">Categorización, marca y características específicas del producto.</p>
</header>
<div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">

    
 <div class="flex flex-col">
  <label class="text-sm font-medium dark:text-[#9da9b5] dark:text-black-300 pb-2" for="status">
    Marca <span class="text-red-500">*</span>
  </label>
  <select class="form-input w-full rounded-lg dark:text-[#9da9b5] dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm"
          id="codigo_marca" name="codigo_marca" required>
    <option selected disabled value="">Seleccione la Marca</option>
    <?php
    // Conexión a SQL Server
    $serverName = "localhost";
    $connectionOptions = array(
      "Database" => "Veterinaria",
      "Uid" => "sa",
      "PWD" => "16993845"
    );
    $conn = sqlsrv_connect($serverName, $connectionOptions);
    if ($conn === false) {
      die(print_r(sqlsrv_errors(), true));
    }

    // Consulta de estados
    $sql = "SELECT codigo_marca,nombre_marca FROM marca";
    $stmt = sqlsrv_query($conn, $sql);

    while ($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
      echo '<option value="' . htmlspecialchars($row['codigo_marca']) . '">' . htmlspecialchars($row['nombre_marca']) . '</option>';
    }

    sqlsrv_free_stmt($stmt);
    sqlsrv_close($conn);
    ?>
  </select>
  <div class="text-black-500 text-xs mt-1 hidden peer-invalid:block">
    Por favor seleccione una marca válida.
  </div>
</div>       
 

    
    
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="model">Modelo</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="modelo" name="modelo"  type="text"/>
</div>

 
    
    
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="color">Color</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="color" name="color" type="text"/>
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="talla">Talla</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="talla" name="talla" type="text"/>
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="temporada">Temporada</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="temporada" name="temporada"  type="text"/>
</div>

 <div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="pais_origen">País de Origen</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="pais_origen" name="pais_origen" type="text"/>
</div> 

    
    
 <div class="flex flex-col">
  <label class="text-sm font-medium dark:text-[#9da9b5] dark:text-black-300 pb-2" for="status">
    Tipo de Producto <span class="text-red-500">*</span>
  </label>
  <select class="form-input w-full rounded-lg dark:text-[#9da9b5] dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm"
          id="codtip" name="codtip" required>
    <option selected disabled value="">Seleccione el tipo de Producto</option>
    <?php
    // Conexión a SQL Server
    $serverName = "localhost";
    $connectionOptions = array(
      "Database" => "Veterinaria",
      "Uid" => "sa",
      "PWD" => "16993845"
    );
    $conn = sqlsrv_connect($serverName, $connectionOptions);
    if ($conn === false) {
      die(print_r(sqlsrv_errors(), true));
    }

    // Consulta de estados
    $sql = "SELECT codtip,nomtip FROM tipodeproducto";
    $stmt = sqlsrv_query($conn, $sql);

    while ($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
      echo '<option value="' . htmlspecialchars($row['codtip']) . '">' . htmlspecialchars($row['nomtip']) . '</option>';
    }

    sqlsrv_free_stmt($stmt);
    sqlsrv_close($conn);
    ?>
  </select>
  <div class="text-red-500 text-xs mt-1 hidden peer-invalid:block">
    Por favor seleccione una marca válida.
  </div>
</div>     
    
    
    </div>
<?php
// Conexión a SQL Server
$serverName = "localhost";
$connectionOptions = array(
  "Database" => "Veterinaria",
  "Uid" => "sa",
  "PWD" => "16993845"
);
$conn = sqlsrv_connect($serverName, $connectionOptions);
if ($conn === false) { die(print_r(sqlsrv_errors(), true)); }

// --- Construcción del árbol ---
$arbol = [];

// 1. Familias
$sqlFamilias = "SELECT codfam, nomfam FROM familia";
$resFamilias = sqlsrv_query($conn, $sqlFamilias);

while ($fam = sqlsrv_fetch_array($resFamilias, SQLSRV_FETCH_ASSOC)) {
    $familiaNode = [
        "id" => "1",
        "text" => $fam['nomfam'],
"data" => $fam['codfam'],

//        "nivel" => $fam['1'],
        "children" => []
    ];

    // 2. Categorías
    $sqlCat = "SELECT codcat, nomcat FROM categoria WHERE codfam = ?";
    $resCat = sqlsrv_query($conn, $sqlCat, [$fam['codfam']]);

    while ($cat = sqlsrv_fetch_array($resCat, SQLSRV_FETCH_ASSOC)) {
        $catNode = [
            "id" => "2",
            "text" => $cat['nomcat'],
            "data" => $cat['codcat'],
            "children" => []
        ];

        // 3. Conjuntos
        $sqlCon = "SELECT codcon, nomcon FROM conjunto WHERE codcat = ?";
        $resCon = sqlsrv_query($conn, $sqlCon, [$cat['codcat']]);

        while ($con = sqlsrv_fetch_array($resCon, SQLSRV_FETCH_ASSOC)) {
            $conNode = [
                "id" => "3",
                "text" => $con['nomcon'],
             "data" =>$con['codcon'],

                "children" => []
            ];

            // 4. Grupos
            $sqlGru = "SELECT codgru, nomgru FROM grupo WHERE codcon = ?";
            $resGru = sqlsrv_query($conn, $sqlGru, [$con['codcon']]);

            while ($gru = sqlsrv_fetch_array($resGru, SQLSRV_FETCH_ASSOC)) {
                $gruNode = [
                    "id" => "4",
                    "text" => $gru['nomgru'],
                   "data" => $gru['codgru'],

                    "children" => []
                ];

                // 5. Subs
                $sqlSubs = "SELECT codsub, nomsub FROM sub WHERE codgru = ?";
                $resSubs = sqlsrv_query($conn, $sqlSubs, [$gru['codgru']]);

                while ($s = sqlsrv_fetch_array($resSubs, SQLSRV_FETCH_ASSOC)) {
                    $gruNode['children'][] = [
                        "id" => "5",
                        "text" => $s['nomsub'],
                        "data" => $s['codsub']
                    ];
                }

                $conNode['children'][] = $gruNode;
            }

            $catNode['children'][] = $conNode;
        }

        $familiaNode['children'][] = $catNode;
    }

    $arbol[] = $familiaNode;
}

sqlsrv_free_stmt($resFamilias);
sqlsrv_close($conn);
?>
  <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/jstree/3.3.12/themes/default/style.min.css" />
  <script src="https://cdnjs.cloudflare.com/ajax/libs/jstree/3.3.12/jstree.min.js"></script>
  <style>
    /* Evita que el texto se marque como seleccionado */
    .jstree-default .jstree-clicked { background: transparent; box-shadow: none; }
  </style>
  <h2 class="text-lg font-semibold text-gray-800 dark:text-gray-200 mb-4">Niveles Mercadológicos</h2>
  <div id="miArbol"></div>

  <script>
    // Inicializar jstree solo cuando el modal se muestre
    $('#modalprod').on('shown.bs.modal', function() {
      if ($('#miArbol').length && !$('#miArbol').data('jstree-initialized')) {
        var data = <?php echo json_encode($arbol); ?>;

        $('#miArbol').jstree({
          plugins: ['checkbox'],
          core: {
            data: data,
            multiple: true,
            dblclick_toggle: false
          },
          checkbox: {
            tie_selection: false,   // separa selección de check
            whole_node: false,      // checkbox solo en el cuadradito
            keep_selected_style: false,
            three_state: false,     // 👈 evita que se marquen padres/hijos automáticamente
            cascade: 'none'         // 👈 no propaga selección a hijos ni padres
          }
        });

        // Marcar como inicializado
        $('#miArbol').data('jstree-initialized', true);

        // Clic en el texto: expandir/colapsar
        $('#miArbol').on('click', '.jstree-anchor', function(e) {
          e.preventDefault();
          e.stopPropagation();
          var tree = $('#miArbol').jstree(true);
          var node = tree.get_node($(this));
          tree.toggle_node(node);
        });

        // Clic en el checkbox: solo marcar/desmarcar
        $('#miArbol').on('click', '.jstree-checkbox', function(e) {
          e.preventDefault();
          e.stopPropagation();
          var tree = $('#miArbol').jstree(true);
          var $li = $(this).closest('li');
          var node = tree.get_node($li.attr('id'));
          if (tree.is_checked(node)) tree.uncheck_node(node);
          else tree.check_node(node);
        });
      }
    });
  </script>


    
<div class="space-y-6" id="precios-stock">
<header>
<h3 class="text-lg font-semibold text-gray-800 dark:text-gray-200 mb-1">Costos y Stock</h3>
<p class="text-sm text-gray-500 dark:text-gray-400">Información financiera y de inventario.</p>
</header>
<div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="costo_estandar">Costo Estándar</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="costo_estandar" name="costo_estandar" min="0" placeholder="0.00" type="number"/>
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="costo_promedio">Costo Promedio</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="costo_promedio" name="costo_promedio" min="0" placeholder="0.00" type="number"/>
</div>

<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="margen_objetivo">Margen Objetivo (%)</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="margen_objetivo" name="margen_objetivo" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>


<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="punto_reorden">Punto de Reorden</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="punto_reorden" name="punto_reorden" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>     
  <div class="flex flex-col">
  <label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="metodo_valuacion">
   Método de Valoración<span class="text-red-500">*</span>
  </label>
  <select class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm"
          id="metodo_valuacion" name="metodo_valuacion" required>
    <option selected disabled value="">Seleccione el Método</option>
<option>FIFO</option>
<option>LIFO</option>
<option>Promedio Ponderado</option>
  </select>
  <div class="text-red-500 text-xs mt-1 hidden peer-invalid:block">
    Por favor seleccione un Método válido.
  </div>
</div>       
    
    
 <div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="stock_maximo">Stock Máximo</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="stock_maximo" name="stock_maximo" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>
    
 <div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="stock_minimo">Stock Mínimo</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="stock_minimo" name="stock_minimo" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>
    

  <div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="lead_time_dias">Lead Time Dias</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="lead_time_dias" name="lead_time_dias" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>    

  <div class="flex flex-col">
  <label class="text-sm font-medium dark:text-[#9da9b5] dark:text-gray-300 pb-2" for="codtip">
    Tipo de Impuesto <span class="text-red-500">*</span>
  </label>
  <select class="form-input w-full rounded-lg dark:text-[#9da9b5] dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm"
          id="codigo_impuesto" name="codigo_impuesto" required>
    <option selected disabled value="">Seleccione el Impuesto</option>
    <?php
    // Conexión a SQL Server
    $serverName = "localhost";
    $connectionOptions = array(
      "Database" => "Veterinaria",
      "Uid" => "sa",
      "PWD" => "16993845"
    );
    $conn = sqlsrv_connect($serverName, $connectionOptions);
    if ($conn === false) {
      die(print_r(sqlsrv_errors(), true));
    }

    // Consulta de estados
    $sql = "SELECT codigo_impuesto,nombre_impuesto FROM tipo_impuesto";
    $stmt = sqlsrv_query($conn, $sql);

    while ($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
      echo '<option value="' . htmlspecialchars($row['codigo_impuesto']) . '">' . htmlspecialchars($row['nombre_impuesto']) . '</option>';
    }

    sqlsrv_free_stmt($stmt);
    sqlsrv_close($conn);
    ?>
  </select>
  <div class="text-black-500 text-xs mt-1 hidden peer-invalid:block">
    Por favor seleccione una marca válida.
  </div>
</div>

    
<div class="flex items-center">
<input checked="" class="h-4 w-4 rounded border-black dark:border-black text-primary focus:ring-primary bg-gray-100 dark:bg-gray-700" id="gestiona_stock" name="gestiona_stock" type="checkbox"/>
<label class="ml-3 block text-sm font-medium text-gray-700 dark:text-gray-300" for="gestiona_stock">Gestionar stock</label>
</div>      
 
<div class="flex items-center">
<input checked="" class="h-4 w-4 rounded border-black dark:border-black text-primary focus:ring-primary bg-gray-100 dark:bg-gray-700" id="requiere_lote" name="requiere_lote" type="checkbox"/>
<label class="ml-3 block text-sm font-medium text-gray-700 dark:text-gray-300" for="requiere_lote">Requiere Lote</label>
</div>      

<div class="flex items-center">
<input checked="" class="h-4 w-4 rounded border-black dark:border-black text-primary focus:ring-primary bg-gray-100 dark:bg-gray-700" id="requiere_serie" name="requiere_serie" type="checkbox"/>
<label class="ml-3 block text-sm font-medium text-gray-700 dark:text-gray-300" for="requiere_serie">Requiere Serie</label>
</div>

<div class="flex items-center">
<input checked="" class="h-4 w-4 rounded border-black dark:border-black text-primary focus:ring-primary bg-gray-100 dark:bg-gray-700" id="requiere_caducidad" name="requiere_caducidad" type="checkbox"/>
<label class="ml-3 block text-sm font-medium text-gray-700 dark:text-gray-300" for="requiere_caducidad">Requiere Caducidad</label>
</div>
    
</div>    
</div>
</div>  


    
    
    
    
  
<div class="space-y-6" id="logistica-dimensiones">
<header>
<h3 class="text-lg font-semibold text-gray-800 dark:text-gray-200 mb-1">Logística y Dimensiones</h3>
<p class="text-sm text-gray-500 dark:text-gray-400">Datos para envío, almacenamiento y manejo del producto.</p>
</header>
 <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">   
 

   
    
  <div class="flex flex-col">
  <label class="text-sm font-medium dark:text-[#9da9b5] dark:text-gray-300 pb-2" for="status">
    Unidad de Medida <span class="text-red-500">*</span>
  </label>
  <select class="form-input w-full rounded-lg dark:text-[#9da9b5] dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm"
          id="codigo_unidad" name="codigo_unidad" required>
    <option selected disabled value="">Seleccione una Unidad</option>
    <?php
    // Conexión a SQL Server
    $serverName = "localhost";
    $connectionOptions = array(
      "Database" => "Veterinaria",
      "Uid" => "sa",
      "PWD" => "16993845"
    );
    $conn = sqlsrv_connect($serverName, $connectionOptions);
    if ($conn === false) {
      die(print_r(sqlsrv_errors(), true));
    }

    // Consulta de estados
    $sql = "SELECT codigo_unidad,nombre_unidad FROM unidad_medida";
    $stmt = sqlsrv_query($conn, $sql);

    while ($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
      echo '<option value="' . htmlspecialchars($row['codigo_unidad']) . '">' . htmlspecialchars($row['nombre_unidad']) . '</option>';
    }

    sqlsrv_free_stmt($stmt);
    sqlsrv_close($conn);
    ?>
  </select>
  <div class="text-black-500 text-xs mt-1 hidden peer-invalid:block">
    Por favor seleccione una marca válida.
  </div>
</div>   
    
    

<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="peso">Peso Neto(kg)</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="peso_neto_kg" name="peso_neto_kg" min="0" placeholder="0.00" step="0.01" type="number"/>
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="peso">Peso Bruto(kg)</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="peso_bruto_kg" name="peso_bruto_kg" min="0" placeholder="0.00" step="0.01" type="number"/>
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="largo">Largo (cm)</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="largo_cm" name="largo_cm" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="ancho">Ancho (cm)</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="ancho_cm" name="ancho_cm" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="alto">Alto (cm)</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="alto_cm" name="alto_cm" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>
        
   
 <div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="unidad_contenido">Unidad Contenido</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="unidad_contenido" name="unidad_contenido" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>    
 
 <div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="contenido_neto">Contenido Neto</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="contenido_neto" name="contenido_neto" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>   
    
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="unidades_caja">Unidades por caja</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="unidades_por_caja" name="unidades_por_caja" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>
    
    
 <div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="cajas_por_pallet">Cajas por Pallets</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" id="cajas_por_pallet" name="cajas_por_pallet" min="0" placeholder="0.0" step="0.1" type="number"/>
</div>
    
</div>
</div>
     

  
<div class="space-y-6" id="auditoria">
<header>
<h3 class="text-lg font-semibold text-gray-800 dark:text-gray-200 mb-1">Auditoría</h3>
<p class="text-sm text-gray-500 dark:text-gray-400">Historial de creación y modificaciones del producto.</p>
</header>
<div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="fecha-alta">Fecha de Alta</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" disabled="" id="fecha_alta" name="fecha_alta" type="text" />
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="fecha-modificacion">Última Modificación</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" disabled="" id="fecha_modificacion" name="fecha_modificacion" type="text"/>
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="usuario-creacion">Creado por</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" disabled="" id="codusu" name="codusu" type="text" />
</div>
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="usuario-modificacion">Modificado por</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" disabled="" id="usuario_modificacion" name="usuario_modificacion" type="text"/>
</div>
    
<div class="flex flex-col">
<label class="text-sm font-medium text-black dark:text-gray-300 pb-2" for="fecha-baja">Fecha de Baja</label>
<input class="form-input w-full rounded-lg text-black dark:text-[#9da9b5] border border-black dark:border-black dark:bg-[#1a252f] h-11 px-4 text-sm" disabled="" id="fecha_baja" name="fecha_baja" type="text" />
</div>    


</div>

</div>

    <div class="flex items-center justify-end p-4 border-t border-white dark:border-white space-x-3 shrink-0">
<button type="button" id="btncancelar" data-bs-dismiss="modal"
 class="px-4 py-2 rounded-lg text-sm font-semibold text-gray-700 dark:text-gray-300 bg-white dark:bg-transparent border border-gray dark:border-gray hover:bg-gray-50 dark:hover:bg-gray-700">Cancelar</button>
 <button type="submit" id="btnguardar" class="px-4 py-2 rounded-lg text-sm font-semibold text-white bg-primary hover:bg-primary/90">Guardar Cambios</button>
</div>
</form>
</div>


   

    











   

    
<!--<div id="pantallaFormulario" style="display:none; position:fixed; inset:0; background:rgba(0,0,0,0.5);">
    <div style="width:80%; height:80%; margin:auto; background:#fff; padding:20px;">
      <iframe id="iframeFormulario" src="" style="width:100%; height:100%; border:none;"></iframe>
    </div>
  </div>-->




<script>


</script>









</div>
</div>
</div>

</div>
</div>   

                        </div>
                    </div>               
                </div>


       
    </div>
</div>