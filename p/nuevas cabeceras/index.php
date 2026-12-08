<?php
// listar_usuarios_con_columnas.php
header('Content-Type: application/json');
header("Cache-Control: no-cache, must-revalidate");
header("Expires: Sat, 1 Jan 2000 00:00:00 GMT");
header("Pragma: no-cache");

require_once "../../modelos/Usuario.php";
$usuario = new Usuario();

// 1️⃣ Lee solo los campos activos
$cols = $usuario->cabeceras('USUARIOS'); // devuelve array de ['nomcampver'=>'NombreCampo', 'key'=>'campo_bd']

// 2️⃣ Lee los datos
$rows = $usuario->get_usuario(); // array de rows asociativas

// 3️⃣ Construye definición de columnas para DataTables
$columns = [];
foreach($cols as $c){
  // cada $c debería incluir el nombre de campo como clave, p.ej. 'nomusu'
  $columns[] = [
    'title' => $c['nomcampver'],
    'data'  => $c['key']
  ];
}
// añade tus botones
$columns[] = ['title'=>'Editar','data'=>null,'render'=> 'function(d){return \'<button onClick="editar(\'+d.codusu+\')">✎</button>\';}'];
$columns[] = ['title'=>'Eliminar','data'=>null,'render'=> 'function(d){return \'<button onClick="eliminar(\'+d.codusu+\')">✖</button>\';}'];

echo json_encode([
  'columns' => $columns,
  'data'    => $rows
]);


