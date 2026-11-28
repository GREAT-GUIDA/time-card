@echo off
pushd "%~dp0.."
start "" "E:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --path "." --script verification/foil_preview.gd
popd
