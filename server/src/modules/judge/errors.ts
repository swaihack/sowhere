/** 요청 값이 잘못됐을 때. Route Handler가 400으로 바꾼다. */
export class InputError extends Error {}
/** 현재 상태에서 처리할 수 없을 때. Route Handler가 409로 바꾼다. */
export class StateError extends Error {}
