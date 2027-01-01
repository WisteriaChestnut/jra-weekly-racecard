function Convert-AppColor([Drawing.Color]$color,[bool]$inverse) {
    if (!$inverse -or $color.IsEmpty -or !$color.A) { return $color }
    return [Drawing.Color]::FromArgb($color.A,(255-$color.R),(255-$color.G),(255-$color.B))
}

function Get-WindowPalette($control) {
    $entry=@{
        Control=$control; Back=$control.BackColor; Fore=$control.ForeColor; Appearance=$null
    }
    if ($control -is [Windows.Forms.ButtonBase]) {
        $flat=$control.FlatAppearance
        $entry.Appearance=@{
            Border=$flat.BorderColor; Hover=$flat.MouseOverBackColor; Down=$flat.MouseDownBackColor; Checked=$flat.CheckedBackColor
        }
    }
    $entry
    foreach ($child in $control.Controls) { Get-WindowPalette $child }
}

function Set-WindowPalette($entries,[bool]$inverse) {
    foreach ($entry in $entries) {
        $control=$entry.Control
        $control.BackColor=Convert-AppColor $entry.Back $inverse
        $control.ForeColor=Convert-AppColor $entry.Fore $inverse
        if ($entry.Appearance) {
            $flat=$control.FlatAppearance
            $flat.BorderColor=Convert-AppColor $entry.Appearance.Border $inverse
            $flat.MouseOverBackColor=Convert-AppColor $entry.Appearance.Hover $inverse
            $flat.MouseDownBackColor=Convert-AppColor $entry.Appearance.Down $inverse
            $flat.CheckedBackColor=Convert-AppColor $entry.Appearance.Checked $inverse
        }
    }
}
