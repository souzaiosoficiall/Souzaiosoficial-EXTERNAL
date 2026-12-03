# Pesquisa: acesso a pastas escolhidas pelo usuário no iOS

## Fatos relevantes

- A Apple documenta a seleção de diretórios fora do container do app por meio de `UIDocumentPickerViewController` com o tipo `folder` (iOS 13+). A seleção retorna uma URL com escopo de segurança e dá acesso à pasta escolhida e aos itens nela; não concede acesso a containers privados de outros apps.
- Antes de acessar URL com escopo, chamar `startAccessingSecurityScopedResource()`; encerrar com `stopAccessingSecurityScopedResource()` ao concluir. Para manter acesso após reinício, a Apple documenta salvar bookmark `.minimalBookmark`, resolvê-lo depois e tratar permissões revogadas/bookmark obsoleto.
- Para operações em documentos externos, a Apple recomenda `NSFileCoordinator` para coordenar leitura/gravação; usar FileManager/NSData sem coordenação não é o padrão documentado para File Providers.
- Consequência para este projeto: o painel deve enviar caminho relativo dentro da pasta escolhida pelo usuário. Um caminho absoluto do servidor não concede permissão. A operação PATCH deverá usar a URL autorizada, validar segmentos relativos e coordenar acesso. Não implementar acesso a paths privados de outros apps nem técnicas de escape de sandbox.

## Fontes oficiais

[1] https://developer.apple.com/documentation/uikit/providing-access-to-directories — “Providing access to directories”; seleção, URL de escopo, bookmark e start/stop access.
[2] https://developer.apple.com/documentation/uikit/uidocumentpickerviewcontroller — UIDocumentPicker; operações open/export, URLs de escopo, bookmark e NSFileCoordinator.
[3] https://developer.apple.com/documentation/foundation/nsurl/startaccessingsecurityscopedresource() — ciclo de vida do acesso scoped.
[4] https://developer.apple.com/documentation/foundation/nsfilecoordinator — coordenação de leitura/gravação entre file presenters e providers.

## Diagnóstico da falha HS PESCOÇO v5

O `WQAccess.m` original opera em paths POSIX e inclui a técnica `worse_query`, que usa interfaces privadas do container manager/extensões de sandbox. Isso não equivale ao seletor Arquivos nem deve ser usado pelo PATCH para contornar o sandbox ou entrar no container privado de outro aplicativo.

No fluxo PATCH autorizado, `destinationPath` do painel é relativo à pasta escolhida. `.` significa a própria pasta; outro valor aponta uma subpasta nela. O path absoluto do servidor não identifica um diretório local permitido. Se HS PESCOÇO v5 ainda estiver cadastrada com destino POSIX absoluto, precisa de correção manual no painel; não se pode deduzir uma tradução segura para o dispositivo.

A mensagem específica “O diretório de destino não existe ou não está disponível neste dispositivo.” não é mais emitida pelo `WQExternal.m` instrumentado, embora ainda exista como chave antiga nas localizações. Isso indica que o binário que mostrou essa mensagem pode ainda estar executando o fluxo anterior ou tradução antiga. O Build 119 identifica a revisão instrumentada.

O cliente agora testa o bookmark e a leitura coordenada da pasta antes da preparação/download. O logger interno WQFiles (`wq_log`, também incluído no relatório “Log”) registra destino relativo solicitado, URL de seleção/resolução, êxito de acesso scoped, diagnóstico da preparação, resultado/erro da coordenação, backup e gravação. Não registra a Key nem bytes do payload.

Não foi possível confirmar gravação em aparelho real neste ambiente Linux: não há `xcrun`, Xcode nem iPhone conectado. As verificações locais não substituem um teste em dispositivo com uma pasta gravável selecionada no app Arquivos; os logs do Build 119 devem ser enviados após reproduzir a falha.
