.section .rodata
.align 32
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
    vmovsd  const_1e_99(%rip), %xmm0        /* 1e-99 */
    vmovsd  const_0p85(%rip), %xmm1         /* 0.85 */
    vmovsd  const_0p75(%rip), %xmm2         /* 0.75 */
    vmovsd  const_1(%rip), %xmm4            /* 1.0 */
    vmovsd  const_0(%rip), %xmm5            /* 0.0 */
    vmovsd  const_0p1(%rip), %xmm6          /* 0.1 = 0.85 - 0.75 */
    vmovsd  const_0p5(%rip), %xmm7          /* 0.5 = 0.75 - 0.25 */
    vmovdqa abs_mask(%rip), %xmm3           /* absolute value mask */

    /* Arguments: %rdi = n, %rsi = q, %rdx = flat */
    mov     %rdi, %rcx            /* %rcx = n (loop counter) */
    mov     %rdx, %rdi            /* %rdi = flat (output pointer) */
    lea     168(%rsi), %r8        /* %r8 = base_i = q + 56*0 + 168 (cell 0) */

    test    %rcx, %rcx
    jle     .L_end                /* n <= 0 (should not happen per spec) */

.L_outer_loop:
    vmovsd  %xmm4, %xmm8          /* m = 1.0 */

    /* ===== j = i-1 ===== */
    lea     -56(%r8), %r9         /* %r9 = base address of cell j=i-1 */

    /* d1 = |p[j+1] - p[j-1]| */
    vmovsd  -24(%r9), %xmm9       /* p_{j-1} */
    vmovsd  88(%r9), %xmm10       /* p_{j+1} */
    vsubsd  %xmm9, %xmm10, %xmm11
    vandpd  %xmm3, %xmm11, %xmm11 /* d1 = |p_{j+1} - p_{j-1}| */

    /* d2 = |p[j+2] - p[j-2]| */
    vmovsd  -80(%r9), %xmm9       /* p_{j-2} */
    vmovsd  144(%r9), %xmm10      /* p_{j+2} */
    vsubsd  %xmm9, %xmm10, %xmm12
    vandpd  %xmm3, %xmm12, %xmm12 /* d2 = |p_{j+2} - p_{j-2}| */

    /* beta = d1 / max(d2, 1e-99) */
    vmaxsd  %xmm0, %xmm12, %xmm13
    vdivsd  %xmm13, %xmm11, %xmm13

    /* z = d1 / (gamma_j * p_j) */
    vmovsd  32(%r9), %xmm9        /* p_j */
    vmovsd  40(%r9), %xmm10       /* gamma_j */
    vmulsd  %xmm9, %xmm10, %xmm14
    vdivsd  %xmm14, %xmm11, %xmm14

    /* f1 = max(0, min(1, (0.85 - beta) / 0.1)) */
    vsubsd  %xmm13, %xmm1, %xmm15
    vdivsd  %xmm6, %xmm15, %xmm15
    vmaxsd  %xmm5, %xmm15, %xmm15
    vminsd  %xmm4, %xmm15, %xmm15 /* f1 in xmm15 */

    /* Check u[j+1] < u[j-1] */
    vmovsd  -48(%r9), %xmm9       /* u_{j-1} */
    vmovsd  64(%r9), %xmm10       /* u_{j+1} */
    vucomisd %xmm9, %xmm10
    jb      .L_j1_u_less

    /* u[j+1] >= u[j-1]: f = 1.0 */
    vmovsd  %xmm4, %xmm15
    jmp     .L_j1_f_done

.L_j1_u_less:
    /* f2 = max(0, min(1, (0.75 - z) / 0.5)) */
    vsubsd  %xmm14, %xmm2, %xmm9
    vdivsd  %xmm7, %xmm9, %xmm9
    vmaxsd  %xmm5, %xmm9, %xmm9
    vminsd  %xmm4, %xmm9, %xmm9   /* f2 in xmm9 */
    vmaxsd  %xmm9, %xmm15, %xmm15 /* f = max(f1, f2) */

.L_j1_f_done:
    vminsd  %xmm15, %xmm8, %xmm8  /* m = min(m, f) */

    /* ===== j = i ===== */
    add     $56, %r9              /* %r9 = base address of cell j=i */

    /* d1 = |p[j+1] - p[j-1]| */
    vmovsd  -24(%r9), %xmm9
    vmovsd  88(%r9), %xmm10
    vsubsd  %xmm9, %xmm10, %xmm11
    vandpd  %xmm3, %xmm11, %xmm11

    /* d2 = |p[j+2] - p[j-2]| */
    vmovsd  -80(%r9), %xmm9
    vmovsd  144(%r9), %xmm10
    vsubsd  %xmm9, %xmm10, %xmm12
    vandpd  %xmm3, %xmm12, %xmm12

    /* beta = d1 / max(d2, 1e-99) */
    vmaxsd  %xmm0, %xmm12, %xmm13
    vdivsd  %xmm13, %xmm11, %xmm13

    /* z = d1 / (gamma_j * p_j) */
    vmovsd  32(%r9), %xmm9
    vmovsd  40(%r9), %xmm10
    vmulsd  %xmm9, %xmm10, %xmm14
    vdivsd  %xmm14, %xmm11, %xmm14

    /* f1 = max(0, min(1, (0.85 - beta) / 0.1)) */
    vsubsd  %xmm13, %xmm1, %xmm15
    vdivsd  %xmm6, %xmm15, %xmm15
    vmaxsd  %xmm5, %xmm15, %xmm15
    vminsd  %xmm4, %xmm15, %xmm15

    /* Check u[j+1] < u[j-1] */
    vmovsd  -48(%r9), %xmm9
    vmovsd  64(%r9), %xmm10
    vucomisd %xmm9, %xmm10
    jb      .L_j2_u_less

    vmovsd  %xmm4, %xmm15
    jmp     .L_j2_f_done

.L_j2_u_less:
    vsubsd  %xmm14, %xmm2, %xmm9
    vdivsd  %xmm7, %xmm9, %xmm9
    vmaxsd  %xmm5, %xmm9, %xmm9
    vminsd  %xmm4, %xmm9, %xmm9
    vmaxsd  %xmm9, %xmm15, %xmm15

.L_j2_f_done:
    vminsd  %xmm15, %xmm8, %xmm8

    /* ===== j = i+1 ===== */
    add     $56, %r9              /* %r9 = base address of cell j=i+1 */

    /* d1 = |p[j+1] - p[j-1]| */
    vmovsd  -24(%r9), %xmm9
    vmovsd  88(%r9), %xmm10
    vsubsd  %xmm9, %xmm10, %xmm11
    vandpd  %xmm3, %xmm11, %xmm11

    /* d2 = |p[j+2] - p[j-2]| */
    vmovsd  -80(%r9), %xmm9
    vmovsd  144(%r9), %xmm10
    vsubsd  %xmm9, %xmm10, %xmm12
    vandpd  %xmm3, %xmm12, %xmm12

    /* beta = d1 / max(d2, 1e-99) */
    vmaxsd  %xmm0, %xmm12, %xmm13
    vdivsd  %xmm13, %xmm11, %xmm13

    /* z = d1 / (gamma_j * p_j) */
    vmovsd  32(%r9), %xmm9
    vmovsd  40(%r9), %xmm10
    vmulsd  %xmm9, %xmm10, %xmm14
    vdivsd  %xmm14, %xmm11, %xmm14

    /* f1 = max(0, min(1, (0.85 - beta) / 0.1)) */
    vsubsd  %xmm13, %xmm1, %xmm15
    vdivsd  %xmm6, %xmm15, %xmm15
    vmaxsd  %xmm5, %xmm15, %xmm15
    vminsd  %xmm4, %xmm15, %xmm15

    /* Check u[j+1] < u[j-1] */
    vmovsd  -48(%r9), %xmm9
    vmovsd  64(%r9), %xmm10
    vucomisd %xmm9, %xmm10
    jb      .L_j3_u_less

    vmovsd  %xmm4, %xmm15
    jmp     .L_j3_f_done

.L_j3_u_less:
    vsubsd  %xmm14, %xmm2, %xmm9
    vdivsd  %xmm7, %xmm9, %xmm9
    vmaxsd  %xmm5, %xmm9, %xmm9
    vminsd  %xmm4, %xmm9, %xmm9
    vmaxsd  %xmm9, %xmm15, %xmm15

.L_j3_f_done:
    vminsd  %xmm15, %xmm8, %xmm8

    /* Store result */
    vmovsd  %xmm8, (%rdi)

    /* Advance to next cell */
    add     $56, %r8              /* base_i += 56 */
    add     $8, %rdi              /* flat += 8 */
    dec     %rcx
    jnz     .L_outer_loop

.L_end:
    ret

.size spark_flattening, . - spark_flattening
