/* void spark_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q, rdx = flat
 *
 * q holds cells -3 .. n+2, 7 doubles per cell:
 *   0 density, 8 vx, 16 vy, 24 vz, 32 pressure, 40 gamma, 48 eint
 * Cell j lives at  q + 56*(j+3).
 *
 * Strategy: one scalar pass over j = -1 .. n computing f_j, keeping the
 * last three f values in registers.  At step j (j >= 1) we can emit
 *   flat[j-1] = min(f_{j-2}, f_{j-1}, f_j).
 * Pressure reads touch j-2 .. j+2, i.e. cells -3 .. n+2: exactly the
 * guard cells provided.
 */

        .section .rodata
        .align  16
.LCabs:         .quad   0x7fffffffffffffff
                .quad   0x7fffffffffffffff
        .align  8
.LCone:         .double 1.0
.LCeta:         .double 1e-99
.LC085:         .double 0.85
.LC075:         .double 0.75
.LCinv10:       .double 10.0            /* 1 / (0.85 - 0.75) */
.LCinv05:       .double 2.0             /* 1 / (0.75 - 0.25) */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        .cfi_startproc

        /* r8 -> cell j = -1, i.e. q + 56*2 */
        leaq    112(%rsi), %r8
        movq    $-1, %rcx               /* j */

        vmovsd  .LCone(%rip),   %xmm8
        vmovsd  .LCeta(%rip),   %xmm9
        vmovsd  .LC085(%rip),   %xmm10
        vmovsd  .LC075(%rip),   %xmm11
        vmovsd  .LCinv10(%rip), %xmm12
        vmovsd  .LCinv05(%rip), %xmm13
        vxorpd  %xmm14, %xmm14, %xmm14          /* 0.0 */
        vmovapd .LCabs(%rip), %xmm1             /* abs mask */

        /* window: xmm5 = f_{j-2}, xmm6 = f_{j-1}, xmm7 = f_j */
        vmovapd %xmm8, %xmm5
        vmovapd %xmm8, %xmm6
        vmovapd %xmm8, %xmm7

.Lloop:
        /* ---- Delta p_j = |p_{j+1} - p_{j-1}| ---- */
        vmovsd   88(%r8), %xmm3                 /* p_{j+1} */
        vsubsd  -24(%r8), %xmm3, %xmm15         /* - p_{j-1} */
        vandpd  %xmm1, %xmm15, %xmm15           /* xmm15 = Delta p_j */

        /* ---- denom = max(eta, |p_{j+2} - p_{j-2}|) ---- */
        vmovsd  144(%r8), %xmm0                 /* p_{j+2} */
        vsubsd  -80(%r8), %xmm0, %xmm0          /* - p_{j-2} */
        vandpd  %xmm1, %xmm0, %xmm0
        vmaxsd  %xmm9, %xmm0, %xmm0

        /* b_j, then a_j = max(0, min(1, (0.85 - b_j) * 10)) */
        vdivsd  %xmm0, %xmm15, %xmm0            /* b_j */
        vsubsd  %xmm0, %xmm10, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vminsd  %xmm8, %xmm0, %xmm0
        vmaxsd  %xmm14, %xmm0, %xmm0            /* a_j */

        /* Z_j = Delta p_j / (gamma_j * p_j) */
        vmovsd  32(%r8), %xmm2                  /* p_j */
        vmulsd  40(%r8), %xmm2, %xmm2           /* * gamma_j */
        vdivsd  %xmm2, %xmm15, %xmm2            /* Z_j */

        /* min(1, (0.75 - Z_j) * 2), then max with a_j */
        vsubsd  %xmm2, %xmm11, %xmm2
        vmulsd  %xmm13, %xmm2, %xmm2
        vminsd  %xmm8, %xmm2, %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2

        /* f_j = (u_{j+1} < u_{j-1}) ? above : 1.0 */
        vmovsd   64(%r8), %xmm3                 /* u_{j+1} */
        vmovsd  -48(%r8), %xmm4                 /* u_{j-1} */
        vcmpltsd %xmm4, %xmm3, %xmm3
        vblendvpd %xmm3, %xmm2, %xmm8, %xmm2    /* mask ? xmm2 : 1.0 */

        /* shift window */
        vmovapd %xmm6, %xmm5
        vmovapd %xmm7, %xmm6
        vmovapd %xmm2, %xmm7

        /* flat[j-1] = min(f_{j-2}, f_{j-1}, f_j) for j >= 1 */
        cmpq    $1, %rcx
        jl      .Lnext
        vminsd  %xmm6, %xmm5, %xmm0
        vminsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, -8(%rdx,%rcx,8)

.Lnext:
        addq    $56, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jle     .Lloop

        vzeroupper
        ret
        .cfi_endproc
        .size   spark_flattening, .-spark_flattening
        .section .note.GNU-stack,"",@progbits
