// handleClick is mentioned in this comment
const alias = handleClick

export function handleClick(event) {
  return event
}

export class Consumer {
  consume(event) {
    return handleClick(event)
  }
}
