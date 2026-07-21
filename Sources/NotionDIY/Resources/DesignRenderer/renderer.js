(function () {
  const stage = document.getElementById("stage");
  const viewport = document.getElementById("viewport");
  let currentDesign = null;
  let viewportSize = { width: 390, height: 844 };
  let interactionMode = "play"; // Preserve play semantics unless the in-app preview requests edit mode.
  let currentFitScale = 1;
  let dragState = null; // { nodeID, el, startX, startY, origLeft, origTop, moved }
  let suppressClick = false;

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

  let selectedNodeID = null;

  function applySelectionHighlight() {
    if (!viewport) return;
    var nodes = viewport.querySelectorAll("[data-node-id]");
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      if (selectedNodeID && el.getAttribute("data-node-id") === selectedNodeID) {
        el.style.outline = "2px solid #2563EB";
        el.style.outlineOffset = "1px";
      } else {
        el.style.outline = "";
        el.style.outlineOffset = "";
      }
    }
  }

  function setSelectedNode(nodeID) {
    selectedNodeID = nodeID ? String(nodeID) : null;
    applySelectionHighlight();
  }


  function applyOpacityAndStroke(el, node) {
    if (node.opacity != null && isFinite(Number(node.opacity))) {
      var opacity = Number(node.opacity);
      if (opacity < 0) opacity = 0;
      if (opacity > 1) opacity = 1;
      el.style.opacity = String(opacity);
    }
    if (node.stroke) {
      el.style.borderStyle = "solid";
      el.style.borderColor = node.stroke;
      var width = node.strokeWidth != null && isFinite(Number(node.strokeWidth)) ? Number(node.strokeWidth) : 1;
      el.style.borderWidth = width + "px";
    }
  }

  function renderNode(node, parent) {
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
          el.style.backgroundColor = node.fill;
        }
        applyInteractiveFill(el, node, "backgroundColor", node.fill || "");
        (node.children || []).forEach(function (child) {
          renderNode(child, el);
        });
        break;
      case "text":
        el.style.display = "flex";
        el.style.alignItems = "flex-start";
        el.style.overflow = "hidden";
        el.style.color = node.fill || "#111827";
        el.style.fontSize = (node.fontSize || 16) + "px";
        el.style.lineHeight = "1.25";
        el.style.whiteSpace = "pre-wrap";
        el.textContent = node.text || "";
        applyInteractiveFill(el, node, "color", node.fill || "#111827");
        break;
      case "rect":
        if (node.fill) {
          el.style.backgroundColor = node.fill;
        }
        if (node.cornerRadius != null) {
          el.style.borderRadius = node.cornerRadius + "px";
        }
        applyInteractiveFill(el, node, "backgroundColor", node.fill || "");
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
      post("selectNode", { nodeID: node.id });
    });

    if (interactionMode === "edit" && node.id !== currentDesign.root.id) {
      el.addEventListener("pointerdown", function (event) {
        if (String(node.id) !== selectedNodeID) return;
        dragState = {
          nodeID: String(node.id),
          el: el,
          startX: event.clientX,
          startY: event.clientY,
          origLeft: Number(node.x) || 0,
          origTop: Number(node.y) || 0,
          moved: false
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
    var x = dragState.origLeft + dx;
    var y = dragState.origTop + dy;
    dragState.el.style.left = x + "px";
    dragState.el.style.top = y + "px";
    dragState.el.style.cursor = "grabbing";
  }

  function onPointerUp(event) {
    if (!dragState) return;
    var state = dragState;
    dragState = null;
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
    var x = state.origLeft + finalDX;
    var y = state.origTop + finalDY;
    post("moveNode", { nodeID: state.nodeID, x: x, y: y });
  }

  function onPointerCancel() {
    if (!dragState) return;
    var state = dragState;
    dragState = null;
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
    renderNode(root, viewport);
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
    if (currentDesign && currentDesign.root) {
      renderDesign(currentDesign);
    }
  }

  window.__notiondiy = {
    setDesign: setDesign,
    setViewport: setViewport,
    setSelectedNode: setSelectedNode,
    setInteractionMode: setInteractionMode
  };
  window.setDesign = setDesign;
  window.setViewport = setViewport;
  window.setSelectedNode = setSelectedNode;
  window.setInteractionMode = setInteractionMode;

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
