.code64

.section .rodata
.align 16
half:
    .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    /* Arguments:
     *   rdi = n (long)
     *   rsi = s0 (const double*)
     *   rdx = s (double*)
     *   rcx = flux (const double*)
     *   xmm0 = dt
     *   xmm1 = dx
     *   xmm2 = c1
     *   xmm3 = c2
     *   xmm4 = c3
     *   xmm5 = smalldens
     *   xmm6 = smalle
     */

    /* Save callee-saved GP registers */
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Allocate stack space:
     *   Save 10 XMM registers (xmm6-xmm15): 10*16 = 160 bytes
     *   W[5] (5 doubles): 40 bytes
     *   E0, E: 16 bytes
     *   Total = 216, round up to 224 for 16-byte alignment
     */
    sub     $224, %rsp

    /* Save callee-saved XMM registers (xmm6-xmm15) */
    vmovdqu %xmm6,  0(%rsp)
    vmovdqu %xmm7, 16(%rsp)
    vmovdqu %xmm8, 32(%rsp)
    vmovdqu %xmm9, 48(%rsp)
    vmovdqu %xmm10, 64(%rsp)
    vmovdqu %xmm11, 80(%rsp)
    vmovdqu %xmm12, 96(%rsp)
    vmovdqu %xmm13, 112(%rsp)
    vmovdqu %xmm14, 128(%rsp)
    vmovdqu %xmm15, 144(%rsp)

    /* Compute factor = -dt/dx */
    vdivsd  %xmm1, %xmm0, %xmm7     # xmm7 = dt/dx
    vxorpd  %xmm0, %xmm0, %xmm0     # xmm0 = 0
    vsubsd  %xmm7, %xmm0, %xmm7     # xmm7 = -dt/dx  (factor)

    /* Move constants to callee-saved registers (xmm8-xmm12, xmm13) */
    vmovsd  %xmm2, %xmm8            # c1
    vmovsd  %xmm3, %xmm9            # c2
    vmovsd  %xmm4, %xmm10           # c3
    vmovsd  %xmm5, %xmm11           # smalldens
    vmovsd  %xmm6, %xmm12           # smalle
    vmovsd  half(%rip), %xmm13      # 0.5

    /* Set up pointers and loop counter */
    mov     %rsi, %r12              # p_s0 = s0
    mov     %rdx, %r13              # p_s  = s
    mov     %rcx, %r14              # p_flux = flux (points to flux[i])
    mov     %rdi, %r15              # counter = n

    /* Offsets for stack locals (after saved XMMs) */
    .equ W0, 160
    .equ W1, 168
    .equ W2, 176
    .equ W3, 184
    .equ W4, 192
    .equ E0_STK, 200
    .equ E_STK, 208

.Lloop:
    /* Load s0: rho0, vx0, vy0, vz0, E0 */
    vmovsd  0(%r12), %xmm0          # rho0
    vmovsd  8(%r12), %xmm1          # vx0
    vmovsd  16(%r12), %xmm2         # vy0
    vmovsd  24(%r12), %xmm3         # vz0
    vmovsd  32(%r12), %xmm4         # E0

    /* Load s: rho, vx, vy, vz, E (internal energy not read) */
    vmovsd  0(%r13), %xmm5          # rho
    vmovsd  8(%r13), %xmm6          # vx
    vmovsd  16(%r13), %xmm14        # vy
    vmovsd  24(%r13), %xmm15        # vz
    vmovsd  32(%r13), %xmm4         # E (overwrites E0)

    /* Spill E and E0 to stack */
    vmovsd  %xmm4, E_STK(%rsp)      # store E
    vmovsd  32(%r12), %xmm4         # reload E0 from s0
    vmovsd  %xmm4, E0_STK(%rsp)     # store E0

    /* We'll compute W[k] = c1*U0[k] + c2*Us[k] + flux_term for k=0..4 */
    /* flux_term = c3 * factor * (flux[i+1][k] - flux[i][k]) */
    /* factor in xmm7, c3 in xmm10 */

    /* ---------- k = 0 (mass) ---------- */
    /* flux_term */
    vmovsd  40(%r14), %xmm4         # flux_i1[0]
    vsubsd  0(%r14), %xmm4, %xmm4   # flux_i1[0] - flux_i[0]
    vmulsd  %xmm7, %xmm4, %xmm4     # * factor
    vmulsd  %xmm10, %xmm4, %xmm4    # * c3

    /* c1*U0[0] + c2*Us[0] */
    vmovsd  %xmm0, %xmm1            # rho0
    vmulsd  %xmm8, %xmm1, %xmm1     # c1*rho0
    vmovsd  %xmm5, %xmm2            # rho
    vmulsd  %xmm9, %xmm2, %xmm2     # c2*rho
    vaddsd  %xmm2, %xmm1, %xmm1     # c1*U0 + c2*Us

    /* add flux_term */
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, W0(%rsp)         # W[0]

    /* ---------- k = 1 (x-momentum) ---------- */
    /* flux_term */
    vmovsd  48(%r14), %xmm4         # flux_i1[1]
    vsubsd  8(%r14), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4

    /* c1*U0[1] + c2*Us[1] */
    vmovsd  %xmm0, %xmm1            # rho0
    vmulsd  %xmm1, %xmm1, %xmm1     # rho0*vx0 (xmm1 still holds rho0? Wait: xmm1 was overwritten above. We need vx0 in xmm1. But we lost vx0! We must reload vx0 or preserve it.)
    /* Fix: we need vx0. We have it originally in xmm1 but we overwrote it. Let's use a different register for the c1*U0 computation. We have xmm2, xmm3 free? xmm2=vy0, xmm3=vz0. We can use xmm4? But xmm4 holds flux_term. We'll use xmm1 for vx0, but we must not overwrite it until after we compute U0[1]. So we should compute U0[1] using a temporary that doesn't destroy vx0. Let's restructure: use xmm4 for flux_term, and use xmm1 for vx0, but we need a temp for c1*U0. We can use xmm2? But xmm2 holds vy0. We can use xmm3? We'll use xmm2 for c1*U0[1] and then restore? Better: keep vx0 in xmm1, and use xmm4 for flux_term, but we need another register for c1*U0. We have xmm5 (rho), xmm6 (vx). We can use xmm5? No, we need rho. Let's use xmm14? It holds vy. We can spill vy0? Actually we have plenty of registers if we use the saved ones. But we are using xmm14 for vy (from s). We can use xmm14 as temp after we've loaded vy? But we need vy for k=2. Let's just use xmm1 for vx0 and compute c1*U0[1] in xmm1 itself? That would destroy vx0. But we don't need vx0 after k=1. So we can overwrite xmm1. However, we need vx0 for U0[1] computation: rho0*vx0. We have rho0 in xmm0, vx0 in xmm1. We can do vmulsd %xmm0, %xmm1, %xmm1 -> xmm1 = rho0*vx0. Then multiply by c1. That's fine because we don't need vx0 afterwards. But we used xmm1 for W[0] result? No, W[0] is stored. So we can reuse xmm1. Let's do that. */

    /* Recompute k=1 with correct register usage: */
    /* flux_term already in xmm4 */
    /* c1*U0[1] */
    vmovsd  %xmm0, %xmm1            # rho0 (xmm0 still rho0)
    vmulsd  8(%r12), %xmm1, %xmm1   # rho0 * vx0 (load vx0 from memory)
    vmulsd  %xmm8, %xmm1, %xmm1     # c1*rho0*vx0

    /* c2*Us[1] */
    vmovsd  %xmm5, %xmm2            # rho
    vmulsd  %xmm6, %xmm2, %xmm2     # rho*vx (vx in xmm6)
    vmulsd  %xmm9, %xmm2, %xmm2     # c2*rho*vx

    vaddsd  %xmm2, %xmm1, %xmm1     # c1*U0 + c2*Us
    vaddsd  %xmm4, %xmm1, %xmm1     # + flux_term
    vmovsd  %xmm1, W1(%rsp)         # W[1]

    /* ---------- k = 2 (y-momentum) ---------- */
    /* flux_term */
    vmovsd  56(%r14), %xmm4         # flux_i1[2]
    vsubsd  16(%r14), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4

    /* c1*U0[2] */
    vmovsd  %xmm0, %xmm1            # rho0
    vmulsd  16(%r12), %xmm1, %xmm1  # rho0 * vy0 (load vy0 from memory)
    vmulsd  %xmm8, %xmm1, %xmm1     # c1*rho0*vy0

    /* c2*Us[2] */
    vmovsd  %xmm5, %xmm2            # rho
    vmulsd  %xmm14, %xmm2, %xmm2    # rho*vy (vy in xmm14)
    vmulsd  %xmm9, %xmm2, %xmm2     # c2*rho*vy

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, W2(%rsp)         # W[2]

    /* ---------- k = 3 (z-momentum) ---------- */
    /* flux_term */
    vmovsd  64(%r14), %xmm4         # flux_i1[3]
    vsubsd  24(%r14), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4

    /* c1*U0[3] */
    vmovsd  %xmm0, %xmm1            # rho0
    vmulsd  24(%r12), %xmm1, %xmm1  # rho0 * vz0 (load vz0 from memory)
    vmulsd  %xmm8, %xmm1, %xmm1     # c1*rho0*vz0

    /* c2*Us[3] */
    vmovsd  %xmm5, %xmm2            # rho
    vmulsd  %xmm15, %xmm2, %xmm2    # rho*vz (vz in xmm15)
    vmulsd  %xmm9, %xmm2, %xmm2     # c2*rho*vz

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, W3(%rsp)         # W[3]

    /* ---------- k = 4 (energy) ---------- */
    /* flux_term */
    vmovsd  72(%r14), %xmm4         # flux_i1[4]
    vsubsd  32(%r14), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4

    /* c1*U0[4] */
    vmovsd  E0_STK(%rsp), %xmm1     # E0
    vmulsd  %xmm0, %xmm1, %xmm1     # rho0*E0
    vmulsd  %xmm8, %xmm1, %xmm1     # c1*rho0*E0

    /* c2*Us[4] */
    vmovsd  E_STK(%rsp), %xmm2      # E
    vmulsd  %xmm5, %xmm2, %xmm2     # rho*E
    vmulsd  %xmm9, %xmm2, %xmm2     # c2*rho*E

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, W4(%rsp)         # W[4]

    /* ---------- Compute updated state ---------- */
    /* rho' = max(W[0], smalldens) */
    vmovsd  W0(%rsp), %xmm0
    vmaxsd  %xmm11, %xmm0, %xmm0    # rho'
    vmovsd  %xmm0, 0(%r13)          # store rho'

    /* vx' = W[1] / rho' */
    vmovsd  W1(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r13)

    /* vy' = W[2] / rho' */
    vmovsd  W2(%rsp), %xmm2
    vdivsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%r13)

    /* vz' = W[3] / rho' */
    vmovsd  W3(%rsp), %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, 24(%r13)

    /* E' = max(W[4] / rho', smalle) */
    vmovsd  W4(%rsp), %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4
    vmaxsd  %xmm12, %xmm4, %xmm4    # E'
    vmovsd  %xmm4, 32(%r13)

    /* e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    vmulsd  %xmm1, %xmm1, %xmm5     # vx'^2
    vmulsd  %xmm2, %xmm2, %xmm6     # vy'^2
    vmulsd  %xmm3, %xmm3, %xmm7     # vz'^2
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5     # sum of squares
    vmulsd  %xmm13, %xmm5, %xmm5    # 0.5 * sum
    vsubsd  %xmm5, %xmm4, %xmm5     # E' - 0.5*sum
    vmaxsd  %xmm12, %xmm5, %xmm5    # e'
    vmovsd  %xmm5, 40(%r13)         # store e'

    /* Advance pointers */
    add     $48, %r12               # s0 += 6*8
    add     $48, %r13               # s  += 6*8
    add     $40, %r14               # flux_i += 5*8
    dec     %r15
    jnz     .Lloop

    /* Restore callee-saved XMM registers */
    vmovdqu 0(%rsp), %xmm6
    vmovdqu 16(%rsp), %xmm7
    vmovdqu 32(%rsp), %xmm8
    vmovdqu 48(%rsp), %xmm9
    vmovdqu 64(%rsp), %xmm10
    vmovdqu 80(%rsp), %xmm11
    vmovdqu 96(%rsp), %xmm12
    vmovdqu 112(%rsp), %xmm13
    vmovdqu 128(%rsp), %xmm14
    vmovdqu 144(%rsp), %xmm15

    /* Clean up stack and return */
    add     $224, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

.size spark_rkupdate, .-spark_rkupdate
