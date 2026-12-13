# AltStore / AltServer "Team Paga"

Fork do [altstoreio/AltStore](https://github.com/altstoreio/AltStore), branch `classic` (commit `96adc5d8`, 25/11/2026), com correções para usar uma **team de desenvolvedor paga (organização)** em vez da team gratuita da mesma Apple ID.

## O problema

O AltServer e o AltStore escolhem a team nesta ordem: individual paga → gratuita → qualquer outra. Uma team paga do tipo **organização** perde para a gratuita, então a instalação cai no limite de 3 apps da conta gratuita.

## O que muda

| Arquivo | Mudança |
|---|---|
| `AltServer/Devices/ALTDeviceManager+Installation.swift` | Escolhe a team `93YH86Y6L3` (ou a da variável `ALT_TEAM_ID`) e, se não houver, qualquer team paga antes da gratuita. Registra as teams no log com `[TeamPaga]`. No "Install AltStore", instala o IPA compilado localmente (`~/iloader-build/AltStore-TeamPaga.ipa`) em vez do oficial. |
| `AltStore/Operations/AuthenticationOperation.swift` | No login e nos refreshes do iPad, a team paga vence até a team ativa salva. |
| `Dependencies/AltSign` → `ALTAppleAPI+Authentication.swift` | O pedido do código de 2FA por SMS passou a ser JSON (`PUT /auth/verify/phone` e `POST /auth/verify/phone/securitycode`). A Apple recusa o formato plist antigo com HTTP 415. |
| `Dependencies/AltSign` → `Package.swift` | O alvo `ldid` linka com `-undefined dynamic_lookup` (Xcode 27). |
| `AltStore.xcodeproj/project.pbxproj` | AltSign estático no lugar do dinâmico (o dinâmico não gera binário no Xcode 27). |

O `build.sh` também aplica ajustes só de compilação: alvos mínimos iOS 15 / macOS 12 nas dependências, `libcurl.a` refeito em arm64, binários do AltStore marcados como SDK 26.2 (o mesmo do build oficial) e assinatura ad hoc com os entitlements.

Todas as mudanças da tabela ficam em `team-paga/patches/` e são aplicadas pelo `build.sh` (de forma idempotente: patch já aplicado é pulado). Assim o código-fonte da branch fica idêntico ao upstream, e as alterações em submódulos de terceiros não precisam ser versionadas. Para aplicar sem compilar: `git apply team-paga/patches/altstore-*.patch` na raiz e `git apply ../../team-paga/patches/altsign.patch` em `Dependencies/AltSign`.

## Como compilar

Requisitos: macOS com Xcode completo (testado com Xcode 27.2) e Rust (`rustup`).

```bash
git clone --recursive -b team-paga https://github.com/beyondlevi/AltStore.git
cd AltStore
./team-paga/build.sh
```

Gera em `~/iloader-build/`:

- `AltServer (Team Paga).app`: abra no lugar do AltServer oficial (feche o oficial antes).
- `AltStore-TeamPaga.ipa`: instalado pelo menu **Install AltStore** do AltServer acima.

Para outra team: troque `93YH86Y6L3` nos dois patches do AltStore, ou rode o AltServer com `ALT_TEAM_ID=<TEAMID>`.

## Status

Testado em 13/12/2026 num iPad Pro (iPad16,5): AltStore instalado como `com.93YH86Y6L3.com.rileytestut.AltStore`, login com 2FA por SMS e instalação de apps funcionando.

Licença original: AGPL-3.0.
