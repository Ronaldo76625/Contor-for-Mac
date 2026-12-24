# Mando TV para Mac

Controla el vídeo que ves en la Mac desde el navegador de tu teléfono. El mando tiene pausa, reproducción, saltos en ambos sentidos, silencio y una barra horizontal de volumen.

## Permiso para controlar el vídeo

**Mando TV necesita permiso para enviar atajos al navegador.** Sirve para pausar, adelantar, retroceder y ajustar el volumen del reproductor cuando el audio sale por HDMI. El permiso permite interactuar con la interfaz del navegador, lo que incluye leer el título y la dirección de la página activa para reconocer el reproductor. **Mando TV no necesita grabar la pantalla**, instalar extensiones ni conocer tu contraseña del servicio.

1. Abre el vídeo y Mando TV. Si falta el permiso, el aviso de la Mac indica el navegador. Pulsa **Abrir Ajustes** para ir directamente al apartado del permiso. macOS puede pedirte que confirmes tu identidad.
2. En **System & App Protection Override** («Anular protección del sistema y de las apps» en español latino), selecciona **Mando TV**. Si falta, usa **+** y añádela desde Aplicaciones. Elige **solo el navegador** que usas, por ejemplo DuckDuckGo, y marca **Always** o **Siempre**. Deja desactivado el control de toda la Mac.
3. Si tu versión de macOS solo ofrece **Accesibilidad**, el permiso es general y tiene mayor alcance. Activa **Mando TV** únicamente si confías en la copia que instalaste. Puedes retirar el acceso desde el mismo apartado.
4. Vuelve al navegador, haz clic dentro del vídeo y deja esa pestaña al frente. Al actualizar Mando TV o cambiar de navegador, macOS podría solicitar otra autorización.

Si eliges **Ahora no**, los controles multimedia que macOS ofrece directamente siguen disponibles. Para volver a abrir el aviso, usa el icono del mando en la barra de menús → **Permisos del navegador…** o toca **Mostrar aviso en la Mac** en el móvil. Si hay varios navegadores abiertos, elige el del vídeo y pulsa **Autorizar**.

## Instala y conecta

1. Descarga el **DMG universal** desde [Releases](https://github.com/Ronaldo76625/Contor-for-Mac/releases). Si elegiste el ZIP, descomprímelo primero.
2. Abre el DMG, arrastra **Mando TV** a **Aplicaciones** y abre la copia instalada.
3. Conecta la Mac y el móvil a la misma red doméstica. Acepta el permiso de red local si macOS lo solicita.
4. Escanea el QR con el móvil. También puedes abrir la dirección que muestra la Mac y escribir el código de seis cifras.
5. Inicia un vídeo en la Mac. Si aparece el aviso de permisos, sigue los pasos de arriba y vuelve a hacer clic en el vídeo.

El icono del mando está en la barra de menús. Desde ahí puedes volver a mostrar el QR, renovar el código para desconectar los móviles o cerrar la app. El mando se apaga al cabo de seis horas. Puedes cerrar la ventana del QR sin detenerlo.

### Primera apertura

Esta compilación tiene firma local y carece de notarización de Apple. Si macOS impide abrirla, verifica el origen y el archivo. Si confías en la copia, intenta abrirla y ve a **Ajustes del Sistema → Privacidad y seguridad → Abrir de todos modos**. Consulta la [guía de Apple](https://support.apple.com/es-mx/guide/mac-help/mh40616/mac).

## Compatibilidad

- Binario universal para Apple Silicon e Intel, compilado con destino mínimo macOS 11. La prueba de Intel se realizó con Rosetta. El comportamiento depende del sistema, del navegador y de las funciones que expone cada reproductor.
- Los navegadores prioritarios son DuckDuckGo, Edge, Chrome, Safari, Brave y Firefox. También se reconocen Chromium, Arc, Opera, Vivaldi y Zen.
- Para Netflix, Prime Video, HBO Max, Crunchyroll, Disney+ y Apple TV en el navegador, los botones de avance y retroceso envían primero las flechas del reproductor. El salto previsto es de 10 segundos y puede variar según el sitio. También hay perfiles para YouTube y Vimeo. Los atajos actúan en el navegador que está al frente y requieren que el foco esté en el vídeo. Consulta los atajos de [YouTube](https://support.google.com/youtube/answer/7631406?hl=es), [Disney+](https://help.disneyplus.com/en-GB/article/disneyplus-en-bh-accessibility), [Netflix](https://help.netflix.com/es/node/24855), [Prime Video](https://www.primevideo.com/help?nodeId=GE4VW9VWJD7FM6DR) y [HBO Max](https://help.hbomax.com/US-en/Answer/Detail/000002817).
- Otras apps multimedia pueden responder si aparecen en **En reproducción** de macOS. Los controles dependen de las funciones disponibles. Cuando macOS permite cambiar la posición se usan saltos de 15 segundos en otras apps y de 10 en la app TV. Si el reproductor web informa su posición y el atajo parece no haber funcionado, el mando puede pedir a macOS la posición de destino original. Algunos directos, anuncios y vídeos incrustados limitan estas funciones.
- En una salida ajustable se controla el volumen de la Mac. Con HDMI de volumen fijo se usan los atajos del reproductor web. Si el sitio oculta su nivel, la barra permite cambios relativos desde el centro. Para modificar el límite físico del televisor usa su propio mando.

## Privacidad

La conexión HTTP local requiere una red privada de confianza. El servidor se enlaza a una dirección IPv4 privada y acepta clientes de su subred. El QR y el código dan acceso a los controles y al título multimedia. No los compartas fuera de casa. Las credenciales se generan en memoria al iniciar la sesión. Si cambias de red, vuelve a escanear el QR.

Los atajos se limitan a navegadores y sitios definidos en el código. La dirección del vídeo se comprueba en la Mac y no se envía al móvil.

## Desarrollo

Para compilar se necesitan las herramientas de línea de comandos de Xcode y un SDK reciente. El usuario final solo instala la app. La biblioteca [MediaRemoteAdapter](vendor/README.md) se compila desde las fuentes incluidas, bajo licencia BSD de tres cláusulas. Usa el Perl de macOS si está disponible. Los atajos del navegador y el volumen del sistema son independientes de esa biblioteca.

```sh
./build.sh
./tests/run.sh
python3 -m venv build/packaging
build/packaging/bin/python -m pip install dmgbuild==1.6.7
./tools/package.sh
./tools/verify.sh
```

Para las pruebas móviles instala Node y ejecuta los comandos siguientes en una Mac con una dirección privada de red.

```sh
npm ci --prefix tests
tests/node_modules/.bin/playwright-core install chromium webkit firefox
./tests/run.sh --ui
```

Las pruebas nativas simulan las 36 combinaciones de los seis navegadores prioritarios y los seis servicios, con y sin posición disponible. También comprueban el aviso de permisos, el enlace a Ajustes y el QR. Las pruebas del mando en WebKit, Chromium y Firefox verifican el acceso al servidor, los límites del PIN, los controles simulados y los tamaños de pantalla. No reproducen contenido de suscripción.

Para distribuir una build notarizada, configura `DEVELOPER_ID` con una identidad **Developer ID Application** y `NOTARY_PROFILE` con el nombre del perfil de notarytool del llavero antes de compilar y empaquetar. Los instaladores quedan en `dist/` junto con las sumas SHA-256.

### Preparar un borrador en GitHub

El flujo de GitHub Actions se ejecuta al subir a `main` las notas de una versión en `releases/v*.md` o al iniciarlo manualmente. Compila, prueba la app y verifica el contenido del DMG. Después crea un borrador con el DMG, el ZIP y sus sumas SHA-256. La publicación es manual. Si ya existe un release con esa etiqueta, se conserva sin cambios.
