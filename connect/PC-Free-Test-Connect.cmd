@echo off
title PC-Free Test - One-click Remote Desktop
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0PC-Free-Test-Connect.ps1"
if errorlevel 1 pause
