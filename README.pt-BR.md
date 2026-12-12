# Pilot Bots para R1Delta — Fork de compatibilidade atualizado

**Compatibilidade:** cliente R1Delta **v5.1.1** · Titanfall 1 · Windows x64 · partidas privadas hospedadas pelo cliente

Este fork, mantido de forma independente, atualiza a compatibilidade do mod original Pilot Bots com a arquitetura mais recente do R1Delta e oferece um instalador atualizado. **lcvb1997 é o desenvolvedor original** dos bots e da IA; este fork não reivindica autoria desse trabalho. Consulte o [projeto original](https://github.com/lcvb1997/R1Delta-PilotBots-Mod) e o [README e changelog originais preservados](docs/upstream-pilotbots-2.1.7-README.md).

## Download e instalação

Baixe o pacote independente na página de [Releases deste fork](https://github.com/schnippshly-sudo/R1Delta-PilotBots-Mod/releases/latest). O pacote inclui o módulo nativo pré-compilado, scripts, recursos, instalador, reparo, desinstalador e avisos de licença. Não inclui arquivos do jogo e não exige compilação.

1. Extraia o ZIP da versão e feche o R1Delta.
2. Execute `Install-PilotBotsCompat.cmd`. O instalador procura as pastas comuns, confere a versão v5.1.1 e os hashes dos arquivos e faz backup da DLL original do R1Delta.
3. Abra o R1Delta. Se necessário, ative PilotBotsCompat na tela Mods. Em uma partida privada, ajuste a quantidade e a letalidade dos bots em Match Settings.

Para reparar, execute `Install-PilotBotsCompat.cmd -Repair`. Para desinstalar, execute `Uninstall-PilotBotsCompat.cmd`; ele restaura a DLL salva e remove somente o add-on administrado por este instalador. Consulte o [guia do instalador](compat/r1delta-5.1.1/README.md) para caminhos personalizados e detalhes.

## Alterações deste fork

O port restaura a compatibilidade com R1Delta v5.1.1; ele não substitui nem reivindica a implementação original da IA.

- A integração nativa registra as funções Pilot Bots pelas interfaces e callbacks da VM de servidor do v5.1.1.
- A criação dos bots usa o bot manager e as interfaces de clientes falsos/vagas de jogador atuais do R1Delta; os comandos usam a interface atual de movimento.
- O add-on `PilotBotsCompat` inclui os scripts de bots originais da versão 2.1.7 com entradas de script de servidor, configurações, menus e integração de localização compatíveis com R1Delta.
- O instalador PowerShell detecta instalações, verifica versão e hashes, salva a DLL original, oferece reparo e remove somente arquivos administrados.
- Um patch do código-fonte do R1Delta e instruções de build reproduzível acompanham o módulo nativo.

## Funcionalidade verificada e limitações

**Validação do port:** um cliente isolado R1Delta v5.1.1 hospedou Angel City / Attrition com 10 bots e letalidade Normal. Foram observados inicialização nativa e de scripts, criação de bots, navegação por nós, desvios e saltos, mira, combate, mortes, reaparecimentos e avanço do tempo e placar. A validação cobre somente essa configuração de partida privada.

Os demais modos e comportamentos da IA vêm do projeto original Pilot Bots 2.1.7 e não foram novamente validados neste port. Outros mapas e modos, transições de campanha, servidores dedicados, combinações com Frontier Overhaul, estabilidade prolongada e versões posteriores do R1Delta não foram verificados. O log registrou uma exceção em `PlayerMelee_ExecutionEndTarget()` quando o modo do alvo de execução estava em 0; a atividade dos bots continuou, mas o efeito no jogo não foi isolado.

## Changelog de compatibilidade

- **Compatibilidade com R1Delta v5.1.1:** integração nativa com a VM, criação de jogadores/bots e interfaces de movimento atualizadas; scripts de servidor, configurações e menus compatíveis; pacote independente com instalação, reparo e remoção; diagnósticos nativos temporários removidos da versão final.
- Este port não reivindica novos comportamentos de bots nem alterações de balanceamento.

## Changelog upstream

O changelog original do Pilot Bots 2.1.7 e versões anteriores está preservado no [README original](docs/upstream-pilotbots-2.1.7-README.md#changelog). Essas entradas descrevem o projeto original, não novas alterações ou validações deste fork.

## Build do código-fonte

O pacote de release já inclui o módulo pré-compilado. Para reproduzi-lo, use Visual Studio 2022 Build Tools com MSVC v143 x64, Windows SDK, CMake e Ninja; clone o R1Delta com submódulos, use o commit `6f9d3ce78f0f9a4f21f191a739813306d487c397` e execute `Build-PilotBotsCompat.ps1 -R1DeltaSourceRoot <caminho>`. O script aplica `patches/r1delta-v5.1.1.patch` e compila o módulo nativo. As instruções completas e os hashes estão no [guia de compatibilidade](compat/r1delta-5.1.1/README.md).

## Créditos e licença

Implementação original do Pilot Bots: **lcvb1997**, sob GPL-3.0; consulte [LICENSE.md](LICENSE.md). As alterações de compatibilidade com R1Delta deste fork são uma contribuição separada. Os avisos de licença do R1Delta e de terceiros estão em `compat/r1delta-5.1.1/licenses/`.
