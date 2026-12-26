.section .rodata
.align 8
.Lhalf:
    .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    /* Save smalle (xmm6) and smalldens (xmm5) to preserved registers */
    vmovsd  %xmm6, %xmm8                 # xmm8 = smalle
    vmovsd  %xmm5, %xmm9                 # xmm9 = smalldens

    /* Compute factor = -c3 * dt / dx */
    vmulsd  %xmm4, %xmm0, %xmm7          # xmm7 = c3 * dt
    vdivsd  %xmm1, %xmm7, %xmm7          # xmm7 = (c3*dt)/dx
    vxorpd  %xmm10, %xmm10, %xmm10       # zero
    vsubsd  %xmm7, %xmm10, %xmm7         # xmm7 = factor = -(c3*dt)/dx

    /* Broadcast constants to YMM registers */
    vbroadcastsd %xmm2, %ymm0            # ymm0 = c1
    vbroadcastsd %xmm3, %ymm1            # ymm1 = c2
    vbroadcastsd %xmm7, %ymm2            # ymm2 = factor

    /* Load 0.5 constant */
    vmovsd  .Lhalf(%rip), %xmm13         # xmm13 = 0.5

    /* Load initial flux[0] */
    vmovupd (%rcx), %ymm11               # flux[0] components 0-3
    vmovsd  32(%rcx), %xmm12             # flux[0] component 4

    /* Loop counter */
    mov     %rdi, %r10                   # n
    test    %r10, %r10
    jz      .Lend

.Lloop:
    /* Load flux[i+1] */
    vmovupd 40(%rcx), %ymm13             # flux[i+1] components 0-3
    vmovsd  72(%rcx), %xmm14             # flux[i+1] component 4

    /* Load s0[i] and s[i] */
    vmovupd (%rsi), %ymm4                # s0[i]: rho0, vx0, vy0, vz0
    vmovsd  32(%rsi), %xmm9              # s0[i]: E0
    vmovupd (%rdx), %ymm5                # s[i]: rho, vx, vy, vz
    vmovsd  32(%rdx), %xmm10             # s[i]: E

    /* Compute flux differences */
    vsubpd  %ymm11, %ymm13, %ymm15       # flux_diff_4 = flux[i+1]_4 - flux[i]_4
    vsubsd  %xmm12, %xmm14, %xmm11       # flux_diff_5 in xmm11

    /* Update flux_i for next iteration */
    vmovapd %ymm13, %ymm11
    vmovapd %xmm14, %xmm12

    /* U0_4 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0) */
    vmovq   %xmm4, %xmm0                 # rho0 (low 64 of ymm4)
    vbroadcastsd %xmm0, %ymm3            # broadcast rho0
    vmulpd  %ymm3, %ymm4, %ymm6          # (rho0^2, rho0*vx0, rho0*vy0, rho0*vz0)
    vblendpd $1, %ymm3, %ymm6, %ymm6     # U0_4 in ymm6

    /* U0_5 = rho0 * E0 */
    vmulsd  %xmm0, %xmm9, %xmm9

    /* Us_4 = (rho, rho*vx, rho*vy, rho*vz) - compute in ymm4 (free after U0_4) */
    vmovq   %xmm5, %xmm1                 # rho (low 64 of ymm5)
    vbroadcastsd %xmm1, %ymm3            # broadcast rho (reuse ymm3)
    vmulpd  %ymm3, %ymm5, %ymm4          # (rho^2, rho*vx, rho*vy, rho*vz)
    vblendpd $1, %ymm3, %ymm4, %ymm4     # Us_4 in ymm4

    /* Us_5 = rho * E */
    vmulsd  %xmm1, %xmm10, %xmm10

    /* W_4 = c1*U0_4 + c2*Us_4 + factor*flux_diff_4 */
    vmulpd  %ymm0, %ymm6, %ymm6          # c1*U0_4
    vmulpd  %ymm1, %ymm4, %ymm4          # c2*Us_4
    vaddpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm2, %ymm15, %ymm15        # factor*flux_diff_4
    vaddpd  %ymm15, %ymm6, %ymm6         # W_4 in ymm6

    /* W_5 = c1*U0_5 + c2*Us_5 + factor*flux_diff_5 */
    vmulsd  %xmm2, %xmm9, %xmm9          # c1*U0_5
    vmulsd  %xmm3, %xmm10, %xmm10        # c2*Us_5
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm7, %xmm11, %xmm11        # factor*flux_diff_5
    vaddsd  %xmm11, %xmm9, %xmm9         # W_5 in xmm9

    /* rho' = max(W_4[0], smalldens) */
    vmovq   %xmm6, %xmm10                # W_4[0]
    vmaxsd  %xmm9, %xmm10, %xmm10        # rho' in xmm10 (xmm9 = smalldens)

    /* vx', vy', vz' = W_4[1..3] / rho' */
    vbroadcastsd %xmm10, %ymm10
    vdivpd  %ymm10, %ymm6, %ymm15        # ymm15 = (W0/rho', vx', vy', vz')

    /* E' = max(W_5 / rho', smalle) */
    vdivsd  %xmm10, %xmm9, %xmm14
    vmaxsd  %xmm8, %xmm14, %xmm14        # E' in xmm14 (xmm8 = smalle)

    /* e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    vextractf128 $0, %ymm15, %xmm11      # xmm11 = (W0/rho', vx')
    vextractf128 $1, %ymm15, %xmm13      # xmm13 = (vy', vz')
    vunpckhpd %xmm11, %xmm11, %xmm11     # xmm11 = vx'
    vmovq   %xmm13, %xmm0                # xmm0 = vy'
    vunpckhpd %xmm13, %xmm13, %xmm1      # xmm1 = vz'
    vmulsd  %xmm11, %xmm11, %xmm11       # vx'^2
    vmulsd  %xmm0, %xmm0, %xmm0          # vy'^2
    vmulsd  %xmm1, %xmm1, %xmm1          # vz'^2
    vaddsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm1, %xmm11, %xmm11        # sum of squares
    vmulsd  %xmm13, %xmm11, %xmm11       # 0.5 * sum (xmm13 = 0.5)
    vsubsd  %xmm11, %xmm14, %xmm11       # E' - 0.5*sum
    vmaxsd  %xmm8, %xmm11, %xmm11        # e' in xmm11

    /* Store results: first 4 components (rho', vx', vy', vz') */
    vblendpd $1, %ymm10, %ymm15, %ymm15  # ymm15 = (rho', vx', vy', vz')
    vmovupd %ymm15, (%rdx)
    vmovsd  %xmm14, 32(%rdx)             # E'
    vmovsd  %xmm11, 40(%rdx)             # e'

    /* Advance pointers */
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx

    decq    %r10
    jnz     .Lloop

.Lend:
    vzeroupper
    ret

.size spark_rkupdate, .-spark_rkupdate
