<?php
/* =========================================================================
   EL PAPEL DE LA NOTA DE CREDITO O DE DEBITO

   Pagina aparte, sin la plantilla del sistema: lo que se ve en pantalla es
   exactamente lo que sale por la impresora.

   Se imprime lo que esta GUARDADO en la nota -numero, timbrado, importes,
   detalle-, no una consulta armada ahora. Una nota es un comprobante fiscal
   ya entregado: reimprimirla dentro de seis meses tiene que dar el mismo
   papel.
   ========================================================================= */
require_once("../../conexion/conexion.php");
require_once("../../modelos/NotasVenta.php");

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");
    exit;
}

$numero = isset($_GET["numero"]) ? trim((string)$_GET["numero"]) : '';

$nv = new NotasVenta();
$d  = $numero === '' ? null : $nv->get_nota($numero);
$cab = $d === null ? null : $d["cabecera"];

function h($v) {
    return htmlspecialchars((string)$v, ENT_QUOTES, 'UTF-8');
}

/* Miles con punto, sin decimales: es como se escriben los guaranies. */
function g($v) {
    return number_format((float)$v, 0, ',', '.');
}

function g2($v) {
    $n = (float)$v;
    return $n == floor($n) ? number_format($n, 0, ',', '.') : number_format($n, 2, ',', '.');
}

function fecha_larga($v) {
    static $meses = array(1=>'enero','febrero','marzo','abril','mayo','junio','julio',
                          'agosto','setiembre','octubre','noviembre','diciembre');
    $p = explode('-', substr((string)$v, 0, 10));
    if (count($p) !== 3) { return (string)$v; }
    return (int)$p[2] . ' de ' . $meses[(int)$p[1]] . ' de ' . $p[0];
}

function fecha_corta($v) {
    $p = explode('-', substr((string)$v, 0, 10));
    if (count($p) !== 3) { return (string)$v; }
    return $p[2] . '/' . $p[1] . '/' . $p[0];
}

$MOTIVOS = array(
    'DEVOLUCION' => 'Devolución de mercadería',
    'DESCUENTO'  => 'Descuento posterior',
    'ERROR'      => 'Error de facturación',
    'ANULACION'  => 'Anulación de la venta',
    'INTERES'    => 'Intereses',
    'GASTO'      => 'Gastos',
    'AJUSTE_PRECIO' => 'Ajuste de precio'
);
?>
<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><?php echo $cab === null ? 'Nota' : h($cab["numero_nota"]); ?></title>
<style>
  * { box-sizing: border-box; }
  body {
    font-family: Georgia, 'Times New Roman', serif;
    color:#111; background:#e5e7eb; margin:0; padding:1.5rem;
    font-size:11.5pt; line-height:1.45;
  }
  .hoja { background:#fff; width:21cm; min-height:15cm; margin:0 auto;
          padding:1.8cm 2cm; box-shadow:0 2px 12px rgba(0,0,0,.15); }

  .barra { width:21cm; margin:0 auto .8rem; text-align:right; font-family:system-ui, sans-serif; }
  .barra button, .barra a {
    font-size:10pt; padding:.45rem .9rem; border:1px solid #94a3b8; background:#fff;
    border-radius:.3rem; cursor:pointer; text-decoration:none; color:#111;
  }

  .cabecera { display:flex; justify-content:space-between; align-items:flex-start;
              border-bottom:2px solid #111; padding-bottom:.7rem; margin-bottom:1rem; }
  .emisor .nombre { font-size:16pt; font-weight:bold; }
  .emisor .datos { font-size:9.5pt; color:#374151; margin-top:.15rem; }

  .comprobante { border:2px solid #111; padding:.5rem .8rem; text-align:center; min-width:7.5cm; }
  .comprobante .tipo { font-size:12pt; font-weight:bold; letter-spacing:.06em; }
  .comprobante .numero { font-family:ui-monospace, monospace; font-size:15pt; font-weight:bold;
                         letter-spacing:.05em; margin:.2rem 0; }
  .comprobante .timb { font-size:8.5pt; color:#374151; }

  .datos-cliente { border:1px solid #d1d5db; padding:.6rem .8rem; margin-bottom:1rem; font-size:10.5pt; }
  .datos-cliente table { width:100%; border-collapse:collapse; }
  .datos-cliente td { padding:.1rem .4rem; vertical-align:top; }
  .datos-cliente .et { color:#4b5563; width:16%; }

  table.detalle { width:100%; border-collapse:collapse; font-size:10.5pt; margin-bottom:1rem; }
  table.detalle th, table.detalle td { border:1px solid #9ca3af; padding:.35rem .5rem; }
  table.detalle th { background:#f3f4f6; text-align:left; }
  table.detalle td.n { text-align:right; }

  .totales { width:8.5cm; margin-left:auto; font-size:11pt; }
  .totales table { width:100%; border-collapse:collapse; }
  .totales td { padding:.2rem .5rem; }
  .totales td.n { text-align:right; }
  .totales tr.grande td { border-top:2px solid #111; font-size:13pt; font-weight:bold; padding-top:.35rem; }

  .firma { margin-top:2.5cm; display:flex; justify-content:space-around; }
  .firma div { text-align:center; width:7cm; }
  .firma .linea { border-top:1px solid #111; margin-bottom:.25rem; }
  .firma small { color:#374151; font-size:9pt; }

  .lugar { margin-top:1.2rem; font-size:10.5pt; }
  .pie { margin-top:1.2rem; padding-top:.5rem; border-top:1px solid #d1d5db;
         font-size:9pt; color:#4b5563; text-align:center; }

  .anulado { border:3px solid #b91c1c; color:#b91c1c; font-weight:bold; text-align:center;
             padding:.5rem; margin-bottom:1rem; letter-spacing:.1em;
             font-family:system-ui, sans-serif; }
  .falta { color:#b91c1c; }
  .nota-stock { font-size:9.5pt; color:#374151; margin-bottom:1rem; }

  @media print {
    body { background:#fff; padding:0; }
    .hoja { width:auto; min-height:0; margin:0; padding:1.2cm; box-shadow:none; }
    .barra { display:none; }
  }
</style>
</head>
<body>

<div class="barra">
  <button type="button" onclick="window.print()">Imprimir</button>
  <a href="./">Volver</a>
</div>

<div class="hoja">
<?php if ($cab === null): ?>

  <h2>NOTA NO ENCONTRADA</h2>
  <p>No existe una nota con el número <b><?php echo h($numero); ?></b>.</p>

<?php else:
    $c = $d["clinica"];
    $nombre = ($c && trim((string)$c["clinica_nombre"]) !== '') ? $c["clinica_nombre"] : 'VETERINARIA';

    $lineas_emisor = array();
    if ($c) {
        if (trim((string)$c["clinica_direccion"]) !== '') { $lineas_emisor[] = $c["clinica_direccion"]; }
        if (trim((string)$c["clinica_telefono"])  !== '') { $lineas_emisor[] = 'Tel. ' . $c["clinica_telefono"]; }
        if (trim((string)$c["clinica_ruc"])       !== '') { $lineas_emisor[] = 'RUC ' . $c["clinica_ruc"]; }
    }

    $es_credito = $cab["clase"] === 'CREDITO';
?>

  <?php if ((int)$cab["anulada"] === 1): ?>
    <div class="anulado">
      NOTA ANULADA<?php echo trim((string)$cab["motivo_anulacion"]) !== ''
          ? ' — ' . h($cab["motivo_anulacion"]) : ''; ?>
    </div>
  <?php endif; ?>

  <div class="cabecera">
    <div class="emisor">
      <div class="nombre"><?php echo h($nombre); ?></div>
      <div class="datos">
        <?php echo count($lineas_emisor) > 0
            ? h(implode(' · ', $lineas_emisor))
            : '<span class="falta">Faltan los datos de la veterinaria: cargalos en Configuración.</span>'; ?>
      </div>
    </div>

    <div class="comprobante">
      <div class="tipo"><?php echo $es_credito ? 'NOTA DE CRÉDITO' : 'NOTA DE DÉBITO'; ?></div>
      <div class="numero"><?php echo h($cab["numero_nota"]); ?></div>
      <div class="timb">
        <?php if (trim((string)$cab["numero_timbrado"]) !== ''): ?>
          Timbrado Nº <?php echo h($cab["numero_timbrado"]); ?><br>
          <?php if ($cab["timbrado_desde"]): ?>
            Vigencia <?php echo h(fecha_corta($cab["timbrado_desde"])); ?><?php
              echo $cab["timbrado_hasta"] ? ' al ' . h(fecha_corta($cab["timbrado_hasta"])) : ''; ?>
          <?php endif; ?>
        <?php else: ?>
          <span class="falta">Sin timbrado</span>
        <?php endif; ?>
      </div>
    </div>
  </div>

  <div class="datos-cliente">
    <table>
      <tr>
        <td class="et">Fecha</td>
        <td><?php echo h(fecha_corta($cab["fecha"])); ?></td>
        <td class="et">Motivo</td>
        <td><b><?php echo h(isset($MOTIVOS[$cab["motivo"]]) ? $MOTIVOS[$cab["motivo"]] : $cab["motivo"]); ?></b></td>
      </tr>
      <tr>
        <td class="et">Señor(es)</td>
        <td><b><?php echo h($cab["nomclie"] ?: '—'); ?></b></td>
        <td class="et">RUC / C.I.</td>
        <td><?php echo h($cab["documento"] ?: '—'); ?></td>
      </tr>
      <tr>
        <td class="et">Domicilio</td>
        <td><?php echo h($cab["direclie"] ?: '—'); ?></td>
        <td class="et">Teléfono</td>
        <td><?php echo h($cab["telclie"] ?: '—'); ?></td>
      </tr>
      <?php if ($cab["numero_venta"]): ?>
      <tr>
        <td class="et">Documento que modifica</td>
        <td colspan="3">
          Venta <b><?php echo h($cab["numero_venta"]); ?></b>
          del <?php echo h(fecha_corta($cab["fecha_venta"])); ?>
        </td>
      </tr>
      <?php endif; ?>
    </table>
  </div>

  <?php if ((int)$cab["afecta_stock"] === 1): ?>
    <div class="nota-stock">
      La mercadería detallada <b>volvió al depósito
      <?php echo h($cab["deposito"] ?: ''); ?></b>.
    </div>
  <?php endif; ?>

  <table class="detalle">
    <thead>
      <tr>
        <th style="width:2rem">#</th>
        <th>Concepto</th>
        <th style="width:3.5rem">Cant.</th>
        <th style="width:3rem">IVA</th>
        <th style="width:3.5cm">Precio unit.</th>
        <th style="width:3.5cm">Importe</th>
      </tr>
    </thead>
    <tbody>
    <?php foreach ($d["detalle"] as $i => $l): ?>
      <tr>
        <td><?php echo $i + 1; ?></td>
        <td><?php echo h($l["descripcion"]); ?></td>
        <td class="n"><?php echo h(g2($l["cantidad"])); ?><?php
            echo $l["nombre_unidad"] ? ' ' . h($l["nombre_unidad"]) : ''; ?></td>
        <td class="n"><?php echo (float)$l["porcentaje_impuesto"] > 0
            ? h(g($l["porcentaje_impuesto"])) . '%' : 'Ex.'; ?></td>
        <td class="n"><?php echo h(g($l["precio_unitario"])); ?></td>
        <td class="n"><?php echo h(g($l["total_linea"])); ?></td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table>

  <div class="totales">
    <table>
      <?php if ((float)$cab["total_exento"] > 0): ?>
      <tr><td>Exentas</td><td class="n"><?php echo h(g($cab["total_exento"])); ?></td></tr>
      <?php endif; ?>
      <tr><td>IVA incluido</td><td class="n"><?php echo h(g($cab["total_iva"])); ?></td></tr>
      <tr class="grande">
        <td><?php echo $es_credito ? 'Total a favor del cliente' : 'Total a cargo del cliente'; ?></td>
        <td class="n"><?php echo h(g($cab["total"])); ?></td>
      </tr>
    </table>
  </div>

  <?php if (trim((string)$cab["observacion"]) !== ''): ?>
    <div style="margin-top:1rem; font-size:10.5pt;">
      <b>Observación:</b> <?php echo h($cab["observacion"]); ?>
    </div>
  <?php endif; ?>

  <div class="lugar">
    <?php
      $ciudad = $c && trim((string)$c["clinica_ciudad"]) !== '' ? $c["clinica_ciudad"] : '';
      echo $ciudad !== '' ? h($ciudad) . ', ' : '';
      echo h(fecha_larga($cab["fecha"])) . '.';
    ?>
  </div>

  <div class="firma">
    <div>
      <div class="linea"></div>
      <small>Por la empresa<?php echo $cab["emitida_por"]
          ? ' — ' . h($cab["emitida_por"]) : ''; ?></small>
    </div>
    <div>
      <div class="linea"></div>
      <small>Recibí conforme — <?php echo h($cab["nomclie"] ?: 'el cliente'); ?></small>
    </div>
  </div>

  <?php if ($c && trim((string)$c["clinica_pie"]) !== ''): ?>
    <div class="pie"><?php echo h($c["clinica_pie"]); ?></div>
  <?php endif; ?>

<?php endif; ?>
</div>

</body>
</html>
