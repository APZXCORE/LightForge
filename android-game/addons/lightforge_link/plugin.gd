@tool
extends EditorPlugin
var link: EditorExportPlugin
func _enter_tree() -> void: link = Link.new(); add_export_plugin(link)
func _exit_tree() -> void: remove_export_plugin(link)
class Link extends EditorExportPlugin:
	func _get_name() -> String: return "LightforgeLink"
	func _supports_platform(p: EditorExportPlatform) -> bool: return p is EditorExportPlatformAndroid
	func _get_android_manifest_application_element_contents(_p: EditorExportPlatform, _debug: bool) -> String:
		return """<activity-alias android:name=".JoinLink" android:targetActivity="com.godot.game.GodotApp" android:exported="true">
			<intent-filter><action android:name="android.intent.action.VIEW" /><category android:name="android.intent.category.DEFAULT" /><category android:name="android.intent.category.BROWSABLE" /><data android:scheme="lightforge" android:host="join" /></intent-filter></activity-alias>"""
