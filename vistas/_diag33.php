<?php
/* NEUTRALIZADO el 2026-11-10.

   Este era un archivo de diagnostico o de arreglo puntual que vivia en la
   raiz del sitio y NO PEDIA SESION: cualquiera que llegara al servidor
   podia ejecutarlo escribiendo la direccion. Los de diagnostico dejaban
   ver la estructura y los datos de la base; los fix_, menu_ y migracion_
   ademas escribian en ella.

   Ninguna pantalla los llama. Se pueden borrar: quedan en 404 porque desde
   aca no se pueden eliminar archivos.

   El unico que sigue vivo es diag_parse_v1.php -verifica la sintaxis de
   los .sql antes de correrlos- y ahora pide sesion. */
http_response_code(404);
