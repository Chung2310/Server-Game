const socket = new WebSocket("ws://127.0.0.1:24580");
setTimeout(() => process.exit(1), 4000);
socket.onopen = () => socket.send(JSON.stringify({v:2,type:"ping"}));
socket.onerror = () => process.exit(1);
socket.onmessage = ({data}) => {
  const message = JSON.parse(data);
  if (message.v === 2 && message.type === "pong") process.exit(0);
};
