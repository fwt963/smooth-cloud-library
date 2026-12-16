// custom.js - 私人影库方案 v0.1 模板
// 作用：在 Stash 场景页加「直连播放」按钮，点击后经 potplayerdirect:// 协议
//       交给本地 handler 换 115 直链并启动 PotPlayer。
// 安装位置：Stash 程序所在目录（即启动时的工作目录）下的 custom.js，
//           并在 Stash 设置 Interface 里启用 Custom JavaScript（见主文档步骤 5）。
//           安装后重启 Stash 并强刷浏览器。
// 预取开关：默认关闭。打开后进场景页会后台预换直链（点按钮秒开），
//           但每进一页多打一次网盘接口，必须先确认浏览器免弹窗策略已生效，
//           否则每页都会弹协议确认框。打开前先读主文档「优化项-预取直链」。
(function () {
  'use strict';

  var PREFETCH_ENABLED = false; // 预取直链开关，默认关
  var PREFETCH_DEBOUNCE_MS = 1500; // 进页停留多久才预取，快速翻页不触发
  var BUTTON_ID = 'private-library-direct-btn';

  var currentSceneId = null;
  var prefetchedSceneId = null;
  var prefetchTimer = null;
  var pathCache = {}; // sceneId -> Windows 路径，避免重复查 GraphQL

  function sceneIdFromUrl() {
    var m = window.location.pathname.match(/\/scenes\/(\d+)/);
    return m ? m[1] : null;
  }

  function fetchScenePath(sceneId) {
    if (pathCache[sceneId]) return Promise.resolve(pathCache[sceneId]);
    var query = 'query FindScene($id: ID!) { findScene(id: $id) { files { path } } }';
    return fetch('/graphql', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      credentials: 'same-origin',
      body: JSON.stringify({ query: query, variables: { id: sceneId } })
    })
      .then(function (r) { return r.json(); })
      .then(function (json) {
        var scene = json && json.data && json.data.findScene;
        if (!scene || !scene.files || scene.files.length === 0) {
          throw new Error('场景没有关联文件');
        }
        // 多文件场景取第一个文件；如需指定主文件，见主文档待验证事项
        var path = scene.files[0].path;
        pathCache[sceneId] = path;
        return path;
      });
  }

  function triggerHandler(mode, windowsPath) {
    var url = 'potplayerdirect://' + mode + '?path=' + encodeURIComponent(windowsPath);
    var iframe = document.createElement('iframe');
    iframe.style.display = 'none';
    iframe.src = url;
    document.body.appendChild(iframe);
    setTimeout(function () { iframe.remove(); }, 1000);
  }

  function ensureButton() {
    var sceneId = sceneIdFromUrl();
    var btn = document.getElementById(BUTTON_ID);
    if (!sceneId) {
      if (btn) btn.style.display = 'none';
      clearTimeout(prefetchTimer);
      currentSceneId = null;
      return;
    }
    if (!btn) {
      btn = document.createElement('button');
      btn.id = BUTTON_ID;
      btn.textContent = '直连播放';
      btn.style.cssText = [
        'position:fixed', 'right:24px', 'bottom:96px', 'z-index:9999',
        'padding:8px 16px', 'border:none', 'border-radius:6px',
        'background:#1a7f37', 'color:#fff', 'font-size:14px', 'cursor:pointer',
        'box-shadow:0 2px 8px rgba(0,0,0,.35)'
      ].join(';');
      btn.addEventListener('click', function () {
        var id = sceneIdFromUrl();
        if (!id) return;
        btn.disabled = true;
        btn.textContent = '换链中…';
        fetchScenePath(id)
          .then(function (path) { triggerHandler('play', path); })
          .catch(function (err) { alert('直连播放失败：' + err.message); })
          .then(function () {
            btn.disabled = false;
            btn.textContent = '直连播放';
          });
      });
      document.body.appendChild(btn);
    }
    btn.style.display = '';

    if (sceneId !== currentSceneId) {
      currentSceneId = sceneId;
      if (PREFETCH_ENABLED && prefetchedSceneId !== sceneId) {
        clearTimeout(prefetchTimer);
        prefetchTimer = setTimeout(function () {
          fetchScenePath(sceneId)
            .then(function (path) {
              triggerHandler('prefetch', path);
              prefetchedSceneId = sceneId;
            })
            .catch(function () { /* 预取失败静默，点播放时再正式换链 */ });
        }, PREFETCH_DEBOUNCE_MS);
      }
    }
  }

  var observer = new MutationObserver(ensureButton);
  observer.observe(document.body, { childList: true, subtree: true });
  ensureButton();
})();
