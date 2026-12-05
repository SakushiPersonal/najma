import { con, type Textos } from '../i18n'
import type { Invitacion } from '../lib/invitacion'

type Props = { t: Textos; invitacion: Invitacion | null; alCrear: () => void; alEntrar: () => void }

export function TarjetaInvitacion({ t, invitacion }: { t: Textos; invitacion: Invitacion }) {
  if (!invitacion.valida) return <p className="error" role="alert">{t.invitacionVencida}</p>
  return (
    <section className="tarjeta invitacion">
      {invitacion.invitado && <span className="etiqueta">{con(t.invitacionHola, { invitado: invitacion.invitado })}</span>}
      <h2>{invitacion.invita ? con(t.invitacionDe, { invita: invitacion.invita }) : t.invitacionSinNombre}</h2>
    </section>
  )
}

export function Bienvenida({ t, invitacion, alCrear, alEntrar }: Props) {
  return (
    <main className="pantalla pantalla--centro">
      <div className="grupo">
        <span className="etiqueta">{t.marca} · {t.lema}</span>
        <h1>{t.bienvenidaTitulo}</h1>
        <p className="suave">{t.bienvenidaTexto}</p>
      </div>

      {invitacion ? (
        <>
          <TarjetaInvitacion t={t} invitacion={invitacion} />
          {invitacion.valida && <p className="suave chico">{t.invitacionTexto}</p>}
        </>
      ) : (
        <ul className="lista">
          <li>{t.punto1}</li>
          <li>{t.punto2}</li>
          <li>{t.punto3}</li>
        </ul>
      )}

      <div className="grupo">
        <button type="button" onClick={alCrear}>{t.crearCuenta}</button>
        <button type="button" className="secundario" onClick={alEntrar}>{t.yaTengoCuenta}</button>
      </div>
    </main>
  )
}
