.section .rodata
.align 16
.LC_eta:
    .double 1e-99
.LC_0_85:
    .double 0.85
.LC_0_75:
    .double 0.75
.LC_0_25:
    .double 0.25
.LC_0_10:
    .double 0.10
.LC_0_50:
    .double 0.50
.LC_1_0:
    .double 1.0
.LC_0_0:
    .double 0.0
.LC_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* Load constants into XMM registers (xmm8-xmm15) */
    vmovsd .LC_eta(%rip), %xmm8
    vmovsd .LC_0_85(%rip), %xmm9
    vmovsd .LC_0_75(%rip), %xmm10
    vmovsd .LC_0_25(%rip), %xmm11
    vmovsd .LC_0_10(%rip), %xmm12
    vmovsd .LC_0_50(%rip), %xmm13
    vmovsd .LC_1_0(%rip), %xmm14
    vmovsd .LC_0_0(%rip), %xmm15

    /* rdi = n, rsi = q, rdx = flat */
    mov %rdi, %rcx                /* rcx = loop counter (n) */
    test %rcx, %rcx
    jle .Lend                     /* if n <= 0 return (n>=1 per spec) */

    lea 112(%rsi), %r8            /* r8 = cell_ptr = q + 14 doubles (112 bytes) */

.Lloop:
    /* Load all needed values for cell i (relative to cell_ptr in %r8) */
    vmovsd -80(%r8), %xmm0        /* p_{i-2} */
    vmovsd -24(%r8), %xmm1        /* p_{i-1} */
    vmovsd  32(%r8), %xmm2        /* p_i */
    vmovsd  88(%r8), %xmm3        /* p_{i+1} */
    vmovsd 144(%r8), %xmm4        /* p_{i+2} */
    vmovsd   8(%r8), %xmm5        /* u_i */
    vmovsd  64(%r8), %xmm6        /* u_{i+1} */
    vmovsd  40(%r8), %xmm7        /* gamma_i */

    /* Delta_p_i = |p_{i+1} - p_{i-1}| */
    vsubsd %xmm1, %xmm3, %xmm1    /* xmm1 = p_{i+1} - p_{i-1} */
    vandpd .LC_abs_mask(%rip), %xmm1, %xmm1   /* xmm1 = |Delta_p_i| */

    /* denom = |p_{i+2} - p_{i-2}| */
    vsubsd %xmm0, %xmm4, %xmm3    /* xmm3 = p_{i+2} - p_{i-2} */
    vandpd .LC_abs_mask(%rip), %xmm3, %xmm3   /* xmm3 = denom */

    /* Save Delta_p_i in xmm4 (p_{i+2} no longer needed) */
    vmovapd %xmm1, %xmm4          /* xmm4 = Delta_p_i (128-bit move) */

    /* b_i = Delta_p_i / max(eta, denom) */
    vmaxsd %xmm8, %xmm3, %xmm0    /* xmm0 = max(eta, denom) */
    vdivsd %xmm0, %xmm1, %xmm1    /* xmm1 = b_i */

    /* Z_i = Delta_p_i / (gamma_i * p_i) */
    vmulsd %xmm2, %xmm7, %xmm0    /* xmm0 = gamma_i * p_i */
    vdivsd %xmm0, %xmm4, %xmm0    /* xmm0 = Z_i */

    /* a_i = max(0, min(1, (0.85 - b_i) / 0.10)) */
    vsubsd %xmm1, %xmm9, %xmm1    /* xmm1 = 0.85 - b_i */
    vdivsd %xmm12, %xmm1, %xmm1   /* xmm1 = (0.85 - b_i) / 0.10 */
    vminsd %xmm14, %xmm1, %xmm1   /* xmm1 = min(1, ...) */
    vmaxsd %xmm15, %xmm1, %xmm1   /* xmm1 = a_i */

    /* If u_{i+1} < u_i then compute f_i else f_i = 1 */
    vucomisd %xmm6, %xmm5         /* compare u_i (xmm5) and u_{i+1} (xmm6) */
    ja .Lcompute_f                /* jump if u_i > u_{i+1} (i.e., u_{i+1} < u_i) */

    /* else branch: f_i = 1 */
    vmovapd %xmm14, %xmm1         /* xmm1 = 1.0 (copy whole 128 bits) */
    jmp .Lstore

.Lcompute_f:
    /* f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50)) */
    vsubsd %xmm0, %xmm10, %xmm0   /* xmm0 = 0.75 - Z_i */
    vdivsd %xmm13, %xmm0, %xmm0   /* xmm0 = (0.75 - Z_i) / 0.50 */
    vminsd %xmm14, %xmm0, %xmm0   /* xmm0 = min(1, ...) */
    vmaxsd %xmm1, %xmm0, %xmm1    /* xmm1 = max(a_i, ...) = f_i */

.Lstore:
    vmovsd %xmm1, (%rdx)          /* store f_i to flat[i] */
    add $8, %rdx                  /* advance flat pointer */
    add $56, %r8                  /* advance cell_ptr by 7 doubles (56 bytes) */
    dec %rcx
    jne .Lloop

.Lend:
    ret

.size ni_flattening, .-ni_flattening
