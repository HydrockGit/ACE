xCopy "$(ProjectDir)resources\Calculation_Template.docx" "$(ProjectDir)bin\$(ConfigurationName)\Libraries\" /Y

if not exist "$(AppData)\Magma Works\Scaffold\Libraries\" mkdir "$(AppData)\Magma Works\Scaffold\Libraries\"
Copy "$(TargetDir)ColumnDesignCalcs.dll" "$(AppData)\Magma Works\Scaffold\Libraries\" /d


set "destPath=$(AppData)\Magma Works\Scaffold\Data\"

@REM Copy data files to the Scaffold Data directory

if not exist "%destPath%" mkdir "%destPath%"
Copy "$(SolutionDir)ColumnDesignCalcs\Data\*.csv" "%destPath%"