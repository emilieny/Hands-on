# Relatório de Atividades - Semana 05

| Campo | Informação |
| --- | --- |
| Projeto | Acelerador AES com interface SPI e baixo consumo |
| Autor | Emilieny De Souza Silva |
| Semana | 05 |
| Tag da entrega conjunta (sugerida) | `w05-06-spi-pll-memory-aes-v1.0` |

## 1. Implementação

- `rtl/minisoc_spi/minisoc_spi.sv`: SPI Mode 0, MSB-first, frame de 40 bits,
  banco de registradores e transferência do evento de frame por toggle entre
  `spi_sclk` e `clk`. Os sinais de status do AES são sincronizados para `clk`.
- `rtl/minisoc_pll/minisoc_pll_mock.sv`: modelo de PLL com enable, indicação
  de lock e seleção dos divisores `/1`, `/2`, `/4` e `/8`.
- `tb/minisoc_aes/tb_semana05_spi_pll.sv`: teste dirigido dos registradores,
  registradores somente leitura e dos quatro divisores do PLL.

## 2. Premissas de implementação

O registrador `VERSION` está no endereço `0x0D` (`6'h0D`). O Block Guide não
fixa o valor de leitura desse registrador; foi escolhido `32'h0001_0000` como
identificador da versão 1.0.0 do front-end.
O atraso do PLL é pseudoaleatório, determinístico após reset, entre 4 e 11
ciclos de referência. Essas escolhas são detalhes do modelo RTL.

## 3. Verificação e resultados

Executado no servidor com Synopsys VCS:

```sh
make run_semana05
```

O testbench imprime o resultado por grupo de verificações
e por divisor. 
```text
============================================================
 SEMANA 05 | SPI, banco de registradores e PLL mock
============================================================
[PASS] KEY0-KEY3: escrita e leitura SPI
[PASS] IV0-IV3: escrita e leitura SPI
[PASS] Registradores de configuracao: escrita/leitura
[PASS] Registradores RO: escrita nao altera o valor
[PASS] PLL divisor /1: lock/status/disable
[PASS] PLL divisor /2: lock/status/disable
[PASS] PLL divisor /4: lock/status/disable
[PASS] PLL divisor /8: lock/status/disable
------------------------------------------------------------
RESULTADO FINAL: PASS | 0 erros | Semana 05 concluida
============================================================
```

O teste verificou escrita e leitura dos registradores, que os registradores
somente leitura não fossem alterados por escrita, e o lock do PLL nos quatro
divisores. A execução também gerou `waves_semana05_spi_pll.fsdb`.
Para abrir a forma de onda no Verdi, use `make wave_semana05`.

## 4. Lint

`make syntax`, que invoca `vlogan` com `+lint=all`, terminou sem erros de
sintaxe. Foram reportados avisos `Lint-[NS] Null statement` em testbenches:
as instruções de atraso (`#...`) e de espera por evento (`@(...)`) são usadas
intencionalmente para controlar o tempo de simulação e não executam uma
operação adicional. Os avisos observados estão em testbenches; não foi
reportado erro de lint no RTL.

## 5. Conclusão

O testbench da Semana 05 passou no VCS. Os avisos de lint observados são
esperas temporais intencionais dos testbenches e foram registrados para
justificação.
