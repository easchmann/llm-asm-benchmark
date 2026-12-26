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

    /* Move double arguments to permanent registers */
    movsd   %xmm0, %xmm7        # dt
    movsd   %xmm1, %xmm8        # dx
    vdivsd  %xmm8, %xmm7, %xmm7 # dt/dx
    vxorpd  %xmm8, %xmm8, %xmm8 # zero
    vsubsd  %xmm7, %xmm8, %xmm7 # -dt/dx  -> factor in xmm7

    movsd   %xmm2, %xmm9        # c1
    movsd   %xmm3, %xmm10       # c2
    movsd   %xmm4, %xmm11       # c3
    movsd   %xmm5, %xmm12       # smalldens
    movsd   %xmm6, %xmm13       # smalle

    /* Load constant 0.5 into xmm14 (preserved throughout loop) */
    movsd   half(%rip), %xmm14  # 0.5

    /* Set up pointers and loop counter */
    mov     %rsi, %r11          # p_s0 = s0
    mov     %rdx, %r12          # p_s  = s
    mov     %rcx, %r13          # p_flux_i = flux
    mov     %rdi, %r10          # counter = n

    /* Allocate stack space for W[5] (40 bytes) + spilled E0, E (16 bytes) = 56, round to 64 */
    sub     $64, %rsp

.Lloop:
    /* Load s0: rho0, vx0, vy0, vz0, E0 */
    movsd   0(%r11), %xmm0      # rho0
    movsd   8(%r11), %xmm1      # vx0
    movsd   16(%r11), %xmm2     # vy0
    movsd   24(%r11), %xmm3     # vz0
    movsd   32(%r11), %xmm4     # E0

    /* Load s: rho, vx, vy, vz, E */
    movsd   0(%r12), %xmm5      # rho
    movsd   8(%r12), %xmm6      # vx
    movsd   16(%r12), %xmm8     # vy
    movsd   24(%r12), %xmm15    # vz
    movsd   32(%r12), %xmm4     # E (reuse xmm4, E0 will be spilled first)

    /* Spill E0 and E to stack (free xmm4) */
    movsd   %xmm4, 48(%rsp)     # E  (temporarily in xmm4)
    movsd   32(%r11), %xmm4     # reload E0
    movsd   %xmm4, 40(%rsp)     # E0

    /* ---------- k = 0 (mass) ---------- */
    /* flux_term = c3 * factor * (flux_i1[0] - flux_i[0]) */
    movsd   40(%r13), %xmm4             # flux_i1[0]
    vsubsd  0(%r13), %xmm4, %xmm4       # flux_i1[0] - flux_i[0]
    vmulsd  %xmm7, %xmm4, %xmm4         # * factor
    vmulsd  %xmm11, %xmm4, %xmm4        # * c3

    /* c1 * U0[0] = c1 * rho0 */
    movsd   %xmm0, %xmm15
    vmulsd  %xmm9, %xmm15, %xmm15

    /* add flux_term */
    vaddsd  %xmm4, %xmm15, %xmm15

    /* c2 * Us[0] = c2 * rho */
    movsd   %xmm5, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4

    /* W[0] = c1*U0[0] + c2*Us[0] + flux_term */
    vaddsd  %xmm4, %xmm15, %xmm15
    movsd   %xmm15, 0(%rsp)             # store W[0]

    /* ---------- k = 1 (x-momentum) ---------- */
    /* flux_term */
    movsd   48(%r13), %xmm4             # flux_i1[1]
    vsubsd  8(%r13), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm11, %xmm4, %xmm4

    /* c1 * U0[1] = c1 * rho0 * vx0 */
    movsd   %xmm0, %xmm15
    vmulsd  %xmm1, %xmm15, %xmm15       # rho0 * vx0
    vmulsd  %xmm9, %xmm15, %xmm15       # * c1

    /* c2 * Us[1] = c2 * rho * vx (reuse xmm1 for temporary) */
    movsd   %xmm5, %xmm1                # rho
    vmulsd  %xmm6, %xmm1, %xmm1         # rho * vx
    vmulsd  %xmm10, %xmm1, %xmm1        # * c2

    /* W[1] */
    vaddsd  %xmm1, %xmm15, %xmm15
    vaddsd  %xmm4, %xmm15, %xmm15
    movsd   %xmm15, 8(%rsp)             # store W[1]

    /* ---------- k = 2 (y-momentum) ---------- */
    /* flux_term */
    movsd   56(%r13), %xmm4             # flux_i1[2]
    vsubsd  16(%r13), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm11, %xmm4, %xmm4

    /* c1 * U0[2] = c1 * rho0 * vy0 */
    movsd   %xmm0, %xmm15
    vmulsd  %xmm2, %xmm15, %xmm15
    vmulsd  %xmm9, %xmm15, %xmm15

    /* c2 * Us[2] = c2 * rho * vy (reuse xmm2) */
    movsd   %xmm5, %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2

    /* W[2] */
    vaddsd  %xmm2, %xmm15, %xmm15
    vaddsd  %xmm4, %xmm15, %xmm15
    movsd   %xmm15, 16(%rsp)            # store W[2]

    /* ---------- k = 3 (z-momentum) ---------- */
    /* flux_term */
    movsd   64(%r13), %xmm4             # flux_i1[3]
    vsubsd  24(%r13), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm11, %xmm4, %xmm4

    /* c1 * U0[3] = c1 * rho0 * vz0 (use xmm1 as temp, vx0 no longer needed) */
    movsd   %xmm0, %xmm1                # rho0
    vmulsd  %xmm3, %xmm1, %xmm1         # rho0 * vz0
    vmulsd  %xmm9, %xmm1, %xmm1         # * c1

    /* c2 * Us[3] = c2 * rho * vz (vz is in xmm15, vz0 in xmm3 no longer needed) */
    movsd   %xmm5, %xmm3                # rho -> xmm3
    vmulsd  %xmm15, %xmm3, %xmm3        # rho * vz
    vmulsd  %xmm10, %xmm3, %xmm3        # * c2

    /* W[3] = c1*U0[3] + flux_term + c2*Us[3] */
    vaddsd  %xmm4, %xmm1, %xmm1         # c1*U0 + flux
    vaddsd  %xmm3, %xmm1, %xmm1         # + c2*Us
    movsd   %xmm1, 24(%rsp)             # store W[3]

    /* ---------- k = 4 (energy) ---------- */
    /* flux_term */
    movsd   72(%r13), %xmm4             # flux_i1[4]
    vsubsd  32(%r13), %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vmulsd  %xmm11, %xmm4, %xmm4

    /* c1 * U0[4] = c1 * rho0 * E0 (reload E0) */
    movsd   40(%rsp), %xmm15            # E0
    vmulsd  %xmm0, %xmm15, %xmm15       # rho0 * E0
    vmulsd  %xmm9, %xmm15, %xmm15       # * c1

    /* c2 * Us[4] = c2 * rho * E (reload E, use xmm1 as temp) */
    movsd   48(%rsp), %xmm1             # E
    vmulsd  %xmm5, %xmm1, %xmm1         # rho * E
    vmulsd  %xmm10, %xmm1, %xmm1        # * c2

    /* W[4] */
    vaddsd  %xmm1, %xmm15, %xmm15
    vaddsd  %xmm4, %xmm15, %xmm15
    movsd   %xmm15, 32(%rsp)            # store W[4]

    /* ---------- Compute updated state ---------- */
    /* rho' = max(W[0], smalldens) */
    movsd   0(%rsp), %xmm0
    vmaxsd  %xmm12, %xmm0, %xmm0        # rho'
    movsd   %xmm0, 0(%r12)              # store rho'

    /* vx' = W[1] / rho' */
    movsd   8(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, 8(%r12)

    /* vy' = W[2] / rho' */
    movsd   16(%rsp), %xmm2
    vdivsd  %xmm0, %xmm2, %xmm2
    movsd   %xmm2, 16(%r12)

    /* vz' = W[3] / rho' */
    movsd   24(%rsp), %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3
    movsd   %xmm3, 24(%r12)

    /* E' = max(W[4] / rho', smalle) */
    movsd   32(%rsp), %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4
    vmaxsd  %xmm13, %xmm4, %xmm4        # E'
    movsd   %xmm4, 32(%r12)

    /* e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    vmulsd  %xmm1, %xmm1, %xmm5         # vx'^2
    vmulsd  %xmm2, %xmm2, %xmm6         # vy'^2
    vmulsd  %xmm3, %xmm3, %xmm8         # vz'^2
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm8, %xmm5, %xmm5         # sum of squares
    vmulsd  %xmm14, %xmm5, %xmm5        # 0.5 * sum (0.5 in xmm14)
    vsubsd  %xmm5, %xmm4, %xmm5         # E' - 0.5*sum
    vmaxsd  %xmm13, %xmm5, %xmm5        # e'
    movsd   %xmm5, 40(%r12)             # store e'

    /* Advance pointers */
    add     $48, %r11                   # s0 += 6*8
    add     $48, %r12                   # s  += 6*8
    add     $40, %r13                   # flux_i += 5*8
    dec     %r10
    jnz     .Lloop

    /* Clean up stack and return */
    add     $64, %rsp
    pop     %r13
    pop     %r12
    ret

.size spark_rkupdate, .-spark_rkupdate
