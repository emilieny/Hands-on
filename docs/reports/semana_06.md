# Relatório de Atividades - Semana 06

| Campo | Informação |
| --- | --- |
| Projeto | Acelerador AES com interface SPI e baixo consumo |
| Autor | Emilieny De Souza Silva |
| Semana | 06 |
| Tag da entrega conjunta (sugerida) | `w05-06-spi-pll-memory-aes-v1.0` |

## 1. Implementação

- `rtl/minisoc_mem/minisoc_memory.sv`: memória síncrona single-port de 1024 x
  32 bits, sem reset funcional, com seleção de ownership via `mem_sel_aes`.
- `rtl/minisoc_aes/minisoc_aes_top.sv`: engine multi-bloco, processamento
  in-place, estados BUSY/DONE/ERROR/BLOCKS_DONE e modos ECB, CBC e CTR.
- `tb/minisoc_aes/tb_semana06_aes_engine.sv`: integração do engine com a
  memória e comparação dos resultados com vetores de referência independentes.
- `tb/minisoc_aes/semana06_reference.py`: modelo AES-128 independente em
  Python, sem dependências externas; valida vetores conhecidos antes de gerar
  os dados consumidos pelo testbench.

## 2. Verificação

O modelo Python gera 768 vetores: 256 para cada modo ECB, CBC e CTR. Cada
vetor contém o bloco de entrada e seu resultado cifrado. O testbench testa
1, 2 e 256 blocos por modo, tanto em cifragem quanto em decriptação. A
decriptação recebe os textos cifrados calculados pelo modelo e verifica se o
engine recupera os textos de entrada. Também é testada uma configuração
inválida de quantidade de blocos.

O alvo `make run_semana06` gera `tb/minisoc_aes/semana06_vectors.hex`
automaticamente antes da simulação. O arquivo gerado não precisa ser
versionado.

## 3. Execução e resultados

Executado no servidor com Synopsys VCS:

```sh
make run_semana06
```

O testbench imprime uma linha por modo e quantidade,
com nomes de modo e operações explícitos. 

```text
============================================================
 SEMANA 06 | Memoria compartilhada e AES engine
 Referencia independente: modelo AES-128 em Python
============================================================
[PASS] Mode ECB |   1 block(s) | encrypt + decrypt
[PASS] Mode ECB |   2 block(s) | encrypt + decrypt
[PASS] Mode ECB | 256 block(s) | encrypt + decrypt
[PASS] Mode CBC |   1 block(s) | encrypt + decrypt
[PASS] Mode CBC |   2 block(s) | encrypt + decrypt
[PASS] Mode CBC | 256 block(s) | encrypt + decrypt
[PASS] Mode CTR |   1 block(s) | encrypt + decrypt
[PASS] Mode CTR |   2 block(s) | encrypt + decrypt
[PASS] Mode CTR | 256 block(s) | encrypt + decrypt
[PASS] Configuracao invalida rejeitada corretamente
------------------------------------------------------------
RESULTADO FINAL: PASS | 0 erros | Semana 06 concluida
============================================================
```

Essa apresentação substitui os códigos numéricos de modo por ECB, CBC e CTR.
A execução também gera `waves_semana06_aes_engine.fsdb`.
Para abrir a forma de onda no Verdi, use `make wave_semana06`.

## 4. Lint

`make syntax`, que invoca `vlogan` com `+lint=all`, terminou sem erros de
sintaxe. Foram reportados avisos `Lint-[NS] Null statement` em testbenches:
as instruções de atraso (`#...`) e de espera por evento (`@(...)`) são usadas
intencionalmente para controlar o tempo de simulação e não executam uma
operação adicional. Os avisos observados estão em testbenches; não foi
reportado erro de lint no RTL.

## 5. Conclusão

O engine e a memória passaram nos testes de integração para ECB, CBC e CTR,
com cifragem e decriptação de 1, 2 e 256 blocos. Os resultados de cifragem
foram comparados com vetores gerados por um modelo independente em software.
Os avisos de lint observados são esperas temporais intencionais dos
testbenches e foram registrados para justificação.
