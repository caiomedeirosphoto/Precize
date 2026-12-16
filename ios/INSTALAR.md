# Instalar o Precize no iPhone (grátis, sem Mac)

O app é compilado automaticamente no GitHub (num Mac da nuvem, com o Xcode 27) toda vez que o código muda.
O arquivo pronto fica em **Releases → "Precize para iPhone" → `Precize.ipa`**:
https://github.com/caiomedeirosphoto/Precize/releases/tag/ios-latest

Os dados são os mesmos do Precize da web (mesma conta, mesmo Firebase). Entre com o mesmo e-mail e senha.

## Jeito mais simples: Sideloadly (Windows)

1. No PC, instale o **iTunes** e o **iCloud** baixados do site da Apple (não os da Microsoft Store) e depois o **Sideloadly** (sideloadly.io).
2. Ligue o iPhone no PC com o cabo e toque em **Confiar** no iPhone.
3. Baixe o `Precize.ipa` do link acima e arraste para o Sideloadly.
4. Em **Apple ID**, coloque o seu ID Apple (de preferência um ID secundário, só para isso) e clique em **Start**. Digite a senha e, se pedir, o código de duas etapas.
5. No iPhone:
   - **Ajustes → Privacidade e Segurança → Modo de Desenvolvedor → ligar** (o iPhone reinicia; confirme "Ativar").
   - **Ajustes → Geral → VPN e Gerenciamento de Dispositivo** → toque no seu e-mail → **Confiar**.
6. Abra o Precize. 🎉

### A cada 7 dias
Com ID Apple gratuito, a Apple deixa o app funcionando por 7 dias. Para renovar, ligue o iPhone no PC e clique em **Start** de novo no Sideloadly (os dados não se perdem: ficam na nuvem e no próprio iPhone).
Dica: no Sideloadly, ative **"Auto refresh"** para ele renovar sozinho quando o iPhone e o PC estiverem na mesma rede Wi‑Fi.

## Alternativa: SideStore (renova pelo próprio iPhone)
O SideStore instala uma "loja" no iPhone que renova o app sozinha pelo Wi‑Fi, sem precisar do PC toda semana. A primeira instalação ainda é feita pelo PC (siga o guia em sidestore.io). Depois é só abrir o SideStore, tocar em **+** e escolher o `Precize.ipa`.

## Limites do ID Apple gratuito
- Até 3 apps instalados assim ao mesmo tempo.
- Validade de 7 dias (renova sem perder nada).
- Se um dia quiser sem limite, a conta paga de desenvolvedor da Apple (US$ 99/ano) dá validade de 1 ano.
