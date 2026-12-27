(() => {
  "use strict";

  const config = window.TS3_CONFIG || {};
  const name =
    typeof config.name === "string" && config.name.trim()
      ? config.name.trim()
      : "Teamspeak Server";
  const host =
    (typeof config.host === "string" && config.host.trim()) ||
    location.hostname ||
    "localhost";
  const port =
    Number.isInteger(config.port) && config.port > 0 && config.port < 65536
      ? config.port
      : 9987;
  const notice = typeof config.notice === "string" ? config.notice.trim() : null;

  const isIPv6 = host.includes(":") && !host.startsWith("[") && host.split(":").length > 2;
  const displayHost = isIPv6 ? `[${host}]` : host;
  const connectUrl = `ts3server://${displayHost}?port=${port}`;

  document.title = `${name} · TeamSpeak 3`;

  const metaDescription = document.querySelector('meta[name="description"]');
  if (metaDescription) {
    metaDescription.content = `${name}：TeamSpeak 3 语音服务器连接指南，服务器地址 ${displayHost}，端口 ${port}。`;
  }

  document.querySelectorAll('[data-bind="name"]').forEach((el) => {
    el.textContent = name;
  });
  document.querySelectorAll('[data-bind="host"]').forEach((el) => {
    el.textContent = displayHost;
  });
  document.querySelectorAll('[data-bind="port"]').forEach((el) => {
    el.textContent = String(port);
  });

  const connectLink = document.querySelector("[data-connect]");
  if (connectLink) {
    connectLink.href = connectUrl;
  }

  const noticeEl = document.getElementById("notice");
  const noticeText = document.getElementById("notice-text");
  if (noticeEl && noticeText && notice !== null) {
    if (notice) {
      noticeText.textContent = notice;
      noticeEl.hidden = false;
    } else {
      noticeEl.hidden = true;
    }
  }

  const toast = document.getElementById("toast");
  let toastTimer;

  function showToast(message) {
    if (!toast) return;
    toast.textContent = message;
    toast.classList.add("is-visible");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => {
      toast.classList.remove("is-visible");
      toast.textContent = "";
    }, 1800);
  }

  function legacyCopy(text) {
    const previousFocus = document.activeElement;
    const field = Object.assign(document.createElement("textarea"), { value: text });
    field.setAttribute("readonly", "");
    field.style.cssText = "position:fixed;top:0;left:0;opacity:0";
    document.body.append(field);
    field.select();
    let ok = false;
    try {
      ok = document.execCommand("copy");
    } catch {
      ok = false;
    }
    field.remove();
    if (previousFocus instanceof HTMLElement) {
      previousFocus.focus({ preventScroll: true });
    }
    return ok;
  }

  async function copyText(text) {
    if (navigator.clipboard && window.isSecureContext) {
      try {
        await navigator.clipboard.writeText(text);
        return true;
      } catch {
        // Fall through to the legacy path when clipboard access is denied.
      }
    }
    return legacyCopy(text);
  }

  const timers = new WeakMap();

  function selectText(element) {
    if (!element) return;
    const selection = window.getSelection();
    if (!selection) return;
    const range = document.createRange();
    range.selectNodeContents(element);
    selection.removeAllRanges();
    selection.addRange(range);
  }

  async function copyFrom(button, target) {
    const text = target
      ? target.matches("input, textarea")
        ? target.value
        : target.innerText.trim()
      : "";
    if (!text) return;

    const label = button.querySelector("[data-label]") || button;
    const original = button.dataset.label || label.textContent.trim();
    button.dataset.label = original;

    const ok = await copyText(text);

    clearTimeout(timers.get(button));
    button.removeAttribute("data-copied");
    button.removeAttribute("data-failed");
    button.setAttribute(ok ? "data-copied" : "data-failed", "");
    label.textContent = ok ? "已复制" : "复制失败";
    if (ok) {
      showToast("已复制到剪贴板");
    } else {
      selectText(target);
      showToast("复制失败，已选中文本，请按 Ctrl+C");
    }

    timers.set(
      button,
      setTimeout(() => {
        button.removeAttribute("data-copied");
        button.removeAttribute("data-failed");
        label.textContent = original;
      }, 1600)
    );
  }

  document.addEventListener(
    "command",
    (event) => {
      if (event.command === "--copy") {
        copyFrom(event.source, event.target);
      }
    },
    true
  );

  if (!("CommandEvent" in window)) {
    document.addEventListener("click", (event) => {
      if (event.defaultPrevented) return;
      const button =
        event.target instanceof Element
          ? event.target.closest('button[command="--copy"]')
          : null;
      if (!button) return;
      const target = document.getElementById(button.getAttribute("commandfor"));
      if (target) copyFrom(button, target);
    });
  }
})();
