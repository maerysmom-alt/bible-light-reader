import { useEffect, useRef, useState } from "react";
import { toast } from "sonner";
import { Pause, Play, Send, Trash2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { useI18n } from "@/i18n/I18nProvider";
import { formatDuration, isSpeaking, toPeaks, voiceFormat, voiceLevel, VOICE_MAX_SECONDS, type VoiceClip } from "@/lib/community";
import { silenceMusic } from "@/lib/music-channel";

const SHOWN = 44;

/** Records a voice message: quiet dots in silence, bars that follow the voice while someone speaks. */
export function VoiceRecorder({ onSend, onClose }: { onSend: (clip: VoiceClip) => Promise<void>; onClose: () => void }) {
  const { t } = useI18n();
  const [seconds, setSeconds] = useState(0);
  const [levels, setLevels] = useState<number[]>([]);
  const [paused, setPaused] = useState(false);
  const [once, setOnce] = useState(false);
  const [ready, setReady] = useState(false);
  const [sending, setSending] = useState(false);
  const recorder = useRef<MediaRecorder | null>(null);
  const all = useRef<number[]>([]);
  const elapsed = useRef(0);
  const live = useRef({ paused: false, once: false, send: false, onSend, onClose, micError: t("community.voiceMicError"), sendError: t("community.voiceError") });
  live.current = { ...live.current, paused, once, onSend, onClose, micError: t("community.voiceMicError"), sendError: t("community.voiceError") };

  useEffect(() => {
    let active = true;
    let stream: MediaStream | null = null;
    let audio: AudioContext | null = null;
    let timer: ReturnType<typeof setInterval> | undefined;
    const format = voiceFormat((mime) => typeof MediaRecorder !== "undefined" && MediaRecorder.isTypeSupported(mime));
    const release = () => { stream?.getTracks().forEach((track) => track.stop()); void audio?.close().catch(() => {}); audio = null; };
    void (async () => {
      try {
        if (!format) throw new Error("unsupported");
        stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } });
        if (!active) { release(); return; }
        silenceMusic();
        const rec = new MediaRecorder(stream, { mimeType: format.mime, audioBitsPerSecond: 32000 });
        const chunks: Blob[] = [];
        rec.ondataavailable = (event) => { if (event.data.size) chunks.push(event.data); };
        rec.onstop = () => {
          clearInterval(timer);
          release();
          if (!live.current.send) return;
          setSending(true);
          const clip: VoiceClip = {
            blob: new Blob(chunks, { type: format.type }), ext: format.ext,
            seconds: Math.min(VOICE_MAX_SECONDS, Math.max(1, Math.round(elapsed.current / 1000))),
            peaks: toPeaks(all.current), viewOnce: live.current.once,
          };
          void live.current.onSend(clip).catch(() => toast.error(live.current.sendError)).finally(() => live.current.onClose());
        };
        audio = new AudioContext();
        const analyser = audio.createAnalyser();
        analyser.fftSize = 2048;
        audio.createMediaStreamSource(stream).connect(analyser);
        // Created after the microphone prompt, the audio graph can start suspended.
        void audio.resume().catch(() => {});
        const samples = new Uint8Array(analyser.fftSize);
        rec.start(1000);
        recorder.current = rec;
        setReady(true);
        let previous = performance.now();
        let loudest = 0;
        let tick = false;
        timer = setInterval(() => {
          const now = performance.now();
          const delta = now - previous;
          previous = now;
          if (live.current.paused || rec.state !== "recording") return;
          elapsed.current += delta;
          analyser.getByteTimeDomainData(samples);
          // Listening every 50 ms covers the whole signal; one bar is kept per 100 ms, at its loudest.
          loudest = Math.max(loudest, voiceLevel(samples));
          if ((tick = !tick)) return;
          all.current.push(loudest);
          loudest = 0;
          setLevels(all.current.slice(-SHOWN));
          setSeconds(Math.floor(elapsed.current / 1000));
          if (elapsed.current >= VOICE_MAX_SECONDS * 1000) { live.current.send = true; rec.stop(); }
        }, 50);
      } catch {
        release();
        if (active) { toast.error(live.current.micError); live.current.onClose(); }
      }
    })();
    return () => {
      active = false;
      clearInterval(timer);
      if (recorder.current && recorder.current.state !== "inactive") recorder.current.stop(); else release();
    };
  }, []);

  const togglePause = () => {
    const rec = recorder.current;
    if (!rec || rec.state === "inactive") return;
    if (paused) rec.resume(); else rec.pause();
    setPaused(!paused);
  };
  const cancel = () => { live.current.send = false; onClose(); };
  const send = () => {
    const rec = recorder.current;
    if (!rec || rec.state === "inactive" || sending) return;
    live.current.send = true;
    rec.stop();
  };
  const last = levels[levels.length - 1] ?? 0;
  const speaking = !paused && isSpeaking(last);

  return (
    <div className="grid gap-2 border-t border-border px-3 py-2">
      <div className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-3">
        <span className="min-w-12 font-mono text-lg tabular-nums" aria-label={t("community.voiceMessage")}>{formatDuration(seconds)}</span>
        <div className="flex h-9 items-center justify-end gap-[3px] overflow-hidden" data-speaking={speaking} data-testid="voice-wave" aria-hidden="true">
          {levels.map((level, index) => isSpeaking(level)
            ? <span key={index} className="w-[3px] shrink-0 rounded-full bg-call" style={{ height: `${6 + Math.round(level * 30)}px` }} />
            : <span key={index} className="size-[3px] shrink-0 rounded-full bg-muted-foreground/60" />)}
        </div>
        <button type="button" aria-pressed={once} aria-label={t("community.voiceOnce")}
          onClick={() => { setOnce(!once); if (!once) toast(t("community.voiceOnceOn")); }}
          className={`grid size-8 place-items-center rounded-full border-2 text-sm font-bold focus-visible:outline-2 focus-visible:outline-primary ${once ? "border-foreground bg-foreground text-background" : "border-muted-foreground text-muted-foreground"}`}>1</button>
        <span className="sr-only" role="status">{t(speaking ? "community.voiceSpeaking" : "community.voiceSilent")}</span>
      </div>
      <div className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-3">
        <Button type="button" size="icon" variant="ghost" className="rounded-full text-destructive" aria-label={t("community.voiceCancel")} onClick={cancel}><Trash2 /></Button>
        <Button type="button" variant="secondary" className="rounded-full" disabled={!ready || sending} onClick={togglePause}>
          {paused ? <Play /> : <Pause />}{t(paused ? "community.voiceResume" : "community.voicePause")}
        </Button>
        <Button type="button" size="icon" className="rounded-full bg-call text-call-foreground hover:bg-call/90" disabled={!ready || sending} aria-label={t("community.voiceSend")} onClick={send}><Send /></Button>
      </div>
    </div>
  );
}
