# Relatório de Atividades - Semana 07

| Campo | Informação |
| --- | --- |
| Projeto | Acelerador AES com interface SPI e baixo consumo |
| Semana | 07 |


## 1. Implementação

- `rtl/minisoc_top.sv` conecta o front-end SPI, o PLL mock, a memória e o
  engine AES, mantendo a interface externa definida no Block Guide.
- O domínio `clk` transfere configuração e START ao domínio `sys_clk` por
  handshake toggle com payload estável. BUSY, DONE e ERROR passam por
  sincronizadores; `blocks_done` atravessa como Gray code.
- A memória continua sem reset de conteúdo. O sinal `control_rst_n` reinicia
  somente os enables do mux de clock que arbitra o acesso externo e o acesso
  do engine. `aes_clk_valid` desabilita o lado AES do mux caso o PLL perca
  LOCK, evitando bloquear a recuperação do acesso externo.
- O reset do engine é mantido ativo enquanto o reset global estiver ativo ou
  o PLL não estiver LOCKED. Após LOCKED, ele é liberado depois de duas bordas
  de subida de `sys_clk`. O Block Guide não especifica o número de ciclos;
  dois ciclos foram adotados como escolha de implementação.
- `tb/minisoc_aes/tb_semana07_top.sv` percorre o fluxo de configuração via
  SPI, programa PLL e AES em CBC, grava um bloco pela interface de memória,
  inicia o engine, consulta o status e lê a saída pela interface externa.

## 2. Verificação

O caso ponta a ponta usa o vetor CBC conhecido:

| Campo | Valor |
| --- | --- |
| Chave | `2b7e151628aed2a6abf7158809cf4f3c` |
| IV | `000102030405060708090a0b0c0d0e0f` |
| Entrada | `6bc1bee22e409f96e93d7e117393172a` |
| Saída esperada | `7649abac8119b246cee98e9b12e9197d` |

O testbench espera PLL LOCKED, verifica DONE e ERROR=0, devolve a ownership
da memória ao acesso externo e compara o readback com o vetor esperado.

Execute no servidor com Synopsys VCS:

```sh
make run_semana07
```

Para abrir a forma de onda no Verdi:

```sh
make wave_semana07
```

## 3. Execução e resultados

As simulações foram executadas no servidor com Synopsys VCS. A regressão da
Semana 6 passou após a alteração do mux de clock da memória, cobrindo ECB,
CBC e CTR com cifragem e decriptação de 1, 2 e 256 blocos. O teste ponta a
ponta da Semana 7 também passou:

```text
[PASS] PLL LOCKED
[PASS] AES DONE, ERROR=0
[PASS] CBC output read through MEMORY DATA: 7649abac8119b246cee98e9b12e9197d
RESULTADO FINAL: PASS | 0 erros | Semana 07
```

## 4. Lint 

`make syntax` foi executado com `vlogan +lint=all` e concluiu a compilação.
O log mostra avisos `Lint-[NS] Null statement` apenas nos testbenches,
associados a atrasos (`#`) e esperas por eventos (`@`/`repeat`), usados
intencionalmente para controlar a simulação. Não há avisos de lint do RTL no
log enviado.
