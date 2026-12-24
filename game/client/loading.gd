class_name Loading
## Talks to the loading display of the page around the browser version
## (tools/web/shell.html). Everywhere else these calls do nothing.
##
## The page cannot see what the game is doing, and while the game builds the
## yard nothing else on the page gets a turn. So the game says beforehand
## how far it will get and how long that may take, and the page lets its
## bar creep there by itself.


## Says how far the game's own building will be (0 to 1) after the stretch
## that starts now, and how many seconds that stretch will probably take.
## The bar is nearly there by then and creeps on if it takes longer.
static func aim(part: float, seconds: float) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.scrapRiot && window.scrapRiot.loading(%.3f, %.2f)" % [part, seconds], true)


## Everything is built and has been drawn once: the display can go.
static func ready() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.scrapRiot && window.scrapRiot.ready()", true)
