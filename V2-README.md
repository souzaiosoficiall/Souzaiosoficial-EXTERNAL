# Allan iOS V2 — cliente baseado no WQFiles

Este diretório é uma variante separada do Allan iOS V1 e preserva o código, os créditos e a licença GPL-3.0-or-later do WQFiles original.

A API do servidor V2 fica configurada separadamente no mesmo host do V1. O cliente abre uma tela Allan iOS V2, valida a KEY e mostra somente as funções ativas retornadas pelo servidor. Ao tocar em uma função, ele baixa o arquivo protegido e abre a folha padrão de compartilhamento/importação do iOS; o usuário escolhe explicitamente o aplicativo ou destino.

Uma função V2 criada no painel fica ativa automaticamente assim que o arquivo original é importado. O ADMIN pode desativá-la depois pelo botão de ativação; funções desativadas não aparecem no cliente.

Para trocar o endereço do servidor, edite `AllanV2Gate.m`, na constante `AllanV2BaseURL`, antes de compilar. O endereço não é uma credencial e não deve ser tratado como segredo.

A API do servidor V2 usa:

- `POST /api/v2/client/login` com `key`, `deviceId` e `deviceModel`;
- `GET /api/v2/client/functions/:id/file?key=...&deviceId=...` para download protegido;
- metadados de destino: `targetAppName`, `targetBundleId`, `targetDirectory` e `targetFilename`.

Os arquivos não são embutidos na IPA. A importação deve ser confirmada pelo fluxo de arquivos/autorização do iOS e pelo usuário. Não se deve adicionar escrita silenciosa em containers privados nem distribuir a chave ADMIN na aplicação.

## Compilação

O workflow `.github/workflows/build-wqfiles-v2.yml` roda o `build.sh` original em macOS/Xcode completo e publica `Allan-iOS-V2-WQFiles.ipa` como artifact. Preserve o App Group declarado em `entitlements.plist` ao assinar pelo seu método de sideload.

A compatibilidade depende da versão do iOS e do comportamento do WQFiles original. O README original continua sendo a referência técnica; não atualizar para versões do iOS que o projeto declara como incompatíveis.
