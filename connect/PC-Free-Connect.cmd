@echo off
title PC-Free - One-click Remote Desktop
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0PC-Free-Connect.ps1"
if errorlevel 1 pause
