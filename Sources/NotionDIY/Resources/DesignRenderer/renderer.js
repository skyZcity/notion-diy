(function () {
  const stage = document.getElementById("stage");
  const viewport = document.getElementById("viewport");
  const rulerTop = document.getElementById("ruler-top");
  const rulerLeft = document.getElementById("ruler-left");
  const guidesLayer = document.getElementById("guides");
  let currentDesign = null;
  let viewportSize = { width: 390, height: 844 };
  let interactionMode = "play"; // Preserve play semantics unless the in-app preview requests edit mode.
  let currentFitScale = 1;
  let dragState = null; // { nodeID, el, startX, startY, origLeft, origTop, width, height, moved, snappedX, snappedY }
  let suppressClick = false;
  let selectedNodeIDs = [];
  let annotationItems = [];
  let guidesEnabled = true;
  const SNAP_THRESHOLD = 4;

  function post(type, payload) {
    if (!window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.designBridge) {
      return;
    }
    window.webkit.messageHandlers.designBridge.postMessage(Object.assign({ type: type }, payload || {}));
  }

  function postError(message) {
    post("error", { message: String(message) });
  }

  function linkPageID(node) {
    if (!node.linkPageID) return null;
    var raw = String(node.linkPageID).trim();
    return raw || null;
  }

  function effectiveLinkURL(node) {
    if (!node.linkURL) return null;
    var raw = String(node.linkURL).trim();
    if (!raw) return null;
    var lower = raw.toLowerCase();
    if (lower.indexOf("http://") === 0 || lower.indexOf("https://") === 0) return raw;
    if (raw.indexOf("#") === 0) return raw;
    return null;
  }

  function openLink(url) {
    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.designBridge) {
      post("openURL", { url: url });
    } else {
      window.open(url, "_blank");
    }
  }

  function isGradientFill(value) {
    if (!value || typeof value !== "string") return false;
    return /gradient\s*\(/i.test(value.trim());
  }

  function fillStyleProperty(fillValue) {
    return isGradientFill(fillValue) ? "background" : "backgroundColor";
  }

  function applyFill(el, fillValue) {
    if (!fillValue) return;
    if (isGradientFill(fillValue)) {
      // Shorthand is required for gradients; clear any prior solid color first.
      el.style.removeProperty("background-color");
      el.style.background = fillValue;
    } else {
      // Never assign background="" after backgroundColor — Chromium/WebKit treat that
      // as clearing the shorthand and wipe the solid fill (logo/button/rects vanish).
      el.style.removeProperty("background");
      el.style.backgroundColor = fillValue;
    }
  }

  function applyPadding(el, padding) {
    if (!padding) return;
    if (Array.isArray(padding)) {
      if (padding.length === 1) {
        el.style.padding = Number(padding[0]) + "px";
      } else if (padding.length === 2) {
        el.style.padding = Number(padding[0]) + "px " + Number(padding[1]) + "px";
      } else if (padding.length === 4) {
        el.style.padding = padding.map(function (value) { return Number(value) + "px"; }).join(" ");
      }
      return;
    }
    if (typeof padding === "object") {
      var top = padding.top != null ? Number(padding.top) : 0;
      var right = padding.right != null ? Number(padding.right) : top;
      var bottom = padding.bottom != null ? Number(padding.bottom) : top;
      var left = padding.left != null ? Number(padding.left) : right;
      el.style.padding = top + "px " + right + "px " + bottom + "px " + left + "px";
    }
  }

  function applyCornerRadius(el, node) {
    if (node.cornerRadius == null || !isFinite(Number(node.cornerRadius))) return;
    el.style.borderRadius = Number(node.cornerRadius) + "px";
    el.style.overflow = "hidden";
  }

  function applyTypography(el, node) {
    if (node.fontWeight != null && String(node.fontWeight).trim() !== "") {
      el.style.fontWeight = String(node.fontWeight).trim();
    }
    if (node.fontFamily != null && String(node.fontFamily).trim() !== "") {
      el.style.fontFamily = String(node.fontFamily).trim();
    }
    var align = node.textAlign != null ? String(node.textAlign).trim().toLowerCase() : "";
    if (!align) {
      el.style.alignItems = "flex-start";
      el.style.justifyContent = "flex-start";
      return;
    }
    el.style.textAlign = align;
    if (align === "center" || align === "centre" || align === "middle") {
      el.style.justifyContent = "center";
      el.style.alignItems = "center";
      el.style.textAlign = "center";
    } else if (align === "right" || align === "end") {
      el.style.justifyContent = "flex-end";
      el.style.alignItems = "center";
      el.style.textAlign = "right";
    } else if (align === "justify") {
      el.style.justifyContent = "flex-start";
      el.style.alignItems = "flex-start";
      el.style.textAlign = "justify";
    } else {
      el.style.justifyContent = "flex-start";
      el.style.alignItems = "flex-start";
      el.style.textAlign = "left";
    }
  }

  function applyShadow(el, shadow) {
    if (!shadow || typeof shadow !== "object") return;
    var blur = Number(shadow.blur);
    var offsetX = Number(shadow.offsetX) || 0;
    var offsetY = Number(shadow.offsetY) || 0;
    var color = shadow.color || "rgba(0,0,0,0.15)";
    if (!isFinite(blur)) blur = 0;
    el.style.boxShadow = offsetX + "px " + offsetY + "px " + blur + "px " + color;
  }

  function applyInteractiveFill(el, node, cssProperty, baseValue) {
    if (!node.hoverFill && !node.pressFill) return;
    var ms = Number(node.transitionMs);
    if (!isFinite(ms) || ms < 0) ms = 150;
    el.style.transition = cssProperty + " " + (ms / 1000) + "s ease";
    var hovering = false;
    var pressing = false;

    function paint() {
      if (pressing && node.pressFill) {
        el.style[cssProperty] = node.pressFill;
      } else if (hovering && node.hoverFill) {
        el.style[cssProperty] = node.hoverFill;
      } else {
        el.style[cssProperty] = baseValue;
      }
    }

    el.addEventListener("mouseenter", function () {
      hovering = true;
      paint();
    });
    el.addEventListener("mouseleave", function () {
      hovering = false;
      pressing = false;
      paint();
    });
    el.addEventListener("mousedown", function () {
      pressing = true;
      paint();
    });
    el.addEventListener("mouseup", function () {
      pressing = false;
      paint();
    });
  }

  function applySelectionHighlight() {
    if (!viewport) return;
    var selected = {};
    for (var s = 0; s < selectedNodeIDs.length; s++) {
      selected[selectedNodeIDs[s]] = true;
    }
    var annotated = {};
    for (var a = 0; a < annotationItems.length; a++) {
      annotated[annotationItems[a].nodeID] = annotationItems[a].label || "";
    }
    var nodes = viewport.querySelectorAll("[data-node-id]");
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      var id = el.getAttribute("data-node-id");
      if (selected[id]) {
        el.style.outline = "2px solid #2563EB";
        el.style.outlineOffset = "1px";
      } else if (Object.prototype.hasOwnProperty.call(annotated, id)) {
        el.style.outline = "2px solid #EF4444";
        el.style.outlineOffset = "1px";
      } else {
        el.style.outline = "";
        el.style.outlineOffset = "";
      }
    }
    drawAnnotationLabels(annotated);
  }

  function drawAnnotationLabels(annotated) {
    if (!guidesLayer) return;
    var existing = guidesLayer.querySelectorAll(".annotation-label");
    for (var i = 0; i < existing.length; i++) {
      existing[i].remove();
    }
    if (!viewport || !annotated) return;
    var ids = Object.keys(annotated);
    for (var j = 0; j < ids.length; j++) {
      var nodeID = ids[j];
      var el = viewport.querySelector('[data-node-id="' + nodeID + '"]');
      if (!el) continue;
      var rect = el.getBoundingClientRect();
      var stageRect = (stage || viewport).getBoundingClientRect();
      var label = document.createElement("div");
      label.className = "annotation-label";
      label.textContent = annotated[nodeID] || "";
      label.style.position = "absolute";
      label.style.left = (rect.left - stageRect.left) + "px";
      label.style.top = Math.max(0, rect.top - stageRect.top - 22) + "px";
      label.style.background = "#EF4444";
      label.style.color = "#fff";
      label.style.fontSize = "11px";
      label.style.lineHeight = "16px";
      label.style.padding = "2px 6px";
      label.style.borderRadius = "4px";
      label.style.whiteSpace = "nowrap";
      label.style.maxWidth = "180px";
      label.style.overflow = "hidden";
      label.style.textOverflow = "ellipsis";
      label.style.pointerEvents = "none";
      label.style.zIndex = "20";
      guidesLayer.appendChild(label);
    }
  }

  function setAnnotations(items) {
    annotationItems = Array.isArray(items)
      ? items.map(function (item) {
          return {
            nodeID: String(item.nodeID || item.id || ""),
            label: String(item.label || item.text || "")
          };
        }).filter(function (item) { return !!item.nodeID; })
      : [];
    applySelectionHighlight();
  }

  function postSelection() {
    post("selectNodes", { nodeIDs: selectedNodeIDs.slice() });
  }

  function setSelectedNodes(nodeIDs) {
    selectedNodeIDs = Array.isArray(nodeIDs)
      ? nodeIDs.map(function (id) { return String(id); }).filter(Boolean)
      : [];
    applySelectionHighlight();
  }

  function setSelectedNode(nodeID) {
    setSelectedNodes(nodeID ? [nodeID] : []);
  }

  function clearGuides() {
    if (!guidesLayer) return;
    guidesLayer.innerHTML = "";
  }

  function drawGuide(orientation, positionPx) {
    if (!guidesLayer) return;
    var line = document.createElement("div");
    line.className = "guide-line " + orientation;
    if (orientation === "v") {
      line.style.left = positionPx + "px";
    } else {
      line.style.top = positionPx + "px";
    }
    guidesLayer.appendChild(line);
  }

  function designToStagePoint(x, y) {
    if (!currentDesign || !currentDesign.root) return { x: 0, y: 0 };
    var root = currentDesign.root;
    var contentW = Number(root.width) || 0;
    var contentH = Number(root.height) || 0;
    var scale = currentFitScale || 1;
    var stageW = viewportSize.width;
    var stageH = viewportSize.height;
    var left = (stageW - contentW * scale) / 2;
    var top = (stageH - contentH * scale) / 2;
    return {
      x: left + x * scale,
      y: top + y * scale
    };
  }

  function findNodeAndParent(nodeID, node, parent) {
    if (String(node.id) === String(nodeID)) {
      return { node: node, parent: parent || null };
    }
    var children = node.children || [];
    for (var i = 0; i < children.length; i++) {
      var found = findNodeAndParent(nodeID, children[i], node);
      if (found) return found;
    }
    return null;
  }

  function snapDrag(x, y, width, height, nodeID) {
    clearGuides();
    if (!guidesEnabled || !currentDesign || !currentDesign.root) {
      return { x: x, y: y };
    }
    var found = findNodeAndParent(nodeID, currentDesign.root, null);
    if (!found || !found.parent) {
      return { x: x, y: y };
    }
    var parent = found.parent;
    var targetsX = [0, parent.width / 2, parent.width];
    var targetsY = [0, parent.height / 2, parent.height];
    var siblings = parent.children || [];
    for (var i = 0; i < siblings.length; i++) {
      var sibling = siblings[i];
      if (String(sibling.id) === String(nodeID)) continue;
      targetsX.push(sibling.x, sibling.x + sibling.width / 2, sibling.x + sibling.width);
      targetsY.push(sibling.y, sibling.y + sibling.height / 2, sibling.y + sibling.height);
    }

    var edgesX = [x, x + width / 2, x + width];
    var edgesY = [y, y + height / 2, y + height];
    var bestDX = null;
    var bestDY = null;
    var guideXs = [];
    var guideYs = [];

    for (var ex = 0; ex < edgesX.length; ex++) {
      for (var tx = 0; tx < targetsX.length; tx++) {
        var dx = targetsX[tx] - edgesX[ex];
        if (Math.abs(dx) <= SNAP_THRESHOLD && (bestDX == null || Math.abs(dx) < Math.abs(bestDX))) {
          bestDX = dx;
          guideXs = [targetsX[tx]];
        } else if (bestDX != null && Math.abs(dx - bestDX) < 0.01) {
          guideXs.push(targetsX[tx]);
        }
      }
    }
    for (var ey = 0; ey < edgesY.length; ey++) {
      for (var ty = 0; ty < targetsY.length; ty++) {
        var dy = targetsY[ty] - edgesY[ey];
        if (Math.abs(dy) <= SNAP_THRESHOLD && (bestDY == null || Math.abs(dy) < Math.abs(bestDY))) {
          bestDY = dy;
          guideYs = [targetsY[ty]];
        } else if (bestDY != null && Math.abs(dy - bestDY) < 0.01) {
          guideYs.push(targetsY[ty]);
        }
      }
    }

    var snappedX = bestDX == null ? x : x + bestDX;
    var snappedY = bestDY == null ? y : y + bestDY;
    var absOrigin = absoluteOrigin(found.parent);
    for (var gx = 0; gx < guideXs.length; gx++) {
      var pt = designToStagePoint(absOrigin.x + guideXs[gx], 0);
      drawGuide("v", pt.x);
    }
    for (var gy = 0; gy < guideYs.length; gy++) {
      var pty = designToStagePoint(0, absOrigin.y + guideYs[gy]);
      drawGuide("h", pty.y);
    }
    return { x: snappedX, y: snappedY };
  }

  function absoluteOrigin(node) {
    if (!currentDesign || !currentDesign.root || !node) return { x: 0, y: 0 };
    var path = [];
    function walk(current, parents) {
      if (String(current.id) === String(node.id)) {
        path = parents.concat([current]);
        return true;
      }
      var kids = current.children || [];
      for (var i = 0; i < kids.length; i++) {
        if (walk(kids[i], parents.concat([current]))) return true;
      }
      return false;
    }
    walk(currentDesign.root, []);
    var x = 0;
    var y = 0;
    for (var i = 0; i < path.length - 1; i++) {
      x += Number(path[i].x) || 0;
      y += Number(path[i].y) || 0;
    }
    // Parent origin in root coordinates: sum of ancestors including parent itself relative to root.
    // path includes root ... parent. Coordinates of children are relative to parent.
    // Absolute parent origin = sum of x/y along path excluding root's own x/y? Root is at stage origin for content.
    x = 0;
    y = 0;
    for (var j = 1; j < path.length; j++) {
      x += Number(path[j].x) || 0;
      y += Number(path[j].y) || 0;
    }
    return { x: x, y: y };
  }

  function paintRulers() {
    if (!rulerTop || !rulerLeft || !currentDesign || !currentDesign.root) return;
    rulerTop.innerHTML = "";
    rulerLeft.innerHTML = "";
    var root = currentDesign.root;
    var contentW = Number(root.width) || 0;
    var contentH = Number(root.height) || 0;
    var scale = currentFitScale || 1;
    var stageW = viewportSize.width;
    var stageH = viewportSize.height;
    var left = (stageW - contentW * scale) / 2;
    var top = (stageH - contentH * scale) / 2;
    var step = 50;
    if (scale < 0.5) step = 100;
    if (scale > 1.5) step = 25;

    for (var x = 0; x <= contentW; x += step) {
      var sx = left + x * scale - 16;
      var tick = document.createElement("div");
      tick.className = "ruler-tick";
      tick.style.left = sx + "px";
      tick.style.bottom = "0";
      tick.style.width = "1px";
      tick.style.height = "6px";
      rulerTop.appendChild(tick);
      var label = document.createElement("div");
      label.className = "ruler-label";
      label.style.left = (sx + 2) + "px";
      label.style.top = "2px";
      label.textContent = String(x);
      rulerTop.appendChild(label);
    }
    for (var y = 0; y <= contentH; y += step) {
      var sy = top + y * scale - 16;
      var tickY = document.createElement("div");
      tickY.className = "ruler-tick";
      tickY.style.top = sy + "px";
      tickY.style.right = "0";
      tickY.style.height = "1px";
      tickY.style.width = "6px";
      rulerLeft.appendChild(tickY);
      var labelY = document.createElement("div");
      labelY.className = "ruler-label";
      labelY.style.top = (sy + 2) + "px";
      labelY.style.left = "1px";
      labelY.style.transform = "rotate(-90deg)";
      labelY.style.transformOrigin = "left top";
      labelY.textContent = String(y);
      rulerLeft.appendChild(labelY);
    }
  }


  function applyOpacityAndStroke(el, node) {
    if (node.opacity != null && isFinite(Number(node.opacity))) {
      var opacity = Number(node.opacity);
      if (opacity < 0) opacity = 0;
      if (opacity > 1) opacity = 1;
      el.style.opacity = String(opacity);
    }
    var stroke = node.stroke || node.borderColor;
    if (stroke) {
      el.style.borderStyle = "solid";
      el.style.borderColor = stroke;
      var width = node.strokeWidth != null && isFinite(Number(node.strokeWidth))
        ? Number(node.strokeWidth)
        : (node.borderWidth != null && isFinite(Number(node.borderWidth)) ? Number(node.borderWidth) : 1);
      el.style.borderWidth = width + "px";
    }
    applyShadow(el, node.shadow);
  }

  function shouldLetClickPassThrough(node, parentNode) {
    if (interactionMode !== "edit" || !parentNode) return false;
    if (node.type !== "text") return false;
    if (!(parentNode.type === "rect" || parentNode.type === "frame")) return false;
    return !!(parentNode.hoverFill || parentNode.pressFill);
  }

  function renderNode(node, parent, parentNode) {
    const el = document.createElement("div");
    el.setAttribute("data-node-id", node.id);
    el.style.position = "absolute";
    el.style.left = node.x + "px";
    el.style.top = node.y + "px";
    el.style.width = node.width + "px";
    el.style.height = node.height + "px";
    el.style.boxSizing = "border-box";
    applyOpacityAndStroke(el, node);

    switch (node.type) {
      case "frame":
        if (node.fill) {
          applyFill(el, node.fill);
        }
        applyCornerRadius(el, node);
        applyInteractiveFill(el, node, fillStyleProperty(node.fill || ""), node.fill || "");
        (node.children || []).forEach(function (child) {
          renderNode(child, el, node);
        });
        break;
      case "text":
        el.style.display = "flex";
        el.style.overflow = "hidden";
        el.style.color = node.fill || "#111827";
        el.style.fontSize = (node.fontSize || 16) + "px";
        el.style.lineHeight = "1.25";
        el.style.whiteSpace = "pre-wrap";
        applyTypography(el, node);
        el.textContent = node.text || "";
        if (node.backgroundColor) {
          applyFill(el, node.backgroundColor);
        }
        applyPadding(el, node.padding);
        applyCornerRadius(el, node);
        applyInteractiveFill(el, node, "color", node.fill || "#111827");
        if (shouldLetClickPassThrough(node, parentNode)) {
          el.style.pointerEvents = "none";
        }
        break;
      case "rect":
        if (node.fill) {
          applyFill(el, node.fill);
        }
        applyCornerRadius(el, node);
        applyInteractiveFill(el, node, fillStyleProperty(node.fill || ""), node.fill || "");
        (node.children || []).forEach(function (child) {
          renderNode(child, el, node);
        });
        break;
      case "instance":
        applyFill(el, node.fill || "rgba(37, 99, 235, 0.12)");
        el.style.border = "1px dashed " + (node.stroke || "#2563EB");
        el.style.display = "flex";
        el.style.alignItems = "center";
        el.style.justifyContent = "center";
        el.style.fontSize = "12px";
        el.style.color = "#2563EB";
        el.textContent = node.name || "Component";
        break;
      default:
        throw new Error("Unknown node type: " + node.type);
    }

    var pageID = linkPageID(node);
    var link = effectiveLinkURL(node);
    var hasLink = !!(pageID || link);

    if (hasLink && interactionMode === "play") {
      el.style.cursor = "pointer";
    } else if (interactionMode === "edit" && node.id !== currentDesign.root.id) {
      el.style.cursor = "grab";
    }

    el.addEventListener("click", function (event) {
      if (suppressClick) {
        event.preventDefault();
        event.stopPropagation();
        return;
      }
      if (interactionMode === "play" && hasLink && !event.altKey) {
        event.preventDefault();
        event.stopPropagation();
        if (pageID) {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.designBridge) {
            post("openPage", { pageID: pageID });
          } else if (window.__notiondiyPageFiles) {
            var file = window.__notiondiyPageFiles[pageID];
            if (file) {
              location.href = file;
            }
          }
        } else if (link) {
          openLink(link);
        }
        return;
      }
      event.preventDefault();
      event.stopPropagation();
      var id = String(node.id);
      if (interactionMode === "edit" && (event.metaKey || event.ctrlKey)) {
        var index = selectedNodeIDs.indexOf(id);
        if (index >= 0) {
          selectedNodeIDs.splice(index, 1);
        } else {
          selectedNodeIDs.push(id);
        }
        applySelectionHighlight();
        postSelection();
        return;
      }
      selectedNodeIDs = [id];
      applySelectionHighlight();
      postSelection();
    });

    el.addEventListener("contextmenu", function (event) {
      if (interactionMode !== "edit") return;
      event.preventDefault();
      event.stopPropagation();
      var id = String(node.id);
      if (selectedNodeIDs.indexOf(id) < 0) {
        selectedNodeIDs = [id];
        applySelectionHighlight();
        postSelection();
      }
      post("contextMenu", {
        nodeIDs: selectedNodeIDs.slice(),
        x: event.clientX,
        y: event.clientY
      });
    });

    if (interactionMode === "edit" && node.id !== currentDesign.root.id) {
      el.addEventListener("pointerdown", function (event) {
        if (event.button !== 0) return;
        var id = String(node.id);
        if (selectedNodeIDs.indexOf(id) < 0) return;
        dragState = {
          nodeID: id,
          el: el,
          startX: event.clientX,
          startY: event.clientY,
          origLeft: Number(node.x) || 0,
          origTop: Number(node.y) || 0,
          width: Number(node.width) || 0,
          height: Number(node.height) || 0,
          moved: false,
          snappedX: Number(node.x) || 0,
          snappedY: Number(node.y) || 0
        };
        el.setPointerCapture(event.pointerId);
        event.preventDefault();
        event.stopPropagation();
      });
    }

    parent.appendChild(el);
  }

  function onPointerMove(event) {
    if (!dragState) return;
    var scale = currentFitScale || 1;
    var dx = (event.clientX - dragState.startX) / scale;
    var dy = (event.clientY - dragState.startY) / scale;
    if (Math.abs(dx) >= 2 || Math.abs(dy) >= 2) {
      dragState.moved = true;
    }
    var rawX = dragState.origLeft + dx;
    var rawY = dragState.origTop + dy;
    var snapped = snapDrag(rawX, rawY, dragState.width, dragState.height, dragState.nodeID);
    dragState.snappedX = snapped.x;
    dragState.snappedY = snapped.y;
    dragState.el.style.left = snapped.x + "px";
    dragState.el.style.top = snapped.y + "px";
    dragState.el.style.cursor = "grabbing";
  }

  function onPointerUp(event) {
    if (!dragState) return;
    var state = dragState;
    dragState = null;
    clearGuides();
    state.el.style.cursor = "grab";
    var scale = currentFitScale || 1;
    var finalDX = (event.clientX - state.startX) / scale;
    var finalDY = (event.clientY - state.startY) / scale;
    var movedAtRelease = Math.abs(finalDX) >= 2 || Math.abs(finalDY) >= 2;
    if (state.moved || movedAtRelease) {
      suppressClick = true;
      setTimeout(function () { suppressClick = false; }, 0);
    }
    if (!movedAtRelease) return;
    var snapped = snapDrag(
      state.origLeft + finalDX,
      state.origTop + finalDY,
      state.width,
      state.height,
      state.nodeID
    );
    clearGuides();
    post("moveNode", { nodeID: state.nodeID, x: snapped.x, y: snapped.y });
  }

  function onPointerCancel() {
    if (!dragState) return;
    var state = dragState;
    dragState = null;
    clearGuides();
    state.el.style.left = state.origLeft + "px";
    state.el.style.top = state.origTop + "px";
    state.el.style.cursor = "grab";
  }

  function applyFit() {
    if (!currentDesign || !currentDesign.root) return;
    const root = currentDesign.root;
    const contentW = Number(root.width) || 0;
    const contentH = Number(root.height) || 0;
    const vw = viewportSize.width;
    const vh = viewportSize.height;

    stage.style.width = vw + "px";
    stage.style.height = vh + "px";
    stage.style.position = "relative";
    stage.style.overflow = "hidden";

    let scale = 1;
    if (contentW > 0 && contentH > 0 && vw > 0 && vh > 0) {
      scale = Math.min(vw / contentW, vh / contentH);
    }

    viewport.style.width = contentW + "px";
    viewport.style.height = contentH + "px";
    viewport.style.position = "absolute";
    viewport.style.left = "50%";
    viewport.style.top = "50%";
    currentFitScale = scale;
    viewport.style.transform = "translate(-50%, -50%) scale(" + scale + ")";
    viewport.style.transformOrigin = "center center";
    paintRulers();
  }

  function renderDesign(document) {
    if (!document || !document.root) {
      throw new Error("Design document is missing root");
    }
    const root = document.root;
    if (root.type !== "frame") {
      throw new Error("Design root must be a frame");
    }

    currentDesign = document;
    viewport.innerHTML = "";
    clearGuides();
    renderNode(root, viewport, null);
    applyFit();
    applySelectionHighlight();
  }

  function setDesign(jsonOrString) {
    try {
      const document = typeof jsonOrString === "string" ? JSON.parse(jsonOrString) : jsonOrString;
      renderDesign(document);
    } catch (error) {
      postError(error && error.message ? error.message : error);
    }
  }

  function setViewport(size) {
    try {
      viewportSize = {
        width: Number(size.width) || 390,
        height: Number(size.height) || 844
      };
      applyFit();
    } catch (error) {
      postError(error && error.message ? error.message : error);
    }
  }

  function setInteractionMode(mode) {
    var next = mode === "play" ? "play" : "edit";
    if (next === interactionMode) return;
    interactionMode = next;
    dragState = null;
    clearGuides();
    if (currentDesign && currentDesign.root) {
      renderDesign(currentDesign);
    }
  }

  function setGuidesEnabled(enabled) {
    guidesEnabled = !!enabled;
    if (!guidesEnabled) clearGuides();
  }

  window.__notiondiy = {
    setDesign: setDesign,
    setViewport: setViewport,
    setSelectedNode: setSelectedNode,
    setSelectedNodes: setSelectedNodes,
    setAnnotations: setAnnotations,
    setInteractionMode: setInteractionMode,
    setGuidesEnabled: setGuidesEnabled
  };
  window.setDesign = setDesign;
  window.setViewport = setViewport;
  window.setSelectedNode = setSelectedNode;
  window.setSelectedNodes = setSelectedNodes;
  window.setAnnotations = setAnnotations;
  window.setInteractionMode = setInteractionMode;
  window.setGuidesEnabled = setGuidesEnabled;

  document.addEventListener("pointermove", onPointerMove);
  document.addEventListener("pointerup", onPointerUp);
  document.addEventListener("pointercancel", onPointerCancel);

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", function () {
      post("ready");
    });
  } else {
    post("ready");
  }
})();
