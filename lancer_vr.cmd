@echo off
rem Lance Potion Craft v6 dans un casque relie au PC (Meta Quest via Link / Air Link, ou autre runtime OpenXR actif).
rem Avant : casque connecte (Quest : Parametres rapides > Link > ce PC > Lancer).
rem Godot : variable d'environnement GODOT (chemin de l'executable), sinon "godot" doit etre dans le PATH.
title Potion Craft v6 - VR
set "EXE=%GODOT%"
if "%EXE%"=="" set "EXE=godot"
"%EXE%" --path "%~dp0." --xr-mode on %*
if errorlevel 1 pause
