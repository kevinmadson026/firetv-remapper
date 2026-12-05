# Fire TV Remote Button Remapper

A utility for remapping the dedicated buttons on a Fire TV remote to launch apps of your choice.

<img width="224" height="365" alt="Fire TV remote" src="https://github.com/user-attachments/assets/377983f0-aa08-4f6e-b8de-720c8664aa5a" />

## Features

- **Fully customizable:** Change the app launched by each dedicated button, or inspect remote-control event codes and configure additional buttons.
- **Sleep-aware monitoring:** Event capture pauses while the Fire TV is asleep and resumes after it wakes.
- **Auto-Preservation:** This script is capable of running continuously because it has a built-in watchdog that eliminates the need for other monitoring methods.
  
- **Default button mappings:**
  Prime Video opens YouTube (`com.google.android.youtube.tv`);
  Netflix opens Kodi
( `org.xbmc.kodi`);
  Disney+ opens VLC
(`org.videolan.vlc`);
  Hulu opens Downloader (`com.esaba.downloader`);
  and the TV button opens Recent Apps.
  
- **(Optional/deprecated) keep-alive monitoring:** The Windows or Linux computer-side watchdog can monitor the service over ADB and restart it if it stops responding. The simple `run_adb.sh` mode does not keep a watchdog running on the computer.

## How It Works

`firetv-remapper.sh` runs on the Fire TV and listens for remote-control events. When it detects a configured button press, it closes the original app and launches the app mapped to that button. ADB is used to transfer the script, start the service, and inspect its state and log.

For continuous health monitoring, `run.bat` on Windows or `run_linux.sh` on Linux stays running on the computer and can restart the remote service if needed. In the simple ADB mode, `run_adb.sh` starts the service in the background without a computer-side watchdog; follow the log on the Fire TV when you need to inspect it.

## Requirements

- ADB/Android Platform Tools installed and available on your PATH.
- ADB debugging enabled on the Fire TV, with authorization granted to the computer.
- The Fire TV and computer on the same network when connecting over Wi-Fi.
- Bash for `run_adb.sh`. On Windows, use WSL or Git Bash; for the Windows watchdog with separate windows, use `run.bat`.

Check the ADB connection with:

```sh
adb connect FIRE_TV_IP:5555
adb devices
```

The device should appear with the status `device`. If it appears as `unauthorized`, approve the debugging request on the Fire TV. The IP address may change; find it under **Settings > My Fire TV > About > Network**. A DHCP reservation on your router can help keep the address fixed.

## How to run it ( Windows / Linux / WSL or Termux on Android )

- **The simplest, manual way to run this script:**

Download `firetv_remapper.sh` from this project

Connect to your Fire TV using ADB:

remember to replace FIRETV_IP with the IP address of your Fire TV

```adb connect FIRETV_IP:5555```

Push the script to it:

```adb -s FIRETV_IP:5555 push firetv-remapper.sh /sdcard/```

and now run the script:

```adb -s FIRETV_IP:5555 shell “nohup sh /sdcard/firetv-remapper.sh > /sdcard/firetv-remapper.log 2>&1 &”```

That’s it—the script is now running with the default settings. If you want to customize it, see the `Customization` section below for instructions.

or see how to run using other methods:

| File | Runs on | What it does |
|---|---|---|
| `run.bat` | Windows computer | Computer-side watchdog. Uploads the script to the Fire TV, starts/restarts the service, and opens a second window to follow the remote log. Keep both windows open. |
| `run_linux.sh` | Linux computer | Computer-side watchdog. Monitors/restarts the remote service and displays status messages in the terminal. Requires `firetv-remapper.sh` to already be in `/sdcard/` on the Fire TV; this launcher does not upload it. |
| `run_adb.sh` | Linux, macOS, WSL, or Termux with Bash and ADB | Simple launch, with no computer-side watchdog. Uploads the script, stops old instances, and starts the remote service in the background. The remapper itself writes the log on the Fire TV. |
| `run_adb_autofind.sh` | Linux, macOS, WSL, or Termux with Bash and ADB | Launcher with Firetv Search on network, the same as the launcher above but search your firetv automatically.|
| `watchdog_adb.sh` | Termux on the Fire TV (or an environment with ADB) | Network-discovery watchdog that searches for Fire TVs and restarts the remapper. It is **not** the computer-side watchdog. Configure the subnet before use. |
| `firetv-remapper.sh` | Fire TV | Main service that reads remote-control events and opens the configured apps. This is the file uploaded or started by the launchers. |


## Simple ADB launch (`run_adb.sh`)

1. Open `run_adb.sh` in a text editor and change the `IP` variable near the top:

   ```bash
   IP="192.168.1.20:5555"
   ```

   Use the Fire TV's current IP address and keep `:5555`.

2. Place `run_adb.sh` and `firetv-remapper.sh` in the same folder.
3. Run it from a terminal:

   ```sh
   chmod +x run_adb.sh   # needed only the first time on Linux/macOS
   ./run_adb.sh
   ```

The launcher connects to the device, uploads `firetv-remapper.sh` to `/sdcard/firetv-remapper.sh`, stops old `firetv-remapper.sh` and `getevent` processes, and starts one instance in the background. It does not run a watchdog on the computer: after startup, the remote process continues without keeping the terminal open. To follow the log:


```sh
adb -s 192.168.1.20:5555 shell tail -f /sdcard/firetv-remapper.log
```

Replace the example IP with the address configured in the script. To stop the service manually:

```sh
adb -s 192.168.1.20:5555 shell 'pkill -9 -f firetv-remapper.sh; pkill -9 -f getevent'
```

If you prefer, you can use the `run_adb_autofind.sh` script, which eliminates the need to change the IP address since it automatically searches for your Fire TV on the network; however, you must install the `nc` and `subnet` packages before running it.

## Watchdogs ( optional/deprecated )

Watchdogs are scripts that constantly monitor to ensure everything works correctly at all times. I eliminated the need for them in the latest version, but I left them in the project in case anyone wants them. Here's how to use them:

### Windows Computer

Edit `IP_ADDRESS` near the top of `run.bat` to use the current IP, in the format `192.168.1.20:5555`, then run `run.bat`. It uploads the local script, prepares the log file, starts the service, and performs health checks. The launcher opens two windows: the main watchdog and the log helper (`log_watchdog.bat`). Keep both open while you want the computer-side watchdog to monitor and recover the service.

### Linux

Edit `IP_ADDRESS` near the top of `run_linux.sh`, for example:

```bash
IP_ADDRESS="192.168.1.20:5555"
```

Before the first run, upload the main script once (or use `run_adb.sh` to upload it and start the service):

```sh
adb connect 192.168.1.20:5555
adb -s 192.168.1.20:5555 push firetv-remapper.sh /sdcard/
```

Then run `./run_linux.sh` and keep the terminal open. This Linux script monitors the service and restarts it when needed, but does not automatically upload an updated local copy of the script.

## Simple Watchdog using ADB (`watchdog_adb.sh`) - Linux/Termux/WSL

It attempts to find Fire TVs on the configured subnet and restart the remapper over ADB if stop working.

To use it, review the `SUBNET` and `PORT` variables at the top of the file. For example, for addresses in `192.168.1.x`, set `SUBNET="192.168.1"`. This mode requires `adb`, `nc`, and network access; discovery scans addresses in the configured subnet.

## Customization

In `firetv-remapper.sh`, change the app packages associated with the buttons:

```sh
APP01_PACKAGE="com.google.android.youtube.tv" # Prime Video
APP02_PACKAGE="org.xbmc.kodi"                 # Netflix
APP03_PACKAGE="org.videolan.vlc"              # Disney+
APP04_PACKAGE="com.esaba.downloader"           # Hulu
```

Default event mappings:

```sh
TARGET_EVENT_PRIMEVIDEO="02e9"
TARGET_EVENT_NETFLIX="02e8"
TARGET_EVENT_DISNEY="02ea"
TARGET_EVENT_HULU="02eb"
```

To identify remote-control events, run `adb -s FIRE_TV_IP:5555 shell getevent` and press the buttons. 

App package names can be listed, for example, with `adb -s FIRE_TV_IP:5555 shell pm list packages`.

If you want to know the package name of an app that is currently running:

```sh
adb connect FIRETV_IP:5555`
adb -s FIRETV_IP:5555 shell dumpsys window windows | grep -E “mCurrentFocus|mFocusedApp”
```

## Status and troubleshooting

The service writes its log and status to the Fire TV. Check the current state with:

```sh
adb -s FIRE_TV_IP:5555 shell cat /sdcard/firetv-remapper.state
adb -s FIRE_TV_IP:5555 shell tail -f /sdcard/firetv-remapper.log
```

Normal states include `MONITORING` and `SLEEPING`. The service pauses event capture while the Fire TV is asleep and resumes after it wakes. To check for `getevent` processes:

```sh
adb -s FIRE_TV_IP:5555 shell "ps | grep '[g]etevent'"
```

The `.gitattributes` file preserves LF line endings for shell scripts. If the Fire TV cannot be reached, check the IP configured in the launcher, ADB authorization, and the Wi-Fi connection. On Windows, `run.bat` normalizes the line endings of the uploaded file.

---

# Fire TV Remote Button Remapper (Português — Brasil)

Utilitário para remapear os botões dedicados do controle do Fire TV para abrir aplicativos escolhidos pelo usuário.

## Funcionalidades

- **Totalmente personalizável:** Altere o aplicativo aberto por cada botão dedicado ou consulte os códigos de evento do controle para configurar outros botões.
- **Monitoramento ciente do modo de repouso:** A captura de eventos é pausada enquanto o Fire TV está em repouso e retomada quando ele desperta.
- **Autopreservação:** Este script é capaz de funcionar continuamente, pois possui um watchdog integrado que elimina a necessidade de outros métodos de monitoramento.
- **Mapeamentos padrão:**

- Prime Video abre o YouTube (`com.google.android.youtube.tv`);
-  Netflix abre o Kodi
( `org.xbmc.kodi`);
-  Disney+ abre o VLC
(`org.videolan.vlc`);
-  Hulu abre o Downloader (`com.esaba.downloader`);
-  e o botão TV abre os "Aplicativos recentes".

- **Monitoramento keep-alive opcional:** O watchdog do computador, no Windows ou Linux, pode monitorar o serviço por ADB e reiniciá-lo se parar de responder. O modo simples `run_adb.sh` não mantém um watchdog rodando no computador.

## Como funciona

O `firetv-remapper.sh` roda no Fire TV e escuta os eventos do controle remoto. Quando detecta o pressionamento de um botão configurado, fecha o aplicativo original e abre o aplicativo associado àquele botão. O ADB é usado para transferir o script, iniciar o serviço e consultar o estado e o log.

Para monitoramento contínuo de saúde, o `run.bat` no Windows ou `run_linux.sh` no Linux permanece aberto no computador e pode reiniciar o serviço remoto se necessário. No modo simples ADB, o `run_adb.sh` inicia o serviço em segundo plano sem watchdog no computador; consulte o log no Fire TV quando precisar verificar o funcionamento.

## Requisitos

- ADB/Android Platform Tools instalados e disponíveis no PATH.
- Depuração ADB ativada no Fire TV e autorização concedida para o computador.
- Fire TV e computador na mesma rede quando a conexão for por Wi-Fi.
- Para `run_adb.sh`, Bash. No Windows, use WSL ou Git Bash; para o fluxo Windows com janelas e watchdog, use `run.bat`.

## Como executar ( Windows / Linux / WSL ou Termux no Android )

- **A forma mais simples e manual de executar este script:**

Descarregue o ficheiro `firetv_remapper.sh` deste projeto

Ligue-se ao seu Fire TV utilizando o ADB:

Obs: lembre-se de trocar FIRETV_IP pelo endereço ip do seu firetv

```adb connect FIRETV_IP:5555```

Envie o script para o dispositivo:

```adb -s FIRETV_IP:5555 push firetv-remapper.sh /sdcard/```

e, agora, execute o script:

```adb -s 192.168.1.20:5555 shell “nohup sh /sdcard/firetv-remapper.sh > /sdcard/firetv-remapper.log 2>&1 &”```

E pronto — o script está agora a ser executado com as definições predefinidas. Se quiser personalizá-lo, consulte a secção `Personalização` abaixo para obter instruções.

Ou veja como executá-lo utilizando outros métodos:

| Arquivo | Onde roda | O que faz |
|---|---|---|
| `run.bat` | Computador Windows | Watchdog do computador. Envia o script ao Fire TV, inicia/reinicia o serviço e abre uma segunda janela para acompanhar o log remoto. Deixe as janelas abertas. |
| `run_linux.sh` | Computador Linux | Watchdog do computador. Monitora/reinicia o serviço remoto e mostra mensagens de status no terminal. Requer que `firetv-remapper.sh` já esteja em `/sdcard/` no Fire TV; este launcher não envia o arquivo. |
| `run_adb.sh` | Linux, macOS, WSL ou Termux com Bash e ADB | Execução simples, sem watchdog no computador. Envia o script, encerra instâncias antigas e inicia o serviço remoto em segundo plano. O próprio remapper grava o log no Fire TV. |
| `run_adb_autofind.sh` | Linux, macOS, WSL ou Termux com Bash e ADB | Lançador com pesquisa na Fire TV na rede, igual ao lançador acima, mas que pesquisa automaticamente o seu Fire TV.|
| `watchdog_adb.sh` | Termux no Fire TV (ou ambiente com ADB) | Watchdog que procura Fire TVs na rede e reinicia o remapper. **Não é** o watchdog do computador. Configure a sub-rede antes de usar. |
| `firetv-remapper.sh` | Fire TV | Serviço principal que lê eventos do controle e abre os aplicativos configurados. É este arquivo que os launchers enviam ou iniciam. |

Verifique a conexão com:

```sh
adb connect IP_DO_FIRE_TV:5555
adb devices
```

O dispositivo deve aparecer como `device`. Se aparecer `unauthorized`, aceite a solicitação de depuração na tela do Fire TV. O IP pode mudar; consulte **Configurações > Meu Fire TV > Sobre > Rede**. Uma reserva DHCP no roteador ajuda a manter o mesmo endereço.

## Execução simples com ADB (`run_adb.sh`)

1. Abra `run_adb.sh` em um editor de texto e altere a variável `IP` logo no começo do arquivo:

   ```bash
   IP="192.168.1.20:5555"
   ```

   Use o IP atual do Fire TV, mantendo `:5555`.

2. Deixe `run_adb.sh` e `firetv-remapper.sh` na mesma pasta.
3. Execute no terminal:

   ```sh
   chmod +x run_adb.sh   # necessário apenas na primeira vez no Linux/macOS
   ./run_adb.sh
   ```

O launcher conecta ao dispositivo, envia `firetv-remapper.sh` para `/sdcard/firetv-remapper.sh`, encerra processos antigos de `firetv-remapper.sh` e `getevent`, e inicia uma instância em segundo plano. Ele não mantém um watchdog no computador: depois de iniciado, o processo remoto continua sem ser necessário deixar o terminal aberto. Para acompanhar o log:

```sh
adb -s 192.168.1.20:5555 shell tail -f /sdcard/firetv-remapper.log
```

Troque o IP do exemplo pelo endereço configurado no script. Para parar manualmente:

```sh
adb -s 192.168.1.20:5555 shell 'pkill -9 -f firetv-remapper.sh; pkill -9 -f getevent'
```

se preferir pode usar a versão run_adb_autofind.sh que dispensa mudar o ip uma vez que ele procura automaticamente pelo seu firetv na rede, mas é necessário instalar nc e subnet package antes de rodar

## Watchdogs ( Opcional e obsoleto)

watchdogs são scripts que monitoram constantemente para que tudo funcione corretamente o tempo todo, eu eliminei a necessidade deles na versão mais recente, mas deixei eles no projeto caso alguém queira, veja como usar:

### Windows

Edite `IP_ADDRESS` no início de `run.bat` para o IP atual, no formato `192.168.1.20:5555`, e execute `run.bat`. Ele envia o script local, prepara o arquivo de log, inicia o serviço e mantém verificações de saúde. O launcher abre duas janelas: a janela principal do watchdog e a janela auxiliar do log (`log_watchdog.bat`). Mantenha ambas abertas enquanto quiser que o watchdog do computador monitore e recupere o serviço.

### Linux

Edite `IP_ADDRESS` no início de `run_linux.sh`, por exemplo:

```bash
IP_ADDRESS="192.168.1.20:5555"
```

Antes da primeira execução, envie o script principal uma vez (ou use `run_adb.sh` para enviá-lo e iniciar o serviço):

```sh
adb connect 192.168.1.20:5555
adb -s 192.168.1.20:5555 push firetv-remapper.sh /sdcard/
```

Depois, execute `./run_linux.sh` e mantenha o terminal aberto. Esse script Linux monitora a saúde e reinicia o serviço quando necessário, mas não envia automaticamente uma versão atualizada do arquivo local.

## Watchdog simples usando ADB (`watchdog_adb.sh`) - Linux/Termux/WSL

Este watchdog tenta localizar Fire TVs na sub-rede configurada e reiniciar o remapper pelo Adb caso ele pare de funcionar.

Para usar, revise as variáveis `SUBNET` e `PORT` no início do arquivo. Por exemplo, para endereços `192.168.1.x`, use `SUBNET="192.168.1"`. Esse modo requer `adb`, `nc` e acesso à rede; a descoberta percorre os endereços da sub-rede configurada. 

## Personalização

Em `firetv-remapper.sh`, altere os pacotes dos aplicativos associados aos botões:

```sh
APP01_PACKAGE="com.google.android.youtube.tv" # Prime Video
APP02_PACKAGE="org.xbmc.kodi"                 # Netflix
APP03_PACKAGE="org.videolan.vlc"              # Disney+
APP04_PACKAGE="com.esaba.downloader"           # Hulu
```

Mapeamentos padrão de eventos:

```sh
TARGET_EVENT_PRIMEVIDEO="02e9"
TARGET_EVENT_NETFLIX="02e8"
TARGET_EVENT_DISNEY="02ea"
TARGET_EVENT_HULU="02eb"
```

Para descobrir eventos do controle, execute `adb -s IP_DO_FIRE_TV:5555 shell getevent` e pressione os botões. 

Os nomes dos pacotes podem ser consultados, por exemplo, com `adb -s IP_DO_FIRE_TV:5555 shell pm list packages`.

Se quiser saber o nome do pacote de uma aplicação que está a ser executada neste momento:

```sh
adb connect FIRETV_IP:5555`
adb -s FIRETV_IP:5555 shell dumpsys window windows | grep -E “mCurrentFocus|mFocusedApp”
```

## Estado e diagnóstico

O serviço grava log e estado no Fire TV. O estado pode ser consultado assim:

```sh
adb -s IP_DO_FIRE_TV:5555 shell cat /sdcard/firetv-remapper.state
adb -s IP_DO_FIRE_TV:5555 shell tail -f /sdcard/firetv-remapper.log
```

Entre os estados normais estão `MONITORING` e `SLEEPING`. O serviço pausa a captura de eventos quando o Fire TV está em repouso e retoma ao acordar. Para conferir processos `getevent`:

```sh
adb -s IP_DO_FIRE_TV:5555 shell "ps | grep '[g]etevent'"
```

O arquivo `.gitattributes` preserva finais de linha LF nos scripts shell. Se o Fire TV não for encontrado, confira o IP configurado no launcher, a autorização ADB e a rede Wi-Fi. No Windows, o `run.bat` normaliza finais de linha do arquivo enviado.
