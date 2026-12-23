.section .rodata
.align 16
const_1e_99: .double 1e-99
const_0p85:  .double 0.85
const_0p75:  .double 0.75
const_1:     .double 1.0
const_0:     .double 0.0
const_0p1:   .double 0.1
const_0p5:   .double 0.5
.align 16
abs_mask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.global spark_flattening
.type spark_flattening, @function

spark_flattening:
    /* Load constants into XMM registers */
    movsd   const_1e_99(%rip), %xmm0        /* 1e-99 */
    movsd   const_0p85(%rip), %xmm1         /* 0.85 */
    movsd   const_0p75(%rip), %xmm2         /* 0.75 */
    movsd   const_1(%rip), %xmm4            /* 1.0 */
    movsd   const_0(%rip), %xmm5            /* 0.0 */
    movsd   const_0p1(%rip), %xmm6          /* 0.1 = 0.85 - 0.75 */
    movsd   const_0p5(%rip), %xmm7          /* 0.5 = 0.75 - 0.25 */
    movdqa  abs_mask(%rip), %xmm3           /* absolute value mask */

    /* Arguments: %rdi = n, %rsi = q, %rdx = flat */
    mov     %rdi, %rcx            /* %rcx = n (loop counter) */
    mov     %rdx, %rdi            /* %rdi = flat (output pointer) */
    lea     168(%rsi), %r8        /* %r8 = base_i = q + 56*0 + 168 (cell 0) */

    test    %rcx, %rcx
    jle     .L_end                /* n <= 0 (should not happen per spec) */

.L_outer_loop:
    movsd   %xmm4, %xmm8          /* m = 1.0 */

    /* ===== j = i-1 ===== */
    lea     -56(%r8), %r9         /* %r9 = base address of cell j=i-1 */

    /* d1 = |p[j+1] - p[j-1]| */
    movsd   -24(%r9), %xmm9       /* p_{j-1} */
    movsd   88(%r9), %xmm10       /* p_{j+1} */
    subsd   %xmm9, %xmm10
    movsd   %xmm10, %xmm11
    andpd   %xmm3, %xmm11         /* d1 = |p_{j+1} - p_{j-1}| */

    /* d2 = |p[j+2] - p[j-2]| */
    movsd   -80(%r9), %xmm9       /* p_{j-2} */
    movsd   144(%r9), %xmm10      /* p_{j+2} */
    subsd   %xmm9, %xmm10
    movsd   %xmm10, %xmm12
    andpd   %xmm3, %xmm12         /* d2 = |p_{j+2} - p_{j-2}| */

    /* beta = d1 / max(d2, 1e-99) */
    movsd   %xmm11, %xmm13        /* xmm13 = d1 */
    movsd   %xmm12, %xmm14        /* xmm14 = d2 */
    maxsd   %xmm0, %xmm14         /* xmm14 = max(d2, 1e-99) */
    divsd   %xmm14, %xmm13        /* xmm13 = beta */

    /* z = d1 / (gamma_j * p_j) */
    movsd   32(%r9), %xmm9        /* p_j */
    movsd   40(%r9), %xmm10       /* gamma_j */
    mulsd   %xmm10, %xmm9         /* xmm9 = gamma_j * p_j */
    divsd   %xmm9, %xmm11         /* xmm11 = z = d1 / (gamma*p) */

    /* f1 = max(0, min(1, (0.85 - beta) / 0.1)) */
    movsd   %xmm1, %xmm15         /* 0.85 */
    subsd   %xmm13, %xmm15        /* 0.85 - beta */
    divsd   %xmm6, %xmm15         /* / 0.1 */
    maxsd   %xmm5, %xmm15         /* max(0, ...) */
    minsd   %xmm4, %xmm15         /* min(1, ...) */  /* f1 in xmm15 */

    /* Check u[j+1] < u[j-1] */
    movsd   -48(%r9), %xmm9       /* u_{j-1} */
    movsd   64(%r9), %xmm10       /* u_{j+1} */
    ucomisd %xmm9, %xmm10
    jnb     .L_j1_f_is_1

    /* u[j+1] < u[j-1]: compute f2 */
    movsd   %xmm2, %xmm9          /* 0.75 */
    subsd   %xmm11, %xmm9         /* 0.75 - z */
    divsd   %xmm7, %xmm9          /* / 0.5 */
    maxsd   %xmm5, %xmm9          /* max(0, ...) */
    minsd   %xmm4, %xmm9          /* min(1, ...) */  /* f2 in xmm9 */
    maxsd   %xmm9, %xmm15         /* f = max(f1, f2) */
    jmp     .L_j1_f_done

.L_j1_f_is_1:
    movsd   %xmm4, %xmm15         /* f = 1.0 */

.L_j1_f_done:
    minsd   %xmm15, %xmm8         /* m = min(m, f) */

    /* ===== j = i ===== */
    add     $56, %r9              /* %r9 = base address of cell j=i */

    /* d1 = |p[j+1] - p[j-1]| */
    movsd   -24(%r9), %xmm9
    movsd   88(%r9), %xmm10
    subsd   %xmm9, %xmm10
    movsd   %xmm10, %xmm11
    andpd   %xmm3, %xmm11

    /* d2 = |p[j+2] - p[j-2]| */
    movsd   -80(%r9), %xmm9
    movsd   144(%r9), %xmm10
    subsd   %xmm9, %xmm10
    movsd   %xmm10, %xmm12
    andpd   %xmm3, %xmm12

    /* beta = d1 / max(d2, 1e-99) */
    movsd   %xmm11, %xmm13
    movsd   %xmm12, %xmm14
    maxsd   %xmm0, %xmm14
    divsd   %xmm14, %xmm13

    /* z = d1 / (gamma_j * p_j) */
    movsd   32(%r9), %xmm9
    movsd   40(%r9), %xmm10
    mulsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm11

    /* f1 = max(0, min(1, (0.85 - beta) / 0.1)) */
    movsd   %xmm1, %xmm15
    subsd   %xmm13, %xmm15
    divsd   %xmm6, %xmm15
    maxsd   %xmm5, %xmm15
    minsd   %xmm4, %xmm15

    /* Check u[j+1] < u[j-1] */
    movsd   -48(%r9), %xmm9
    movsd   64(%r9), %xmm10
    ucomisd %xmm9, %xmm10
    jnb     .L_j2_f_is_1

    movsd   %xmm2, %xmm9
    subsd   %xmm11, %xmm9
    divsd   %xmm7, %xmm9
    maxsd   %xmm5, %xmm9
    minsd   %xmm4, %xmm9
    maxsd   %xmm9, %xmm15
    jmp     .L_j2_f_done

.L_j2_f_is_1:
    movsd   %xmm4, %xmm15

.L_j2_f_done:
    minsd   %xmm15, %xmm8

    /* ===== j = i+1 ===== */
    add     $56, %r9              /* %r9 = base address of cell j=i+1 */

    /* d1 = |p[j+1] - p[j-1]| */
    movsd   -24(%r9), %xmm9
    movsd   88(%r9), %xmm10
    subsd   %xmm9, %xmm10
    movsd   %xmm10, %xmm11
    andpd   %xmm3, %xmm11

    /* d2 = |p[j+2] - p[j-2]| */
    movsd   -80(%r9), %xmm9
    movsd   144(%r9), %xmm10
    subsd   %xmm9, %xmm10
    movsd   %xmm10, %xmm12
    andpd   %xmm3, %xmm12

    /* beta = d1 / max(d2, 1e-99) */
    movsd   %xmm11, %xmm13
    movsd   %xmm12, %xmm14
    maxsd   %xmm0, %xmm14
    divsd   %xmm14, %xmm13

    /* z = d1 / (gamma_j * p_j) */
    movsd   32(%r9), %xmm9
    movsd   40(%r9), %xmm10
    mulsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm11

    /* f1 = max(0, min(1, (0.85 - beta) / 0.1)) */
    movsd   %xmm1, %xmm15
    subsd   %xmm13, %xmm15
    divsd   %xmm6, %xmm15
    maxsd   %xmm5, %xmm15
    minsd   %xmm4, %xmm15

    /* Check u[j+1] < u[j-1] */
    movsd   -48(%r9), %xmm9
    movsd   64(%r9), %xmm10
    ucomisd %xmm9, %xmm10
    jnb     .L_j3_f_is_1

    movsd   %xmm2, %xmm9
    subsd   %xmm11, %xmm9
    divsd   %xmm7, %xmm9
    maxsd   %xmm5, %xmm9
    minsd   %xmm4, %xmm9
    maxsd   %xmm9, %xmm15
    jmp     .L_j3_f_done

.L_j3_f_is_1:
    movsd   %xmm4, %xmm15

.L_j3_f_done:
    minsd   %xmm15, %xmm8

    /* Store result */
    movsd   %xmm8, (%rdi)

    /* Advance to next cell */
    add     $56, %r8              /* base_i += 56 */
    add     $8, %rdi              /* flat += 8 */
    dec     %rcx
    jnz     .L_outer_loop

.L_end:
    ret

.size spark_flattening, . - spark_flattening
