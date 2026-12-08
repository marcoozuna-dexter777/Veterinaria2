<?php
/* =========================================================================
   COMPROBANTE DE UNA COMPRA  -  informe 1

   Este es el ejemplo a copiar para los demas informes del sistema. El patron
   completo es:

       modelos/InformesCompras.php    los datos, solo lectura
       este archivo                   la pagina, que arma el HTML
       CSS de impresion               lo que se ve en papel
       jsPDF / SheetJS                los dos botones de descarga

   Se renderiza EN EL SERVIDOR, no con JavaScript. Asi el informe se imprime
   bien aunque el navegador tenga el JS trabado, y "Ver codigo fuente" muestra
   el informe entero. El JS solo agrega los dos botones de descarga.

   Uso:  comprobante_compra.php?codigo=20
   ========================================================================= */

require_once("../../conexion/conexion.php");

/* Un comprobante dice quien es el proveedor y a que precio se le compra: es
   informacion del negocio, no se sirve sin sesion. Mismo criterio que el
   resto del modulo. */
if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");
    exit;
}

require_once(__DIR__ . "/../../modelos/InformesCompras.php");

/* Solo digitos. Si llegara texto, la conversion a int lo dejaria en 0 y el
   informe saldria vacio en vez de fallar raro. */
$codigo = isset($_GET["codigo"]) ? (int)$_GET["codigo"] : 0;

$datos = $codigo > 0 ? (new InformesCompras())->comprobante($codigo) : null;

/* Atajo para no repetir htmlspecialchars en cada celda. Todos los valores de
   abajo pasan por aca: los nombres los cargan personas y pueden traer < o >,
   y sin escapar eso se interpretaria como HTML. */
function e($v){ return htmlspecialchars((string)$v, ENT_QUOTES, 'UTF-8'); }

/* El importe se formatea en un solo lugar. Los numeros vienen de SQL Server
   con punto decimal; aca se muestran con coma y separador de miles. */
function money($v){ return number_format((float)$v, 2, ',', '.'); }

/* Quien esta emitiendo el comprobante.

   No se usa $_SESSION["usuario"] a secas: en esta base esa columna viene
   vacia para varios usuarios -se ve en el propio sistema, donde el
   "Bienvenido !" del menu sale sin nombre- y el pie terminaba diciendo
   "Emitido el 08/09/2026 por .". Se arma con nombre y apellido, que es lo
   que el encabezado del sistema ya muestra, y se cae hacia atras hasta el
   codigo antes que quedar en blanco. */
function usuario_actual(){
    $nombre = trim((isset($_SESSION["nomemp"]) ? $_SESSION["nomemp"] : '') . ' ' .
                   (isset($_SESSION["apeemp"]) ? $_SESSION["apeemp"] : ''));
    if ($nombre !== '') { return $nombre; }
    if (!empty($_SESSION["usuario"])) { return $_SESSION["usuario"]; }
    return 'usuario ' . $_SESSION["codusu"];
}
?>
<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width, initial-scale=1"/>
<title>Compra N° <?php echo e($codigo); ?></title>

<style>
/* =====================================================================
   PANTALLA
   ===================================================================== */
:root {
    --tinta:   #111921;
    --suave:   #637588;
    --linea:   #d5dbe2;
    --primary: #197fe6;
}

* { box-sizing: border-box; }

body {
    margin: 0;
    background: #f6f7f8;
    color: var(--tinta);
    font-family: Inter, "Segoe UI", system-ui, sans-serif;
    font-size: 14px;
}

.barra {
    background: #fff;
    border-bottom: 1px solid var(--linea);
    padding: 12px 24px;
    display: flex;
    gap: 8px;
    align-items: center;
    position: sticky;
    top: 0;
}
.barra .titulo { font-weight: 600; margin-right: auto; }

.boton {
    border: 1px solid var(--linea);
    background: #fff;
    color: var(--tinta);
    border-radius: 8px;
    padding: 8px 14px;
    font-size: 13px;
    font-weight: 600;
    cursor: pointer;
}
.boton:hover { background: #f0f3f6; }
.boton.primario { background: var(--primary); border-color: var(--primary); color: #fff; }

/* La hoja. En pantalla se ve como una hoja A4 centrada, para que lo que se
   ve sea lo que sale impreso y no haya sorpresas al mandar a papel. */
.hoja {
    background: #fff;
    width: 210mm;
    min-height: 297mm;
    margin: 24px auto;
    padding: 18mm 16mm;
    border: 1px solid var(--linea);
}

.encabezado { display: flex; justify-content: space-between; align-items: flex-start; }
.encabezado h1 { font-size: 20px; margin: 0 0 2px; }
.encabezado .sub { color: var(--suave); font-size: 12px; }
.numero { text-align: right; }
.numero .n { font-size: 28px; font-weight: 700; line-height: 1; }
.numero .etq { color: var(--suave); font-size: 11px; text-transform: uppercase; letter-spacing: .06em; }

hr { border: 0; border-top: 1px solid var(--linea); margin: 18px 0; }

.datos { display: grid; grid-template-columns: repeat(3, 1fr); gap: 12px 20px; }
.dato .etq   { color: var(--suave); font-size: 11px; text-transform: uppercase; letter-spacing: .05em; }
.dato .valor { font-weight: 600; }

table { width: 100%; border-collapse: collapse; margin-top: 6px; }
thead th {
    text-align: left;
    font-size: 11px;
    text-transform: uppercase;
    letter-spacing: .05em;
    color: var(--suave);
    border-bottom: 1px solid var(--linea);
    padding: 8px 6px;
}
tbody td { padding: 8px 6px; border-bottom: 1px solid #eef1f4; }
.num { text-align: right; font-variant-numeric: tabular-nums; }

tfoot td {
    padding: 12px 6px;
    font-weight: 700;
    border-top: 2px solid var(--tinta);
    font-size: 16px;
}

.vacio { padding: 40px; text-align: center; color: var(--suave); }
.pie   { margin-top: 28px; color: var(--suave); font-size: 11px; }

/* =====================================================================
   IMPRESION

   Lo que no es el informe no se imprime: la barra de botones desaparece, la
   hoja pierde sombra y margenes de pantalla, y el fondo gris se va. Sin
   esto, "Imprimir" saca los botones y un recuadro gris alrededor.
   ===================================================================== */
@media print {
    @page { size: A4; margin: 14mm; }

    body  { background: #fff; }
    .barra { display: none; }
    .hoja  { width: auto; min-height: 0; margin: 0; padding: 0; border: 0; }

    /* thead dentro de <table> se repite solo en cada pagina cuando el
       detalle no entra en una sola: el navegador lo hace si la tabla no
       tiene position ni float raros. */
    thead { display: table-header-group; }
    tr    { break-inside: avoid; }
}
</style>
</head>
<body>

<div class="barra">
    <span class="titulo">Comprobante de compra</span>
    <button class="boton" onclick="history.back()">Volver</button>
    <button class="boton" id="btnExcel">Excel</button>
    <button class="boton" id="btnPdf">PDF</button>
    <button class="boton primario" onclick="window.print()">Imprimir</button>
</div>

<?php if ($datos === null) { ?>

    <div class="hoja">
        <div class="vacio">
            <?php if ($codigo > 0) { ?>
                No existe la compra N° <?php echo e($codigo); ?>.
            <?php } else { ?>
                Falta indicar que compra imprimir.
            <?php } ?>
        </div>
    </div>

<?php } else {
    $c = $datos["cabecera"];
    $d = $datos["detalle"];
?>

<div class="hoja" id="hoja">

    <div class="encabezado">
        <div>
            <h1>Comprobante de Compra</h1>
            <div class="sub">Veterinaria</div>
        </div>
        <div class="numero">
            <div class="etq">Compra N°</div>
            <div class="n"><?php echo e($c["codigo_compras"]); ?></div>
        </div>
    </div>

    <hr/>

    <div class="datos">
        <div class="dato"><div class="etq">Fecha</div>          <div class="valor"><?php echo e($c["fecha"]); ?></div></div>
        <div class="dato"><div class="etq">Proveedor</div>      <div class="valor"><?php echo e($c["nomprov"]); ?></div></div>
        <div class="dato"><div class="etq">Estado</div>         <div class="valor"><?php echo e($c["nomesta"]); ?></div></div>
        <div class="dato"><div class="etq">Almacén</div>        <div class="valor"><?php echo e($c["nombre_almacen"]); ?></div></div>
        <div class="dato"><div class="etq">Moneda</div>         <div class="valor"><?php echo e($c["nombre_tipo_de_monedas"]); ?></div></div>
        <div class="dato"><div class="etq">Centro de costo</div><div class="valor"><?php echo e($c["nombre_centro_costo"]); ?></div></div>
        <div class="dato"><div class="etq">Registrado por</div> <div class="valor"><?php echo e($c["nomusu"]); ?></div></div>
    </div>

    <hr/>

    <table id="tablaDetalle">
        <thead>
            <tr>
                <th style="width:70px">Código</th>
                <th>Producto</th>
                <th class="num" style="width:90px">Cantidad</th>
                <th class="num" style="width:110px">Precio</th>
                <th class="num" style="width:120px">Total</th>
            </tr>
        </thead>
        <tbody>
        <?php if (count($d) === 0) { ?>
            <tr><td colspan="5" class="vacio">Esta compra no tiene productos cargados.</td></tr>
        <?php } else {
            foreach ($d as $l) { ?>
            <tr>
                <td><?php echo e($l["codigo_producto"]); ?></td>
                <td><?php echo e($l["nombre_producto"]); ?></td>
                <td class="num"><?php echo money($l["cantidad"]); ?></td>
                <td class="num"><?php echo money($l["precio"]); ?></td>
                <td class="num"><?php echo money($l["valor_total"]); ?></td>
            </tr>
        <?php }
        } ?>
        </tbody>
        <tfoot>
            <tr>
                <td colspan="4" class="num">Total</td>
                <td class="num"><?php echo money($c["total_compras"]); ?></td>
            </tr>
        </tfoot>
    </table>

    <div class="pie">
        Emitido el <?php echo date('d/m/Y H:i'); ?> por <?php echo e(usuario_actual()); ?>.
    </div>

</div>

<!-- =====================================================================
     LAS DOS DESCARGAS

     jsPDF genera el PDF a partir de los DATOS, no de una foto de la
     pantalla. Por eso el texto del PDF se puede seleccionar y buscar, y pesa
     unos kilobytes en vez de un megabyte. La alternativa habitual
     -html2canvas- saca una captura: se ve borrosa al imprimir y no se puede
     copiar nada de adentro.

     Las dos librerias salen del mismo CDN que ya usa el sistema para
     DataTables y SweetAlert2, y con la version fijada, por lo mismo que se
     fijo la de Tailwind: sin numero, la URL devuelve "la ultima" y el
     informe cambiaria solo.
     ===================================================================== -->
<script src="https://cdnjs.cloudflare.com/ajax/libs/jspdf/2.5.1/jspdf.umd.min.js"></script>
<script src="https://cdnjs.cloudflare.com/ajax/libs/jspdf-autotable/3.8.2/jspdf.plugin.autotable.min.js"></script>
<script src="https://cdnjs.cloudflare.com/ajax/libs/xlsx/0.18.5/xlsx.full.min.js"></script>

<script>
/* Los datos del informe, tal como los devolvio el servidor. Se emiten aca
   como JSON en vez de leerlos de vuelta del HTML con selectores: leer del
   DOM ata las descargas al maquetado, y cualquier cambio de diseno rompe el
   PDF sin que nadie se entere. */
var INFORME = <?php echo json_encode(array(
    "codigo"  => $codigo,
    "cabecera"=> $datos === null ? null : $datos["cabecera"],
    "detalle" => $datos === null ? array() : $datos["detalle"]
), JSON_UNESCAPED_UNICODE); ?>;

function nombreArchivo(ext){ return 'compra-' + INFORME.codigo + '.' + ext; }

/* Las filas del detalle, ya formateadas, en el mismo orden que la tabla. Las
   usan las dos descargas: una sola definicion de "que columnas tiene el
   informe". */
function filasDetalle(){
    return INFORME.detalle.map(function (l) {
        return [l.codigo_producto, l.nombre_producto,
                Number(l.cantidad), Number(l.precio), Number(l.valor_total)];
    });
}

document.getElementById('btnPdf').addEventListener('click', function () {
    var doc = new window.jspdf.jsPDF({ unit: 'mm', format: 'a4' });
    var c = INFORME.cabecera;

    doc.setFontSize(16);
    doc.text('Comprobante de Compra', 14, 20);
    doc.setFontSize(10);
    doc.text('Compra N° ' + INFORME.codigo, 14, 27);

    doc.autoTable({
        startY: 33,
        theme: 'plain',
        styles: { fontSize: 9, cellPadding: 1 },
        body: [
            ['Fecha', c.fecha,          'Proveedor', c.nomprov],
            ['Estado', c.nomesta,       'Almacén',   c.nombre_almacen],
            ['Moneda', c.nombre_tipo_de_monedas, 'Centro de costo', c.nombre_centro_costo],
            ['Registrado por', c.nomusu, '', '']
        ],
        columnStyles: { 0: { fontStyle: 'bold' }, 2: { fontStyle: 'bold' } }
    });

    doc.autoTable({
        startY: doc.lastAutoTable.finalY + 6,
        head: [['Código', 'Producto', 'Cantidad', 'Precio', 'Total']],
        body: filasDetalle(),
        foot: [['', '', '', 'Total', Number(c.total_compras).toFixed(2)]],
        styles:     { fontSize: 9 },
        headStyles: { fillColor: [25, 127, 230] },
        footStyles: { fillColor: [255, 255, 255], textColor: 20, fontStyle: 'bold' },
        columnStyles: { 2: { halign: 'right' }, 3: { halign: 'right' }, 4: { halign: 'right' } }
    });

    doc.save(nombreArchivo('pdf'));
});

document.getElementById('btnExcel').addEventListener('click', function () {
    var c = INFORME.cabecera;

    /* Cabecera y detalle en la misma hoja, separados por una fila vacia: es
       lo que espera quien despues va a filtrar o sumar en la planilla. */
    var filas = [
        ['Comprobante de Compra'],
        ['Compra N°', INFORME.codigo],
        ['Fecha', c.fecha],
        ['Proveedor', c.nomprov],
        ['Estado', c.nomesta],
        ['Almacén', c.nombre_almacen],
        ['Moneda', c.nombre_tipo_de_monedas],
        ['Centro de costo', c.nombre_centro_costo],
        ['Registrado por', c.nomusu],
        [],
        ['Código', 'Producto', 'Cantidad', 'Precio', 'Total']
    ].concat(filasDetalle());

    filas.push([], ['', '', '', 'Total', Number(c.total_compras)]);

    var hoja = XLSX.utils.aoa_to_sheet(filas);
    hoja['!cols'] = [{wch:10},{wch:40},{wch:12},{wch:14},{wch:14}];

    var libro = XLSX.utils.book_new();
    XLSX.utils.book_append_sheet(libro, hoja, 'Compra ' + INFORME.codigo);
    XLSX.writeFile(libro, nombreArchivo('xlsx'));
});
</script>

<?php } ?>

</body>
</html>
