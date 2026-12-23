import { http } from '@kit.NetworkKit';
import hilog from '@ohos.hilog';
import { LocalDshEndpoint } from './DshLocalHost';
import { jsonBool, jsonObject, jsonString, mapOf, parseObject } from './DshJson';

export class PureTalkLocalApi {
  private static sequence: number = 0;

  static async call(endpoint: LocalDshEndpoint, method: string,
    payload: Record<string, Object> = {}): Promise<Record<string, Object>> {
    const client = http.createHttp();
    try {
      const response = await client.request(`http://127.0.0.1:${endpoint.port}/api/${method}`, {
        method: http.RequestMethod.POST,
        header: mapOf(['Content-Type', 'Authorization'], ['application/json', `Bearer ${endpoint.token}`]),
        extraData: JSON.stringify(mapOf(['type', 'method', 'rpcId', 'payload'],
          ['client-request', method, `native-settings-${++PureTalkLocalApi.sequence}`, payload])),
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 5000,
        readTimeout: method === 'code.repair' ? 60000 : 15000,
        maxLimit: method === 'artifact.read' ? 24 * 1024 * 1024 : 5 * 1024 * 1024
      });
      const result = jsonObject(parseObject(String(response.result)), 'result');
      if (response.responseCode !== 200 || !jsonBool(result, 'ok')) {
        if (method === 'attachment.upload') {
          const error = jsonObject(result, 'error');
          const reason = jsonString(jsonObject(error, 'details'), 'reason');
          const code = jsonString(error, 'code');
          hilog.warn(0x0D51, 'PTRequest', 'attachment status=%{public}d code=%{public}s reason=%{public}s',
            response.responseCode, /^(session|gateway)\/[a-z-]{1,48}$/.test(code) ? code : 'unknown',
            /^ATTACHMENT_[A-Z_]{1,48}$/.test(reason) ? reason : 'unknown');
        }
        throw new Error(jsonString(jsonObject(result, 'error'), 'message', '本机服务暂不可用'));
      }
      return jsonObject(result, 'value');
    } finally {
      client.destroy();
    }
  }
}
