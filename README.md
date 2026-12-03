# EXTERNAL Allan IOS — IPA automática no GitHub Actions

Projeto derivado do código original [WQFiles](https://github.com/kolbicz/WQFiles), revisão `f73c787381f420a77bacc9900cdcd647165f09bf` (`v0.9.32-test1`, Build 119). A integração EXTERNAL, o login por Key, o catálogo remoto e o PATCH dedicado permanecem na árvore. Para PATCH, o usuário escolhe uma pasta no app Arquivos; o app persiste o bookmark com escopo de segurança, revalida/renova a autorização ao abrir ou retomar quando ainda acessível e grava dentro dela usando `NSFileCoordinator`. Antes de informar sucesso, relê o arquivo e confere tipo regular, tamanho e SHA-256; o backup anterior também é confirmado antes da substituição. O PATCH registra diagnóstico detalhado no log do WQFiles. O clone upstream original foi mantido separado e intacto.

## Executar o workflow no GitHub

1. Mantenha `.github/workflows/build.yml` no caminho indicado e coloque `EXTERNAL-Allan-IOS-project.zip` na raiz do repositório. O workflow extrai esse ZIP automaticamente. Também aceita os arquivos do projeto já extraídos na raiz.
2. Abra **Actions → Build unsigned iOS IPA → Run workflow** e execute na branch desejada. O workflow também roda em `push` para `main` e `master`.
3. Aguarde o job no runner macOS Intel. Os comandos de build aparecem nos logs; erros de compilação fazem o job falhar.
4. Quando terminar, abra o resumo da execução e baixe **EXTERNAL-Allan-IOS-unsigned-IPA-<número>** na seção **Artifacts**. O artifact expira após 14 dias.

O workflow não requer senha, certificado, token de assinatura ou outro GitHub Secret. Ele usa permissão somente de leitura do repositório e publica a IPA como artifact da própria execução.

## Detecção de projeto e processo usado

O workflow procura automaticamente um `.xcworkspace` e um `.xcodeproj`. Se encontrar um workspace, ele tem prioridade; o scheme é lido com `xcodebuild -list -json` (preferindo nomes que contenham EXTERNAL, Allan ou WQFiles) e o Bundle Identifier é obtido dos build settings, com `Info.plist` como fallback.

**Esta revisão não contém `.xcodeproj` nem `.xcworkspace`.** O projeto WQFiles tem um processo artesanal de build (`build.sh`) que compila os arquivos Objective-C e Swift, gera metadados App Intents, compila o catálogo de assets e empacota a app. Por isso o workflow escolhe automaticamente esse caminho. Se um projeto/workspace Xcode for adicionado futuramente, o workflow usa a rota Xcode e empacota o app produzido.

## IPA sem assinatura — importante

O job define `EXTERNAL_UNSIGNED_IPA=1` e não chama `codesign` no caminho atual. O pacote resultante é intencionalmente **sem assinatura e sem provisioning profile**. Ele serve para baixar e assinar depois; **não pode ser instalado diretamente**. Ao assinar, preserve/conceda o entitlement App Group exigido por WQAccess. O modo padrão local de `build.sh` continua ad hoc assinado para validações locais; a opção `EXTERNAL_UNSIGNED_IPA=1` desativa a assinatura e valida que não foi incluída.

Como o artefato é construído sem assinatura, `ExportOptions.plist` e `xcodebuild -exportArchive` não se aplicam a esta configuração: o workflow cria o `.ipa` diretamente a partir da pasta `Payload`. Não há `Podfile`, `Gemfile` nem Fastlane no projeto atual; não existem dependências CocoaPods/Ruby a instalar. O workflow detecta e instala essas dependências apenas se esses arquivos forem adicionados mais tarde.

## Build local em Mac

Requer macOS e Xcode completo, incluindo `xcrun`, SDK iOS, `swiftc`, `clang`, `appintentsmetadataprocessor`, `actool`, `plutil`, `codesign`, `zip` e `unzip`.

```bash
./tests/run_all_tests.sh
EXTERNAL_UNSIGNED_IPA=1 ./build.sh
```

O resultado padrão é `EXTERNAL-Allan-IOS.ipa` na pasta do projeto. Para outro caminho, defina `EXTERNAL_FINAL_IPA=/caminho/EXTERNAL-Allan-IOS.ipa`; `WQFILES_FINAL_IPA` continua aceito como variável de compatibilidade. O build completo passa no runner de testes e nas verificações arm64 do iOS antes de publicar o arquivo.

No GitHub Actions, o workflow grava a IPA em `build/EXTERNAL-Allan-IOS.ipa`, valida o ZIP e confere que o pacote não contém `_CodeSignature` nem `embedded.mobileprovision` antes do upload.

## Dependências e segurança do repositório

O código não contém certificados, chaves privadas ou senhas de assinatura. O `.gitignore` exclui IPA, DerivedData, arquivos de provisionamento/certificados e arquivos de ambiente privados. Não comite credenciais de assinatura; a execução atual não precisa delas.

## Compatibilidade e funcionamento

O mínimo declarado é iOS 26.0. Partes preexistentes do WQFiles mantêm o mecanismo legado `worse_query` e podem depender da versão/build do iOS; esse mecanismo não é usado para o fluxo PATCH baseado na pasta escolhida e não concede acesso a containers privados de outros apps. PATCH só pode gravar dentro de uma pasta disponível no app Arquivos e autorizada pelo usuário. Se a autorização expirar ou for revogada, será necessário escolher novamente a pasta. A IPA sem assinatura não pode ser instalada diretamente; valide a assinatura e o comportamento em dispositivo compatível.

O cliente consulta o catálogo remoto e baixa payloads do servidor somente durante a execução; nenhum payload administrado pelo painel é empacotado na IPA. O servidor fornece um caminho relativo dentro da pasta escolhida no dispositivo. O app valida o caminho, coordena a gravação e cria um backup local antes de substituir um arquivo existente. Não consegue aplicar dados em diretórios privados de outro aplicativo. Recibos enviados ao servidor são relatos do cliente, não prova independente da gravação.

## Licença

Projeto derivado sob **GPL-3.0-or-later** (consulte `LICENSE`). Preserve os avisos do upstream e cumpra as obrigações de disponibilização do código-fonte ao distribuir binários.
