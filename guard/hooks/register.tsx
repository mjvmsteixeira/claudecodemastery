import type { Register } from 'claude-code'
import { registerApproval } from './approval'
import { startAuditTrail } from './audit-trail'
import { registerBrake, startBrake } from './brake'
import { registerCommands, startCommands } from './commands'
import { registerRules, startRules } from './rules'
import { registerRedaction, startRedaction } from './redact'
import { registerObservers } from './observers'
import { registerPanel, startPanel } from './panel'
import { registerMemory } from './memory'
import { refreshStatus } from './status'
import { registerSecretTool, startSecretTool } from './secret-tool'
import { registerAgents, startAgents } from './agents'

export const register: Register = on => {
  // Primeiro: o despachante dos eventos partilhados é o hook mais exterior (ver observers.ts).
  registerObservers(on)
  registerApproval(on)
  registerRules(on)
  registerRedaction(on)
  registerCommands(on)
  registerPanel(on)
  registerBrake(on)
  registerSecretTool(on)

  // Único session.start sem matcher do módulo: cada funcionalidade expõe a sua função de arranque.
  on('session.start', async ($, e, next) => {
    await startRedaction($)
    await startCommands($)
    await startPanel($)
    await startBrake($)
    await startAuditTrail($)
    await startSecretTool($)
    await startAgents($)
    await startRules($)
    await refreshStatus($)
    return next(e)
  })

  registerAgents(on)
  registerMemory(on)
}
