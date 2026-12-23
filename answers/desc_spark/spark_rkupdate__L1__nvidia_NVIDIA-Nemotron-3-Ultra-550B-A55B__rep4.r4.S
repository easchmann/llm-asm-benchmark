.section .rodata
.align 8
.Lhalf:
    .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    /* Save smalldens (xmm5) and smalle (xmm6) to stack */
    subq    $16, %rsp
    vmovsd  %xmm5, (%rsp)           # smalldens
    vmovsd  %xmm6, 8(%rsp)          # smalle

    /* Load them into high registers (from memory, avoids reg-reg move issues) */
    vmovsd  (%rsp), %xmm14          # xmm14 = smalldens
    vmovsd  8(%rsp), %xmm15         # xmm15 = smalle

    /* Compute factor = -c3 * dt / dx */
    vmulsd  %xmm4, %xmm0, %xmm7     # xmm7 = c3 * dt
    vdivsd  %xmm1, %xmm7, %xmm7     # xmm7 = (c3*dt)/dx
    vxorpd  %xmm0, %xmm0, %xmm0     # zero
    vsubsd  %xmm7, %xmm0, %xmm7     # xmm7 = factor = -(c3*dt)/dx

    /* Broadcast constants to YMM registers */
    vbroadcastsd %xmm2, %ymm0       # ymm0 = c1
    vbroadcastsd %xmm3, %ymm1       # ymm1 = c2
    vbroadcastsd %xmm7, %ymm2       # ymm2 = factor

    /* Save c1, c2 scalars for component 5 */
    vmovsd  %xmm2, %xmm5            # xmm5 = c1
    vmovsd  %xmm3, %xmm6            # xmm6 = c2

    /* Load 0.5 constant */
    vmovsd  .Lhalf(%rip), %xmm10    # xmm10 = 0.5

    /* Load initial flux[0] */
    vmovupd (%rcx), %ymm8           # flux[0] components 0-3
    vmovsd  32(%rcx), %xmm9         # flux[0] component 4

    /* Loop counter */
    mov     %rdi, %r10              # n
    test    %r10, %r10
    jz      .Lend

.Lloop:
    /* Load flux[i+1] */
    vmovupd 40(%rcx), %ymm9         # flux[i+1] components 0-3
    vmovsd  72(%rcx), %xmm11        # flux[i+1] component 4

    /* Load s0[i] and s[i] */
    vmovupd (%rsi), %ymm4           # s0[i]: rho0, vx0, vy0, vz0
    vmovsd  32(%rsi), %xmm13        # s0[i]: E0
    vmovupd (%rdx), %ymm5           # s[i]: rho, vx, vy, vz
    vmovsd  32(%rdx), %xmm3         # s[i]: E

    /* Compute flux differences */
    vsubpd  %ymm8, %ymm9, %ymm7     # flux_diff_4 = flux[i+1]_4 - flux[i]_4
    vsubsd  %xmm9, %xmm11, %xmm12   # flux_diff_5

    /* Update flux_i for next iteration */
    vmovapd %ymm9, %ymm8
    vmovapd %xmm11, %xmm9

    /* U0_4 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0) */
    vmovq   %xmm4, %xmm0            # rho0
    vbroadcastsd %xmm0, %ymm3
    vmulpd  %ymm3, %ymm4, %ymm6     # (rho0^2, rho0*vx0, rho0*vy0, rho0*vz0)
    vblendpd $1, %ymm3, %ymm6, %ymm6 # U0_4 in ymm6

    /* U0_5 = rho0 * E0 */
    vmulsd  %xmm0, %xmm13, %xmm13

    /* Us_4 = (rho, rho*vx, rho*vy, rho*vz) */
    vmovq   %xmm5, %xmm1            # rho
    vbroadcastsd %xmm1, %ymm3
    vmulpd  %ymm3, %ymm5, %ymm5     # (rho^2, rho*vx, rho*vy, rho*vz)
    vblendpd $1, %ymm3, %ymm5, %ymm5 # Us_4 in ymm5

    /* Us_5 = rho * E */
    vmulsd  %xmm1, %xmm3, %xmm3

    /* W_4 = c1*U0_4 + c2*Us_4 + factor*flux_diff_4 */
    vmulpd  %ymm0, %ymm6, %ymm6     # c1*U0_4
    vmulpd  %ymm1, %ymm5, %ymm5     # c2*Us_4
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm2, %ymm7, %ymm7     # factor*flux_diff_4
    vaddpd  %ymm7, %ymm6, %ymm6     # W_4 in ymm6

    /* W_5 = c1*U0_5 + c2*Us_5 + factor*flux_diff_5 */
    vmulsd  %xmm5, %xmm13, %xmm13   # c1*U0_5
    vmulsd  %xmm6, %xmm3, %xmm3     # c2*Us_5
    vaddsd  %xmm3, %xmm13, %xmm13
    vmulsd  %xmm7, %xmm12, %xmm12   # factor*flux_diff_5
    vaddsd  %xmm12, %xmm13, %xmm13  # W_5 in xmm13

    /* rho' = max(W_4[0], smalldens) */
    vmovq   %xmm6, %xmm0            # W_4[0]
    vmaxsd  %xmm14, %xmm0, %xmm0    # rho' in xmm0

    /* vx', vy', vz' = W_4[1..3] / rho' */
    vbroadcastsd %xmm0, %ymm1
    vdivpd  %ymm1, %ymm6, %ymm6     # ymm6 = (W0/rho', vx', vy', vz')
    vblendpd $1, %ymm1, %ymm6, %ymm6 # replace lane 0 with rho' -> (rho', vx', vy', vz')

    /* E' = max(W_5 / rho', smalle) */
    vdivsd  %xmm0, %xmm13, %xmm13
    vmaxsd  %xmm15, %xmm13, %xmm13  # E' in xmm13

    /* e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    vextractf128 $0, %ymm6, %xmm12  # xmm12 = (rho', vx')
    vextractf128 $1, %ymm6, %xmm11  # xmm11 = (vy', vz')
    vunpckhpd %xmm12, %xmm12, %xmm12 # xmm12 = (vx', vx')
    vmovq   %xmm11, %xmm1           # xmm1 = vy'
    vunpckhpd %xmm11, %xmm11, %xmm11 # xmm11 = (vz', vz')

    vmulsd  %xmm12, %xmm12, %xmm12  # vx'^2
    vmulsd  %xmm1, %xmm1, %xmm1     # vy'^2
    vmulsd  %xmm11, %xmm11, %xmm11  # vz'^2

    vaddsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12  # sum of squares

    vmulsd  %xmm10, %xmm12, %xmm12  # 0.5 * sum

    vsubsd  %xmm12, %xmm13, %xmm12  # E' - 0.5*sum
    vmaxsd  %xmm15, %xmm12, %xmm12  # e' in xmm12

    /* Store results */
    vmovupd %ymm6, (%rdx)           # rho', vx', vy', vz'
    vmovsd  %xmm13, 32(%rdx)        # E'
    vmovsd  %xmm12, 40(%rdx)        # e'

    /* Advance pointers */
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx

    decq    %r10
    jnz     .Lloop

.Lend:
    addq    $16, %rsp
    vzeroupper
    ret

.size spark_rkupdate, .-spark_rkupdate
