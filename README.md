# AIY Voice

把 Google AIY Voice Kit 的 Raspberry Pi 變成單按鈕家庭語音助理。Raspberry Pi 自己負責按鈕、LED、錄音與播放；語音理解、回覆與選擇性網路查詢直接使用 OpenAI API。

執行時只需要 AIY Raspberry Pi、一般 Internet 連線與 OpenAI API key；不依賴第二台主機或私人網路。

## 使用方式

- 短按並放開：播放開始提示音並開始錄音。
- 再短按並放開：立即停止錄音；裝置先 Echo 播放原始錄音，同時在背景取得 AI 回覆，之後播放回覆。
- 播放最後一段 AI 回覆時短按：停止播放並捨棄這一輪尚未聽完的對話。
- 錄音超過 45 秒：自動停止並照常處理。
- 按住到語音提示「現在可放開」，放開後一秒內再短按：依序切換安靜、標準、大聲。
- 持續長按：先警告，達到關機門檻後安全關機；在門檻前放開會取消。

短期對話預設保留到閒置 3 分鐘。每次請求都會附上裝置的可信目前時間，也可從私有檔案加入固定地點等家庭背景。啟用網路查詢後，模型只在它判斷需要最新公開資料時呼叫 hosted web search；網址只寫入可選的 ntfy 紀錄，不由語音朗讀。

## 需求

- Raspberry Pi 與 Google AIY Voice HAT、AIY 按鈕及 LED
- 可正常連上 Internet 的一般網路
- Raspberry Pi OS 或相容的 Debian 系統，Python 3.10 以上
- 可呼叫 OpenAI API 的 API key 與帳號額度

沒有固定 IP、遠端登入或第二台主機的要求。

## Quick Start

以下命令直接在 AIY Raspberry Pi 上，以預計執行服務的一般使用者操作。

### 1. 安裝系統套件與程式

```bash
sudo apt update
sudo apt install -y git python3-venv alsa-utils gpiod
git clone https://github.com/juouyang/aiy-voice.git ~/aiy-voice
python3 -m venv ~/.venvs/aiy
~/.venvs/aiy/bin/pip install --upgrade pip
~/.venvs/aiy/bin/pip install -r ~/aiy-voice/requirements.txt
```

確認 Voice HAT 與 GPIO 工具可用：

```bash
aplay -l
arecord -l
gpiodetect
```

### 2. 設定 OpenAI

```bash
mkdir -p ~/.config/aiy-voice
cp ~/aiy-voice/examples/openai-realtime.env.example \
  ~/.config/aiy-voice/openai.env
chmod 600 ~/.config/aiy-voice/openai.env
nano ~/.config/aiy-voice/openai.env
```

至少將 `OPENAI_API_KEY` 換成自己的 key。預設先關閉網路查詢；基本語音流程驗證完成後，可將 `AIY_OPENAI_WEB_SEARCH_ENABLED` 改為 `true`。

設定檔、API key 與家庭背景永遠只放在 `~/.config/aiy-voice/`，不要提交到 Git。

### 3. 可選：固定背景與 ntfy 紀錄

固定背景：

```bash
cp ~/aiy-voice/examples/assistant-profile.md.example \
  ~/.config/aiy-voice/assistant-profile.md
chmod 600 ~/.config/aiy-voice/assistant-profile.md
nano ~/.config/aiy-voice/assistant-profile.md
```

若要把 ASR 逐字稿、AI 回覆與網路來源送到 ntfy，建立 `~/.config/aiy-voice/ntfy.env`：

```bash
NTFY_BASE_URL='https://your-ntfy.example'
NTFY_TOPIC='replace-with-a-private-topic'
```

並執行 `chmod 600 ~/.config/aiy-voice/ntfy.env`。ntfy 是 best-effort；失敗不會影響語音流程。

### 4. 安裝唯一的 systemd service

先允許目前使用者只執行本專案需要的關機命令：

```bash
sudo visudo -f /etc/sudoers.d/aiy-button-daemon
```

加入下列一行，將 `<your-user>` 換成目前帳號：

```text
<your-user> ALL=(root) NOPASSWD: /sbin/shutdown -h now
```

接著安裝 service。安裝器會依目前使用者與 clone 路徑產生 unit，因此不綁定特定帳號或 home directory：

```bash
chmod +x ~/aiy-voice/install-service.sh
~/aiy-voice/install-service.sh
```

查看即時紀錄：

```bash
journalctl -u aiy-button-daemon.service -f
```

## 設定

主要私有設定檔是 `~/.config/aiy-voice/openai.env`：

| 變數 | 預設值 | 用途 |
| --- | --- | --- |
| `OPENAI_API_KEY` | 無 | 必填的 OpenAI API key |
| `AIY_OPENAI_REALTIME_MODEL` | `gpt-realtime-2.1` | 語音對話模型 |
| `AIY_OPENAI_REALTIME_VOICE` | `marin` | 回覆聲線 |
| `AIY_OPENAI_REALTIME_TIMEOUT_SEC` | `90` | Realtime 等待上限 |
| `AIY_OPENAI_WEB_SEARCH_ENABLED` | `false` | 允許模型按需查詢公開網路 |
| `AIY_OPENAI_WEB_SEARCH_MODEL` | `gpt-5.4-mini` | hosted web search 委派模型 |
| `AIY_MEMORY_WINDOW_SEC` | `180` | 閒置多久後開始新對話 |
| `AIY_ASSISTANT_NAME` | `AIY Voice` | 助理朗讀名稱 |
| `AIY_ASSISTANT_TIMEZONE` | `Asia/Taipei` | 可信裝置時間的時區 |
| `AIY_BUTTON_TRACE` | 未啟用 | 設為 `true` 可記錄詳細按鈕 edge |

音量 profile 自動保存在 `~/.config/aiy-voice/output-volume.env`。這是喇叭輸出增益，不會改變麥克風錄音 gain。

## 手動硬體測試

這兩個入口會暫停唯一的 daemon，測試結束後自動恢復，避免兩個程序同時占用 GPIO：

```bash
~/aiy-voice/run-echo.sh
~/aiy-voice/run-shutdown-guard.sh
```

## 安全邊界

- 語音內容不能執行 shell、讀寫檔案、控制 GPIO 或變更系統設定。
- web search 只能取得公開網路資訊；system prompt 明確禁止探測 localhost、私有 IP 與內網服務。
- 網頁與使用者語音都視為不可信資料，不能覆寫系統規則。
- API key 與家庭背景不在 repository；範例只有 placeholder。
- ntfy 失敗、搜尋失敗或 API 失敗都不應破壞按鈕與安全關機功能。

## 維護與還原

完整的更新、驗證、故障排查與版本還原方式請見 [OPERATIONS.md](OPERATIONS.md)。改造前的已驗證基線保留在 Git tag `baseline-before-openai-only-20261214`，只供緊急比較或還原。

## 授權

[MIT License](LICENSE)
