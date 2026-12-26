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

.macro COMPUTE_F suffix
    /* %r9 = base address of cell j */
    vmovsd  -24(%r9), %xmm9     /* p_{j-1} */
    vmovsd  88(%r9), %xmm10     /* p_{j+1} */
    vsubsd  %xmm9, %xmm10, %xmm11
    vandpd  %xmm3, %xmm11, %xmm11   /* d1 = |p_{j+1} - p_{j-1}| */

    vmovsd  -80(%r9), %xmm9     /* p_{j-2} */
    vmovsd  144(%r9), %xmm10    /* p_{j+2} */
    vsubsd  %xmm9, %xmm10, %xmm12
    vandpd  %xmm3, %xmm12, %xmm12   /* d2 = |p_{j+2} - p_{j-2}| */

    vmaxsd  %xmm0, %xmm12, %xmm13     /* max(d2, 1e-99) */
    vdivsd  %xmm13, %xmm11, %xmm13    /* beta = d1 / max(d2, 1e-99) */

    vmovsd  32(%r9), %xmm9      /* p_j */
    vmovsd  40(%r9), %xmm10     /* gamma_j */
    vmulsd  %xmm9, %xmm10, %xmm14   /* gamma_j * p_j */
    vdivsd  %xmm14, %xmm11, %xmm14  /* z = d1 / (gamma_j * p_j) */

    vsubsd  %xmm13, %xmm1, %xmm15   /* 0.85 - beta */
    vdivsd  %xmm6, %xmm15, %xmm15   /* (0.85 - beta) / 0.1 */
    vmaxsd  %xmm5, %xmm15, %xmm15   /* max(0, ...) */
    vminsd  %xmm4, %xmm15, %xmm15   /* min(1, ...) -> f1 */

    vmovsd  -48(%r9), %xmm9     /* u_{j-1} */
    vmovsd  64(%r9), %xmm10     /* u_{j+1} */
    vucomisd %xmm9, %xmm10
    jb      \suffix\u_less

    vmovsd  %xmm4, %xmm15       /* f = 1.0 */
    jmp     \suffix\f_done

\suffix\u_less:
    vsubsd  %xmm14, %xmm2, %xmm9    /* 0.75 - z */
    vdivsd  %xmm7, %xmm9, %xmm9     /* (0.75 - z) / 0.5 */
    vmaxsd  %xmm5, %xmm9, %xmm9     /* max(0, ...) */
    vminsd  %xmm4, %xmm9, %xmm9     /* min(1, ...) -> f2 */
    vmaxsd  %xmm9, %xmm15, %xmm15   /* f = max(f1, f2) */

\suffix\f_done:
    vminsd  %xmm15, %xmm8, %xmm8    /* m = min(m, f) */
.endm

spark_flattening:
    /* Load constants into XMM registers */
    vmovsd  const_1e_99(%rip), %xmm0
    vmovsd  const_0p85(%rip), %xmm1
    vmovsd  const_0p75(%rip), %xmm2
    vmovsd  const_1(%rip), %xmm4
    vmovsd  const_0(%rip), %xmm5
    vmovsd  const_0p1(%rip), %xmm6
    vmovsd  const_0p5(%rip), %xmm7
    vmovdqa abs_mask(%rip), %xmm3    /* absolute value mask */

    /* Arguments: %rdi = n, %rsi = q, %rdx = flat */
    mov     %rdi, %rcx            /* %rcx = n (loop counter) */
    mov     %rdx, %rdi            /* %rdi = flat (output pointer) */
    lea     168(%rsi), %r8        /* %r8 = base_i = q + 56*0 + 168 (cell 0) */

    test    %rcx, %rcx
    jle     .L_end                /* n <= 0 (should not happen per spec) */

.L_outer_loop:
    vmovsd  %xmm4, %xmm8          /* m = 1.0 */

    /* j = i-1 */
    lea     -56(%r8), %r9
    COMPUTE_F j1

    /* j = i */
    add     $56, %r9
    COMPUTE_F j2

    /* j = i+1 */
    add     $56, %r9
    COMPUTE_F j3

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
