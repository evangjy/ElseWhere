import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { HostBridge } from '../native/HostBridge';
import { WebAssets } from '../native/WebAssets';

@Entry
@Component
struct Index {
  private controller: webview.WebviewController = new webview.WebviewController();
  private context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
  private bridge: HostBridge = new HostBridge(this.context, this.controller);
  private assets: WebAssets = new WebAssets(this.context, this.bridge.library);

  build() {
    Column() {
      Web({ src: WebAssets.ORIGIN + '/index.html', controller: this.controller })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(false)
        .zoomAccess(false)
        .mediaPlayGestureAccess(false)
        .horizontalScrollBarAccess(false)
        .verticalScrollBarAccess(false)
        .overScrollMode(OverScrollMode.NEVER)
        .backgroundColor('#161B26')
        .javaScriptProxy({
          object: this.bridge,
          name: 'hostBridge',
          methodList: ['postMessage'],
          controller: this.controller
        })
        .onLoadIntercept((event) => {
          return event ? !WebAssets.isLocal(event.data.getRequestUrl()) : true;
        })
        .onInterceptRequest((event) => {
          return this.assets.handle(event ? event.request.getRequestUrl() : '');
        })
        .width('100%')
        .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#161B26')
  }
}
