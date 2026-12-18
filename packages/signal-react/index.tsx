import { useId, forwardRef, type ComponentPropsWithoutRef, type ReactNode } from 'react';

const modes = ['original', 'modern', 'mono'] as const;
export type Appearance = { mode: typeof modes[number]; fx: boolean };
export const defaultAppearance: Appearance = { mode: 'original', fx: true };

export function Screen({ appearance = defaultAppearance, ...props }:
  ComponentPropsWithoutRef<'div'> & { appearance?: Appearance }) {
  return <div {...props} data-signal={appearance.mode} data-fx={appearance.fx} />;
}

export function Controls({ value, onChange, label = 'Оформление' }: {
  value: Appearance;
  onChange: (value: Appearance) => void;
  label?: string;
}) {
  return <div data-ui="controls" role="group" aria-label={label}>
    {modes.map(mode => <button type="button" key={mode}
      aria-pressed={mode === value.mode} onClick={() => onChange({ ...value, mode })}>
      {mode[0].toUpperCase() + mode.slice(1)}
    </button>)}
    <button type="button" role="switch" aria-checked={value.fx}
      onClick={() => onChange({ ...value, fx: !value.fx })}>FX</button>
  </div>;
}

export function Panel(props: ComponentPropsWithoutRef<'section'>) {
  return <section {...props} data-ui="panel" />;
}

export function Label(props: ComponentPropsWithoutRef<'span'>) {
  return <span {...props} data-ui="label" />;
}

export function Stat({ label, children }: { label: ReactNode; children: ReactNode }) {
  return <div data-ui="stat"><Label>{label}</Label><strong>{children}</strong></div>;
}

export const Button = forwardRef<HTMLButtonElement,
  ComponentPropsWithoutRef<'button'> & { variant?: 'solid' | 'outline' }>(
  function Button({ variant = 'solid', ...props }, ref) {
    return <button type="button" {...props} ref={ref} data-ui="button" data-variant={variant} />;
  }
);

export const Input = forwardRef<HTMLInputElement, ComponentPropsWithoutRef<'input'>>(
  function Input(props, ref) {
    return <input {...props} ref={ref} data-ui="input" />;
  }
);

export function Meter(props: ComponentPropsWithoutRef<'progress'>) {
  return <progress {...props} data-ui="meter" />;
}

export function Notice(props: ComponentPropsWithoutRef<'div'>) {
  return <div role="alert" {...props} data-ui="notice" />;
}

export function SegmentedMeter({ value, label }: { value: number; label: string }) {
  const percent = Number.isFinite(value) ? Math.min(100, Math.max(0, value * 100)) : 0;
  return <div data-ui="segmented" role="progressbar" aria-label={label} aria-valuenow={percent}>
    <div style={{ width: percent + '%' }} />
  </div>;
}

export function ChoiceGroup({ options, label, value, onChange }: {
  options: readonly string[];
  label: string;
  value: string;
  onChange: (choice: string) => void;
}) {
  return <div data-ui="controls" role="group" aria-label={label}>
    {options.map(option => <button key={option} type="button" aria-pressed={option === value}
      onClick={() => onChange(option)}>{option}</button>)}
  </div>;
}

export function AreaChart({ points, label }: { points: readonly number[]; label: string }) {
  const id = useId();
  if (!points.length || points.some(n => !Number.isFinite(n))) return null;
  const min = Math.min(0, ...points);
  const max = Math.max(0, ...points);
  const y = (value: number) => 112 - (value - min) / (max - min || 1) * 104;
  const x = (index: number) => 5 + index * 390 / Math.max(1, points.length - 1);
  const path = points.map((n, i) => (i ? 'L' : 'M') + x(i) + ' ' + y(n)).join(' ');
  const end = points.length - 1;
  return <svg viewBox="0 0 400 120" data-ui="chart" role="img" aria-label={label}>
    <defs>
      <linearGradient id={id} x2="0" y2="1">
        <stop stopColor="currentColor" stopOpacity=".36" />
        <stop offset="1" stopColor="currentColor" stopOpacity=".02" />
      </linearGradient>
    </defs>
    <path d="M5 8H395 M5 60H395 M5 112H395 M102 8V112 M200 8V112 M298 8V112"
      stroke="currentColor" opacity=".22" />
    <path d={path + ' V' + y(0) + ' H5 Z'} fill={'url(#' + id + ')'} />
    <path d={path} fill="none" stroke="currentColor" strokeLinejoin="round" strokeWidth="2.5" />
    <circle cx={x(end)} cy={y(points[end])} r="4" fill="currentColor" />
  </svg>;
}

export function Feedback({ children, action, onAction, onDismiss, dismissLabel = 'Закрыть' }: {
  children: ReactNode;
  action: string;
  onAction: () => void;
  onDismiss: () => void;
  dismissLabel?: string;
}) {
  return <div data-ui="feedback">
    <span role="status">{children}</span>
    <button type="button" onClick={onAction}>{action}</button>
    <button type="button" aria-label={dismissLabel} onClick={onDismiss}>×</button>
  </div>;
}

export function ActionRow({ label, value, action, onAction, icon }: {
  label: ReactNode;
  value: ReactNode;
  action: string;
  onAction: () => void;
  icon?: ReactNode;
}) {
  return <div data-ui="action-row">
    <span>{label}</span>
    <strong>{value}</strong>
    <button type="button" title={action} aria-label={action} onClick={onAction}>
      {icon ?? action}
    </button>
  </div>;
}
