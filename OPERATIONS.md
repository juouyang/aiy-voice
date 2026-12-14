# AIY Voice 維運手冊

這份文件讓維護者只靠 public repository 與 AIY Raspberry Pi 就能接手。以下命令預設直接在 Pi 本機執行，不假設任何特定管理電腦或私人網路。

## 架構與檔案

```text
AIY button / microphone
        ↓
aiy-button-daemon.service
        ↓
OpenAI Realtime API
        ├── direct speech response
        └── optional Responses hosted web search
        ↓
AIY speaker
```

Git 管理的 runtime：

- `aiy_button_daemon.py`：唯一 GPIO owner 與互動狀態機
- `openai_realtime_voice.py`：Realtime WebSocket、音訊轉換與選擇性 web search
- `aiy_button_echo.py`：錄音、Echo 與播放處理
- `button_shutdown_guard.py`：長按警告與安全關機
- `run-button-daemon.sh`：載入私有設定並啟動 daemon
- `systemd/aiy-button-daemon.service`：可移植的 unit template
- `install-service.sh`：依使用者與 clone 路徑安裝 unit
- `assets/`：固定提示音

不進 Git 的裝置資料：

```text
~/.config/aiy-voice/openai.env
~/.config/aiy-voice/assistant-profile.md
~/.config/aiy-voice/ntfy.env
~/.config/aiy-voice/output-volume.env
~/.aiy_volume.env
```

前三個檔案應為 mode `600`；最後一個檔案只在用 `volume.sh` 自訂底層播放或麥克風 gain 後出現。API key 與私人背景需另存在密碼管理器或加密備份；clone repository 不會也不應恢復秘密。

## 日常檢查

```bash
systemctl is-enabled aiy-button-daemon.service
systemctl is-active aiy-button-daemon.service
systemctl --no-pager --full status aiy-button-daemon.service
journalctl -u aiy-button-daemon.service -n 100 --no-pager
```

啟動紀錄應顯示 `AI runtime: OpenAI Realtime`。

## 安全更新

先確認沒有未保存的本機修改：

```bash
cd ~/aiy-voice
git status --short
git fetch --tags origin
git pull --ff-only
~/.venvs/aiy/bin/pip install -r requirements.txt
~/.venvs/aiy/bin/python -m py_compile \
  aiy_button_daemon.py openai_realtime_voice.py \
  aiy_button_echo.py button_shutdown_guard.py
sudo systemctl restart aiy-button-daemon.service
systemctl is-active aiy-button-daemon.service
journalctl -u aiy-button-daemon.service -n 50 --no-pager
```

接著做一次完整現場驗收：錄音、第二次短按停止、Echo、AI 回覆、播放期間短按取消、音量手勢，以及在安全前提下驗證長按取消警告。

## 還原

更新前先記錄目前 commit：

```bash
cd ~/aiy-voice
git rev-parse HEAD
```

若新版無法使用，可先把 service 停在已知 commit 的 detached checkout，不覆寫私人設定：

```bash
sudo systemctl stop aiy-button-daemon.service
git switch --detach <known-good-commit-or-tag>
~/.venvs/aiy/bin/pip install -r requirements.txt
sudo systemctl start aiy-button-daemon.service
```

確認後再建立修復 branch 或切回 `main`。OpenAI-only 改造前的完整基線 tag 是 `baseline-before-openai-only-20261214`。

## 重新安裝 service

repository 移動、使用者變更或重新安裝 OS 後，不要手動寫死 unit 路徑，直接執行：

```bash
cd ~/aiy-voice
./install-service.sh
```

安裝器會產生 `/etc/systemd/system/aiy-button-daemon.service` 並立即啟用。另需重新建立 `/etc/sudoers.d/aiy-button-daemon` 的單一 `/sbin/shutdown -h now` 權限。

## 常見問題

### Service 啟動失敗

```bash
journalctl -u aiy-button-daemon.service -b --no-pager
test -r ~/.config/aiy-voice/openai.env
stat -c '%a %n' ~/.config/aiy-voice/openai.env
~/.venvs/aiy/bin/python -c 'import websocket; print(websocket.__version__)'
```

### 找不到 Voice HAT 或沒有聲音

```bash
aplay -l
arecord -l
cat /proc/asound/cards
~/aiy-voice/run-echo.sh
```

### 按鈕或 LED 無反應

```bash
gpiodetect
gpioinfo gpiochip0
```

可在 `openai.env` 暫時設 `AIY_BUTTON_TRACE=true`、重啟 service，再從 journal 查看 edge；問題釐清後關閉。

### 第二次短按沒有停止錄音

先看 trace 是否收到完整的 press/release edge，並確認只有 `aiy-button-daemon.service` 使用 GPIO：

```bash
pgrep -af 'aiy_button_daemon|aiy_button_echo|button_shutdown_guard|gpiomon|gpioset'
```

不要同時手動執行 PoC 與 daemon；應使用 `run-echo.sh` 或 `run-shutdown-guard.sh`，它們會負責暫停與恢復 service。

### 網路或 OpenAI API 失敗

確認 Pi 能使用 HTTPS 連外與系統時間正確，再查看 journal 中的 Realtime HTTP/WebSocket 錯誤。語音助理不需要連到任何內網主機；若一般 Internet 正常，請檢查 API key、帳號額度、模型權限與 OpenAI 服務狀態。

## OS 升級前清單

1. 確認所有程式 commit 與 tag 已推送到 remote。
2. 將 `~/.config/aiy-voice/` 放入加密備份；不要提交 Git。
3. 記錄 `git rev-parse HEAD`、Python 版本與 `pip freeze`。
4. 升級後重新 clone、建立 venv、還原私有設定、執行 `install-service.sh`。
5. 依「安全更新」章節做完整現場驗收。
