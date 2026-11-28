.pragma library

const extensions = ["png", "jpg", "jpeg", "webp", "bmp", "gif", "avif"];

function localPath(fileUrl) {
    const path = fileUrl ? fileUrl.toString() : "";
    return path.startsWith("file://") ? decodeURIComponent(path.slice(7)) : path;
}

function shortPath(fileUrl) {
    const folders = localPath(fileUrl).split("/").filter(folder => folder !== "");
    return folders.slice(-2).join("/");
}
