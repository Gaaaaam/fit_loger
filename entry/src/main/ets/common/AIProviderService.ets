import { http } from '@kit.NetworkKit';
import { OUTPUT_SCHEMA_VERSION, PROMPT_VERSION } from '../model/AIModels';

export type AIProviderErrorCategory = 'network' | 'auth' | 'rate_limit' | 'context_limit' |
  'schema_validation' | 'storage' | 'unknown';

export const DEFAULT_PROVIDER: string = 'deepseek';
export const DEFAULT_BASE_URL: string = 'https://api.deepseek.com';
export const DEFAULT_MODEL: string = 'deepseek-flash';

export interface ProviderConfig {
  provider: string;
  baseUrl: string;
  model: string;
}

export interface ProviderResult {
  ok: boolean;
  rawJson: string;
  errorCategory: AIProviderErrorCategory | '';
  errorMessage: string;
}

export function validateProviderUrl(baseUrl: string): boolean {
  return /^https:\/\/[A-Za-z0-9.-]+(?::\d+)?(?:\/.*)?$/i.test(baseUrl);
}

export function classifyProviderError(statusCode: number, message: string): AIProviderErrorCategory {
  const lower: string = message.toLowerCase();
  if (statusCode === 401 || statusCode === 403 || lower.indexOf('api key') >= 0) return 'auth';
  if (statusCode === 429 || lower.indexOf('rate') >= 0) return 'rate_limit';
  if (statusCode === 408 || statusCode >= 500 || lower.indexOf('timeout') >= 0) return 'network';
  if (lower.indexOf('context') >= 0 || statusCode === 413) return 'context_limit';
  return 'unknown';
}

export async function requestStructuredReview(config: ProviderConfig, apiKey: string, contextJson: string): Promise<ProviderResult> {
  if (!validateProviderUrl(config.baseUrl)) {
    return { ok: false, rawJson: '', errorCategory: 'unknown', errorMessage: 'Provider 地址必须使用 HTTPS' };
  }
  const client: http.HttpRequest = http.createHttp();
  try {
    const payload: string = JSON.stringify({
      model: config.model,
      stream: false,
      response_format: { type: 'json_object' },
      messages: [
        { role: 'system', content: `输出版本 ${OUTPUT_SCHEMA_VERSION}，只返回 JSON` },
        { role: 'user', content: contextJson }
      ],
      prompt_version: PROMPT_VERSION
    });
    const response: http.HttpResponse = await client.request(`${config.baseUrl.replace(/\/$/, '')}/chat/completions`, {
      method: http.RequestMethod.POST,
      header: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${apiKey}` },
      extraData: payload,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 10000,
      readTimeout: 30000
    });
    if (response.responseCode < 200 || response.responseCode >= 300) {
      const message: string = typeof response.result === 'string' ? response.result : 'Provider request failed';
      return { ok: false, rawJson: '', errorCategory: classifyProviderError(response.responseCode, message), errorMessage: sanitizeError(message) };
    }
    return { ok: true, rawJson: String(response.result), errorCategory: '', errorMessage: '' };
  } catch (err) {
    return { ok: false, rawJson: '', errorCategory: 'network', errorMessage: 'Provider network request failed' };
  } finally {
    client.destroy();
  }
}

function sanitizeError(value: string): string {
  return value.replace(/Bearer\s+[^\s"']+/gi, 'Bearer [redacted]').slice(0, 300);
}
