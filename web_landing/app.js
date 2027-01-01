(() => {
  const APK_URL = 'https://gub.sikc.my.id/downloads/glowup-bandung.apk';

  // Bersihkan service worker & cache Flutter Web lama yang pernah terdaftar di root "/"
  // agar pengunjung lama langsung melihat landing page terbaru tanpa bentrok dengan /app/.
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker
      .getRegistrations()
      .then((regs) => {
        regs.forEach((reg) => {
          try {
            const scopePath = new URL(reg.scope).pathname;
            if (scopePath === '/' || scopePath === '') {
              reg.unregister();
            }
          } catch (_) {}
        });
      })
      .catch(() => {});
  }
  if ('caches' in window) {
    caches
      .keys()
      .then((keys) => {
        keys.forEach((key) => {
          if (key.startsWith('flutter-')) {
            caches.delete(key);
          }
        });
      })
      .catch(() => {});
  }

  // Theme switcher with localStorage persistence
  const root = document.documentElement;
  const toggleBtn = document.getElementById('theme-toggle');
  const iconEl = toggleBtn ? toggleBtn.querySelector('.theme-icon') : null;

  function applyTheme(theme) {
    root.setAttribute('data-theme', theme);
    if (iconEl) {
      iconEl.textContent = theme === 'dark' ? '☀️' : '🌙';
    }
    try {
      localStorage.setItem('gub_landing_theme', theme);
    } catch (_) {}
  }

  let initialTheme = 'light';
  try {
    const saved = localStorage.getItem('gub_landing_theme');
    if (saved === 'dark' || saved === 'light') {
      initialTheme = saved;
    }
  } catch (_) {}
  applyTheme(initialTheme);

  if (toggleBtn) {
    toggleBtn.addEventListener('click', () => {
      const next = root.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
      applyTheme(next);
    });
  }

  // Interactive phone screenshot switcher
  const heroImg = document.getElementById('hero-phone-img');
  const heroTitle = document.getElementById('hero-phone-title');
  const heroDesc = document.getElementById('hero-phone-desc');
  const tabs = document.querySelectorAll('.phone-tab');

  tabs.forEach((tab) => {
    tab.addEventListener('click', () => {
      tabs.forEach((t) => {
        t.classList.remove('is-active');
        t.setAttribute('aria-selected', 'false');
      });
      tab.classList.add('is-active');
      tab.setAttribute('aria-selected', 'true');

      if (heroImg && tab.dataset.img) {
        heroImg.src = tab.dataset.img;
        heroImg.alt = tab.dataset.title || 'Pratinjau aplikasi Android Glow Up Bandung';
      }
      if (heroTitle && tab.dataset.title) {
        heroTitle.textContent = tab.dataset.title;
      }
      if (heroDesc && tab.dataset.desc) {
        heroDesc.textContent = tab.dataset.desc;
      }
    });
  });

  // Copy APK URL button
  const copyBtn = document.getElementById('copy-apk-link');
  const copyStatus = document.getElementById('copy-status');

  if (copyBtn) {
    copyBtn.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(APK_URL);
        if (copyStatus) copyStatus.textContent = 'Tautan APK disalin!';
      } catch (_) {
        if (copyStatus) copyStatus.textContent = APK_URL;
      }
      window.setTimeout(() => {
        if (copyStatus) copyStatus.textContent = '';
      }, 3000);
    });
  }
})();
