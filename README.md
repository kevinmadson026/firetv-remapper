# Fire TV Remote Button Remapper
 
**[English](#english)** | **[Português (Brasil)](#portugues)**
 
<img width="224" height="365" alt="Fire TV remote" src="https://github.com/user-attachments/assets/377983f0-aa08-4f6e-b8de-720c8664aa5a" />
 
<a id="english"></a>
 
## English
 
A utility for remapping the dedicated buttons on a Fire TV remote to launch apps of your choice.
 
**Contents:** [Features](#en-features) · [Button mappings](#en-mappings) · [How it works](#en-how) · [Requirements](#en-requirements) · [Installation](#en-install) · [Customization](#en-custom) · [Status and troubleshooting](#en-status) · [Limitations](#en-limits) · [License](#en-license)
 
<a id="en-features"></a>
 
### Features
 
- **Fully customizable:** change the app launched by each dedicated button, or inspect remote-control event codes and configure additional buttons.
- **Auto-preservation:** a built-in watchdog lets the script run continuously, with no other monitoring method required.
- **Single and double click:** each button can open one app with a single click and another with a double click, for up to **10** apps on the same remote.
 
<a id="en-mappings"></a>
 
### Default button mappings
 
| Button | Single click | Double click |
|---|---|---|
| Prime Video | YouTube (`com.google.android.youtube.tv`) | Silk Browser (`com.amazon.cloud9`) |
| Netflix | Kodi (`org.xbmc.kodi`) | Amazon Photos (`com.amazon.bueller.photos`) |
| Disney+ | VLC (`org.videolan.vlc`) | Spotify (`com.spotify.tv.android`) |
| Hulu | Downloader (`com.esaba.downloader`) | Fire TV Settings (`android.settings.SETTINGS`) |
| TV | Recent Apps | Venezia (Amazon Appstore) |
 
All mappings can be changed by editing the script or using the Android app.
 
<a id="en-how"></a>
 
### How it works
 
`firetv-remapper.sh` runs on the Fire TV and listens for remote-control events. When it detects a configured button press, it closes the original app and launches the app mapped to that button. ADB is used to transfer the script, start the service, and inspect its state and log.
 
<a id="en-requirements"></a>
 
### Requirements
 
- ADB / Android Platform Tools installed and available on your PATH.
- ADB debugging enabled on the Fire TV, with authorization granted to the computer.
- Fire TV and computer on the same network when connecting over Wi-Fi.
- Bash for `run.sh`. On Windows, use WSL or Git Bash.
 
Check the ADB connection with:
 
```sh
adb connect FIRETV_IP:5555
adb devices
```
 
The device should appear with the status `device`. If it appears as `unauthorized`, approve the debugging request on the Fire TV.
 
The IP address may change. Find it under **Settings > My Fire TV > About > Network**. A DHCP reservation on your router helps keep the address fixed.
 
> In every command below, replace `FIRETV_IP` with the IP address of your Fire TV.
 
<a id="en-install"></a>
 
### Installation
 
Works on Windows, Linux, WSL, or Termux on Android. Choose one of the options below.
 
#### Option 1: Android app (easiest)
 
This app lets you install and manage the remapper script in a simple way:
 
https://github.com/kevinmadson026/firetv-remapper-app
 
#### Option 2: Manual
 
1. Download `firetv-remapper.sh` from this project.
2. Connect to your Fire TV:
 
   ```sh
   adb connect FIRETV_IP:5555
   ```
 
3. Push the script to it:
 
   ```sh
   adb -s FIRETV_IP:5555 push firetv-remapper.sh /sdcard/
   ```
 
4. Run the script:
 
   ```sh
   adb -s FIRETV_IP:5555 shell "nohup sh /sdcard/firetv-remapper.sh > /sdcard/firetv-remapper.log 2>&1 &"
   ```
 
The script is now running with the default settings. To change them, see [Customization](#en-custom).
 
#### Option 3: Launcher (`run.sh`)
 
1. Open `run.sh` in a text editor and set the `IP` variable near the top, keeping `:5555`:
 
   ```bash
   IP="192.168.1.20:5555"
   ```
 
2. Place `run.sh` and `firetv-remapper.sh` in the same folder.
3. Run it from a terminal:
 
   ```sh
   chmod +x run.sh   # needed only the first time on Linux/macOS
   ./run.sh
   ```
 
The launcher connects to the device, uploads the script to `/sdcard/firetv-remapper.sh`, stops old `firetv-remapper.sh` and `getevent` processes, and starts one instance in the background. The remote process keeps running after you close the terminal.
 
In this simple ADB mode, there is no watchdog on the computer; check the log on the Fire TV when you need to verify that it is working. For continuous health monitoring, `run.bat` on Windows or `run_linux.sh` on Linux stays open on the computer and can restart the remote service if necessary.
 
#### Option 4: Automatic discovery (`run_autofind.sh`)
 
This version searches for your Fire TV on the network, so you don't need to change the IP address. Install the `nc` and `subnet` packages before running it.
 
#### Optional: ADB watchdog (`watchdog_adb.sh`)
 
For Linux, Termux, or WSL. It tries to find Fire TVs on the configured subnet and restarts the remapper over ADB if it stops working.
 
Before using it, review the `SUBNET` and `PORT` variables at the top of the file. For addresses in `192.168.1.x`, set `SUBNET="192.168.1"`. This mode requires `adb`, `nc`, and network access.
 
#### Stopping the service
 
```sh
adb -s FIRETV_IP:5555 shell 'pkill -9 -f firetv-remapper.sh; pkill -9 -f getevent'
```
 
<a id="en-custom"></a>
 
### Customization
 
#### Apps
 
In `firetv-remapper.sh`, change the app packages associated with the buttons:
 
```sh
APP01_PACKAGE="com.google.android.youtube.tv" # Prime Video
APP02_PACKAGE="org.xbmc.kodi"                 # Netflix
APP03_PACKAGE="org.videolan.vlc"              # Disney+
APP04_PACKAGE="com.esaba.downloader"          # Hulu
```
 
#### Double click
 
The `cs_double` value sets the time window for detecting the second click. It is measured in hundredths of a second (`cs_double=100` equals 1 second).
 
To disable double click on a button, leave its variable empty:
 
```sh
APP0X_PACKAGE_DOUBLE=""
LIVETV_DOUBLE=""
```
 
#### Remote events
 
Default event mappings:
 
```sh
TARGET_EVENT_PRIMEVIDEO="02e9"
TARGET_EVENT_NETFLIX="02e8"
TARGET_EVENT_DISNEY="02ea"
TARGET_EVENT_HULU="02eb"
```
 
To identify remote-control events, run this command and press the buttons:
 
```sh
adb -s FIRETV_IP:5555 shell getevent
```
 
#### Package names
 
List installed packages:
 
```sh
adb -s FIRETV_IP:5555 shell pm list packages
```
 
Find the package of the app currently on screen:
 
```sh
adb -s FIRETV_IP:5555 shell "dumpsys window windows | grep -E 'mCurrentFocus|mFocusedApp'"
```
 
<a id="en-status"></a>
 
### Status and troubleshooting
 
The service writes its state and log to the Fire TV:
 
```sh
adb -s FIRETV_IP:5555 shell cat /sdcard/firetv-remapper.state
adb -s FIRETV_IP:5555 shell tail -f /sdcard/firetv-remapper.log
```
 
Normal states include `MONITORING` and `SLEEPING`. The service pauses event capture while the Fire TV is asleep and resumes after it wakes.
 
To check for `getevent` processes:
 
```sh
adb -s FIRETV_IP:5555 shell "ps | grep '[g]etevent'"
```
 
If the Fire TV cannot be reached, check the IP configured in the launcher, ADB authorization, and the Wi-Fi connection.
 
The `.gitattributes` file preserves LF line endings for shell scripts. On Windows, `run.bat` normalizes the line endings of the uploaded file.
 
<a id="en-limits"></a>
 
### Limitations
 
**Double click after idle:** after about 30–40 minutes of inactivity, the first click is lost while the remote reconnects, so only single click works at that moment.
 
**Workaround:** press any other button before double-clicking.
 
<a id="en-license"></a>
 
### License
 
This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.
 
---
 
<a id="portugues"></a>
 
## Português (Brasil)
 
Utilitário para remapear os botões dedicados do controle do Fire TV para abrir aplicativos escolhidos pelo usuário.
 
**Conteúdo:** [Funcionalidades](#pt-features) · [Mapeamento dos botões](#pt-mappings) · [Como funciona](#pt-how) · [Requisitos](#pt-requirements) · [Instalação](#pt-install) · [Personalização](#pt-custom) · [Estado e diagnóstico](#pt-status) · [Limitações](#pt-limits) · [Licença](#pt-license)
 
<a id="pt-features"></a>
 
### Funcionalidades
 
- **Totalmente personalizável:** altere o aplicativo aberto por cada botão dedicado, ou consulte os códigos de evento do controle para configurar outros botões.
- **Autopreservação:** um watchdog integrado permite que o script funcione continuamente, sem precisar de outro método de monitoramento.
- **Clique simples e duplo:** cada botão pode abrir um aplicativo com um clique e outro com dois cliques, chegando a até **10** aplicativos no mesmo controle.
 
<a id="pt-mappings"></a>
 
### Mapeamento padrão dos botões
 
| Botão | Clique simples | Clique duplo |
|---|---|---|
| Prime Video | YouTube (`com.google.android.youtube.tv`) | Silk Browser (`com.amazon.cloud9`) |
| Netflix | Kodi (`org.xbmc.kodi`) | Amazon Photos (`com.amazon.bueller.photos`) |
| Disney+ | VLC (`org.videolan.vlc`) | Spotify (`com.spotify.tv.android`) |
| Hulu | Downloader (`com.esaba.downloader`) | Configurações do Fire TV (`android.settings.SETTINGS`) |
| TV | Aplicativos recentes | Venezia (Amazon Appstore) |
 
Todos os mapeamentos podem ser alterados editando o script ou usando o app para Android.
 
<a id="pt-how"></a>
 
### Como funciona
 
O `firetv-remapper.sh` roda no Fire TV e escuta os eventos do controle remoto. Quando detecta o pressionamento de um botão configurado, fecha o aplicativo original e abre o aplicativo associado àquele botão. O ADB é usado para transferir o script, iniciar o serviço e consultar o estado e o log.
 
<a id="pt-requirements"></a>
 
### Requisitos
 
- ADB / Android Platform Tools instalados e disponíveis no PATH.
- Depuração ADB ativada no Fire TV e autorização concedida ao computador.
- Fire TV e computador na mesma rede quando a conexão for por Wi-Fi.
- Bash para o `run.sh`. No Windows, use WSL ou Git Bash.
 
Verifique a conexão ADB com:
 
```sh
adb connect FIRETV_IP:5555
adb devices
```
 
O dispositivo deve aparecer com o status `device`. Se aparecer como `unauthorized`, aprove o pedido de depuração no Fire TV.
 
O endereço IP pode mudar. Ele fica em **Configurações > Minha Fire TV > Sobre > Rede**. Uma reserva DHCP no roteador ajuda a manter o endereço fixo.
 
> Em todos os comandos abaixo, troque `FIRETV_IP` pelo endereço IP do seu Fire TV.
 
<a id="pt-install"></a>
 
### Instalação
 
Funciona no Windows, Linux, WSL ou Termux no Android. Escolha uma das opções abaixo.
 
#### Opção 1: App Android (mais fácil)
 
Este app permite instalar e gerenciar o script Remapper de forma simples:
 
https://github.com/kevinmadson026/firetv-remapper-app
 
#### Opção 2: Manual
 
1. Baixe o arquivo `firetv-remapper.sh` deste projeto.
2. Conecte-se ao seu Fire TV:
 
   ```sh
   adb connect FIRETV_IP:5555
   ```
 
3. Envie o script para o dispositivo:
 
   ```sh
   adb -s FIRETV_IP:5555 push firetv-remapper.sh /sdcard/
   ```
 
4. Execute o script:
 
   ```sh
   adb -s FIRETV_IP:5555 shell "nohup sh /sdcard/firetv-remapper.sh > /sdcard/firetv-remapper.log 2>&1 &"
   ```
 
O script agora está rodando com as configurações padrão. Para alterá-las, veja [Personalização](#pt-custom).
 
#### Opção 3: Launcher (`run.sh`)
 
1. Abra o `run.sh` em um editor de texto e altere a variável `IP` no começo do arquivo, mantendo `:5555`:
 
   ```bash
   IP="192.168.1.20:5555"
   ```
 
2. Deixe `run.sh` e `firetv-remapper.sh` na mesma pasta.
3. Execute no terminal:
 
   ```sh
   chmod +x run.sh   # necessário apenas na primeira vez no Linux/macOS
   ./run.sh
   ```
 
O launcher conecta ao dispositivo, envia o script para `/sdcard/firetv-remapper.sh`, encerra processos antigos de `firetv-remapper.sh` e `getevent`, e inicia uma instância em segundo plano. O processo remoto continua rodando depois que você fecha o terminal.
 
Neste modo simples via ADB, não há watchdog no computador; consulte o log no Fire TV quando precisar verificar o funcionamento. Para monitoramento contínuo, o `run.bat` no Windows ou o `run_linux.sh` no Linux permanece aberto no computador e pode reiniciar o serviço remoto se necessário.
 
#### Opção 4: Busca automática (`run_autofind.sh`)
 
Esta versão procura o seu Fire TV na rede, então não é preciso alterar o IP. Instale os pacotes `nc` e `subnet` antes de executá-la.
 
#### Opcional: Watchdog via ADB (`watchdog_adb.sh`)
 
Para Linux, Termux ou WSL. Ele tenta encontrar Fire TVs na sub-rede configurada e reinicia o remapper via ADB caso pare de funcionar.
 
Antes de usar, revise as variáveis `SUBNET` e `PORT` no topo do arquivo. Para endereços `192.168.1.x`, defina `SUBNET="192.168.1"`. Este modo precisa de `adb`, `nc` e acesso à rede.
 
#### Como parar o serviço
 
```sh
adb -s FIRETV_IP:5555 shell 'pkill -9 -f firetv-remapper.sh; pkill -9 -f getevent'
```
 
<a id="pt-custom"></a>
 
### Personalização
 
#### Aplicativos
 
No `firetv-remapper.sh`, altere os pacotes dos aplicativos associados aos botões:
 
```sh
APP01_PACKAGE="com.google.android.youtube.tv" # Prime Video
APP02_PACKAGE="org.xbmc.kodi"                 # Netflix
APP03_PACKAGE="org.videolan.vlc"              # Disney+
APP04_PACKAGE="com.esaba.downloader"          # Hulu
```
 
#### Clique duplo
 
O valor `cs_double` define a janela de tempo para detectar o segundo clique. Ele é medido em centésimos de segundo (`cs_double=100` equivale a 1 segundo).
 
Para desativar o clique duplo em um botão, deixe a variável dele vazia:
 
```sh
APP0X_PACKAGE_DOUBLE=""
LIVETV_DOUBLE=""
```
 
#### Eventos do controle
 
Mapeamentos padrão de eventos:
 
```sh
TARGET_EVENT_PRIMEVIDEO="02e9"
TARGET_EVENT_NETFLIX="02e8"
TARGET_EVENT_DISNEY="02ea"
TARGET_EVENT_HULU="02eb"
```
 
Para descobrir os eventos do controle, execute este comando e pressione os botões:
 
```sh
adb -s FIRETV_IP:5555 shell getevent
```
 
#### Nomes dos pacotes
 
Liste os pacotes instalados:
 
```sh
adb -s FIRETV_IP:5555 shell pm list packages
```
 
Descubra o pacote do aplicativo que está na tela:
 
```sh
adb -s FIRETV_IP:5555 shell "dumpsys window windows | grep -E 'mCurrentFocus|mFocusedApp'"
```
 
<a id="pt-status"></a>
 
### Estado e diagnóstico
 
O serviço grava o estado e o log no Fire TV:
 
```sh
adb -s FIRETV_IP:5555 shell cat /sdcard/firetv-remapper.state
adb -s FIRETV_IP:5555 shell tail -f /sdcard/firetv-remapper.log
```
 
Entre os estados normais estão `MONITORING` e `SLEEPING`. O serviço pausa a captura de eventos quando o Fire TV está em repouso e retoma quando ele acorda.
 
Para conferir os processos `getevent`:
 
```sh
adb -s FIRETV_IP:5555 shell "ps | grep '[g]etevent'"
```
 
Se o Fire TV não for encontrado, confira o IP configurado no launcher, a autorização ADB e a rede Wi-Fi.
 
O arquivo `.gitattributes` preserva os finais de linha LF nos scripts shell. No Windows, o `run.bat` normaliza os finais de linha do arquivo enviado.
 
<a id="pt-limits"></a>
 
### Limitações
 
**Clique duplo após ociosidade:** depois de cerca de 30–40 minutos sem uso, o primeiro clique se perde enquanto o controle reconecta, então apenas o clique simples funciona nesse momento.
 
**Como contornar:** pressione qualquer outro botão antes de dar o clique duplo.
 
<a id="pt-license"></a>
 
### Licença
 
Este projeto está licenciado sob a Licença MIT. Veja o arquivo [LICENSE](LICENSE) para mais detalhes.
 
