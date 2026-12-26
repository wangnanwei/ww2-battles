class_name ChoiceAnswer
extends RefCounted
## For the tests that play whole battles on the screen: answers a battlefield choice the historical way, as a player
## would with the mouse, and waits until its card has closed. Cards of the day that hold the choice back are closed.


static func answer(b: BattleScreen) -> void:
	for i in 900:
		if b.choice == null and not b.choice_wait:
			return
		if b.choice and b.choice.answer == "":
			b.choice._pick(Choices.historical(b.choice.event)["id"])
		elif b.choice and b.choice.open:
			b.choice.close()
		elif b.choice_wait and b.memorial:
			b.memorial.close()
		elif b.choice_wait and b.hud._card.visible:
			b._on_button("card_ok")
		await b.get_tree().process_frame
