<!DOCTYPE html>
<html class="light" lang="es"><head>
<meta charset="utf-8"/>
<meta content="width=device-width, initial-scale=1.0" name="viewport"/>
<title>Gestión de Productos</title>
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800;900&amp;display=swap" rel="stylesheet"/>
<link href="https://fonts.googleapis.com/css2?family=Material+Symbols+Outlined:wght,FILL@100..700,0..1&amp;display=swap" rel="stylesheet"/>
<script src="https://cdn.tailwindcss.com?plugins=forms,container-queries"></script>
<style type="text/tailwindcss">
        .material-symbols-outlined {
            font-variation-settings:
            'FILL' 0,
            'wght' 400,
            'GRAD' 0,
            'opsz' 24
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
    </style>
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
</head>
<body class="font-display bg-background-light dark:bg-background-dark">
<div class="relative flex min-h-screen w-full flex-col items-center justify-center p-4">
<div class="text-center">
<h1 class="text-4xl font-bold text-gray-800 dark:text-white mb-4">Gestión de Productos</h1>
<p class="text-lg text-gray-600 dark:text-gray-400 mb-8">Haz clic en el botón para crear o editar un producto.</p>
<button class="px-6 py-3 rounded-lg text-lg font-semibold text-white bg-primary hover:bg-primary/90 flex items-center justify-center mx-auto">
<span class="material-symbols-outlined mr-2">add_box</span>
<span>Abrir Formulario de Producto</span>
</button>
</div>
</div>

</body></html>