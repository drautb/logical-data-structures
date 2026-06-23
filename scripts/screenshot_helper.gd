extends Node

## Captures a screenshot of the main scene after it loads.

var _frames := 0


func _process(_delta: float) -> void:
    _frames += 1
    if _frames == 10:
        var image = get_viewport().get_texture().get_image()
        if image:
            image.save_png("/project/test_screenshot.png")
            print("Screenshot saved!")
        else:
            print("ERROR: Could not get viewport image")
        get_tree().quit()
