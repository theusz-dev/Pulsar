# Pulsar

Pulsar é um monitor para macOS que mostra a temperatura da CPU direto na barra de menus. Criei o app porque queria acompanhar o calor do meu MacBook Air M5, que não tem ventoinha, enquanto trabalhava.

![Tela de um Mac com o Pulsar na barra de menus mostrando 39,7° e o resumo aberto com temperatura, CPU, RAM, SSD e bateria](docs/assets/capa-pulsar.webp)

[Conheça o Pulsar](https://theusz-dev.github.io/Pulsar/) · [Baixar para Mac](https://github.com/theusz-dev/Pulsar/releases/latest/download/Pulsar-macOS-arm64.zip)

## Baixar e usar

Requer um Mac com **Apple Silicon e macOS 14 ou posterior**. Testado em um MacBook Air M5.

1. Baixe `Pulsar-macOS-arm64.zip` na [release mais recente](https://github.com/theusz-dev/Pulsar/releases/latest).
2. Extraia o ZIP, mova `Pulsar.app` para **Aplicativos** e abra o app.
3. Clique no pulso na barra de menus para ver temperatura, CPU, RAM, SSD e bateria. Use **Abrir painel** para consultar os gráficos e os detalhes.

A distribuição é assinada localmente, sem notarização da Apple. Se o macOS bloquear a primeira abertura, consulte as [orientações da Apple para abrir apps baixados](https://support.apple.com/pt-br/102445).

## Leituras disponíveis

- Maior temperatura entre os sensores internos de CPU disponíveis, com identificação da fonte e estado térmico do macOS.
- Uso total da CPU e por núcleo, RAM em uso e pressão de memória, espaço livre no SSD e rede.
- Carga e temperatura da bateria. A temperatura muda de cor a partir de 40 °C, quando o calor começa a desgastar a bateria mais rápido.
- Histórico de temperatura e CPU de até 15 minutos na sessão atual.

## Temas

Escolha o tema no botão de ajustes do resumo da barra. Líquido, Névoa e Lima têm versão clara e escura, que segue a aparência do macOS ou a que você escolher em **Aparência**. Vácuo, Netrunner e Chuva digital são sempre escuros.

No Líquido, o modo claro é vidro transparente em preto e branco. O escuro segue o visual do macOS: vidro grafite, cantos contínuos, bordas finas iluminadas por cima e cor só para alertas.

## Compilar

Com Swift 6 e o SDK do macOS disponíveis, execute na raiz do projeto.

```sh
./scripts/build-app.sh
open dist/Pulsar.app
```
