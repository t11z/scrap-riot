# Taking part

There is always room on the yard for one more. You can help without writing a
line of code, in English or in German.

| You want to | Go here |
| --- | --- |
| report something broken | [Bug](https://github.com/t11z/scrap-riot/issues/new?template=bug.yml) |
| say that something is unfair, too hard or dull | [Balance](https://github.com/t11z/scrap-riot/issues/new?template=balance.yml) |
| suggest something | [Idea](https://github.com/t11z/scrap-riot/issues/new?template=idea.yml) |
| mend a text, or bring a new language | [Translation](https://github.com/t11z/scrap-riot/issues/new?template=translation.yml) |
| report a security problem | [Privately, please](SECURITY.md) |

**If you are a child:** GitHub does not allow accounts for people under 13. Ask a
grown-up to write for you, and leave out your name, your school and where you
live. What you have to say about the game counts just as much.

## What fits the game, and what does not

The game is for children of ten to twelve who play it on a school laptop. That
decides more than you would think:

- It is a brawl as in a cartoon. There is no blood, and nobody dies. Whoever
  loses flies out of the picture with little stars.
- Cheeky is good, mean is not.
- Players cannot write to each other, and the game asks nobody who they are. This
  will stay so, also if it makes a feature impossible.
- **A lead must not grow by itself.** Everybody builds at the same pace, however
  much of the yard they hold.
- Animals, places and rules are our own. Please no copies out of other games.
- It has to run smoothly in a browser on integrated graphics.

Please open an [idea](https://github.com/t11z/scrap-riot/issues/new?template=idea.yml)
before you build something that changes how the game plays. Thomas decides what
goes in, and nobody wants to turn down a finished pull request. Mistakes, texts
and speed need no question first.

## Changing the code

1. Fork the repository and make a branch.
2. Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). It is one page and tells you
   which file you need. The commands are in
   [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
3. Make the change. Add a test if it is about the rules.
4. Run the tests, and play a match with it.
5. Open a pull request. Show a picture if there is something to see.

What is easily forgotten:

- New texts belong into the language files in every language. If you speak only
  one, put the same words into both columns and say so in the pull request.
- After a change of the rules, `res://tools/tell_rules.gd` tells the guide for
  players. A test complains if you forget it.
- Godot puts a `.uid` file beside every new script. It belongs into the commit.
- Leave the version and `CHANGELOG.md` alone. They are written with the release.
- Commits show everybody your e-mail address. GitHub has an anonymous one for you
  in [your settings](https://github.com/settings/emails).

### Title of the pull request

Every pull request becomes one commit with its title, and the changelog is made
from these. So the title follows
[Conventional Commits](https://www.conventionalcommits.org) and says what changes
for whoever plays or hosts the game:

    feat: let the drone look further on the yard for four
    fix: keep the arrow of the tutorial on small screens

`feat`, `fix` and `perf` appear in the changelog. For everything else there are
`docs`, `test`, `refactor`, `build`, `ci` and `chore`.

### Coding agents

They are welcome, a good part of this game was written that way.
[AGENTS.md](AGENTS.md) is for them. You are the one who hands it in, though:
read what it wrote, try it out, and be able to say why it is the way it is.

## Pictures, models and sounds

Say where they come from. They have to be your own, or under a licence that lets
everybody pass them on and change them, such as CC0 or CC BY. If a service has
made them for you, name it, and look into its terms: some do not allow their
results in a game for children. Keep files small, because there is no Git LFS
here and every clone carries them along for ever.

The game has no sound at the moment. If you know how a shopping trolley sounds
when it hits a wall of tyres, we would like to hear from you.
[assets/README.md](assets/README.md) says what is needed.

## Licence of your work

What you hand in is under the [MIT licence](LICENSE), like the rest. Everybody
here keeps to the [code of conduct](CODE_OF_CONDUCT.md).
