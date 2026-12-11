# 🦖 Dino Dungeons

Dungeon crawler isométrico no estilo *Minecraft Dungeons*, só que com **dinossauros**.
Esta é a **fatia jogável inicial** — feita em **Godot 4** (projeto 3D com câmera ortográfica).

A arte ainda é toda de **formas geométricas** (cápsulas e blocos) como placeholder.

---

## ▶️ Como rodar

1. **Instale o Godot 4** (gratuito, sem conta):
   - Baixe em https://godotengine.org/download/windows/
   - Pegue a versão **Godot Engine 4.x (Standard / .NET não é necessário)**.
   - É um `.exe` portátil: não precisa instalar, é só executar.
2. Abra o Godot. Na tela de projetos, clique em **Import** (Importar).
3. Aponte para o arquivo **`project.godot`** desta pasta e clique em **Import & Edit**.
4. Quando o editor abrir, aperte **F5** (ou o botão ▶ no canto superior direito) para jogar.

> Se a janela do jogo não abrir / tela preta: vá em **Project → Project Settings → Rendering → Renderer**
> e troque `Forward+` por **`Compatibility`**. Isso usa OpenGL e roda em praticamente qualquer PC.

---

## 🎮 Controles

| Ação | Tecla |
|------|-------|
| Mover | **W A S D** ou **Setas** |
| Atacar | **Mouse esquerdo**, **Espaço** ou **J** |
| Trocar de classe | **1** Arqueiro · **2** Lanceiro · **3** Guerreiro · **4** Mago |
| Reiniciar | **R** |

As classes à distância (Arqueiro e Mago) **miram automaticamente** no dino mais próximo.
As classes corpo a corpo (Lanceiro e Guerreiro) batem em arco na direção em que você anda.

---

## 🗺️ O que já está no jogo

- **4 classes** com stats e estilos diferentes (vida, velocidade, dano, alcance, cadência).
- **Herói** que anda em 8 direções relativo à câmera isométrica, com barra de vida.
- **Horda de dinos** que perseguem e atacam por contato.
- **Chefe** (Dino Alfa): maior, mais resistente e com barra de vida própria.
- **Fluxo de partida:** Horda → Sala limpa → Chefe → Vitória (ou Derrota → R para reiniciar).
- **Câmera ortográfica isométrica** que segue o herói suavemente.
- HUD com vida, classe, fase e contador de dinos.

---

## 📁 Estrutura

```
dino_dungeons/
├─ project.godot          # configuração do projeto
├─ icon.svg               # ícone
├─ scenes/
│  └─ Main.tscn           # cena raiz (roda o Main.gd)
└─ scripts/
   ├─ Main.gd             # mundo, câmera, ondas e chefe
   ├─ Player.gd           # herói: movimento, classes, ataque, vida
   ├─ Enemy.gd            # dino: IA de perseguição e ataque (e o chefe)
   ├─ Projectile.gd       # tiro das classes à distância
   ├─ ClassData.gd        # definição das 4 classes
   └─ HUD.gd              # interface (vida, classe, fase, mensagens)
```

> O projeto foi montado **por código** (os nós são criados nos scripts) para abrir e rodar
> de primeira. Conforme o jogo crescer, dá pra migrar partes para cenas `.tscn` visuais no editor.

---

## 🔜 Próximos passos sugeridos

- Sprites/modelos de dinossauro no lugar dos blocos.
- Mais tipos de dino (veloz, blindado, que atira) e mais salas.
- Sistema de loot e encantamentos (como no Minecraft Dungeons).
- Tela de seleção de classe no início.
- Mira com o mouse para as classes à distância.
- Co-op local/online.

## Licença

Todos os direitos reservados. O código e a arte estão disponíveis publicamente apenas para consulta; nenhuma permissão de uso, cópia, modificação ou distribuição é concedida. Os assets da pasta `assets/nature/` são do Nature Kit da [Kenney](https://www.kenney.nl) e seguem a licença CC0 deles. Veja [LICENSE](LICENSE).
