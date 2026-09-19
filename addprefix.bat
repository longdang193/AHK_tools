@echo off
setlocal enabledelayedexpansion

:: Ask for the prefix
set /p prefix=Enter prefix to add to all files: 

:: Loop through all files in the current folder
for %%f in (*.*) do (
    :: Skip if it's the batch file itself
    if "%%~nxf" neq "%~nx0" (
        ren "%%f" "%prefix%%%~nxf"
    )
)

echo Done! All files renamed with prefix "%prefix%".
pause
