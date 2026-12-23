export const initKuikly: () => number;
export const setMainHandler: (fn: (raw: string) => void) => void;
export const postToMain: (raw: string) => void;
export const startLocalDsh: (scriptPath: string, dataDirectory: string) => number;
export const localDshState: () => number;
