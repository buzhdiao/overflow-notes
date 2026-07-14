/**
 * CircularGallery 类型定义（原生 ArkUI 版本）
 */

export interface GalleryItem {
  image: string;
  text: string;
  expandBgColor?: string;
  expandCircleColor?: string;
  expandRevealText?: string;
  icon?: string;
  icons?: string[];
}

export interface Screen {
  width: number;
  height: number;
}
