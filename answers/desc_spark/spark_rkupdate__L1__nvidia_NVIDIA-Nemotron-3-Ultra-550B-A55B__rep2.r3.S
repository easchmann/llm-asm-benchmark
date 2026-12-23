.code64

.section .rodata
.align 8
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

    /* Save callee-saved registers */
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Compute factor = -dt/dx */
    vdivsd  %xmm1, %xmm0, %xmm7     # xmm7 = dt/dx
    vxorpd  %xmm0, %xmm0, %xmm0     # xmm0 = 0
    vsubsd  %xmm7, %xmm0, %xmm7     # xmm7 = -dt/dx  (factor)

    /* Move constants to preserved registers */
    movsd   %xmm2, %xmm8            # c1
    movsd   %xmm3, %xmm9            # c2
    movsd   %xmm4, %xmm10           # c3
    movsd   %xmm5, %xmm11           # smalldens
    movsd   %xmm6, %xmm12           # smalle
    movsd   half(%rip), %xmm13      # 0.5

    /* Set up pointers and loop counter */
    mov     %rsi, %r12              # p_s0 = s0
    mov     %rdx, %r13              # p_s  = s
    mov     %rcx, %r14              # p_flux = flux (points to flux[i])
    mov     %rdi, %r15              # counter = n

    /* Allocate stack space: W[5] (40 bytes) + E0, E (16 bytes) = 56, round to 64 */
    sub     $64, %rsp

.Lloop:
    /* Load s0: rho0, vx0, vy0, vz0, E0 */
    movsd   0(%r12), %xmm0          # rho0
    movsd   8(%r12), %xmm1          # vx0
    movsd   16(%r12), %xmm2         # vy0
    movsd   24(%r12), %xmm3         # vz0
    movsd   32(%r12), %xmm4         # E0

    /* Load s: rho, vx, vy, vz, E */
    movsd   0(%r13), %xmm5          # rho
    movsd   8(%r13), %xmm6          # vx
    movsd   16(%r13), %xmm14        # vy
    movsd   24(%r13), %xmm15        # vz
    movsd   32(%r13), %xmm4         # E (overwrites E0, will spill)

    /* Spill E and E0 to stack */
    movsd   %xmm4, 48(%rsp)         # store E
    movsd   32(%r12), %xmm4         # reload E0 from s0
    movsd   %xmm4, 40(%rsp)         # store E0

    /* We'll compute W[k] = c1*U0[k] + c2*Us[k] + flux_term for k=0..4 */
    /* flux_term = c3 * factor * (flux[i+1][k] - flux[i][k]) */

    /* ---------- k = 0 (mass) ---------- */
    /* flux_term */
    movsd   40(%r14), %xmm4             # flux_i1[0]
    vsubsd  0(%r14), %xmm4, %xmm4       # flux_i1[0] - flux_i[0]
    vmulsd  %xmm7, %xmm4, %xmm4         # * factor
    vmulsd  %xmm10, %xmm4, %xmm4        # * c3

    /* c1*U0[0] + c2*Us[0] */
    movsd   %xmm0, %xmm3                # rho0
    vmulsd  %xmm8, %xmm3, %xmm3         # c1*rho0
    movsd   %xmm5, %xmm2                # rho
    vmulsd  %xmm9, %xmm2, %xmm2         # c2*rho
    vaddsd  %xmm2, %xmm3, %xmm3         # c1*U0 + c2*Us

    /* add flux_term */
    vaddsd  %xmm4, %xmm3, %xmm3
    movsd   %xmm3, 0(%rsp)              # W[0]

    /* ---------- k = 1 (x-momentum) ---------- */
    /* flux_term */
    movsd   48(%r14), %xmm4             # flux_i1[1]
    vsubsd  8(%r14), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4

    /* c1*U0[1] + c2*Us[1] */
    movsd   %xmm0, %xmm3                # rho0
    vmulsd  %xmm1, %xmm3, %xmm3         # rho0*vx0
    vmulsd  %xmm8, %xmm3, %xmm3         # c1*rho0*vx0
    movsd   %xmm5, %xmm2                # rho
    vmulsd  %xmm6, %xmm2, %xmm2         # rho*vx
    vmulsd  %xmm9, %xmm2, %xmm2         # c2*rho*vx
    vaddsd  %xmm2, %xmm3, %xmm3

    vaddsd  %xmm4, %xmm3, %xmm3
    movsd   %xmm3, 8(%rsp)              # W[1]

    /* ---------- k = 2 (y-momentum) ---------- */
    /* flux_term */
    movsd   56(%r14), %xmm4             # flux_i1[2]
    vsubsd  16(%r14), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4

    /* c1*U0[2] + c2*Us[2] */
    movsd   %xmm0, %xmm3                # rho0
    vmulsd  %xmm2, %xmm3, %xmm3         # rho0*vy0
    vmulsd  %xmm8, %xmm3, %xmm3         # c1*rho0*vy0
    movsd   %xmm5, %xmm2                # rho
    vmulsd  %xmm14, %xmm2, %xmm2        # rho*vy
    vmulsd  %xmm9, %xmm2, %xmm2         # c2*rho*vy
    vaddsd  %xmm2, %xmm3, %xmm3

    vaddsd  %xmm4, %xmm3, %xmm3
    movsd   %xmm3, 16(%rsp)             # W[2]

    /* ---------- k = 3 (z-momentum) ---------- */
    /* flux_term */
    movsd   64(%r14), %xmm4             # flux_i1[3]
    vsubsd  24(%r14), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4

    /* c1*U0[3] + c2*Us[3] */
    movsd   %xmm0, %xmm3                # rho0
    vmulsd  %xmm15, %xmm3, %xmm3        # rho0*vz0 (vz0 is in xmm15? Wait: vz0 is in xmm3 originally, but we overwrote xmm3. We need vz0. Let's fix: we have vz0 in xmm3 from load, but we used xmm3 as temp. We should use another register for vz0. Let's restructure: we have vz0 in xmm3 initially, but we used xmm3 for temp. We can use xmm1 for temp instead, since xmm1 (vx0) is no longer needed. But xmm1 is free. Let's use xmm1 for c1*U0[3]. We'll adjust.)

    /* We need to keep vz0. It was loaded into xmm3. But we used xmm3 as temp for c1*U0[0] etc. Actually, we used xmm3 as temp for c1*U0 in each k. We can use a different temp register for each k. Let's use xmm1 for k=3 since vx0 is dead. */

    /* Let's recompute k=3 with correct registers: */
    /* c1*U0[3]: use xmm1 as temp (vx0 dead) */
    movsd   %xmm0, %xmm1                # rho0
    vmulsd  %xmm3, %xmm1, %xmm1         # rho0 * vz0 (vz0 still in xmm3)
    vmulsd  %xmm8, %xmm1, %xmm1         # c1*rho0*vz0

    /* c2*Us[3]: use xmm2 as temp (rho0*vy0 dead) */
    movsd   %xmm5, %xmm2                # rho
    vmulsd  %xmm15, %xmm2, %xmm2        # rho * vz (vz in xmm15)
    vmulsd  %xmm9, %xmm2, %xmm2         # c2*rho*vz

    vaddsd  %xmm2, %xmm1, %xmm1         # c1*U0 + c2*Us
    vaddsd  %xmm4, %xmm1, %xmm1         # + flux_term
    movsd   %xmm1, 24(%rsp)             # W[3]

    /* ---------- k = 4 (energy) ---------- */
    /* flux_term */
    movsd   72(%r14), %xmm4             # flux_i1[4]
    vsubsd  32(%r14), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4

    /* c1*U0[4] + c2*Us[4] */
    movsd   40(%rsp), %xmm1             # E0
    vmulsd  %xmm0, %xmm1, %xmm1         # rho0*E0
    vmulsd  %xmm8, %xmm1, %xmm1         # c1*rho0*E0

    movsd   48(%rsp), %xmm2             # E
    vmulsd  %xmm5, %xmm2, %xmm2         # rho*E
    vmulsd  %xmm9, %xmm2, %xmm2         # c2*rho*E

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    movsd   %xmm1, 32(%rsp)             # W[4]

    /* ---------- Compute updated state ---------- */
    /* rho' = max(W[0], smalldens) */
    movsd   0(%rsp), %xmm0
    vmaxsd  %xmm11, %xmm0, %xmm0        # rho'
    movsd   %xmm0, 0(%r13)              # store rho'

    /* vx' = W[1] / rho' */
    movsd   8(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, 8(%r13)

    /* vy' = W[2] / rho' */
    movsd   16(%rsp), %xmm2
    vdivsd  %xmm0, %xmm2, %xmm2
    movsd   %xmm2, 16(%r13)

    /* vz' = W[3] / rho' */
    movsd   24(%rsp), %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3
    movsd   %xmm3, 24(%r13)

    /* E' = max(W[4] / rho', smalle) */
    movsd   32(%rsp), %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4
    vmaxsd  %xmm12, %xmm4, %xmm4        # E'
    movsd   %xmm4, 32(%r13)

    /* e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    vmulsd  %xmm1, %xmm1, %xmm5         # vx'^2
    vmulsd  %xmm2, %xmm2, %xmm6         # vy'^2
    vmulsd  %xmm3, %xmm3, %xmm7         # vz'^2
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5         # sum of squares
    vmulsd  %xmm13, %xmm5, %xmm5        # 0.5 * sum
    vsubsd  %xmm5, %xmm4, %xmm5         # E' - 0.5*sum
    vmaxsd  %xmm12, %xmm5, %xmm5        # e'
    movsd   %xmm5, 40(%r13)             # store e'

    /* Advance pointers */
    add     $48, %r12                   # s0 += 6*8
    add     $48, %r13                   # s  += 6*8
    add     $40, %r14                   # flux_i += 5*8
    dec     %r15
    jnz     .Lloop

    /* Clean up stack and return */
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

.size spark_rkupdate, .-spark_rkupdate
