(function () {
  const viewport = document.getElementById("viewport");

  function post(type, payload) {
    if (!window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.designBridge) {
      return;
    }
    window.webkit.messageHandlers.designBridge.postMessage(Object.assign({ type: type }, payload || {}));
  }

  function postError(message) {
    post("error", { message: String(message) });
  }

  function renderNode(node, parent) {
    const el = document.createElement("div");
    el.style.position = "absolute";
    el.style.left = node.x + "px";
    el.style.top = node.y + "px";
    el.style.width = node.width + "px";
    el.style.height = node.height + "px";
    el.style.boxSizing = "border-box";

    switch (node.type) {
      case "frame":
        if (node.fill) {
          el.style.backgroundColor = node.fill;
        }
        (node.children || []).forEach(function (child) {
          renderNode(child, el);
        });
        break;
      case "text":
        el.style.display = "flex";
        el.style.alignItems = "flex-start";
        el.style.overflow = "hidden";
        el.style.color = "#111827";
        el.style.fontSize = (node.fontSize || 16) + "px";
        el.style.lineHeight = "1.25";
        el.style.whiteSpace = "pre-wrap";
        el.textContent = node.text || "";
        break;
      case "rect":
        if (node.fill) {
          el.style.backgroundColor = node.fill;
        }
        if (node.cornerRadius != null) {
          el.style.borderRadius = node.cornerRadius + "px";
        }
        break;
      default:
        throw new Error("Unknown node type: " + node.type);
    }

    parent.appendChild(el);
  }

  function renderDesign(document) {
    if (!document || !document.root) {
      throw new Error("Design document is missing root");
    }
    const root = document.root;
    if (root.type !== "frame") {
      throw new Error("Design root must be a frame");
    }

    viewport.innerHTML = "";
    viewport.style.width = "390px";
    viewport.style.height = root.height + "px";
    viewport.style.position = "relative";
    renderNode(root, viewport);
  }

  function setDesign(jsonOrString) {
    try {
      const document = typeof jsonOrString === "string" ? JSON.parse(jsonOrString) : jsonOrString;
      renderDesign(document);
    } catch (error) {
      postError(error && error.message ? error.message : error);
    }
  }

  window.__notiondiy = { setDesign: setDesign };
  window.setDesign = setDesign;

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", function () {
      post("ready");
    });
  } else {
    post("ready");
  }
})();
