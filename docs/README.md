# Documentation

## Document Roles

| Document | Purpose |
| --- | --- |
| [Design](design.md) | The current design in the present tense: scope, decisions with the reasons that still hold, and the delivery plan. Edited in place when the design changes. |
| [Privacy Policy](privacy-policy.md) | What the tool stores on the user's PC, what it sends and where, how long it keeps it, and what stays with the user. |
| [Open questions](open-questions.md) | What is not decided yet, and what will decide each item. |
| [Differences from upstream](compatibility.md) | Concise comparison tables with stable IDs: `D-xx` for upstream behavior versus project behavior, `O-xx` for Unix-like versus Windows destinations, each linked to the detailed design decision. |
| [Behavior defined where the standards are silent](definitions.md) | `U-xx` rows: where the SSH and SFTP standards or the OpenSSH documentation leave a behavior undefined and this tool defines it, with the source and a link to the design. |
| [Adversarial design review](records/design-review.md) | The findings of each review round as they stood that day: counterexamples, upstream behavior, and proposals. The decisions they led to are held by the design, which changes when a decision does; where the review states one, the design is current. |
| [Prior art](records/prior-art.md) | A dated record of other tools that install keys from or onto Windows, compared on the points the design had to decide, frozen when written. |
| [Validation plan](validation.md) | The recording policy and the matrix: scenario IDs, the current status of each, and pending coverage. Fixture success is distinct from product conformance. |
| [User actions](behaviors.md) | What a user can do and what they expect, as Given / When / Then rows, with the tests that pin each row and whether today's behavior differs. |
| [Validation results](records/validation-results.md) | Dated records of the checks behind the matrix: reproducible commands, observed results, and verification narratives, each frozen when written. |

Reproducible environment instructions: [Linux identity experiment](../tests/prototypes/identity-isolation/README.md)
and [Windows dockur fixture](../tests/environments/windows/README.md).

<!-- scope check: a change to this file alone -->
