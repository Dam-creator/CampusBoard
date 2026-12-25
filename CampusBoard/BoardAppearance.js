([host, css]) => {
    if (location.protocol !== 'https:' || location.host !== host || location.pathname !== '/') return;
    const root = document.documentElement;
    if (root.hasAttribute('data-campus-appearance')) return;
    const style = document.createElement('style');
    style.textContent = css;
    (document.head || root).append(style);
    root.setAttribute('data-campus-appearance', '');
}
