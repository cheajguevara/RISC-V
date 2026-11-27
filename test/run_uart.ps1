param(
    [ValidateSet('questa', 'verilator')]
    [string]$Simulator = 'questa'
)

$ErrorActionPreference = 'Stop'

function Invoke-Checked {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Program failed with exit code $LASTEXITCODE"
    }
}

Push-Location $PSScriptRoot
try {
    if ($Simulator -eq 'verilator') {
        Invoke-Checked wsl @('--cd', $PSScriptRoot, '--', 'bash', 'run_uart.sh', 'verilator')
    } else {
        Invoke-Checked wsl @('--cd', $PSScriptRoot, '--', 'bash', 'run_uart.sh', 'firmware')
        if (!(Test-Path 'uart_work')) {
            Invoke-Checked vlib @('uart_work')
        }
        $rtl = @(Get-ChildItem '..\rtl\*.v' | ForEach-Object { $_.FullName })
        Invoke-Checked vlog (@('-work', 'uart_work', '+incdir+..\rtl', '+define+ICARUS') +
            $rtl + @('rv32i_soc.v'))
        Invoke-Checked vlog @('-sv', '-work', 'uart_work', '+incdir+..\rtl', 'rv32i_uart_TB.sv')
        Invoke-Checked vsim @('-c', '-lib', 'uart_work', 'rv32i_uart_TB',
            '-voptargs=+acc', '+TRACE', '-l', 'build_uart\questa_uart.log',
            '-do', 'onerror {quit -code 1}; onbreak {quit -code 1}; run -all; quit -code 0')
        if (!(Select-String -Path 'build_uart\questa_uart.log' -SimpleMatch `
            'UART PASS: received all 12 bytes: Hi from UART' -Quiet)) {
            throw 'Questa did not report UART PASS; inspect build_uart\questa_uart.log'
        }
    }
} finally {
    Pop-Location
}
