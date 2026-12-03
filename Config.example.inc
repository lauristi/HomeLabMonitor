; Copie este arquivo para "Config.inc" (na mesma pasta) e preencha com os dados do seu ambiente.
; O arquivo Config.inc esta no .gitignore: seu IP real e sua senha do Pi-hole nao vao para o Git.

[Variables]
; Endereco IP ou hostname do servidor homelab
Host=192.168.0.10
GlancesPort=61208
AptPort=8099

; Pi-hole API v6 (inclua a porta se nao for a 80, sem /admin)
PiholeUrl=http://192.168.0.10:8081
; Senha de aplicativo: Pi-hole > Settings > Web Interface/API > modo Expert > Configure app password
PiholePassword=SUA_SENHA_DE_APLICATIVO
; Tempo (em segundos) que o bloqueio fica pausado ao clicar. 0 = ate reativar manualmente.
PiholeDisableSeconds=0

; Rotulo exibido na linha de GPU e nome do sensor termico da CPU do servidor (Glances /sensors)
GpuLabel=GPU NVIDIA
TempSensor=Package id 0

; Pontos de montagem e rotulos dos 4 discos monitorados no Glances (/api/4/fs)
Disk1Label=Sistema (/)
Disk1Mount=/rootfs
Disk2Label=docker-data
Disk2Mount=/mnt/docker-data
Disk3Label=xs1000
Disk3Mount=/mnt/xs1000
Disk4Label=xs2000
Disk4Mount=/mnt/xs2000
