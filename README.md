# Fire TV Remote Button Remapper

A utility for remapping the dedicated buttons on a Fire TV remote to launch apps of your choice.

<img width="224" height="365" alt="Fire TV remote" src="https://github.com/user-attachments/assets/377983f0-aa08-4f6e-b8de-720c8664aa5a" />

## Features

- **Fully customizable:** Change the app launched by each dedicated button, or inspect remote-control event codes and configure additional buttons.

- **Auto-Preservation:** This script is capable of running continuously because it has a built-in watchdog that eliminates the need for other monitoring methods.
  
- **Default button mappings:**

  Prime Video opens YouTube (`com.google.android.youtube.tv`);
  
  Netflix opens Kodi
( `org.xbmc.kodi`);

  Disney+ opens VLC
(`org.videolan.vlc`);

  Hulu opens Downloader (`com.esaba.downloader`);
  
  and the TV button opens Recent Apps.

- **Double click** - Double-clicking the same button opens a different app than a single click; now it is possible to open up to **10** apps using the same remote control!

Change the `cs_double` value in milliseconds to increase or decrease second click detection window (100ms equals 1 second, so it should be: `cs_double = 100`)

Leave the variable empty to disable double press on the desired button:

```
APP0X_PACKAGE_DOUBLE=""
LIVETV_DOUBLE=""
```

## How It Works

`firetv-remapper.sh` runs on the Fire TV and listens for remote-control events. When it detects a configured button press, it closes the original app and launches the app mapped to that button. ADB is used to transfer the script, start the service, and inspect its state and log.

## Requirements

- ADB/Android Platform Tools installed and available on your PATH.
- ADB debugging enabled on the Fire TV, with authorization granted to the computer.
- The Fire TV and computer on the same network when connecting over Wi-Fi.
- Bash for `run.sh`. On Windows, use WSL or Git Bash;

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

## Android App - easy install

I made this Android app that allows you to install and manage the Remapper script in a simple way:

https://github.com/kevinmadson026/firetv-remapper-app

## Simple ADB launch (`run.sh`)

1. Open `run.sh` in a text editor and change the `IP` variable near the top:

   ```bash
   IP="192.168.1.20:5555"
   ```

   Use the Fire TV's current IP address and keep `:5555`.

2. Place `run.sh` and `firetv-remapper.sh` in the same folder.
3. Run it from a terminal:

   ```sh
   chmod +x run.sh   # needed only the first time on Linux/macOS
   ./run.sh
   ```

The launcher connects to the device, uploads `firetv-remapper.sh` to `/sdcard/firetv-remapper.sh`, stops old `firetv-remapper.sh` and `getevent` processes, and starts one instance in the background. after startup, the remote process continues without keeping the terminal open. To follow the log:


```sh
adb -s 192.168.1.20:5555 shell tail -f /sdcard/firetv-remapper.log
```

Replace the example IP with the address configured in the script. To stop the service manually:

```sh
adb -s 192.168.1.20:5555 shell 'pkill -9 -f firetv-remapper.sh; pkill -9 -f getevent'
```

If you prefer, you can use the `run_autofind.sh` script, which eliminates the need to change the IP address since it automatically searches for your Fire TV on the network; however, you must install the `nc` and `subnet` packages before running it.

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

## Script Limitations

- **Double click failure** -  FireTV does not recognize the first click after a long idle time (about 30-40 minutes), only single click works after this períod. 

This happens because the click ends up being lost while remote control is reconnecting.

To avoid this: click any other button before double-clicking to open an app after 30-40 minutes idle time.

---

# Fire TV Remote Button Remapper (Português — Brasil)

Utilitário para remapear os botões dedicados do controle do Fire TV para abrir aplicativos escolhidos pelo usuário.

## Funcionalidades

- **Totalmente personalizável:** Altere o aplicativo aberto por cada botão dedicado ou consulte os códigos de evento do controle para configurar outros botões.

- **Autopreservação:** Este script é capaz de funcionar continuamente, pois possui um watchdog integrado que elimina a necessidade de outros métodos de monitoramento.

- **Mapeamentos padrão:**

- Prime Video abre o YouTube (`com.google.android.youtube.tv`);
-  Netflix abre o Kodi
( `org.xbmc.kodi`);
-  Disney+ abre o VLC
(`org.videolan.vlc`);
-  Hulu abre o Downloader (`com.esaba.downloader`);
-  e o botão TV abre os "Aplicativos recentes".

- **Clique duplo** - Clicar duas vezes no mesmo botão abre um aplicativo diferente do que um clique único; agora é possível abrir até **10** apps usando o mesmo controle remoto! 

Altere o valor 'cs_double' em milissegundos para aumentar ou diminuir a janela de detecção de segundos cliques (100ms equivalem a 1 segundo, então deve ser: 'cs_double = 100')

Deixe a variável vazia para desativar o duplo toque no botão desejado:

```
APP0X_PACKAGE_DOUBLE=""
LIVETV_DOUBLE=""
```

## Como funciona

O `firetv-remapper.sh` roda no Fire TV e escuta os eventos do controle remoto. Quando detecta o pressionamento de um botão configurado, fecha o aplicativo original e abre o aplicativo associado àquele botão. O ADB é usado para transferir o script, iniciar o serviço e consultar o estado e o log.

Para monitoramento contínuo de saúde, o `run.bat` no Windows ou `run_linux.sh` no Linux permanece aberto no computador e pode reiniciar o serviço remoto se necessário. No modo simples ADB, o `run.sh` inicia o serviço em segundo plano sem watchdog no computador; consulte o log no Fire TV quando precisar verificar o funcionamento.

## Requisitos

- ADB/Android Platform Tools instalados e disponíveis no PATH.
- Depuração ADB ativada no Fire TV e autorização concedida para o computador.
- Fire TV e computador na mesma rede quando a conexão for por Wi-Fi.
- Para `run.sh`, Bash. No Windows, use WSL ou Git Bash.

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

# Android App - Instalação fácil 

Criei esse app para Android que permite instalar e gerenciar o script Remapper de forma simples:

https://github.com/kevinmadson026/firetv-remapper-app

## Execução simples com ADB (`run.sh`)

1. Abra `run.sh` em um editor de texto e altere a variável `IP` logo no começo do arquivo:

   ```bash
   IP="192.168.1.20:5555"
   ```

   Use o IP atual do Fire TV, mantendo `:5555`.

2. Deixe `run.sh` e `firetv-remapper.sh` na mesma pasta.
3. Execute no terminal:

   ```sh
   chmod +x run.sh   # necessário apenas na primeira vez no Linux/macOS
   ./run.sh
   ```

O launcher conecta ao dispositivo, envia `firetv-remapper.sh` para `/sdcard/firetv-remapper.sh`, encerra processos antigos de `firetv-remapper.sh` e `getevent`, e inicia uma instância em segundo plano. depois de iniciado, o processo remoto continua sem ser necessário deixar o terminal aberto. Para acompanhar o log:

```sh
adb -s 192.168.1.20:5555 shell tail -f /sdcard/firetv-remapper.log
```

Troque o IP do exemplo pelo endereço configurado no script. Para parar manualmente:

```sh
adb -s 192.168.1.20:5555 shell 'pkill -9 -f firetv-remapper.sh; pkill -9 -f getevent'
```

se preferir pode usar a versão run_autofind.sh que dispensa mudar o ip uma vez que ele procura automaticamente pelo seu firetv na rede, mas é necessário instalar nc e subnet package antes de rodar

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

## Limitações do script

- o duplo clique não reconhece no primeiro clique após um longo tempo ocioso (cerca de 30-40 minutos), apenas clique simples funciona após ociosidade.

Isso ocorre devido ao clique acabar se perdendo durante a reconexao do controle. 

Para evitar isso: clique em qualquer outro botão antes de clicar duas vezes para abrir um aplicativo.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
