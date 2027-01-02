/// HTML page hosting the Pannellum viewer inside a WebView.
///
/// Pannellum is loaded from the jsDelivr CDN, so the device needs internet.
/// To work offline, copy pannellum.js/pannellum.css into `assets/pannellum/`,
/// list them in pubspec.yaml and point the two tags below at local files.
///
/// Messages to Flutter go through the `Flutter` JavaScript channel as JSON:
///   {type:'ready'} | {type:'pick', yaw, pitch} | {type:'view', yaw, pitch, hfov}
///   {type:'hotspot', id, label, description, hsType}
///   {type:'scene', id}
/// Flutter calls: initViewer(config), loadScene(id), setEditMode(bool), getView().
const panoramaViewerHtml = r'''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/pannellum@2.5.6/build/pannellum.css"/>
<script src="https://cdn.jsdelivr.net/npm/pannellum@2.5.6/build/pannellum.js"></script>
<style>
  html, body, #panorama { width: 100%; height: 100%; margin: 0; background: #111; }
  .bn-info, .bn-link {
    width: 30px; height: 30px; border-radius: 50%; border: 3px solid #fff;
    box-shadow: 0 1px 6px rgba(0,0,0,.6); cursor: pointer;
  }
  .bn-info { background: #e5484d; }
  .bn-link { background: #2563eb; }
  #msg { position: fixed; top: 40%; width: 100%; text-align: center; color: #fff; font: 15px sans-serif; }
</style>
</head>
<body>
<div id="panorama"></div>
<div id="msg">Loading tour...</div>
<script>
  var viewer = null, editMode = false;
  function post(o) { try { Flutter.postMessage(JSON.stringify(o)); } catch (e) {} }

  function prepare(cfg) {
    var scenes = cfg.scenes || {};
    Object.keys(scenes).forEach(function (sid) {
      (scenes[sid].hotSpots || []).forEach(function (h) {
        h.cssClass = h.type === 'scene' ? 'bn-link' : 'bn-info';
        if (h.type === 'info') {
          h.clickHandlerFunc = function () {
            post({type: 'hotspot', id: h.id, label: h.text, description: h.description, hsType: h.hsType});
          };
        }
      });
    });
    return cfg;
  }

  // 2:1 = full 360. Very wide = one full turn that loops. Others = partial view.
  function fit(scene, img) {
    var ratio = img.naturalWidth / img.naturalHeight;
    if (ratio >= 1.95 && ratio <= 2.05) return;   // loop, ceiling and floor

    if (ratio >= 2.5) {                           // full-turn phone panorama
      scene.haov = 360;
      scene.vaov = 360 / ratio;
      scene.backgroundColor = [0.1, 0.1, 0.1];    // dark ceiling and floor
      return;
    }

    var vaov = 60;
    var haov = Math.max(30, Math.min(360, vaov * ratio));
    scene.haov = haov;
    scene.vaov = vaov;
    scene.minPitch = -vaov / 2;
    scene.maxPitch = vaov / 2;
    scene.minYaw = -haov / 2;
    scene.maxYaw = haov / 2;
    scene.hfov = Math.min(haov, 75);
    scene.avoidShowingBackground = true;
  }

  function initViewer(cfg) {
    var scenes = cfg.scenes || {};
    var checks = Object.keys(scenes).map(function (id) {
      return new Promise(function (done) {
        var img = new Image();
        img.onload = function () { fit(scenes[id], img); done(); };
        img.onerror = done;
        img.src = scenes[id].panorama;
      });
    });
    Promise.all(checks).then(function () {
      document.getElementById('msg').style.display = 'none';
      if (viewer) { try { viewer.destroy(); } catch (e) {} viewer = null; }
      viewer = pannellum.viewer('panorama', prepare(cfg));
      viewer.on('scenechange', function (id) { post({type: 'scene', id: id}); });
      viewer.on('error', function (m) { post({type: 'error', message: String(m)}); });
    });
  }

  function loadScene(id) { if (viewer) viewer.loadScene(id); }
  function setEditMode(b) { editMode = !!b; }
  function getView() {
    if (viewer) post({type: 'view', yaw: viewer.getYaw(), pitch: viewer.getPitch(), hfov: viewer.getHfov()});
  }

  document.getElementById('panorama').addEventListener('click', function (e) {
    if (!editMode || !viewer) return;
    if (e.target && e.target.classList && e.target.classList.contains('pnlm-hotspot-base')) return;
    var c = viewer.mouseEventToCoords(e);   // [pitch, yaw]
    post({type: 'pick', pitch: c[0], yaw: c[1]});
  });

  post({type: 'ready'});
</script>
</body>
</html>
''';