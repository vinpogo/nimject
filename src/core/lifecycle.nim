## How a task's status moves (design-doc §6). Pure: each move answers the
## task as it is afterwards, or why the move is refused.

import results
import ./task

func moved(task: Task, status: Status, now: string): Task =
  result = task
  result.status = status
  result.updated = now

func started*(task: Task, now: string): Result[Task, string] =
  ## Being worked on: from open, or from suspected, setting the evidence aside.
  if task.status == stActive:
    return err(task.id & " is already active")
  var active = task.moved(stActive, now)
  active.evidence = @[]
  ok(active)

func suspected*(task: Task, evidence: Evidence, now: string): Task =
  ## May be done, for the reason `evidence` gives, on top of any it had.
  result = task.moved(stSuspected, now)
  result.evidence.add(evidence)

func reopened*(task: Task, now: string): Result[Task, string] =
  ## Known, not being worked on, without evidence.
  if task.status == stOpen:
    return err(task.id & " is already open")
  var open = task.moved(stOpen, now)
  open.evidence = @[]
  ok(open)
