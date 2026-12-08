/** Height of the app's screen: the phone frame on wide displays, otherwise the window. */
export const appHeight = (): number => document.querySelector<HTMLElement>(".app")?.clientHeight || window.innerHeight;
