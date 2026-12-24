// The page's first script. game.js imports about sixty modules, and when one cannot load none of its code runs, its own error
// screen included, so the loading line would stay for good. This file imports nothing, so it can say so and offer a retry.
// Its text is plain English: the module that could not load may be the one that translates.
import('./game.js').catch(error => {
  console.error(error);
  const loading = document.getElementById('loading');
  if (!loading) return;
  const box = document.createElement('div'), title = document.createElement('strong'), text = document.createElement('p'), retry = document.createElement('button');
  box.className = 'error-box'; box.setAttribute('role', 'alert');
  title.textContent = 'This corner could not load.';
  text.textContent = 'Part of the game did not arrive. Check your connection, then try again. Saved progress is safe.';
  retry.type = 'button'; retry.id = 'retry-boot'; retry.className = 'secondary-button'; retry.textContent = 'Try again';
  retry.addEventListener('click', async () => {
    retry.disabled = true; retry.textContent = 'Trying again…';
    // Just after an update the browser may hold old and new files together, and a reload alone would reuse them: fetch them anew.
    const files = performance.getEntriesByType('resource').map(entry => entry.name).filter(name => name.startsWith(location.origin) && /\.js(\?|$)/.test(name));
    const fresh = Promise.allSettled([...new Set(files)].map(name => fetch(name, { cache: 'reload' })));
    await Promise.race([fresh, new Promise(resolve => setTimeout(resolve, 8000))]);
    location.reload();
  });
  box.append(title, text, retry);
  loading.replaceChildren(box);
});
