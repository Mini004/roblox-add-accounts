# Roblox: add accounts

Signs a list of **your own** Roblox accounts in, one after the other, and gives you their cookies.

For each account it opens a private window of your own Chrome and fills in the name and password. You press the login button and do any check Roblox shows. It does not solve or skip those checks.

> **A cookie is a full login to its account.** Anyone who has it can use the account without the password. Never send your cookies or the text file to anyone, and only paste them into programs you trust.

## You need

- Windows 10 or 11
- [Google Chrome](https://www.google.com/chrome/)

Nothing else to install.

## Get it

1. On this page, click **Code**, then **Download ZIP**.
2. Right-click the ZIP and choose **Extract All**. It does not work from inside the ZIP.

## Use it

1. Make a list with one account per line, name first, then the password:

   ```
   FirstAccount,password1
   SecondAccount,password2
   ```

2. Copy the list, then double-click **Add accounts.cmd**. You can also save the list as a text file and drop it on **Add accounts.cmd**.
3. Chrome opens with the first account filled in. Press **Log In** or **Sign in**, and do any check Roblox shows.
4. Once you are signed in, the window closes and the next account opens. The black window counts your cookies.
5. At the end, all cookies are on your clipboard, with an empty line between them. Paste them where you need them.
6. Press Enter in the black window to clear the clipboard.
7. Delete `roblox cookies.txt` when you no longer need it.

If Windows warns you about the file, that is because it was downloaded and is not signed. You can open both files in Notepad and read them before you run them.

## Good to know

| You want to | Do this |
| --- | --- |
| Skip an account | Close its Chrome window |
| Stop early | Click the black window and press **S**. It tells you where to start next time |
| Get the cookies later | Open `roblox cookies.txt`, next to **Add accounts.cmd**. Every cookie is saved there as soon as its account is signed in |

- New cookies are added below the old ones in the text file.
- Don't log the accounts out on Roblox afterwards: that makes their cookies useless.
- Name and password can also be separated by `:`, `;` or a tab. Quotes around them are fine.

## If something goes wrong

| You see | What to do |
| --- | --- |
| `No accounts found` | The list was not on the clipboard. Copy it again and restart |
| `Not read as name,pass: line 3` | Fix that line. A name has 3 to 20 letters, numbers or `_` |
| `Could not fill in the page` | Type the name and password yourself. The cookie is still picked up |
| `Google Chrome was not found` | Install Chrome and restart |
| Roblox refuses the login | The password is wrong, the account is locked, or there were too many logins in a short time. Wait a while and try one account |

## What it does with your data

- Your list and your cookies stay on your PC. The script only opens Roblox's login page.
- It never saves your passwords.
- It saves the cookies as plain text in `roblox cookies.txt`, until you delete that file.
- Each account gets a fresh Chrome profile, which is deleted when its window closes. Your normal Chrome is not touched.

## Tests

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests.ps1 -Live
```

`-Live` also opens Roblox's real login page with a made-up name. It never submits it.

Not made by or connected to Roblox.
