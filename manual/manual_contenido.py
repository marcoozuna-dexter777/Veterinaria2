# -*- coding: utf-8 -*-
"""
CONTENIDO DEL MANUAL DEL SISTEMA VETERINARIA

Separado del generador a proposito: cuando el sistema cambie, se toca este
archivo y se vuelve a correr manual_build.py. El manual no se escribe a mano
dos veces.

Bloques disponibles:
    ('parte',  titulo, bajada)      arranca en página nueva
    ('cap',    titulo)              capitulo
    ('sec',    titulo)              sección
    ('p',      texto)               párrafo
    ('bullets', [texto, ...])
    ('num',    [texto, ...])
    ('code',   texto)
    ('nota',   titulo, texto)       recuadro
    ('aviso',  titulo, texto)       recuadro de advertencia
    ('tabla',  [encabezados], [[fila], ...], [anchos])
    ('salto',)

El texto admite <b>negrita</b>, <i>cursiva</i> y <font face="Courier">codigo</font>.
"""

CONTENIDO = [

# =============================================================================
('parte', 'Parte 1 — Manual del usuario',
 'Para quien atiende, vende, compra y controla el stock. No hace falta saber '
 'nada de programacion para leer esta parte.'),

# -----------------------------------------------------------------------------
('cap', '1. Qué es este sistema'),

('p', 'Es el sistema de gestión de la veterinaria. Cubre cuatro cosas que antes '
      'estaban sueltas o en papel:'),

('bullets', [
 '<b>La clínica</b>: quiénes son los clientes y sus mascotas, que le pasó a cada animal, '
 'que vacunas tiene, cuando le toca la próxima, los turnos, y los que se quedan internados.',
 '<b>La venta</b>: el mostrador, lo que se cobra y como se cobra.',
 '<b>El stock</b>: que hay, en que depósito, de qué lote, que vence y que hay que comprar.',
 '<b>La compra</b>: el pedido, la orden, la recepción de la mercadería, la factura del '
 'proveedor y su pago.',
]),

('p', 'Todo está conectado: una consulta puede descontar la ampolla que se uso, una venta '
      'descuenta lo que se vendio, y una devolución lo devuelve al mismo lote del que salió. '
      'Esa conexión es la razón de ser del sistema, y también la razón de la mayoria de las '
      'reglas que aparecen más adelante.'),

('sec', 'Como entrar'),

('p', 'El sistema se abre en el navegador, en <font face="Courier">http://localhost/Veterinaria2/</font>. '
      'Pide usuario y contrasena. Lo que cada persona puede ver y hacer depende de su <b>rol</b>: '
      'un cajero no ve lo mismo que el administrador.'),

('aviso', 'Si una pantalla no aparece en el menu',
 'No es un error: es el rol. Los permisos se cargan por rol y por pantalla, y los da el '
 'administrador desde Usuarios > Roles de Usuarios.'),

('sec', 'Como está organizado el menu'),

('tabla',
 ['Modulo', 'Qué hay adentro'],
 [
  ['1. Usuarios', 'Las personas que usan el sistema y sus roles.'],
  ['2. Productos', 'El catálogo: productos, marcas, tipos, unidades, lotes, depósitos y listas de precio.'],
  ['3. Ventas', 'El mostrador, las ventas hechas, los clientes, las mascotas, las notas de crédito y débito, y las remisiones.'],
  ['4. Jurisdicciones', 'Departamentos, distritos y ciudades. Se usan en las fichas de clientes y proveedores.'],
  ['5. Compras', 'Solicitud, orden de compra, recepción, inventarios, facturas y pagos de proveedor, ingreso sin OC, reposición y notas de proveedor.'],
  ['6. Configuración', 'Monedas, impuestos, cotizaciones, niveles de aprobación, timbrados y la configuración de las grillas.'],
  ['7. Logística', 'La consulta de stock y los vencimientos.'],
  ['8. Clínica', 'Historia clínica, agenda de turnos, vacunas, por vencer, recetas y certificados, e internación.'],
 ],
 [110, 330]),

('sec', 'Lo que todas las pantallas tienen en común'),

('bullets', [
 '<b>Las grillas</b> (los listados) se pueden ordenar haciendo clic en el titulo de la columna, '
 'buscar con el cuadro de arriba y exportar. La primera columna suele ser el código o el número, '
 'y es la que se hace clic para abrir el registro.',
 '<b>Nada se borra de verdad.</b> Lo que se "elimina" queda con fecha de baja y deja de aparecer, '
 'pero sigue estando: si un documento viejo lo menciona, tiene que poder seguir explicandose.',
 '<b>Los mensajes de error dicen que hacer</b>, no solo que algo falló. Si un mensaje no se '
 'entiende, vale la pena anotarlo: es un mensaje mal escrito, no una falla del usuario.',
 '<b>El color nunca es el único dato.</b> Una fila roja siempre tiene además una palabra que '
 'dice por que: VENCIDO, BAJO MINIMO, ATRASADO. El listado impreso en blanco y negro se lee igual.',
]),

# -----------------------------------------------------------------------------
('cap', '2. Clientes y mascotas'),

('p', 'Un <b>cliente</b> es la persona. Una <b>mascota</b> es el animal, y siempre pertenece a un '
      'cliente. Toda la historia clínica cuelga de la mascota, no del cliente: si el animal cambia '
      'de dueño, su historia lo acompana.'),

('sec', 'Cargar un cliente'),

('num', [
 'Ventas > Clientes > el botón de agregar.',
 'Nombre y documento son lo que después permite encontrarlo. El resto se puede completar después.',
 'Guardar.',
]),

('p', 'Desde el mostrador también se puede cargar un cliente nuevo sin salir de la venta: es el '
      'caso de alguien que llega por primera vez con el animal en brazos.'),

('sec', 'Cargar una mascota'),

('p', 'Ventas > Mascotas. Lo que conviene completar aunque no sea obligatorio:'),

('bullets', [
 '<b>Especie y raza</b>: sin eso, los avisos de vacunas no saben qué corresponde.',
 '<b>Fecha de nacimiento</b>: de ahí sale la edad que aparece en los certificados.',
 '<b>Microchip</b>: va impreso en el certificado de salud para viajar.',
 '<b>Peso</b>: se actualiza solo con cada consulta y con cada control de internación. No hace falta '
 'mantenerlo a mano.',
]),

('nota', 'Buscar una mascota',
 'En las pantallas de clínica se busca por nombre de la mascota, nombre del dueño, documento, '
 'teléfono o microchip. Todo en el mismo cuadro: no hay que elegir por cuál se busca.'),

# -----------------------------------------------------------------------------
('cap', '3. Vender'),

('sec', 'El mostrador'),

('p', 'Ventas > Registrar Venta. La pantalla está pensada para trabajar con el código de barras: '
      'el cursor arranca en el campo CODIGO, se pasa el producto, se pone la cantidad y se sigue. '
      'No hace falta el mouse para vender.'),

('num', [
 'Elegir el cliente (o cargarlo en el momento).',
 'Opcionalmente, elegir la mascota: así la venta queda en la historia del animal.',
 'Cargar los productos: código de barras, o buscar por nombre.',
 'Revisar el total de la barra de abajo.',
 'Indicar como se cobra y confirmar.',
]),

('aviso', 'Lo cobrado tiene que dar exacto',
 'El sistema no acepta una venta donde lo cobrado no coincide con el total, ni de más ni de menos. '
 'La venta se cobra entera en el acto: no hay saldo pendiente de clientes. El vuelto es plata '
 'física, no un dato del sistema.'),

('sec', 'Qué pasa con el stock'),

('p', 'Al confirmar, los productos que llevan stock salen del depósito. El sistema elige el lote '
      'que vence primero y nunca uno vencido. Si una cantidad no alcanza en un lote, sigue con el '
      'siguiente. <b>Si no hay stock suficiente, la venta no se guarda</b>: no queda una venta '
      'cobrada sin mercadería que la respalde.'),

('p', 'Los servicios —una consulta, una aplicación— se cobran y no mueven stock.'),

('sec', 'Anular una venta'),

('p', 'Ventas > Ventas Registradas, y el botón de anular. La mercadería vuelve a cada lote del que '
      'salió, al mismo costo. La venta queda anulada, no borrada.'),

('aviso', 'Una venta con notas de crédito no se puede anular',
 'Hay que anular primero las notas. La anulación devuelve al stock todo lo que salió; si una parte '
 'ya volvió con una nota de crédito, volvería dos veces y el depósito quedaría con mercadería que '
 'no existe.'),

# -----------------------------------------------------------------------------
('cap', '4. La clínica'),

('sec', 'La historia clínica'),

('p', 'Clínica > Historia Clínica. Se busca la mascota y se ve todo junto: la ficha, las atenciones '
      'anteriores, las vacunas y desparasitaciones con su próxima fecha, y como fue cambiando el '
      'peso. Es la pantalla que conviene mirar <b>antes</b> de tocar al animal.'),

('sec', 'Registrar una atención'),

('num', [
 'Buscar la mascota.',
 'Motivo de la consulta, peso y temperatura.',
 'Anamnesis (lo que cuenta el dueño), diagnóstico, tratamiento e indicaciones.',
 'Si se uso algo del depósito, cargarlo en "Lo que se uso": jeringas, ampollas, gasas.',
 'Si se aplicó una vacuna o una desparasitación, agregarla en su tabla.',
 'Guardar.',
]),

('aviso', 'Si una ampolla no puede salir, no se guarda la atención tampoco',
 'El consumo sale del depósito en la misma operación que la atención. La alternativa —guardar la '
 'atención y que el stock falle aparte— dejaría una historia clínica que dice que se aplicó algo '
 'que nunca salió del depósito.'),

('sec', 'Vacunas y desparasitaciones'),

('p', 'Clínica > Vacunas muestra a quien le toca. La próxima fecha se calcula al aplicar y '
      '<b>queda congelada</b>: si mañana alguien cambia el intervalo en el catálogo, las vacunas ya '
      'aplicadas conservan la fecha con la que se le dijo al dueño que volviera.'),

('p', 'La lista tiene un botón para copiarla: se pega en Excel o en un mensaje, y sirve para hacer '
      'las llamadas del día.'),

('sec', 'La agenda de turnos'),

('p', 'Clínica > Agenda de Turnos. El sistema no deja superponer dos turnos del mismo veterinario y '
      'avisa cuál es el turno que estorba. Los cancelados y los ausentes no cuentan: esa franja '
      'quedó libre.'),

('nota', 'El estado ATENDIDO no se pone a mano',
 'Lo pone el sistema cuando la consulta se guarda desde el turno. Así la agenda no puede decir que '
 'hubo consulta cuando no la hubo. Anular la atención devuelve el turno a PENDIENTE.'),

('sec', 'Recetas y certificados'),

('p', 'Clínica > Recetas y Certificados. Cuatro tipos: <b>receta</b>, <b>certificado de '
      'vacunación</b>, <b>certificado de salud</b> (para viajar) y <b>constancia</b>. Se emiten, se '
      'imprimen y quedan guardados.'),

('bullets', [
 'El medicamento de una receta <b>no tiene que estar en el catálogo</b>: se receta lo que hace '
 'falta, venda o no la veterinaria.',
 'El certificado de vacunación imprime lo que la mascota tenía aplicado <b>a la fecha del '
 'documento</b>. Reimprimir uno de hace tres meses muestra lo que decía entonces, no lo de hoy.',
 'El texto se propone según el tipo y queda editable: lo que quede en la caja es exactamente lo '
 'que se imprime.',
 'Un documento emitido <b>no se edita</b>: se anula y se hace otro.',
]),

('aviso', 'Antes de imprimir el primer papel',
 'Hay que completar los datos de la veterinaria (nombre, dirección, RUC, teléfono, ciudad) en '
 'Configuración, y la matricula del veterinario en su usuario. Sin matricula, la receta sale sin '
 'firma valida. La matricula se copia al documento al emitirlo: cambiarla después no toca los '
 'papeles ya firmados.'),

('sec', 'Internación'),

('p', 'Clínica > Internación. El tablero muestra quien está internado ahora, hace cuántos días y '
      'cuando fue su último control. Los que no tienen control en 12 horas aparecen marcados.'),

('p', 'Adentro de cada internación hay dos cosas distintas, y conviene no mezclarlas:'),

('bullets', [
 '<b>Los controles</b> son lo que se <i>observa</i>: temperatura, peso, frecuencias, si come, el '
 'animo, notas. No tocan el stock.',
 '<b>Los tratamientos</b> son lo que se <i>hace</i>: una ampolla, suero, una curación. Si llevan '
 'producto, <b>descuentan del depósito en el acto</b>.',
]),

('p', 'Al dar el alta se puede cargar el peso de salida, que actualiza la ficha de la mascota. Si el '
      'animal murio, la ficha queda marcada como fallecida: si no, seguiria apareciendo en los '
      'avisos de vacunas.'),

# -----------------------------------------------------------------------------
('cap', '5. El stock'),

('sec', 'Consultar'),

('p', 'Logística > Stock. Una fila por producto, depósito y lote, solo de lo que tiene saldo. La '
      'columna SITUACION dice VENCIDO, POR VENCER, BAJO MINIMO u OK.'),

('sec', 'Vencimientos'),

('p', 'Logística > Vencimientos lista los lotes <b>con stock</b> que están por vencer o ya '
      'vencieron. Un lote vencido con cantidad cero ya se uso y no aparece: sería ruido viejo, y una '
      'alerta llena de ruido viejo es una alerta que la gente deja de mirar.'),

('p', 'Los días de anticipación salen de la configuración, la misma que usa la consulta de stock. '
      'Para sacar del stock lo vencido se hace un ajuste desde Inventarios, así esa salida tiene el '
      'mismo camino y el mismo motivo que cualquier otra.'),

('sec', 'Inventario (conteo físico)'),

('p', 'Compras > Inventarios. Se abre un inventario, se imprime la planilla, se cuenta, se carga lo '
      'contado y se cierra. Al cerrar, el sistema genera los ajustes de la diferencia entre lo '
      'contado y lo que decía el sistema.'),

('sec', 'Reposición: que hay que comprar'),

('p', 'Compras > Reposición contesta una sola pregunta: de todo lo que vendemos y usamos, qué esta '
      'por faltar y cuánto hay que pedir.'),

('bullets', [
 'La sugerencia <b>resta lo que ya está pedido</b>: ordenes de compra en camino y solicitudes sin '
 'OC. Sin eso, un producto del que ya hay una OC se pediría dos veces.',
 'Mira el <b>consumo real</b> del periodo, no solo el mínimo cargado. Un mínimo puesto a ojo hace '
 'pedir de más o de menos.',
 'La cantidad se propone y <b>queda editable</b>: lo que se manda es lo que quedó en la caja.',
 'El botón genera una <b>Solicitud de Compra en BORRADOR</b>, que pasa por las mismas aprobaciones '
 'que cualquier otra. La pantalla no compra: pide.',
]),

# -----------------------------------------------------------------------------
('cap', '6. Comprar'),

('sec', 'El circuito completo'),

('p', 'El camino largo, cuando hay orden de compra:'),

('code', 'Solicitud de Compra  ->  aprobaciones  ->  Orden de Compra\n'
         '     ->  Recepcion de Mercaderias  ->  Factura de Proveedor  ->  Pago'),

('p', 'La <b>recepción</b> es la que mueve el stock: la mercadería entra cuando llega, no cuando se '
      'factura. La <b>factura</b> es la deuda. El <b>pago</b> la baja.'),

('sec', 'Comprar sin orden de compra'),

('p', 'Compras > Ingreso sin OC, para la compra de mostrador: se paga, se trae la mercadería y se '
      'carga directo. Entra al stock igual que una recepción normal, y después se le puede enganchar '
      'la factura.'),

('sec', 'Facturas y pagos'),

('p', 'Una factura puede cubrir varias recepciones y varias ordenes. Un pago puede repartirse entre '
      'varias facturas. El <b>saldo</b> de cada factura se calcula, nunca se guarda: anular un pago '
      'o una nota corrige el saldo solo, sin que nadie tenga que acordarse de recalcular nada.'),

('p', 'El saldo es: <font face="Courier">total - pagos - notas de crédito + notas de débito</font>.'),

# -----------------------------------------------------------------------------
('cap', '7. Notas de crédito, de débito y remisiones'),

('sec', 'Qué es cada una'),

('tabla',
 ['Documento', 'Para qué'],
 [
  ['Nota de crédito', 'Baja lo que el cliente debe, o lo que le debemos al proveedor. Devolución, descuento posterior, error de facturación, anulación.'],
  ['Nota de débito', 'Sube lo que se debe. Intereses, gastos, ajuste de precio.'],
  ['Nota de remisión', 'Acompana a la mercadería en el camino. Dice que sale, de donde a donde, quien lo lleva y en qué vehículo.'],
 ],
 [110, 330]),

('sec', 'Los timbrados'),

('aviso', 'Sin timbrado no se puede emitir nada',
 'Las notas y las remisiones llevan numeración fiscal (001-001-0000123) y timbrado. Hay que cargar '
 'al menos un timbrado activo por tipo de comprobante en Configuración > Timbrados. La pantalla '
 'avisa cuando falta.'),

('p', 'El número no se puede retroceder: emitir dos comprobantes con el mismo número es un problema '
      'con la SET. Y un timbrado dado de baja no se borra, porque los comprobantes ya emitidos tienen '
      'que poder decir con que timbrado salieron.'),

('sec', 'Notas a clientes'),

('p', 'Ventas > Notas de Crédito y Débito. Lo primero que se elige es el <b>motivo</b>, porque el '
      'motivo decide todo lo demas:'),

('bullets', [
 '<b>Devolución</b>: se trabaja sobre las líneas de la venta, y la mercadería <b>vuelve al '
 'depósito</b>, al mismo lote del que salió.',
 '<b>Descuento, error, intereses, gastos</b>: son conceptos con importe. Solo plata, no tocan el stock.',
]),

('p', 'El sistema no deja devolver más de lo vendido —contando las notas anteriores— ni acreditar '
      'más que el total de la venta.'),

('sec', 'Notas de proveedor'),

('p', 'Compras > Notas de Proveedor. Acá <b>el número y el timbrado los pone el proveedor</b>: se '
      'carga lo que llegó, igual que una factura. Si es por devolución, la mercadería <b>sale</b> del '
      'depósito, y se puede elegir de qué lote (útil cuando se devuelve un lote fallado en particular).'),

('p', 'La nota va contra el saldo de una factura. Las pantallas de Facturas y Pagos muestran el saldo '
      'ya corregido.'),

('sec', 'Remisiones'),

('p', 'Ventas > Notas de Remisión. Hay dos clases, y la diferencia importa:'),

('tabla',
 ['Clase', 'Qué pasa con el stock'],
 [
  ['De una venta ya hecha', 'El stock YA salió con la venta. La remisión solo documenta el traslado: no mueve nada.'],
  ['Independiente', 'La mercadería sale AHORA. Se factura después, desde el botón Facturar de la fila.'],
 ],
 [130, 310]),

('p', 'Al facturar una remisión independiente, la venta se registra <b>sin descontar stock otra '
      'vez</b>, porque la mercadería ya salió. La remisión queda marcada como FACTURADA.'),

('nota', 'La remisión no lleva importes',
 'Es el único documento del sistema que viaja arriba de la mercadería y se controla en la ruta. '
 'Por eso el transporte va grande y arriba, y no hay precios: darle el valor de la carga a '
 'cualquiera que la mire en el camino no ayuda a nadie.'),

# -----------------------------------------------------------------------------
('cap', '8. Configuración'),

('sec', 'Los datos de la veterinaria'),

('p', 'Van impresos en recetas, certificados, notas y remisiones: nombre, RUC, dirección, teléfono y '
      'ciudad. Mientras estén vacíos, el encabezado de los papeles sale casi en blanco y las '
      'pantallas lo avisan en rojo.'),

('sec', 'Opciones que cambian como se comporta el sistema'),

('tabla',
 ['Opción', 'Qué hace'],
 [
  ['borrado_modo', 'LOGICO: el botón Eliminar marca la fila y la saca de las grillas, sin perder nada. FISICO: la borra de verdad.'],
  ['moneda_base', 'En qué moneda se valoriza el stock y se lleva el costo promedio.'],
  ['stock_politica_lote', 'FEFO: el sistema elige el lote que vence antes. MANUAL: el usuario tiene que elegirlo.'],
  ['stock_dias_aviso_vencimiento', 'Con cuántos días de anticipación un lote se marca POR VENCER.'],
  ['reposicion_dias_consumo', 'Cuántos días hacia atrás mira la reposición para calcular el consumo por día.'],
  ['reposicion_dias_cobertura', 'Cuántos días de consumo se quiere tener cubiertos.'],
 ],
 [150, 290]),

('sec', 'Configuración de grillas'),

('p', 'Configuración > Configuración de Grillas permite elegir qué columnas salen en cada listado y '
      'en que orden. Tiene además un botón <b>Reparar todas las grillas rotas</b>: si un listado dice '
      '"No se pudo cargar", ese botón es lo primero que hay que probar.'),

# -----------------------------------------------------------------------------
('cap', '9. Cuando algo sale mal'),

('tabla',
 ['Lo que se ve', 'Qué suele ser'],
 [
  ['Un listado dice "No se pudo cargar"', 'La configuración de esa grilla. Configuración > Configuración de Grillas > Reparar todas las grillas rotas.'],
  ['"Tu sesión no es valida"', 'La página quedó abierta mucho tiempo. Recargar y volver a intentar.'],
  ['"No hay stock suficiente de..."', 'Es correcto: no hay, o lo que hay está vencido. El mensaje dice cuánto hay y cuánto se necesita.'],
  ['"No hay un timbrado activo"', 'Falta cargarlo en Configuración > Timbrados.'],
  ['"Esa venta tiene notas vivas"', 'Hay que anular primero las notas de crédito o débito de esa venta.'],
  ['Un papel sale sin los datos de la veterinaria', 'Faltan cargar en Configuración. La pantalla lo avisa antes de imprimir.'],
  ['Una receta sale sin matricula', 'Falta cargar la matricula en el usuario del veterinario.'],
 ],
 [150, 290]),

('p', 'Si el mensaje no encaja en ninguno de estos casos, conviene anotarlo tal cuál aparece: el '
      'texto exacto es lo que permite encontrar el problema.'),

# =============================================================================
('parte', 'Parte 2 — Manual técnico',
 'Para quien va a tocar el código. Asume PHP, SQL Server y algo de JavaScript, '
 'pero no asume nada sobre este sistema en particular.'),

# -----------------------------------------------------------------------------
('cap', '10. La arquitectura en una página'),

('code',
 'Navegador\n'
 '   |  (AJAX, JSON)\n'
 '   v\n'
 'vistas/<modulo>/index.php ............ la pagina\n'
 'vistas/<modulo>/formulario_X.php ..... el modal (fragmento incluido)\n'
 'vistas/<modulo>/funciones_X.js ....... toda la logica de pantalla\n'
 '   |\n'
 '   v\n'
 'controladores/<modulo>.php ........... valida la entrada, arma el JSON\n'
 '   |\n'
 '   v\n'
 'modelos/<Modulo>.php ................. una funcion por procedimiento\n'
 '   |\n'
 '   v\n'
 'SQL Server: dbo.<Procedimiento> ...... TODA la logica de negocio'),

('sec', 'La regla que explica el resto'),

('p', '<b>La lógica de negocio vive en los procedimientos almacenados, no en PHP.</b> El controlador '
      'valida formatos y tipos; el procedimiento decide si la operación es válida y la ejecuta '
      'entera, en una sola transacción.'),

('p', 'No es una preferencia de estilo. Una venta toca cuatro tablas y mueve stock por lote: si esa '
      'secuencia se arma desde PHP, cualquier corte deja el sistema a medias. Adentro de un '
      'procedimiento, o entra todo o no entra nada.'),

('aviso', 'Los totales no vienen de afuera',
 'De la pantalla llegan producto, cantidad, precio y descuento. Las sumas y el IVA los calcula el '
 'procedimiento. Confiar en los totales del navegador es dejar que cualquiera cambie el precio '
 'desde el inspector.'),

# -----------------------------------------------------------------------------
('cap', '11. Convenciones obligatorias'),

('sec', 'Errores: se decide por NÚMERO, no por texto'),

('p', 'Los procedimientos avisan los errores de negocio con <font face="Courier">THROW 50001</font>. '
      'El controlador los traduce mirando el <b>número</b> de error, no el texto:'),

('code',
 'function mensaje_de_negocio($e, $porDefecto) {\n'
 '    $nativo = (isset($e->errorInfo[1])) ? (int)$e->errorInfo[1] : 0;\n'
 '    if ($nativo === 50001) {\n'
 '        $limpio = preg_replace(\'/^.*\\[SQL Server\\]\\s*/s\', \'\', $e->getMessage());\n'
 '        return trim($limpio) !== \'\' ? trim($limpio) : $porDefecto;\n'
 '    }\n'
 '    return $porDefecto;\n'
 '}'),

('p', 'Por qué por número: los mensajes del motor vienen <b>en el idioma de la instancia</b>. Una '
      'comparación por texto funciona en la máquina de desarrollo y falla en la del cliente.'),

('sec', 'Codificación'),

('p', 'La conexión <b>no</b> fija <font face="Courier">CharacterSet=UTF-8</font>, así que el texto '
      'llega en Windows-1252. Todo lo que sale hacia el navegador pasa por '
      '<font face="Courier">utf8_profundo()</font> y <font face="Courier">respuesta_json()</font>.'),

('sec', 'Escrituras'),

('bullets', [
 'Toda operación que escribe va por <b>POST</b> y con <b>token CSRF</b>. La lista de operaciones que '
 'escriben está arriba del <font face="Courier">switch</font> de cada controlador.',
 'Los <b>decimales se mandan como texto</b>: así el separador regional de la conexión no cambia el número.',
 'Las <b>listas de líneas viajan como JSON</b> en un parámetro <font face="Courier">NVARCHAR(MAX)</font> '
 'y se leen con <font face="Courier">OPENJSON</font>.',
]),

('sec', 'Fechas'),

('aviso', 'NVARCHAR a DATETIME depende del idioma',
 'El driver manda los strings como NVARCHAR. Convertir NVARCHAR a DATETIME depende del idioma de la '
 'conexión, y esta instancia está en espanol: "2026-09-27 14:30:00" FALLA. La única forma que se '
 'interpreta igual en cualquier idioma es ISO 8601 CON LA T y con segundos: "2026-09-27T14:30:00". '
 'Para un parámetro DATE, "2026-09-27" anda siempre.'),

('code',
 'function fecha_hora_o_null($v) {\n'
 '    $v = trim((string)$v);\n'
 '    if ($v === \'\') { return null; }\n'
 '    if (!preg_match(\'/^(\\d{4})-(\\d{2})-(\\d{2})([T ](\\d{2}):(\\d{2}))?$/\', $v, $m)) { return null; }\n'
 '    if (!checkdate((int)$m[2], (int)$m[3], (int)$m[1])) { return null; }\n'
 '    $hora = isset($m[5]) && $m[5] !== \'\' ? $m[5] . \':\' . $m[6] . \':00\' : \'00:00:00\';\n'
 '    return $m[1] . \'-\' . $m[2] . \'-\' . $m[3] . \'T\' . $hora;\n'
 '}'),

('p', 'En JavaScript, <b>nunca</b> <font face="Courier">new Date(\'2026-09-27\')</font>: ese formato '
      'se interpreta como UTC y en Paraguay devuelve el día anterior. Las fechas se componen a partir '
      'de sus partes o se parten como texto.'),

# -----------------------------------------------------------------------------
('cap', '12. El motor de grillas'),

('p', 'Los listados genéricos salen de <font face="Courier">dbo.listar</font>, que arma la consulta '
      'leyendo <font face="Courier">dbo.campos</font>. Una fila de <font face="Courier">campos</font> '
      'por columna del listado.'),

('sec', 'Las seis reglas'),

('num', [
 'Tiene que haber <b>exactamente una</b> fila con <font face="Courier">orden = 1</font>.',
 'Esa fila tiene que tener además <font face="Courier">estado = \'SI\'</font>.',
 'Tiene que haber <b>exactamente una</b> fila con <font face="Courier">camposjoin</font> distinto de '
 '<font face="Courier">\'null\'</font>: ahí va el FROM con todos sus JOIN.',
 '<b>Todas</b> las filas tienen que estar numeradas, sin huecos ni repetidos.',
 '<font face="Courier">nomcamp</font> va con prefijo: <font face="Courier">dbo.Tabla.columna</font>, '
 'o el alias si la tabla se aliaso en el join.',
 '<font face="Courier">nomcamp1</font> es el nombre de la columna <b>sin</b> prefijo.',
]),

('aviso', 'Si una regla no se cumple, la grilla sale vacía',
 'Y parece que se borraron los datos. No hay error: la consulta se arma mal y no devuelve nada. '
 'Configuración > Configuración de Grillas tiene un botón que las repara todas.'),

('p', '<font face="Courier">visible = \'NO\'</font> controla si la columna aparece en "Insertar '
      'Campos". Lo que la esconde de la grilla es el atributo '
      '<font face="Courier">data-oculta="SI"</font> del <font face="Courier">&lt;th&gt;</font>. Y ojo: '
      '<font face="Courier">Listar.js</font> pone el enlace en la primera columna visible, así que '
      'ocultar la columna del código mueve el enlace a la de al lado.'),

# -----------------------------------------------------------------------------
('cap', '13. El stock'),

('sec', 'El kardex'),

('p', '<font face="Courier">dbo.Movimientos_Stock</font> es de solo agregar: nunca se actualiza ni se '
      'borra una fila. <font face="Courier">dbo.Stock</font> es el saldo, y lo mantiene el único que '
      'escribe el kardex.'),

('tabla',
 ['Procedimiento', 'Para qué'],
 [
  ['dbo.RegistrarMovimiento', 'El UNICO que escribe en el kardex. Toma el candado del producto, comprueba que no quede stock negativo y recalcula el costo promedio.'],
  ['dbo.RegistrarSalidaStock', 'Una salida que puede repartirse en varios lotes. Con FEFO saca primero el que vence antes, salteando los vencidos.'],
 ],
 [150, 290]),

('aviso', 'La lista de tipos está escrita a mano adentro de RegistrarMovimiento',
 'No alcanza con el CHECK de la tabla: el procedimiento tiene sus propias tablas @entradas y @salidas '
 'y rechaza cualquier otro tipo con "Tipo de movimiento de stock desconocido". Agregar un tipo nuevo '
 'obliga a reemplazar ese procedimiento entero, que son casi 12.000 caracteres y es el corazon del '
 'stock. Por eso los modulos nuevos REUSAN los tipos que ya existen y se distinguen por el campo '
 'origen.'),

('sec', 'Tipos permitidos y como los usa cada modulo'),

('tabla',
 ['Que pasa', 'tipo', 'origen'],
 [
  ['Venta', 'VENTA', 'VENTA'],
  ['Anulación de venta', 'ANULA_VENTA', 'ANULA_VENTA'],
  ['Consumo en una atención', 'CONSUMO', 'ATENCION'],
  ['Tratamiento de internación', 'CONSUMO', 'INTERNACION'],
  ['Devolución de un cliente', 'ANULA_VENTA', 'NOTA_CREDITO'],
  ['Se anula esa nota', 'VENTA', 'ANULA_NOTA_CREDITO'],
  ['Devolución a un proveedor', 'ANULA_RECEPCION', 'NOTA_CREDITO_PROV'],
  ['Se anula esa nota', 'RECEPCION', 'ANULA_NOTA_CREDITO_PROV'],
  ['Remisión independiente', 'TRANSF_SALIDA', 'REMISION'],
  ['Se anula esa remisión', 'TRANSF_ENTRADA', 'ANULA_REMISION'],
 ],
 [170, 130, 140]),

('aviso', 'Cualquier informe de stock tiene que agrupar por tipo Y origen',
 'No por tipo solo. Ya era así antes de las notas: las anulaciones de venta existen con tipo '
 'ANULA_VENTA y origen ANULA_VENTA desde el principio.'),

('sec', 'Devolver al lote correcto'),

('p', 'Con FEFO, una línea de venta puede haber salido de tres lotes distintos. Una devolución '
      '<b>recorre los movimientos originales de esa venta, del último al primero</b>, y devuelve a '
      'cada lote lo que salió de ahí, descontando lo que ya volvió con notas anteriores. Devolver '
      'todo al primer lote que aparezca arruina el vencimiento del depósito.'),

('p', 'Las vueltas atrás van <b>sin costo</b>: la salida no había tocado el costo promedio, así que '
      'la vuelta tampoco tiene que tocarlo. Pasarle un costo la trataría como una compra y movería el '
      'promedio.'),

# -----------------------------------------------------------------------------
('cap', '14. Numeración fiscal'),

('p', '<font face="Courier">dbo.Timbrados</font> guarda un timbrado por tipo de comprobante y punto '
      'de expedición. <font face="Courier">dbo.SiguienteNumeroComprobante</font> entrega el número.'),

('code',
 'UPDATE dbo.Timbrados\n'
 'SET proximo_numero = proximo_numero + 1\n'
 'OUTPUT deleted.proximo_numero INTO @dado(numero)\n'
 'WHERE codigo_timbrado = @codigo_timbrado\n'
 '  AND (hasta_numero IS NULL OR proximo_numero <= hasta_numero);'),

('p', 'Un solo UPDATE con OUTPUT, que el motor resuelve de forma atómica. Con un '
      '<font face="Courier">SELECT MAX</font> seguido de un UPDATE, dos cajeros emitiendo al mismo '
      'tiempo se llevan el mismo número, y un número fiscal repetido es un problema con la SET. La '
      'condición del rango va en el WHERE: si el timbrado se agotó, no actualiza nada y no entrega '
      'número.'),

('nota', 'Por qué tiene parámetros de salida además del conjunto de resultados',
 'Capturar el conjunto desde otro procedimiento obligaría a un INSERT ... EXEC, y este procedimiento '
 'usa UPDATE ... OUTPUT INTO adentro. Las dos cosas juntas son justo la combinación que SQL Server no '
 'admite, y el error habría salido recién al emitir la primera nota.'),

# -----------------------------------------------------------------------------
('cap', '15. Trampas conocidas'),

('sec', 'SSMS sigue después de un error'),

('p', 'Un script largo puede "terminar bien" con la mitad de los objetos sin crear. Por eso '
      '<b>todos</b> los scripts de este proyecto terminan con un bloque que comprueba que los objetos '
      'existan y hace <font face="Courier">THROW</font> si falta alguno.'),

('sec', 'PARSEONLY no detecta todo'),

('p', '<font face="Courier">diag_parse_v1.php</font> usa <font face="Courier">SET PARSEONLY ON</font>: '
      'encuentra errores de <b>sintaxis</b> sin necesidad de permiso de DDL. No encuentra errores de '
      'resolución de nombres ni errores semánticos.'),

('aviso', 'El caso que lo demostró',
 'Un SUM que contenia un EXISTS pasó el PARSEONLY y falló al crear el procedimiento con el error 130: '
 '"No se puede realizar una función de agregado en una expresión que contiene un agregado o una '
 'subconsulta". La forma correcta es resolver el EXISTS antes de agregar, en una CTE o derivada.'),

('sec', 'UNIQUE y los NULL'),

('p', 'En SQL Server, un UNIQUE común trata <b>dos NULL como iguales</b>. Cualquier único sobre una '
      'columna que admite NULL tiene que ir filtrado:'),

('code', 'CREATE UNIQUE INDEX UX_DetRecepcion_linea\n'
         '    ON dbo.Detalles_Recepcion (codigo_recepcion, codigo_detalle_compra)\n'
         '    WHERE codigo_detalle_compra IS NOT NULL;'),

('p', 'El mismo patron se usa para "una internación abierta por mascota": sin el filtro, el único '
      'impediría internar dos veces al mismo animal <b>en toda su vida</b>.'),

('sec', 'ALTER COLUMN'),

('bullets', [
 'Falla si la columna está indexada: hay que soltar el índice, alterar y volver a crearlo.',
 'No se puede alterar una columna <b>IDENTITY</b>, ni siquiera para algo que ya es cierto.',
]),

('sec', 'Tablas de catálogo sin clave primaria'),

('p', 'Alguna tabla vieja no tiene PK. Un <font face="Courier">CREATE TABLE</font> con una clave '
      'foranea que apunte ahí falla, el lote entero muere, SSMS sigue, y la tabla nueva no existe. El '
      'síntoma aparece mucho después, como "nombre de objeto no valido".'),

('sec', 'DataTables del lado del servidor'),

('p', 'El controlador <b>tiene que devolver el <font face="Courier">draw</font> / '
      '<font face="Courier">sEcho</font> que mandó el cliente</b>. Si no, los '
      '<font face="Courier">ajax.reload()</font> se descartan en silencio y parece que la pantalla no '
      'responde.'),

# -----------------------------------------------------------------------------
('cap', '16. Cómo agregar un módulo'),

('num', [
 'Escribir <font face="Courier">conexión/&lt;modulo&gt;.sql</font>: tablas, indices, procedimientos, '
 'la entrada del menu en <font face="Courier">dbo.Submodulos</font>, los permisos, y el bloque de '
 'comprobación del final.',
 'Revisar la sintaxis: <font face="Courier">diag_parse_v1.php?f=&lt;modulo&gt;.sql</font>.',
 'Correrlo en SSMS y leer la pestana Messages hasta el final.',
 'Crear <font face="Courier">modelos/&lt;Modulo&gt;.php</font>: una función publica por '
 'procedimiento, nada más.',
 'Crear <font face="Courier">controladores/&lt;modulo&gt;.php</font>: copiar el esqueleto de uno '
 'existente (las funciones de validación y el bloque de CSRF son iguales en todos).',
 'Crear <font face="Courier">vistas/&lt;modulo&gt;/</font> con <font face="Courier">index.php</font>, '
 '<font face="Courier">formulario_&lt;modulo&gt;.php</font> y '
 '<font face="Courier">funciones_&lt;modulo&gt;.js</font>.',
 'Comprobar con <font face="Courier">diag_estado_v2.php</font> que todo entró y que la entrada del '
 'menu apunta a una carpeta que existe.',
]),

('nota', 'La carpeta de la vista y la URL del menu tienen que coincidir',
 'Es el error que apareció en la revisión del 28/09: dos entradas del modulo Clínica apuntaban a '
 '../historia_clinica/ y ../agenda/, y las pantallas estaban en vistas/atenciones/ y vistas/turnos/. '
 'diag_estado_v2.php lo controla.'),

# -----------------------------------------------------------------------------
('cap', '17. Diagnóstico'),

('p', 'El usuario de la aplicación <b>no tiene permiso de DDL</b>, y no hay consola de SQL. La forma '
      'de mirar la base es un archivo PHP en la raiz que consulta y muestra el resultado.'),

('tabla',
 ['Archivo', 'Para qué'],
 [
  ['diag_estado_v2.php', 'Lee los .sql de conexión/ y dice, script por script, que objetos están y cuáles faltan. Además controla los procedimientos que un script posterior tenía que reemplazar, la configuración que falta cargar, y que cada entrada del menu tenga su carpeta.'],
  ['diag_parse_v1.php?f=X.sql', 'Revisa la sintaxis de un script sin ejecutarlo ni necesitar permiso de DDL.'],
  ['diag_log_v1.php', 'Muestra el log de errores de PHP. Convierte un mensaje genérico de pantalla en el error real.'],
 ],
 [130, 310]),

('aviso', 'Los diag_*.php hay que borrarlos',
 'No piden login y vuelcan el esquema de la base y el log de errores. Sirven mientras se trabaja; '
 'quedarse en el servidor es una puerta abierta.'),

# -----------------------------------------------------------------------------
('cap', '18. Orden de ejecución de los scripts'),

('p', 'Si hubiera que rehacer la base desde cero, este es el orden. Cada script comprueba lo suyo al '
      'final y avisa si algo no entró.'),

('code',
 ' 1. stock.sql              el kardex y el costo promedio\n'
 ' 2. inventario.sql         conteo fisico y motivos de ajuste\n'
 ' 3. campos_admin.sql       el motor de grillas\n'
 ' 4. clientes_mascotas.sql  clientes, mascotas, especies, razas\n'
 ' 5. solicitud_compra.sql   solicitudes\n'
 ' 6. aprobaciones2.sql      el circuito de aprobacion\n'
 ' 7. recepcion.sql          recepcion de mercaderias\n'
 ' 8. ventas.sql             punto de venta y listas de precio\n'
 ' 9. proveedores_pagos.sql  facturas y pagos de proveedor\n'
 '10. compras_sin_oc.sql     ingreso directo al stock\n'
 '11. clinica.sql            atenciones, vacunas, turnos\n'
 '12. vencimientos.sql       alerta de lotes por vencer\n'
 '13. documentos.sql         recetas y certificados\n'
 '14. reposicion.sql         que hay que comprar\n'
 '15. internacion.sql        internacion\n'
 '16. comprobantes.sql       timbrados y numeracion fiscal\n'
 '17. notas_venta.sql        notas de credito y debito a clientes\n'
 '18. notas_proveedor.sql    notas de credito y debito de proveedores\n'
 '19. remisiones.sql         notas de remision'),

('aviso', 'Tres scripts reemplazan procedimientos que ya funcionaban',
 'notas_venta.sql reemplaza dbo.AnularVenta (le agrega el control de las notas). '
 'notas_proveedor.sql reemplaza dbo.SaldoFacturaProveedor (para que reste las notas). '
 'remisiones.sql reemplaza dbo.GuardarVenta (dos parámetros opcionales al final). '
 'Por eso el orden importa: correr uno viejo después de uno nuevo pisa el cambio. '
 'diag_estado_v2.php controla los tres.'),

# -----------------------------------------------------------------------------
('cap', '19. Pendientes técnicos conocidos'),

('p', 'Cosas que se dejaron afuera a proposito, con la razón:'),

('tabla',
 ['Pendiente', 'Por que quedó así'],
 [
  ['La venta no tiene timbrado', 'dbo.Ventas usa VTA-000001 interno. Ponerle numeración fiscal es tocar GuardarVenta y decidir que pasa con las ventas ya hechas: es una decisión aparte, no un agregado.'],
  ['No hay cuenta corriente de clientes', 'La venta se cobra entera en el acto, así que una nota de crédito no tiene saldo contra el cuál aplicarse: el reintegro es plata de la caja.'],
  ['Una nota de proveedor va contra una sola factura', 'Una nota global queda como crédito suelto. El día que haga falta, el camino es el mismo que Pagos_Proveedor_Detalle: una tabla de aplicaciones.'],
  ['No hay libro de ventas ni de IVA', 'Las notas y las ventas guardan total, IVA y exento, que es lo que hace falta para armarlo. El informe no esta.'],
  ['La internación no se factura sola', 'Los tratamientos se marcan facturables y se calcula el total estimado, pero no se genera la venta. Se dejo afuera para ver primero como se usa.'],
  ['La consignación no se sigue', 'Una remisión con motivo CONSIGNACION saca el stock y queda esperando: no hay pantalla que diga en poder de quien esta.'],
  ['El aviso de vacunas no sale solo', 'Las listas están y se pueden copiar; falta el canal (mail o WhatsApp) y una tarea programada que lo dispare.'],
  ['Tailwind se compila en el navegador', 'El CDN compila en cada carga. Sirve para desarrollar; para producción hay que generar el CSS una vez con la CLI.'],
  ['La contrasena de SQL Server está en el código', 'Está medido donde aparece. Sacarla a una variable de entorno es un cambio chico pero toca todos los puntos de conexión.'],
 ],
 [150, 290]),

# -----------------------------------------------------------------------------
('cap', '20. Dónde está cada cosa'),

('tabla',
 ['Carpeta', 'Qué hay'],
 [
  ['conexión/', 'La conexión a la base y TODOS los scripts .sql del sistema.'],
  ['modelos/', 'Una clase por modulo. Cada metodo publico llama a un procedimiento.'],
  ['controladores/', 'Un archivo por modulo. Valida, llama al modelo, devuelve JSON.'],
  ['vistas/<modulo>/', 'index.php (la página), formulario_X.php (el modal), funciones_X.js (la lógica de pantalla), y donde corresponde imprimir.php.'],
  ['vistas/html/', 'Los fragmentos compartidos: head, header, menu, footer, js.'],
  ['assets/', 'La plantilla, las librerias y los estilos.'],
 ],
 [110, 330]),

('p', 'Los documentos de decisiones del proyecto —por que cada modulo quedó como quedó— están en la '
      'carpeta <font face="Courier">claude/</font> del proyecto, uno por modulo. Conviene leer el del '
      'modulo antes de tocarlo: casi todas las rarezas tienen una razón escrita.'),

]
