---
version: "0.1.2"
level: auto
processes:
  design: copilot
  implementation: auto
  testing: auto
  documentation: auto
  review: copilot
  deployment: copilot
---

This format is based on [AI-DECLARATION.md](https://ai-declaration.md/en/0.1.2).

## Notes

- Thomas decides what the game is. The idea and the design are his, and a
  milestone counts once he has played it and is content.
- Claude Code writes the program, the tests, the tools and the documents. It also
  works out proposals for the rules and measures them in whole series of matches
  between computers. It opens pull requests, and Thomas merges them.
- Meshy generated the models, textures, portraits, stickers and the logo from
  descriptions and concept pictures. Scripts then clean, cut and shrink them, see
  [assets/README.md](assets/README.md).
- The running game has no such AI in it. The computer's gangs are ordinary code
  (`game/ai`), and the game sends nothing to any service.
