# Guided protocol 4 · 16 December 2026

The [build log](build.txt), [file hashes](build.sha256) and [helper shutdown and restart checks](helper.txt) cover development checks on this Mac. Automated input sequences do not establish physical success.

## Results on this Mac

The [saved hardware run](main.json) ended at 11:37:23 IST with capture stopped. The [independent checks](verdict.txt) passed for every completed exercise. The mouse and sleep checks were both skipped. The verifier returned 2 for that missing coverage.

| Foreground app | Matched slides | Verified adjustments before lift, down / up | Maximum sampled pointer drift |
|---|---:|---:|---:|
| Finder | 2 / 2 | 7 / 6 | 0 pt |
| Safari | 2 / 2 | 10 / 6 | 0 pt |
| TextEdit | 2 / 2 | 7 / 5 | 0 pt |

Across six slides, the audio adapter verified 41 changes before lift and 42 total including pair restoration. It confirmed baseline at stop. Both Finder controls moved freely by more than 225 points each without filtering or audio changes. All eight steps matched on first attempts with zero focus losses, zero stale frames, 871 filtered movements and zero filter timeouts. Ordinary use in Finder produced 14 single-contact starts and 8 multi-contact sequences in 20.04 seconds with no held candidates or unintended slides. This measures detection during ordinary use with filtering and writes disabled. It does not cover hours of normal work, actual simultaneous use of a second mouse or wake recovery.

## Signing

[Two locally signed builds](signing.txt) have different code hashes and the same certificate-bound designated requirement. The local, self-signed certificate is for development on this Mac only. No trust anchor was installed. The lab creates a separate keychain and a mode-600 unlock file under the user-only directory `~/Library/Application Support/FLOW Trackpad Lab/Signing`. Treat that directory as private. The keychain locks after signing. Other processes running as the same user could access the unlock file. The script refuses to fall back to an ad hoc signature if an existing signing directory is incomplete. Replacing or deleting the identity may require new approval. The previous ad hoc build may still appear enabled in System Settings. After the last ad hoc grant was cleared for this lab only and the signed app received approval, a [fresh signed rebuild](retention.txt) launched in a read-only mode and returned authorized without a prompt. The [test](../../Tests/Signing.sh) checked that its code hash differed and the certificate requirement matched. This verifies one rebuild on this Mac. It does not guarantee future OS behavior.

## Physical evidence

The main report contains six prompted slides across three named apps and two controls. A separate detector runs in observation mode during everyday use. A held candidate is counted separately from an unintended slide. In the optional mouse check the lab requires at least three moves from a known nonmatching sender and at least eight points of pointer displacement during one valid trackpad hold. This is evidence consistent with another pointing device, not proof of the device model. The app saves no device IDs, raw gestures, document contents or website history.

A sleep test requires both system notifications while capture is stopped. An unlocked user can then start a new helper, filter and audio session with a linked report. A display lock alone is insufficient. Unexpected sleep during capture ends the test without automatic restart.

Run `python3 Evidence/P0c/check.py main.json [wake.json]` from TrackpadLab with the matching saved reports. The checker requires at least two volume readbacks before lift on every prompted edge stroke, verified foreground targets, at most three points of sampled drift per edge, free motion on controls and baseline verification. Exit 2 denotes missing optional coverage when the other checks passed. This short run cannot establish long-term false activation rates or meet the larger P0 sample plan.
