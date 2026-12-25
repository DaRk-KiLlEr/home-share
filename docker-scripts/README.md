# Docker Container Recovery

Script Bash para verificar remotamente vários hosts Docker e recuperar containers que permaneçam no estado `Exited` durante o período mínimo configurado.

## Funcionamento

- Liga-se aos hosts definidos na lista `LXC_LIST` através de SSH.
- Verifica as sessões SSH root ativas antes de executar qualquer operação.
- Ignora o host quando deteta mais do que uma sessão SSH root, evitando interferir com uma sessão de trabalho adicional.
- Confirma que o Docker está disponível.
- Identifica containers no estado `Exited` e verifica há quanto tempo estão parados.
- Inicia apenas os containers que ultrapassaram o período mínimo configurado.
- Continua o processamento mesmo quando um host está indisponível ou apresenta erros.
- Apresenta resultados por host e um resumo global no final.

Containers parados há menos tempo do que `MIN_STOPPED_MINUTES` são ignorados. Containers parados manualmente também podem ser iniciados quando cumprem esse critério.

## Requisitos

Na máquina onde o script é executado:

- Bash.
- `ssh`.
- `sshpass`.

Em cada host remoto:

- SSH acessível com o utilizador configurado.
- `loginctl` disponível para identificar sessões SSH.
- Docker instalado e operacional.
- Permissões suficientes para consultar e iniciar containers.

## Configuração

Antes da primeira execução, adapta a secção CONFIGURAÇÃO:

- `SSH_USER`: utilizador usado nas ligações SSH.
- `SSH_PASS`: palavra-passe SSH.
- `DELAY`: intervalo, em segundos, entre ligações a hosts.
- `MIN_STOPPED_MINUTES`: tempo mínimo que um container tem de permanecer parado antes de ser iniciado.
- `LXC_LIST`: endereços IP e nomes dos hosts a verificar.

O valor de `MIN_STOPPED_MINUTES` tem de ser um número inteiro igual ou superior a zero.

**Segurança:** a palavra-passe SSH fica guardada em texto simples no ficheiro. Restringe as permissões de leitura do script ao utilizador autorizado. A opção `StrictHostKeyChecking=accept-new` aceita automaticamente chaves de hosts ainda desconhecidos, mas não substitui a validação de chaves já registadas.

## Execução

```bash
chmod 700 docker_check_down.sh
./docker_check_down.sh
```

## Resultados

O script identifica cada host e apresenta mensagens com os seguintes estados:

- `[OK]`: verificação concluída sem containers elegíveis para iniciar.
- `[SKIP]`: host ignorado devido a sessões SSH adicionais, ou container ainda dentro do período mínimo.
- `[START]`: container iniciado com sucesso.
- `[ERRO]`: falha na verificação ou ao iniciar um container.
- `[RESUMO]`: total de containers iniciados no host.

No final, apresenta o número de hosts consultados, ignorados e indisponíveis, containers iniciados, erros e duração total.

O código de saída é `0` quando os hosts processados terminam sem erros, `1` quando falta um requisito local ou a configuração é inválida, `10` quando um host é ignorado por sessões SSH adicionais, `20` quando ocorre um erro remoto e `255` quando a ligação SSH falha.
