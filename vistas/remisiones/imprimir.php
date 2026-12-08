<?php
/* =========================================================================
   EL PAPEL DE LA NOTA DE REMISION

   Este es el unico documento del sistema que VIAJA: va arriba de la
   mercaderia y lo controlan en la ruta. Por eso los datos del transporte
   -direcciones, transportista, chapa, conductor- van grandes y arriba, no
   escondidos al pie: es lo que se compara con el camion.

   Y NO LLEVA IMPORTES. Una remision documenta el traslado, no la venta. El
   precio va en la factura; imprimirlo aca seria darle el valor de la carga a
   cualquiera que la mire en el camino.
   ========================================================================= */
require_once("../../conexion/conexion.php");
require_once("../../modelos/Remisiones.php");

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");
    exit;
}

$numero = isset($_GET["numero"]) ? trim((string)$_GET["numero"]) : '';

$rm = new Remisiones();
$d  = $numero === '' ? null : $rm->get_remision($numero);
$cab = $d === null ? null : $d["cabecera"];

function h($v) {
    return htmlspecialchars((string)$v, ENT_QUOTES, 'UTF-8');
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
    'VENTA'        => 'Venta',
    'TRASLADO'     => 'Traslado',
    'CONSIGNACION' => 'Consignación',
    'DEVOLUCION'   => 'Devolución',
    'REPARACION'   => 'Reparación',
    'EXPOSICION'   => 'Exposición'
);
?>
<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><?php echo $cab === null ? 'Remisión' : h($cab["numero_remision"]); ?></title>
<style>
  * { box-sizing: border-box; }
  body {
    font-family: Georgia, 'Times New Roman', serif;
    color:#111; background:#e5e7eb; margin:0; padding:1.5rem;
    font-size:11.5pt; line-height:1.45;
  }
  .hoja { background:#fff; width:21cm; min-height:20cm; margin:0 auto;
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

  .caja { border:1px solid #d1d5db; padding:.6rem .8rem; margin-bottom:1rem; font-size:10.5pt; }
  .caja h3 { margin:0 0 .4rem; font-size:10pt; letter-spacing:.08em; text-transform:uppercase;
             color:#374151; font-family:system-ui, sans-serif; }
  .caja table { width:100%; border-collapse:collapse; }
  .caja td { padding:.12rem .4rem; vertical-align:top; }
  .caja .et { color:#4b5563; width:18%; }

  /* El transporte va destacado: es lo que se controla en la ruta. */
  .transporte { border:2px solid #111; }
  .transporte .grande { font-size:13pt; font-weight:bold; }

  table.detalle { width:100%; border-collapse:collapse; font-size:11pt; margin-bottom:1rem; }
  table.detalle th, table.detalle td { border:1px solid #9ca3af; padding:.4rem .5rem; }
  table.detalle th { background:#f3f4f6; text-align:left; }
  table.detalle td.n { text-align:right; }
  table.detalle tr.total td { font-weight:bold; background:#f9fafb; }

  .sin-importes { font-size:9.5pt; color:#4b5563; margin-bottom:1rem; font-style:italic; }

  .firma { margin-top:2cm; display:flex; justify-content:space-around; }
  .firma div { text-align:center; width:6cm; }
  .firma .linea { border-top:1px solid #111; margin-bottom:.25rem; }
  .firma small { color:#374151; font-size:9pt; }

  .lugar { margin-top:1rem; font-size:10.5pt; }
  .pie { margin-top:1.2rem; padding-top:.5rem; border-top:1px solid #d1d5db;
         font-size:9pt; color:#4b5563; text-align:center; }

  .anulado { border:3px solid #b91c1c; color:#b91c1c; font-weight:bold; text-align:center;
             padding:.5rem; margin-bottom:1rem; letter-spacing:.1em;
             font-family:system-ui, sans-serif; }
  .falta { color:#b91c1c; }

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

  <h2>REMISIÓN NO ENCONTRADA</h2>
  <p>No existe una remisión con el número <b><?php echo h($numero); ?></b>.</p>

<?php else:
    $c = $d["clinica"];
    $nombre = ($c && trim((string)$c["clinica_nombre"]) !== '') ? $c["clinica_nombre"] : 'VETERINARIA';

    $lineas_emisor = array();
    if ($c) {
        if (trim((string)$c["clinica_direccion"]) !== '') { $lineas_emisor[] = $c["clinica_direccion"]; }
        if (trim((string)$c["clinica_telefono"])  !== '') { $lineas_emisor[] = 'Tel. ' . $c["clinica_telefono"]; }
        if (trim((string)$c["clinica_ruc"])       !== '') { $lineas_emisor[] = 'RUC ' . $c["clinica_ruc"]; }
    }

    $bultos = 0;
    foreach ($d["detalle"] as $l) { $bultos += (float)$l["cantidad"]; }
?>

  <?php if ((int)$cab["anulada"] === 1 || $cab["estado"] === 'ANULADA'): ?>
    <div class="anulado">
      REMISIÓN ANULADA<?php echo trim((string)$cab["motivo_anulacion"]) !== ''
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
      <div class="tipo">NOTA DE REMISIÓN</div>
      <div class="numero"><?php echo h($cab["numero_remision"]); ?></div>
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

  <div class="caja">
    <h3>Datos del traslado</h3>
    <table>
      <tr>
        <td class="et">Fecha de emisión</td>
        <td><?php echo h(fecha_corta($cab["fecha"])); ?></td>
        <td class="et">Fecha del traslado</td>
        <td><b><?php echo $cab["fecha_traslado"]
            ? h(fecha_corta($cab["fecha_traslado"])) : h(fecha_corta($cab["fecha"])); ?></b></td>
      </tr>
      <tr>
        <td class="et">Motivo</td>
        <td><b><?php echo h(isset($MOTIVOS[$cab["motivo_traslado"]])
            ? $MOTIVOS[$cab["motivo_traslado"]] : $cab["motivo_traslado"]); ?></b></td>
        <td class="et">Comprobante de venta</td>
        <td><?php echo $cab["numero_venta"]
            ? h($cab["numero_venta"]) . ' del ' . h(fecha_corta($cab["fecha_venta"]))
            : '<span style="color:#4b5563">se factura después</span>'; ?></td>
      </tr>
      <tr>
        <td class="et">Destinatario</td>
        <td><b><?php echo h($cab["nomclie"] ?: '—'); ?></b></td>
        <td class="et">RUC / C.I.</td>
        <td><?php echo h($cab["documento"] ?: '—'); ?></td>
      </tr>
    </table>
  </div>

  <div class="caja transporte">
    <h3>Transporte</h3>
    <table>
      <tr>
        <td class="et">Sale de</td>
        <td colspan="3" class="grande">
          <?php echo h($cab["direccion_partida"]
              ?: ($c && $c["clinica_direccion"] ? $c["clinica_direccion"] : '—')); ?>
        </td>
      </tr>
      <tr>
        <td class="et">Llega a</td>
        <td colspan="3" class="grande">
          <?php echo h($cab["direccion_llegada"] ?: ($cab["direclie"] ?: '—')); ?>
        </td>
      </tr>
      <tr>
        <td class="et">Transportista</td>
        <td><?php echo h($cab["transportista"] ?: '—'); ?></td>
        <td class="et">RUC</td>
        <td><?php echo h($cab["ruc_transportista"] ?: '—'); ?></td>
      </tr>
      <tr>
        <td class="et">Chapa del vehículo</td>
        <td class="grande"><?php echo h($cab["chapa_vehiculo"] ?: '—'); ?></td>
        <td class="et">Conductor</td>
        <td><?php echo h($cab["conductor"] ?: '—'); ?><?php
            echo $cab["documento_conductor"]
                ? ' (' . h($cab["documento_conductor"]) . ')' : ''; ?></td>
      </tr>
    </table>
  </div>

  <!-- Ver el comentario del encabezado: la remision no lleva importes. -->
  <table class="detalle">
    <thead>
      <tr>
        <th style="width:2rem">#</th>
        <th>Descripción de la mercadería</th>
        <th style="width:4cm">Lote / vencimiento</th>
        <th style="width:3cm">Cantidad</th>
      </tr>
    </thead>
    <tbody>
    <?php foreach ($d["detalle"] as $i => $l): ?>
      <tr>
        <td><?php echo $i + 1; ?></td>
        <td><?php echo h($l["descripcion"]); ?></td>
        <td><?php
            if ($l["numero_lote"]) {
                echo h($l["numero_lote"]);
                if ($l["Fecha_vencimiento"]) { echo ' — vence ' . h(fecha_corta($l["Fecha_vencimiento"])); }
            } else { echo '—'; }
        ?></td>
        <td class="n"><?php echo h(g2($l["cantidad"])); ?><?php
            echo $l["nombre_unidad"] ? ' ' . h($l["nombre_unidad"]) : ''; ?></td>
      </tr>
    <?php endforeach; ?>
      <tr class="total">
        <td colspan="3">Total de bultos</td>
        <td class="n"><?php echo h(g2($bultos)); ?></td>
      </tr>
    </tbody>
  </table>

  <div class="sin-importes">
    Este documento acredita el traslado de la mercadería detallada. No constituye comprobante de
    venta y no consigna importes.
  </div>

  <?php if (trim((string)$cab["observacion"]) !== ''): ?>
    <div style="margin-bottom:1rem; font-size:10.5pt;">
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
      <small>Conductor<?php echo $cab["conductor"] ? ' — ' . h($cab["conductor"]) : ''; ?></small>
    </div>
    <div>
      <div class="linea"></div>
      <small>Recibí conforme</small>
    </div>
  </div>

  <?php if ($c && trim((string)$c["clinica_pie"]) !== ''): ?>
    <div class="pie"><?php echo h($c["clinica_pie"]); ?></div>
  <?php endif; ?>

<?php endif; ?>
</div>

</body>
</html>
