# HomeLab Monitor (Rainmeter)

> **Créditos de desenvolvimento:** Projeto idealizado e conduzido pelo autor, inicialmente desenvolvido com o auxílio do **Claude** e posteriormente revisado, otimizado e refinado com **Gemini** e **Antigravity**.

Widget leve para desktop Windows (Rainmeter) que centraliza o monitoramento de um servidor homelab Linux, métricas da máquina local e telemetria de jogos — **sem depender de suítes de monitoramento de terceiros** e com **foco em baixo consumo de CPU, rede e energia**.

---

## Visual do Widget

<table>
  <thead>
    <tr>
      <th width="33%" align="center">Modo Game Ativo</th>
      <th width="33%" align="center">Standby / Pi-hole Pausado</th>
      <th width="33%" align="center">Modo Compacto</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td width="33%" align="center" valign="top"><img src="docs/preview-game-active.png" width="240" alt="HomeLab Monitor com modo Game ativo" /></td>
      <td width="33%" align="center" valign="top"><img src="docs/preview-standby.png" width="240" alt="HomeLab Monitor com GPU em Standby e Pi-hole pausado" /></td>
      <td width="33%" align="center" valign="top"><img src="docs/preview-compact.png" width="240" alt="HomeLab Monitor em modo compacto" /></td>
    </tr>
  </tbody>
</table>

---

## O Problema

No uso diário de um desktop/notebook Windows em conjunto com um servidor homelab, tarefas simples exigiam alternar entre várias abas e utilitários:

1. Abrir dashboards web para acompanhar CPU, RAM, temperatura, discos e atualizações `apt` do servidor.
2. Acessar a interface administrativa do Pi-hole sempre que era necessário pausar/reativar o bloqueio DNS temporariamente.
3. Instalar softwares residentes pesados (HWiNFO, LibreHardwareMonitor, apps de fabricante) apenas para ver temperatura de GPU ou bateria do controle Xbox.
4. Lidar com soluções de monitoramento que consultam a GPU dedicada a cada poucos segundos — impedindo notebooks **NVIDIA Optimus** de manter a dGPU em suspensão profunda (`D3cold`).

---

## A Solução

Uma skin única do **Rainmeter** dividida em 3 áreas recolhíveis com estado persistido (`Homelab`, `Desktop` e `Game`), apoiada apenas em recursos nativos do Rainmeter (`WebParser`, `RunCommand`, `ActionTimer`, `Registry`, `Lua`) e do Windows (`PowerShell`, `XInput`, `Windows.Gaming.Input` e `nvidia-smi` do próprio driver NVIDIA).

### Decisões Técnicas (`Problema -> Solução`)

| Problema Técnico | Solução Implementada |
| :--- | :--- |
| **Acordar dGPU NVIDIA Optimus fora de jogos (`D3cold`)** | `mGpuTick` inicia desabilitado (`Disabled=1`) e exibe `Standby`. Só executa `nvidia-smi.exe` (diretamente, sem `cmd.exe`) enquanto um controle Xbox está conectado — gerenciado automaticamente por [xbox.lua](lua/xbox.lua), que também destaca o título `Game` em verde (`#CorGameAtivo#`). |
| **Detecção lenta e custo de polling do controle Xbox** | [XboxStatus.ps1](scripts/XboxStatus.ps1) roda em modo `-Watch` escutando eventos nativos WinRT (`GamepadAdded` / `GamepadRemoved`) via ponte IL estática em memória (`Reflection.Emit`, 4 instruções — sem `Add-Type` nem `csc.exe`). Resposta em **< 1 s** ao ligar/desligar o controle, **~0% CPU** em repouso (sem abrir processos repetidamente) e verificação periódica de bateria a cada 30 s durante o jogo. |
| **XInput reporta bateria `0` com Play & Charge Kit** | Combinação de `XInput` (conexão) com `Windows.Gaming.Input` (capacidade real em mWh e status de carga): quando o WGI retorna percentual válido, [xbox.lua](lua/xbox.lua) exibe o nível **imediatamente** (0 s de espera), mantendo `XbSettle` apenas como fallback para XInput legado. |
| **Múltiplas chamadas HTTP redundantes ao Glances** | `/api/4/mem` alimenta texto em GiB e barra percentual em uma única requisição ([mem.lua](lua/mem.lua)); `/api/4/fs` é baixado 1 única vez a cada 10 min e distribuído para os 4 volumes por [fs.lua](lua/fs.lua), que faz parse isolado por objeto JSON (`%b{}`) e suporta corretamente volumes com `< 1 GiB` livre. |
| **Dados quase estáticos consultados continuamente** | SO do Windows (`Registry` + `winver.lua`), RAM total do Windows, SO do servidor (`/api/4/system`) e estado inicial das seções são lidos **uma única vez** (`UpdateDivider=-1` / `UpdateRate=-1`). Uptime (15 min), discos (10 min) e `apt` (1 h) usam intervalos longos + botão **Refresh** manual não-bloqueante (`ActionTimer`). |
| **Duplo clique, latência e vazamento de sessão no Pi-hole v6** | [PiholeControl.ps1](scripts/PiholeControl.ps1) autentica em `/api/auth`, alterna `/api/dns/blocking`, atualiza o widget imediatamente a partir da resposta do `POST` e executa `DELETE /api/auth` no bloco `finally`. Concorrência bloqueada na UI (`PiShield`) e no SO (`System.Threading.Mutex` com liberação garantida em `finally`). |
| **Fuso horário ao calcular idade do `apt update`** | [apt.lua](lua/apt.lua) converte a data HTTP GMT para epoch UTC usando o algoritmo civil de Howard Hinnant, evitando distorções de fuso horário local. |
| **Segredos no Git e reimplantação pós-formatação** | Toda configuração pessoal (IP, portas, senha do Pi-hole, rótulo da GPU, discos) fica centralizada em um único `Config.inc` (ignorado pelo `.gitignore`), lido tanto pelo Rainmeter quanto por [PiholeControl.ps1](scripts/PiholeControl.ps1) — sem expor a senha na linha de comando. |

---

## Estrutura do Projeto

```text
HomeLabMonitor/
├── HomelabMonitor.ini      # Skin principal (constantes, estilos, medidas e layout)
├── Config.example.inc      # Modelo versionado de configuracao pessoal
├── Config.inc              # Configuracao local (ignorado pelo Git)
├── Estado.inc              # Estado expandido/recolhido das 3 secoes
├── .gitignore
├── docs/                   # Capturas de tela usadas neste README
├── images/                 # Icones monocromaticos (tingidos via ImageTint)
├── lua/                    # Scripts de parsing, estado e controle dinamico
│   ├── apt.lua
│   ├── fs.lua
│   ├── gpu.lua
│   ├── mem.lua
│   ├── os.lua
│   ├── uptime.lua
│   ├── winver.lua
│   └── xbox.lua
└── scripts/                # Integracoes nativas Windows/PowerShell
    ├── Install.ps1         # Instalacao/atualizacao pos-formatacao
    ├── PiholeControl.ps1   # Controle da API v6 do Pi-hole
    └── XboxStatus.ps1      # Watcher WinRT/XInput (aceita -Watch e -Probe)
```

---

## Pré-requisitos

- **Windows 10/11** com **Rainmeter** instalado (sem plugins externos; usa apenas os plugins embutidos `WebParser`, `RunCommand` e `ActionTimer`).
- **Driver NVIDIA** (fornece `nvidia-smi.exe` no `PATH`, opcional se não usar GPU NVIDIA).
- **No servidor homelab:**
  - **Glances** com API v4 ativa (porta padrão `61208`) e `/etc/os-release` montado no container para exibir a distro do host.
  - **Pi-hole v6** com *App Password* configurada em `Settings > Web Interface/API > Expert > Configure app password`.
  - Container/serviço `apt-status` expondo `/notifier/updates-available` e `/periodic/` (porta padrão `8099`).

---

## Reimplantação Rápida (Pós-Formatação)

1. Instale o **Rainmeter**.
2. Clone este repositório e execute o instalador:
   ```powershell
   powershell -ExecutionPolicy Bypass -File ".\scripts\Install.ps1"
   ```
3. Edite o arquivo `Config.inc` criado em `%USERPROFILE%\Documents\Rainmeter\Skins\HomelabMonitor\Config.inc` (ou restaure seu backup de `Config.inc`) preenchendo `Host`, `PiholeUrl` e `PiholePassword`.
4. No Rainmeter, carregue `HomelabMonitor\HomelabMonitor.ini`.

> **Dica de diagnóstico do controle Xbox:** execute manualmente no terminal com o controle conectado:
> ```powershell
> powershell -ExecutionPolicy Bypass -File ".\scripts\XboxStatus.ps1" -Probe
> ```
