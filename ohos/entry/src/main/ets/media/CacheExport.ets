import { common } from "@kit.AbilityKit";
import { fileIo, fileUri } from "@kit.CoreFileKit";
import { photoAccessHelper } from "@kit.MediaLibraryKit";
import { remux } from "libavremux.so";

/**
 * 缓存导出（鸿蒙）：把选中的缓存各自合成一个 mp4 后存入相册。
 *
 * 输入只有缓存目录，投稿名与轨道文件名都从 entry.json / 目录结构读，Dart 不参与。
 * 合成走 libavremux.so（AVCodec Kit 解封装 + 封装，仅转封装，不重编码）。
 */

const VIDEO_MP4 = "0.mp4";
const VIDEO_M4S = "video.m4s";
const AUDIO_M4S = "audio.m4s";

interface PhotoCreationConfig {
  title: string;
  fileNameExtension: string;
  photoType: number;
  subtype: number;
}

interface EntryMeta {
  title: string;
  typeTag: string;
  mediaType: number;
  hasDashAudio: boolean;
}

/** 缓存目录在 Dart 侧是相对路径（无前导斜杠），native 的 open() 需要绝对路径。 */
function absolute(dir: string): string {
  return dir.startsWith("/") ? dir : `/${dir}`;
}

function readMeta(entryDir: string): EntryMeta | null {
  try {
    const json = JSON.parse(fileIo.readTextSync(`${absolute(entryDir)}/entry.json`)) as Record<string, ESObject>;
    const title = json.title as string;
    if (title === undefined || title.length === 0) {
      return null;
    }
    return {
      title: title,
      typeTag: (json.type_tag as string) ?? "",
      mediaType: (json.media_type as number) ?? 1,
      hasDashAudio: (json.has_dash_audio as boolean) ?? false,
    };
  } catch (err) {
    console.error(`CacheExport read entry.json failed: ${err}`);
    return null;
  }
}

function removeQuietly(path: string): void {
  try {
    if (fileIo.accessSync(path)) {
      fileIo.unlinkSync(path);
    }
  } catch (err) {
    // 清理失败不影响导出。
  }
}

/**
 * 清掉这个目录里上一次导出留下的视频。
 *
 * `0.mp4` 是 mediaType==1 的缓存本体，必须保留；其余 .mp4 都是导出产物或中间副本。
 */
function purgeExported(dir: string): void {
  try {
    for (const name of fileIo.listFileSync(dir)) {
      if (name.endsWith(".mp4") && name !== VIDEO_MP4) {
        removeQuietly(`${dir}/${name}`);
      }
    }
  } catch (err) {
    console.error(`CacheExport purge ${dir} failed: ${err}`);
  }
}

function copyTo(src: string, dst: string): boolean {
  try {
    fileIo.copyFileSync(src, dst);
    return true;
  } catch (err) {
    console.error(`CacheExport copy ${src} -> ${dst} failed: ${err}`);
    return false;
  }
}

/**
 * 文件名净化。字符集按 photoAccessHelper 的 PhotoCreationConfig.title 约束收：
 * 相册侧比本地文件系统还多禁止 ' ` < > { } [ ]，只按本地规则替换的话保存到相册
 * 会被拒。另按「title + .mp4 不超过 255 字符」截断。
 */
function safeName(title: string): string {
  const cleaned = title.replace(/[\\/:*?"'`<>|{}[\]]/g, "_").trim();
  const clipped = cleaned.length > 200 ? cleaned.substring(0, 200) : cleaned;
  return clipped.length === 0 ? `bili_${Date.now()}` : clipped;
}

/**
 * 单条缓存合成为 mp4，返回落盘路径；失败抛错。
 *
 * 先把 m4s 拷贝改名（video -> .mp4、audio -> .mp3）再交给 native 转封装，
 * 因为封装器按容器嗅探，扩展名不影响识别，改名只是让中间产物可辨识。
 */
export async function exportOne(entryDir: string): Promise<string> {
  const meta = readMeta(entryDir);
  if (meta === null) {
    throw new Error("缓存缺少 entry.json 或标题为空");
  }
  const dir = absolute(entryDir);
  const sub = meta.typeTag.length > 0 ? `${dir}/${meta.typeTag}` : dir;

  const videoSrc = `${sub}/${meta.mediaType === 1 ? VIDEO_MP4 : VIDEO_M4S}`;
  if (!fileIo.accessSync(videoSrc)) {
    throw new Error("缓存里没有视频文件");
  }
  const audioSrc = meta.mediaType !== 1 && meta.hasDashAudio ? `${sub}/${AUDIO_M4S}` : "";

  purgeExported(sub);

  const outPath = `${sub}/${safeName(meta.title)}.mp4`;
  const tmpVideo = `${sub}/__export_video.mp4`;
  const tmpAudio = `${sub}/__export_audio.mp3`;

  if (!copyTo(videoSrc, tmpVideo)) {
    throw new Error("拷贝视频缓存失败");
  }
  if (audioSrc.length > 0 && !copyTo(audioSrc, tmpAudio)) {
    removeQuietly(tmpVideo);
    throw new Error("拷贝音频缓存失败");
  }

  try {
    await remux(tmpVideo, audioSrc.length > 0 ? tmpAudio : "", outPath);
  } catch (err) {
    removeQuietly(outPath);
    const message = (err as Error).message ?? `${err}`;
    throw new Error(`合成失败：${message}`);
  } finally {
    removeQuietly(tmpVideo);
    removeQuietly(tmpAudio);
  }

  if (!fileIo.accessSync(outPath)) {
    throw new Error("合成未产出文件");
  }
  return outPath;
}

/** 存入系统相册。用创建弹窗换目标 uri，无需申请受限的相册写权限。 */
async function saveToAlbum(context: common.UIAbilityContext, filePath: string): Promise<void> {
  const helper = photoAccessHelper.getPhotoAccessHelper(context);
  const srcUri: string = fileUri.getUriFromPath(filePath);
  const name = filePath.substring(filePath.lastIndexOf("/") + 1, filePath.lastIndexOf("."));
  const configs: PhotoCreationConfig[] = [
    {
      title: name,
      fileNameExtension: "mp4",
      photoType: photoAccessHelper.PhotoType.VIDEO,
      subtype: photoAccessHelper.PhotoSubtype.DEFAULT,
    },
  ];
  const outUris: string[] = await helper.showAssetsCreationDialog([srcUri], configs);
  if (outUris === undefined || outUris.length === 0) {
    throw new Error("相册写入被取消");
  }
  // 源用沙箱真实路径打开（比再解析回 uri 少一步）；目标只能走媒体库给的 uri。
  const src = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY);
  const dst = fileIo.openSync(outUris[0], fileIo.OpenMode.WRITE_ONLY);
  try {
    fileIo.copyFileSync(src.fd, dst.fd);
  } finally {
    fileIo.closeSync(src);
    fileIo.closeSync(dst);
  }
}

/** 批量导出；任一条失败即抛错，避免「导出完成」的提示失真。 */
export async function exportAll(context: common.UIAbilityContext, entryDirs: string[]): Promise<void> {
  if (entryDirs.length === 0) {
    throw new Error("没有选中的缓存");
  }
  for (const dir of entryDirs) {
    const out = await exportOne(dir);
    try {
      await saveToAlbum(context, out);
    } catch (err) {
      throw new Error(`存入相册失败：${(err as Error).message ?? `${err}`}`);
    }
  }
}
