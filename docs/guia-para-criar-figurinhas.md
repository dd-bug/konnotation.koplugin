# Como criar um pacote de figurinhas

A regra principal: **uma pasta com imagens já é um pacote.** O nome da pasta é o nome do pacote, e o nome de cada imagem é o nome da figurinha. O resto é opcional.

---

## 1. Em três passos

1. Crie uma pasta com um nome curto, por exemplo `gatos`.
2. Coloque as imagens dentro dela, cada uma com o nome que quer ver: `feliz.png`, `dormindo.png`.
3. Copie a pasta para o Kindle, em `koreader/konnotation/figurinhas/`.

```
koreader/konnotation/figurinhas/
├── gatos/
│   ├── dormindo.png
│   ├── feliz.png
│   └── pack.json        (opcional)
└── flores/
    └── rosa.png
```

Abra a janela de figurinhas: o pacote já aparece. Não precisa reiniciar o KOReader.

Prefere ajuda? O [criador de figurinhas](https://dd-bug.github.io/#/figurinhas), no navegador, prepara as imagens e entrega o `.zip` pronto.

**Outros jeitos que também funcionam:**

- **Um arquivo `.zip`** colocado em `figurinhas/`. O próprio KOReader descompacta na próxima vez que você abrir a janela de figurinhas, e depois apaga o `.zip`. Ele só fica na pasta se algo não puder entrar no pacote (outro tipo de arquivo, imagem grande demais, pasta dentro de pasta) ou se você preferir manter o pacote atual. Se já houver um pacote com o mesmo nome, o plugin pergunta antes de trocar.
- **Imagens soltas** direto em `figurinhas/`. Elas aparecem num pacote chamado `minhas`.

Pastas dentro da pasta de um pacote são ignoradas.

---

## 2. As imagens

| | O melhor | O que também funciona |
|---|---|---|
| **Formato** | PNG com fundo transparente | WebP, SVG e JPG. O JPG não tem transparência: aparece como um retângulo |
| **Tamanho** | 480 px no lado maior | De 100 a 4000 px no lado maior |
| **Peso** | Até 150 KB cada | Até 2 MB cada |
| **Quantidade** | Até 40 por pacote (2 páginas da janela) | Até 200 |
| **Sobra em volta** | Nenhuma: recorte rente à figura | Com sobra, a figura parece menor |
| **Proporção** | Quase quadrada. Até 1,15 de largura para 1 de altura cabe melhor na margem | Qualquer uma |

GIF não entra: animação não funciona bem em tela de tinta.

O plugin nunca muda nem apaga as suas imagens (o `.zip` só sai depois que tudo foi para a pasta). A única troca é a do pacote inteiro, quando você aceita no aviso do `.zip`.

### Para ficar boa em tela de tinta

- Traço preto e grosso: uns 10 px numa imagem de 480 px.
- Poucos detalhes. No tamanho P, a figurinha tem a altura de uma linha de texto.
- Interior branco e uma borda branca fina em volta, para separar das letras. **Imagens com borda branca funcionam melhor no modo escuro.**
- A cor é opcional: aparece nos aparelhos coloridos e vira cinza nos outros. A figura precisa funcionar sem ela.

---

## 3. Os nomes

- **O melhor:** letras minúsculas sem acento, números e hífen, até 40 letras. Exemplo: `coracao-partido.png`.
- Acentos, espaços, maiúsculas e sublinhado também funcionam. O que não pode: `[`, `]` e `/`.
- Na tela, hífen e sublinhado aparecem como espaço.
- `Meu gato.png` e `meu-gato.png` são o mesmo nome para o plugin. Se os dois existirem no mesmo pacote, vale o primeiro em ordem alfabética.

> **Importante:** depois de usar uma figurinha, não mude o nome da imagem nem o da pasta. A nota guarda esse nome (`[sticker: gatos/dormindo]`) e procura por ele. Para mudar só o que aparece na tela, use o `labels` do `pack.json`.

---

## 4. `pack.json` (opcional)

Serve para o que a pasta sozinha não diz: quem fez, a licença, a capa e a ordem. Todos os campos são opcionais.

```json
{
  "format": 1,
  "name": "Gatos",
  "author": "fulana",
  "feat": ["ciclano"],
  "license": "CC BY 4.0",
  "link": "https://example.com",
  "cover": "feliz",
  "order": ["feliz", "dormindo"],
  "labels": {
    "dormindo": "dormindo"
  }
}
```

| Campo | O que é | Se faltar |
|---|---|---|
| `format` | Versão do formato: 1 | Considera 1 |
| `name` | Nome do pacote na tela (até 80 letras) | Nome da pasta |
| `author`, `feat` | Apelido de quem fez e de quem adaptou (até 40 letras cada). Não sabe quem fez? Escreva `unknown` | "Autoria: não informada" |
| `license` | O que outras pessoas podem fazer com as imagens | "Licença: não informada" |
| `link` | Página de quem fez ou do pacote | Nada |
| `cover` | Figurinha da capa, sem o `.png` | A primeira |
| `order` | Ordem na tela, sem o `.png` | Ordem alfabética. Quem não está na lista vai para o fim |
| `labels` | Nome de cada figurinha na tela (até 80 letras) | Nome do arquivo |

- Se o `pack.json` tiver um erro, o plugin avisa e mostra o pacote sem esses dados.
- Os arquivos são salvos em UTF-8 (o normal na maioria dos editores).

---

## 5. Ver, esconder e conferir

- **Segurar uma figurinha** mostra o nome dela no alto da janela.
- **A autoria** aparece ao lado do nome do pacote, na janela.
- **Segurar a capa** mostra nome, autoria, licença, link e quantidade. Num pacote seu, **Editar autoria** grava apelido, licença e link no `pack.json`. A autoria que já veio no pacote fica travada.
- **Menu do plugin › Figurinhas:** mostra ou esconde cada pacote. Esconder só tira da escolha; o que já foi colado continua aparecendo.
- Uma imagem que não abre fica de fora, e o plugin diz qual é.
- Se você tiver um pacote com o mesmo nome de um que veio com o plugin, vale o seu.

---

## 6. Antes de compartilhar

- Use um **apelido**, não seu nome nem e-mail.
- Só compartilhe imagens suas ou que você tenha permissão para usar, e diga a licença. Dar crédito, ou escrever "autoria desconhecida", não é o mesmo que ter permissão.
