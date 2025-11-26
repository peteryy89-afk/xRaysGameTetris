# PowerShell Tetris s vlastními grafikami a zvuky
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ===== KONFIGURACE CEST K SOUBORŮM =====
$script:blockImagePath = "C:\Users\Pkoci\OneDrive - DPDHL\Dokumenty\xRaysTetris\block.png"
$script:blockImagesFolder = "C:\Users\Pkoci\OneDrive - DPDHL\Dokumenty\xRaysTetris\Blocky"  # Složka s více obrázky bloků (NOVÉ!)
$script:logoImagePath = "C:\Users\Pkoci\OneDrive - DPDHL\Dokumenty\xRaysTetris\logoxRays.png"
$script:backgroundMusicPath = "C:\Users\Pkoci\OneDrive - DPDHL\Dokumenty\xRaysTetris\BackgroundMusic\BackgroundMusic.mp3"
$script:killRowSoundsFolder = "C:\Users\Pkoci\OneDrive - DPDHL\Dokumenty\xRaysTetris\ZvukyRow"
# ======================================

# Globální proměnné
$script:gameBoard = @()
$script:blockImageMap = @()  # NOVÉ - ukládá index obrázku pro každý blok
$script:currentPiece = $null
$script:currentPieceImageIndex = 0  # NOVÉ - index obrázku pro aktuální kostku
$script:nextPiece = $null
$script:nextPieceImageIndex = 0  # NOVÉ - index obrázku pro další kostku
$script:currentX = 0
$script:currentY = 0
$script:score = 0
$script:lines = 0
$script:level = 1
$script:gameOver = $false
$script:isPaused = $false
$script:blockSize = 24
$script:boardWidth = 10
$script:boardHeight = 18
$script:musicPlayer = $null
$script:musicPlaying = $false
$script:soundPlayers = [System.Collections.ArrayList]::new()  # NOVÉ - uchovává aktivní sound players

# Tetris tvary (I, O, T, S, Z, J, L)
$script:pieces = @(
    @(@(1,1,1,1)),  # I
    @(@(1,1),@(1,1)),  # O
    @(@(0,1,0),@(1,1,1)),  # T
    @(@(0,1,1),@(1,1,0)),  # S
    @(@(1,1,0),@(0,1,1)),  # Z
    @(@(1,0,0),@(1,1,1)),  # J
    @(@(0,0,1),@(1,1,1))   # L
)

# Barvy pro jednotlivé tvary
$script:pieceColors = @(
    [System.Drawing.Color]::Cyan,      # I
    [System.Drawing.Color]::Yellow,    # O
    [System.Drawing.Color]::Purple,    # T
    [System.Drawing.Color]::Green,     # S
    [System.Drawing.Color]::Red,       # Z
    [System.Drawing.Color]::Blue,      # J
    [System.Drawing.Color]::Orange     # L
)

# Funkce pro přehrání background music (podporuje MP3 i WAV)
function Start-BackgroundMusic {
    if (Test-Path $script:backgroundMusicPath) {
        try {
            # Vytvoření Windows Media Player objektu pro MP3 podporu
            $script:musicPlayer = New-Object -ComObject WMPlayer.OCX
            $script:musicPlayer.URL = $script:backgroundMusicPath
            $script:musicPlayer.settings.setMode("loop", $true)  # Smyčka
            $script:musicPlayer.settings.volume = 50
            $script:musicPlayer.controls.play()
            $script:musicPlaying = $true
            Write-Host "Background music spuštěna: $($script:backgroundMusicPath)"
        } catch {
            Write-Host "Chyba při přehrávání hudby: $_"
        }
    } else {
        Write-Host "Background music nenalezena: $($script:backgroundMusicPath)"
    }
}

# Funkce pro zastavení background music
function Stop-BackgroundMusic {
    try {
        if ($script:musicPlayer) {
            $script:musicPlayer.controls.stop()
            $script:musicPlayer = $null
        }
        $script:musicPlaying = $false
    } catch {
        Write-Host "Chyba při zastavování hudby: $_"
    }
}

# Funkce pro přehrání random zvuku při odstranění řádku
function Play-KillRowSound {
    if (Test-Path $script:killRowSoundsFolder) {
        try {
            # Hledáme MP3 soubory
            $sounds = Get-ChildItem -Path $script:killRowSoundsFolder -Filter "*.mp3" -ErrorAction SilentlyContinue
            if ($sounds.Count -gt 0) {
                $randomSound = $sounds | Get-Random
                
                # Vytvoříme nový player pro tento zvuk
                $soundPlayer = New-Object -ComObject WMPlayer.OCX
                $soundPlayer.URL = $randomSound.FullName
                $soundPlayer.settings.volume = 80
                
                # DŮLEŽITÉ: Přidáme player do seznamu, aby nebyl garbage collected
                [void]$script:soundPlayers.Add($soundPlayer)
                
                # Spustíme přehrávání
                $soundPlayer.controls.play()
                
                Write-Host "Přehrávám zvuk: $($randomSound.Name)"
                
                # Timer pro vyčištění starých playerů (po 5 sekundách)
                $cleanupTimer = New-Object System.Windows.Forms.Timer
                $cleanupTimer.Interval = 5000
                $cleanupTimer.Add_Tick({
                    # Odstranit playery které už nejsou potřeba
                    for ($i = $script:soundPlayers.Count - 1; $i -ge 0; $i--) {
                        try {
                            $player = $script:soundPlayers[$i]
                            if ($player.playState -eq 1) {  # 1 = stopped
                                $script:soundPlayers.RemoveAt($i)
                            }
                        } catch {
                            $script:soundPlayers.RemoveAt($i)
                        }
                    }
                    # OPRAVENO - kontrola před voláním
                    if ($cleanupTimer) {
                        try {
                            $cleanupTimer.Stop()
                            $cleanupTimer.Dispose()
                        } catch {
                            # Ignorovat chyby při dispose
                        }
                    }
                })
                $cleanupTimer.Start()
                
            } else {
                Write-Host "Žádné MP3 zvuky nenalezeny ve složce: $($script:killRowSoundsFolder)"
            }
        } catch {
            Write-Host "Chyba při přehrávání zvuku: $_"
        }
    }
}

# Inicializace herní desky
function Initialize-GameBoard {
    $script:gameBoard = @()
    $script:blockImageMap = @()  # Inicializace mapy obrázků
    
    for ($i = 0; $i -lt $script:boardHeight; $i++) {
        $row = @()
        $imageRow = @()
        for ($j = 0; $j -lt $script:boardWidth; $j++) {
            $row += 0
            $imageRow += -1  # -1 znamená žádný obrázek
        }
        $script:gameBoard += ,@($row)
        $script:blockImageMap += ,@($imageRow)
    }
}

# Vytvoření nové kostky
function New-Piece {
    $pieceIndex = Get-Random -Minimum 0 -Maximum $script:pieces.Count
    
    # Vybrat random index obrázku (pokud máme obrázky)
    $imageIndex = 0
    if ($script:blockImages.Count -gt 0) {
        $imageIndex = Get-Random -Minimum 0 -Maximum $script:blockImages.Count
    }
    
    return @{
        Shape = $script:pieces[$pieceIndex]
        Color = $script:pieceColors[$pieceIndex]
        Index = $pieceIndex
        ImageIndex = $imageIndex  # NOVÉ - uložený index obrázku
    }
}

# Rotace kostky
function Rotate-Piece {
    param($piece)
    
    $rows = $piece.Shape.Count
    $cols = $piece.Shape[0].Count
    $rotated = @()
    
    for ($j = 0; $j -lt $cols; $j++) {
        $newRow = @()
        for ($i = $rows - 1; $i -ge 0; $i--) {
            $newRow += $piece.Shape[$i][$j]
        }
        $rotated += ,@($newRow)
    }
    
    return @{
        Shape = $rotated
        Color = $piece.Color
        Index = $piece.Index
        ImageIndex = $piece.ImageIndex  # DŮLEŽITÉ - zachovat ImageIndex
    }
}

# Kontrola kolize
function Test-Collision {
    param($piece, $x, $y)
    
    $rows = $piece.Shape.Count
    $cols = $piece.Shape[0].Count
    
    for ($i = 0; $i -lt $rows; $i++) {
        for ($j = 0; $j -lt $cols; $j++) {
            if ($piece.Shape[$i][$j] -eq 1) {
                $boardX = $x + $j
                $boardY = $y + $i
                
                if ($boardX -lt 0 -or $boardX -ge $script:boardWidth -or
                    $boardY -ge $script:boardHeight) {
                    return $true
                }
                
                if ($boardY -ge 0 -and $script:gameBoard[$boardY][$boardX] -ne 0) {
                    return $true
                }
            }
        }
    }
    return $false
}

# Umístění kostky na desku
function Place-Piece {
    $rows = $script:currentPiece.Shape.Count
    $cols = $script:currentPiece.Shape[0].Count
    
    for ($i = 0; $i -lt $rows; $i++) {
        for ($j = 0; $j -lt $cols; $j++) {
            if ($script:currentPiece.Shape[$i][$j] -eq 1) {
                $boardX = $script:currentX + $j
                $boardY = $script:currentY + $i
                if ($boardY -ge 0) {
                    $script:gameBoard[$boardY][$boardX] = $script:currentPiece.Index + 1
                    # NOVÉ - uložit index obrázku
                    $script:blockImageMap[$boardY][$boardX] = $script:currentPiece.ImageIndex
                }
            }
        }
    }
}

# Kontrola a odstranění plných řádků
function Clear-Lines {
    $linesCleared = 0
    
    for ($i = $script:boardHeight - 1; $i -ge 0; $i--) {
        $full = $true
        for ($j = 0; $j -lt $script:boardWidth; $j++) {
            if ($script:gameBoard[$i][$j] -eq 0) {
                $full = $false
                break
            }
        }
        
        if ($full) {
            $linesCleared++
            # Odstranění řádku z gameBoard
            $script:gameBoard = $script:gameBoard[0..($i-1)] + $script:gameBoard[($i+1)..($script:boardHeight-1)]
            # NOVÉ - odstranění řádku z blockImageMap
            $script:blockImageMap = $script:blockImageMap[0..($i-1)] + $script:blockImageMap[($i+1)..($script:boardHeight-1)]
            
            # Přidání nového prázdného řádku nahoře
            $newRow = @()
            $newImageRow = @()
            for ($j = 0; $j -lt $script:boardWidth; $j++) {
                $newRow += 0
                $newImageRow += -1
            }
            $script:gameBoard = ,@($newRow) + $script:gameBoard
            $script:blockImageMap = ,@($newImageRow) + $script:blockImageMap
            $i++  # Zkontrolovat stejný řádek znovu
        }
    }
    
    if ($linesCleared -gt 0) {
        $script:lines += $linesCleared
        $script:score += $linesCleared * 100 * $script:level
        $script:level = [Math]::Floor($script:lines / 10) + 1
        
        # Přehrát random zvuk při odstranění řádku
        Play-KillRowSound
    }
}

# Vytvoření GUI
$form = New-Object System.Windows.Forms.Form
$form.Text = "PowerShell Tetris"
$form.Width = 500
$form.Height = 600
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.BackColor = [System.Drawing.Color]::FromArgb(64, 64, 64)
$form.KeyPreview = $true  # DŮLEŽITÉ - Umožňuje zachycení kláves!

# Kliknutí kamkoliv na formulář vrátí focus
$form.Add_Click({
    $form.ActiveControl = $null
    $form.Focus()
})

# Přepsání ProcessCmdKey pro zachycení kláves i když jiný control má focus
$form.Add_PreviewKeyDown({
    param($sender, $e)
    
    # Označit klávesu jako zpracovanou, aby ji nezachytil jiný control
    $e.IsInputKey = $true
})

# Logo panel (vlevo nahoře)
$logoPanel = New-Object System.Windows.Forms.PictureBox
$logoPanel.Location = New-Object System.Drawing.Point(20, 20)
$logoPanel.Size = New-Object System.Drawing.Size(100, 60)
$logoPanel.SizeMode = 'Zoom'
$logoPanel.BackColor = [System.Drawing.Color]::Transparent
if (Test-Path $script:logoImagePath) {
    try {
        $logoPanel.Image = [System.Drawing.Image]::FromFile($script:logoImagePath)
    } catch {
        Write-Host "Nepodařilo se načíst logo: $_"
    }
}
$form.Controls.Add($logoPanel)

# Panel pro kreslení
$gamePanel = New-Object System.Windows.Forms.Panel
$gamePanel.Location = New-Object System.Drawing.Point(20, 90)
$gamePanel.Size = New-Object System.Drawing.Size(($script:blockSize * $script:boardWidth + 2), ($script:blockSize * $script:boardHeight + 2))
$gamePanel.BorderStyle = 'FixedSingle'
$gamePanel.BackColor = [System.Drawing.Color]::FromArgb(200, 200, 200)
$gamePanel.TabStop = $false  # Panel nemůže získat focus

# DŮLEŽITÉ - Zapnout Double Buffering pro odstranění blikání!
$gamePanel.GetType().GetProperty("DoubleBuffered", [System.Reflection.BindingFlags]::Instance -bor [System.Reflection.BindingFlags]::NonPublic).SetValue($gamePanel, $true, $null)

$form.Controls.Add($gamePanel)

# Přidání obsluhy kliknutí na panel - vrátí focus na formulář
$gamePanel.Add_Click({
    $form.ActiveControl = $null
    $form.Focus()
})

# Přidání MouseEnter - když myš přejede přes panel, vrátí focus
$gamePanel.Add_MouseEnter({
    $form.ActiveControl = $null
    $form.Focus()
})

# Načtení obrázku kostky (jedna hlavní cesta pro zpětnou kompatibilitu)
$blockImage = $null
if (Test-Path $script:blockImagePath) {
    try {
        $blockImage = [System.Drawing.Image]::FromFile($script:blockImagePath)
    } catch {
        Write-Host "Nepodařilo se načíst obrázek kostky: $_"
    }
}

# Načtení více obrázků bloků ze složky (pro random výběr)
$script:blockImages = @()
if (Test-Path $script:blockImagesFolder) {
    try {
        Write-Host "Načítám obrázky ze složky: $script:blockImagesFolder"
        
        # Načtení PNG souborů
        $pngFiles = Get-ChildItem -Path $script:blockImagesFolder -Filter "*.png" -ErrorAction SilentlyContinue
        # Načtení JPG souborů
        $jpgFiles = Get-ChildItem -Path $script:blockImagesFolder -Filter "*.jpg" -ErrorAction SilentlyContinue
        $jpegFiles = Get-ChildItem -Path $script:blockImagesFolder -Filter "*.jpeg" -ErrorAction SilentlyContinue
        
        # Spojit všechny soubory
        $imageFiles = $pngFiles + $jpgFiles + $jpegFiles
        
        Write-Host "Nalezeno souborů: $($imageFiles.Count)"
        
        foreach ($imgFile in $imageFiles) {
            try {
                $img = [System.Drawing.Image]::FromFile($imgFile.FullName)
                $script:blockImages += $img
                Write-Host "  ✓ Načten obrázek: $($imgFile.Name)"
            } catch {
                Write-Host "  ✗ Chyba při načítání $($imgFile.Name): $_"
            }
        }
        Write-Host "Celkem načteno obrázků bloků: $($script:blockImages.Count)"
    } catch {
        Write-Host "Chyba při načítání obrázků ze složky: $_"
    }
} else {
    Write-Host "Složka nenalezena: $script:blockImagesFolder"
}

# Pokud nejsou načteny žádné obrázky ze složky, použij hlavní obrázek
if ($script:blockImages.Count -eq 0 -and $blockImage) {
    Write-Host "Používám záložní obrázek: $script:blockImagePath"
    $script:blockImages += $blockImage
}

# Info panel
$infoPanel = New-Object System.Windows.Forms.Panel
$infoPanel.Location = New-Object System.Drawing.Point(270, 20)
$infoPanel.Size = New-Object System.Drawing.Size(200, 300)
$infoPanel.BackColor = [System.Drawing.Color]::FromArgb(80, 80, 80)
$form.Controls.Add($infoPanel)

# Skóre
$scoreLabel = New-Object System.Windows.Forms.Label
$scoreLabel.Location = New-Object System.Drawing.Point(10, 10)
$scoreLabel.Size = New-Object System.Drawing.Size(180, 60)
$scoreLabel.ForeColor = [System.Drawing.Color]::White
$scoreLabel.Font = New-Object System.Drawing.Font("Arial", 10, [System.Drawing.FontStyle]::Bold)
$scoreLabel.Text = "Skóre: 0`nŘádky: 0`nLevel: 1"
$infoPanel.Controls.Add($scoreLabel)

# Next piece label
$nextLabel = New-Object System.Windows.Forms.Label
$nextLabel.Location = New-Object System.Drawing.Point(10, 80)
$nextLabel.Size = New-Object System.Drawing.Size(180, 20)
$nextLabel.ForeColor = [System.Drawing.Color]::White
$nextLabel.Font = New-Object System.Drawing.Font("Arial", 10, [System.Drawing.FontStyle]::Bold)
$nextLabel.Text = "Další:"
$infoPanel.Controls.Add($nextLabel)

# Next piece panel
$nextPanel = New-Object System.Windows.Forms.Panel
$nextPanel.Location = New-Object System.Drawing.Point(10, 105)
$nextPanel.Size = New-Object System.Drawing.Size(110, 110)
$nextPanel.BackColor = [System.Drawing.Color]::FromArgb(100, 100, 100)
$nextPanel.BorderStyle = 'FixedSingle'

# Zapnout Double Buffering i pro next panel
$nextPanel.GetType().GetProperty("DoubleBuffered", [System.Reflection.BindingFlags]::Instance -bor [System.Reflection.BindingFlags]::NonPublic).SetValue($nextPanel, $true, $null)

$infoPanel.Controls.Add($nextPanel)

# Ovládání label
$controlsLabel = New-Object System.Windows.Forms.Label
$controlsLabel.Location = New-Object System.Drawing.Point(130, 25)
$controlsLabel.Size = New-Object System.Drawing.Size(130, 50)
$controlsLabel.ForeColor = [System.Drawing.Color]::White
$controlsLabel.Font = New-Object System.Drawing.Font("Arial", 8)
$controlsLabel.Text = "← → : Pohyb`n↓ : Rychlý pád`n↑/Mezerník: Otočení`nP : Pauza | R : Restart"
$form.Controls.Add($controlsLabel)

# Tlačítko pro hudbu
$musicButton = New-Object System.Windows.Forms.Button
$musicButton.Location = New-Object System.Drawing.Point(10, 225)
$musicButton.Size = New-Object System.Drawing.Size(180, 30)
$musicButton.Text = "♪ Zapnout hudbu"
$musicButton.BackColor = [System.Drawing.Color]::FromArgb(100, 100, 100)
$musicButton.ForeColor = [System.Drawing.Color]::White
$musicButton.FlatStyle = 'Flat'
$musicButton.TabStop = $false  # DŮLEŽITÉ - Tlačítko nemůže získat focus!
$musicButton.Add_Click({
    if ($script:musicPlaying) {
        Stop-BackgroundMusic
        $musicButton.Text = "♪ Zapnout hudbu"
    } else {
        Start-BackgroundMusic
        $musicButton.Text = "♪ Vypnout hudbu"
    }
    # DŮLEŽITÉ: Uvolnit focus z tlačítka a vrátit na formulář
    $form.ActiveControl = $null
    $gamePanel.Focus()
    $form.Focus()
})
$infoPanel.Controls.Add($musicButton)

# Funkce pro vykreslení herní plochy
$gamePanel.Add_Paint({
    param($sender, $e)
    
    $g = $e.Graphics
    $g.Clear([System.Drawing.Color]::FromArgb(200, 200, 200))
    
    # Vykreslení herní desky
    for ($i = 0; $i -lt $script:boardHeight; $i++) {
        for ($j = 0; $j -lt $script:boardWidth; $j++) {
            if ($script:gameBoard[$i][$j] -ne 0) {
                $x = $j * $script:blockSize
                $y = $i * $script:blockSize
                
                $colorIndex = $script:gameBoard[$i][$j] - 1
                $brush = New-Object System.Drawing.SolidBrush($script:pieceColors[$colorIndex])
                $g.FillRectangle($brush, $x, $y, $script:blockSize, $script:blockSize)
                
                # Pokud máme obrázky, použij ULOŽENÝ index (ne random!)
                if ($script:blockImages.Count -gt 0) {
                    try {
                        $imageIndex = $script:blockImageMap[$i][$j]
                        if ($imageIndex -ge 0 -and $imageIndex -lt $script:blockImages.Count) {
                            $blockImg = $script:blockImages[$imageIndex]
                            $g.DrawImage($blockImg, $x, $y, $script:blockSize, $script:blockSize)
                        }
                    } catch {}
                }
                
                $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::Black, 1)
                $g.DrawRectangle($pen, $x, $y, $script:blockSize, $script:blockSize)
                $pen.Dispose()
                $brush.Dispose()
            }
        }
    }
    
    # Vykreslení aktuální kostky
    if ($script:currentPiece -and -not $script:gameOver -and -not $script:isPaused) {
        $rows = $script:currentPiece.Shape.Count
        $cols = $script:currentPiece.Shape[0].Count
        
        for ($i = 0; $i -lt $rows; $i++) {
            for ($j = 0; $j -lt $cols; $j++) {
                if ($script:currentPiece.Shape[$i][$j] -eq 1) {
                    $boardY = $script:currentY + $i
                    if ($boardY -ge 0) {
                        $x = ($script:currentX + $j) * $script:blockSize
                        $y = $boardY * $script:blockSize
                        
                        $brush = New-Object System.Drawing.SolidBrush($script:currentPiece.Color)
                        $g.FillRectangle($brush, $x, $y, $script:blockSize, $script:blockSize)
                        
                        # Pokud máme obrázky, použij ULOŽENÝ index z currentPiece
                        if ($script:blockImages.Count -gt 0) {
                            try {
                                $imageIndex = $script:currentPiece.ImageIndex
                                if ($imageIndex -ge 0 -and $imageIndex -lt $script:blockImages.Count) {
                                    $blockImg = $script:blockImages[$imageIndex]
                                    $g.DrawImage($blockImg, $x, $y, $script:blockSize, $script:blockSize)
                                }
                            } catch {}
                        }
                        
                        $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::Black, 1)
                        $g.DrawRectangle($pen, $x, $y, $script:blockSize, $script:blockSize)
                        $pen.Dispose()
                        $brush.Dispose()
                    }
                }
            }
        }
    }
    
    # Pokud je game over
    if ($script:gameOver) {
        $font = New-Object System.Drawing.Font("Arial", 18, [System.Drawing.FontStyle]::Bold)
        $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::Red)
        $text = "GAME OVER"
        $size = $g.MeasureString($text, $font)
        $x = ($gamePanel.Width - $size.Width) / 2
        $y = ($gamePanel.Height - $size.Height) / 2
        
        $bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(200, 0, 0, 0))
        $g.FillRectangle($bgBrush, $x - 10, $y - 10, $size.Width + 20, $size.Height + 20)
        
        $g.DrawString($text, $font, $brush, $x, $y)
        $font.Dispose()
        $brush.Dispose()
        $bgBrush.Dispose()
    }
    
    # Pokud je pauza
    if ($script:isPaused -and -not $script:gameOver) {
        $font = New-Object System.Drawing.Font("Arial", 18, [System.Drawing.FontStyle]::Bold)
        $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::Yellow)
        $text = "PAUZA"
        $size = $g.MeasureString($text, $font)
        $x = ($gamePanel.Width - $size.Width) / 2
        $y = ($gamePanel.Height - $size.Height) / 2
        
        $bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(200, 0, 0, 0))
        $g.FillRectangle($bgBrush, $x - 10, $y - 10, $size.Width + 20, $size.Height + 20)
        
        $g.DrawString($text, $font, $brush, $x, $y)
        $font.Dispose()
        $brush.Dispose()
        $bgBrush.Dispose()
    }
})

# Funkce pro vykreslení další kostky
$nextPanel.Add_Paint({
    param($sender, $e)
    
    $g = $e.Graphics
    $g.Clear([System.Drawing.Color]::FromArgb(100, 100, 100))
    
    if ($script:nextPiece) {
        $rows = $script:nextPiece.Shape.Count
        $cols = $script:nextPiece.Shape[0].Count
        $blockSize = 22
        
        $offsetX = ($nextPanel.Width - ($cols * $blockSize)) / 2
        $offsetY = ($nextPanel.Height - ($rows * $blockSize)) / 2
        
        for ($i = 0; $i -lt $rows; $i++) {
            for ($j = 0; $j -lt $cols; $j++) {
                if ($script:nextPiece.Shape[$i][$j] -eq 1) {
                    $x = $offsetX + ($j * $blockSize)
                    $y = $offsetY + ($i * $blockSize)
                    
                    $brush = New-Object System.Drawing.SolidBrush($script:nextPiece.Color)
                    $g.FillRectangle($brush, $x, $y, $blockSize, $blockSize)
                    
                    # Pokud máme obrázky, použij ULOŽENÝ index z nextPiece
                    if ($script:blockImages.Count -gt 0) {
                        try {
                            $imageIndex = $script:nextPiece.ImageIndex
                            if ($imageIndex -ge 0 -and $imageIndex -lt $script:blockImages.Count) {
                                $blockImg = $script:blockImages[$imageIndex]
                                $g.DrawImage($blockImg, $x, $y, $blockSize, $blockSize)
                            }
                        } catch {}
                    }
                    
                    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::Black, 1)
                    $g.DrawRectangle($pen, $x, $y, $blockSize, $blockSize)
                    $pen.Dispose()
                    $brush.Dispose()
                }
            }
        }
    }
})

# Timer pro hru
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 500
$timer.Add_Tick({
    try {
        # Kontrola, zda formulář není disposed
        if ($form.IsDisposed -or -not $form.Visible) {
            $timer.Stop()
            return
        }
        
        if (-not $script:gameOver -and -not $script:isPaused) {
            # Pohyb kostky dolů
            if (-not (Test-Collision $script:currentPiece ($script:currentX) ($script:currentY + 1))) {
                $script:currentY++
            } else {
                # Umístění kostky
                Place-Piece
                Clear-Lines
                
                # Nová kostka
                $script:currentPiece = $script:nextPiece
                $script:nextPiece = New-Piece
                $script:currentX = [Math]::Floor($script:boardWidth / 2) - 1
                $script:currentY = 0
                
                # Kontrola game over
                if (Test-Collision $script:currentPiece $script:currentX $script:currentY) {
                    $script:gameOver = $true
                    $timer.Stop()
                    Stop-BackgroundMusic
                }
            }
            
            # Aktualizace rychlosti podle levelu
            $timer.Interval = [Math]::Max(100, 500 - ($script:level * 50))
            
            # Aktualizace skóre
            $scoreLabel.Text = "Skóre: $($script:score)`nŘádky: $($script:lines)`nLevel: $($script:level)"
            
            $gamePanel.Invalidate()
            $nextPanel.Invalidate()
        }
    } catch {
        # Zachytit jakoukoli chybu v timeru a zastavit ho
        Write-Host "Chyba v timeru: $_"
        $timer.Stop()
    }
})

# Obsluha klávesnice
$form.Add_KeyDown({
    param($sender, $e)
    
    if ($script:gameOver -and $e.KeyCode -eq 'R') {
        # Restart hry
        Initialize-GameBoard
        $script:currentPiece = New-Piece
        $script:nextPiece = New-Piece
        $script:currentX = [Math]::Floor($script:boardWidth / 2) - 1
        $script:currentY = 0
        $script:score = 0
        $script:lines = 0
        $script:level = 1
        $script:gameOver = $false
        $script:isPaused = $false
        $timer.Start()
        if ($script:musicPlaying) {
            Start-BackgroundMusic
        }
        $gamePanel.Invalidate()
        $nextPanel.Invalidate()
        return
    }
    
    if ($e.KeyCode -eq 'P') {
        $script:isPaused = -not $script:isPaused
        $gamePanel.Invalidate()
        return
    }
    
    if ($script:gameOver -or $script:isPaused) {
        return
    }
    
    switch ($e.KeyCode) {
        'Left' {
            if (-not (Test-Collision $script:currentPiece ($script:currentX - 1) $script:currentY)) {
                $script:currentX--
                $gamePanel.Invalidate()
            }
        }
        'Right' {
            if (-not (Test-Collision $script:currentPiece ($script:currentX + 1) $script:currentY)) {
                $script:currentX++
                $gamePanel.Invalidate()
            }
        }
        'Down' {
            if (-not (Test-Collision $script:currentPiece $script:currentX ($script:currentY + 1))) {
                $script:currentY++
                $script:score += 1
                $gamePanel.Invalidate()
            }
        }
        'Up' {
            $rotated = Rotate-Piece $script:currentPiece
            if (-not (Test-Collision $rotated $script:currentX $script:currentY)) {
                $script:currentPiece = $rotated
                $gamePanel.Invalidate()
            }
        }
        'Space' {
            $rotated = Rotate-Piece $script:currentPiece
            if (-not (Test-Collision $rotated $script:currentX $script:currentY)) {
                $script:currentPiece = $rotated
                $gamePanel.Invalidate()
            }
        }
    }
})

# Cleanup při zavření
$form.Add_FormClosing({
    try {
        # Zastavit timer jako první věc
        if ($timer) {
            $timer.Stop()
        }
        
        # Zastavit hudbu
        Stop-BackgroundMusic
        
        # Zastavit všechny sound playery
        foreach ($player in $script:soundPlayers) {
            try {
                if ($player) {
                    $player.controls.stop()
                }
            } catch {
                # Ignorovat chyby při zavírání
            }
        }
        $script:soundPlayers.Clear()
        
        # Dispose timer
        if ($timer) {
            $timer.Dispose()
        }
        
        # Uvolnění všech načtených obrázků
        foreach ($img in $script:blockImages) {
            try {
                if ($img) { $img.Dispose() }
            } catch {}
        }
        
        # Uvolnění loga
        try {
            if ($logoPanel.Image) { $logoPanel.Image.Dispose() }
        } catch {}
        
    } catch {
        Write-Host "Chyba při zavírání: $_"
    }
})

# Inicializace hry
Initialize-GameBoard
$script:currentPiece = New-Piece
$script:nextPiece = New-Piece
$script:currentX = [Math]::Floor($script:boardWidth / 2) - 1
$script:currentY = 0

# Spuštění hry
$timer.Start()
$form.Add_Shown({
    $form.Activate()
    $form.Focus()  # Explicitně nastavit focus na formulář
    Write-Host "Hra spuštěna - formulář má focus"
})
[void]$form.ShowDialog()

# Cleanup
try {
    Stop-BackgroundMusic
    if ($timer) {
        $timer.Dispose()
    }
    # Uvolnění všech načtených obrázků
    foreach ($img in $script:blockImages) {
        try {
            if ($img) { $img.Dispose() }
        } catch {}
    }
    $form.Dispose()
} catch {
    Write-Host "Chyba při finálním cleanup: $_"
}