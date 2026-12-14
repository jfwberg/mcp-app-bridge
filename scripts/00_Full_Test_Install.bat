REM FULL TESTING METADATA SETUP

REM Create a new Scratch Org
call sf org create scratch --definition-file ../config/project-scratch-def.json --alias "mcpappbridgetester" --set-default --no-namespace

REM Deploy the source code (or install package)
call sf project deploy start

REM FSC Process Demo@0.2.0-1
call sf package install --package "04tak000000vJCPAA2" -w 30

REM MCP Admin Friend@0.5.0-1
call sf package install --package "04tP3000002GsjFIAS" -w 30

REM Lightweight - SOAP Util@0.6.0-1
call sf package install -p "04tP3000002MGbFIAW" -w 30


REM Assign permissions sets
call sf org assign permset --name "McpAppBridge"
call sf org assign permset --name "Mcp_Admin_Friend"
call sf org assign permset --name "Lightweight_SOAP_Util"

REM Setup The Metadata
call sf apex run --file "%~dp001_Metadata_Setup_01.apex"
call sf apex run --file "%~dp001_Metadata_Setup_02.apex"

REM Open the org 
call sf org open --target "/lightning/setup/ManageExternalClientApplication/home"

REM Fetch Consumer Secret
REM Test ECA now