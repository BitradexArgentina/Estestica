# Guía: crear una tienda nueva desde la plantilla (en 24 horas)

Base: la tienda "Rogi Creative Store" (tienda + panel del dueño). Todo es un solo archivo `web/index.html` (HTML, CSS y JS), una base Supabase y un sitio estático en Render. Cada cliente tiene SU propio Supabase, SU propio Render y SU propio repositorio de GitHub.

## Reglas que no cambian
- Todo en capas gratis. Español de Argentina. Pantalla adaptada a celular. Tema oscuro fijo.
- El **Propietario** (la persona que vende el servicio) es invisible para el Dueño del negocio: en la pantalla del Dueño nunca aparecen las palabras "propietario", "plataforma" ni "creador".
- Roles: Propietario (cuenta de plataforma), Dueño, Invitado, Repartidor.
- Primero se prueba en una demo solo cuando el usuario lo pide; los problemas que reporta en la tienda real se corrigen directo en la real.
- Verificar antes de subir: `PN_DEMO=false`, sin la palabra `mockSb`, y que cada `<script>` pase `new Function(...)` en node.

## Qué trae la plantilla
- `web/` tienda lista: index.html, img/, íconos, manifest.webmanifest (modo navegador, sin pantalla de app), sw.js.
- `sql/01_tablas_y_permisos.sql`, `02_funciones.sql`, `03_politicas_triggers.sql`, `04_datos_iniciales.sql`: base completa (productos, pedidos, repartos, roles, avisos, copias de seguridad).
- `supabase/functions/notify-order/index.ts`: aviso de pedidos al celular (push).
- `Planilla de datos`: la hoja que completa el cliente (datos del negocio, productos o servicios).

## Paso a paso

### Hora 0–1: cuentas y proyecto
1. Cuentas de este cliente: GitHub, Supabase y Render, cada una con el email/usuario del proyecto. (Una cuenta de Supabase gratis aguanta pocos proyectos activos; por eso se separa por cuenta.)
2. Repositorio nuevo de GitHub con el nombre de la tienda. Subir el contenido de `web/` en la raíz.
3. Supabase: proyecto nuevo (región São Paulo). Anotar URL y clave publicable (anon).
4. Render: Static Site nuevo conectado al repo, sin build, carpeta publicada `.`, auto-deploy activado.

### Hora 1–3: base de datos
Ejecutar en el SQL de Supabase, en este orden: `01`, `02`, `03` (antes reemplazar `__SUPABASE_URL__` y `__ANON_KEY__`), `04` (cambiar el código de primer uso). Después:
- Generar claves VAPID, completar `push_cfg` y desplegar la función `notify-order` (reemplazar `__DOMINIO_TIENDA__`).
- Ir a Authentication y desactivar "Confirm email" si el flujo del dueño lo requiere; en URL Configuration poner el dominio de Render.
- Crear la cuenta del Propietario y agregarla a `platform_admins` (ver `04`).

### Hora 3–6: marca (cambios en web/index.html y archivos)
Buscar y reemplazar:
- URL y clave de Supabase (2 apariciones de `liniryfelnuixwcuxtcz.supabase.co` y `sb_publishable_...`).
- Título de página, `Rogi Creative Store`, `Panel Rogi`, `Repartos Rogi`, textos `alt`.
- Logo: constantes `LOGO` y `LOGO2` y el logo de `img/` del splash; banner `BANNER`; íconos `icon.png`, `icon-192.png`, `apple-touch-icon.png`, `favicon.png`; `manifest.webmanifest` (nombre, colores).
- Colores del tema y detalles de estilo según la planilla.
- Claves de localStorage con prefijo `rogi_` (opcional; no molestan si el dominio es distinto).
- `sw.js`: tag de notificaciones y nombre de caché.
- La firma "Mats" del menú del panel se mantiene (identidad de la agencia).

### Hora 6–10: contenido
- Cargar el negocio desde el panel: nombre, WhatsApp, dirección, horarios, envíos, medios de pago, redes.
- Productos o servicios de la planilla; fotos optimizadas a WebP.
- Categorías según rubro. Para la estética: categorías Pelo, Uñas, Cejas, Pestañas, etc.; "Duración" y "Profesional" van en la descripción hasta que exista el módulo de turnos.

### Hora 10–16: ajustes de rubro
- Carnicería: venta por kilo/unidad/pack, pedido mínimo, cortes especiales (se resuelve en descripción y variantes).
- Estética: sin carrito de envíos (apagar envíos), botón "Pedir turno por WhatsApp"; el módulo de turnos propio es un proyecto aparte.
- Textos de bienvenida, frases y banner del negocio.

### Hora 16–20: pruebas
- Comprar como cliente en celular y en PC, pedido por transferencia y por Mercado Pago, panel del Dueño, Invitado, Repartidor.
- Permisos del Propietario, avisos, abrir/cerrar tienda, copia de seguridad ("Estado del sistema").
- Verificar que el Dueño no vea nada de la plataforma.

### Hora 20–24: entrega
- Pasar usuario de Dueño al cliente, mostrar el panel (10 minutos) y dejar el WhatsApp de soporte.
- Dominio propio si ya lo compró (en Render: Custom Domains; después actualizar URLs en Supabase).
- Guardar en el Project de la tienda: URLs, ids de servicio, fecha de entrega.

## Cosas para recordar
- Cada pedido de cambio del cliente real se corrige y se sube directo; no se hace demo salvo que se pida.
- El orden de productos: el nuevo va primero; el panel pagina de a 20.
- Lo que se aprende en una tienda y sirve a todas se vuelve a pasar a la plantilla.
