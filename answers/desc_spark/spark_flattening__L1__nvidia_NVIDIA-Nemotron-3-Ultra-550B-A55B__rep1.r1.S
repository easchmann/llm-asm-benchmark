.section .rodata
.align 32
const_1e_99: .double 1e-99
const_0p85:  .double 0.85
const_0p75:  .double 0.75
const_1:     .double 1.0
const_0:     .double 0.0
const_0p1:   .double 0.1
const_0p5:   .double 0.5
abs_mask:    .quad 0x7fffffffffffffff

.section .text
.global spark_flattening
.type spark_flattening, @function

.macro COMPUTE_F suffix
    /* r9 = base address of cell j */
    vmovsd  xmm9,  [r9 - 24]    /* p_{j-1} */
    vmovsd  xmm10, [r9 + 88]    /* p_{j+1} */
    vsubsd  xmm11, xmm10, xmm9
    vandpd  xmm11, xmm11, xmm3  /* d1 = |p_{j+1} - p_{j-1}| */

    vmovsd  xmm9,  [r9 - 80]    /* p_{j-2} */
    vmovsd  xmm10, [r9 + 144]   /* p_{j+2} */
    vsubsd  xmm12, xmm10, xmm9
    vandpd  xmm12, xmm12, xmm3  /* d2 = |p_{j+2} - p_{j-2}| */

    vmaxsd  xmm13, xmm12, xmm0  /* max(d2, 1e-99) */
    vdivsd  xmm13, xmm11, xmm13 /* beta = d1 / max(d2, 1e-99) */

    vmovsd  xmm9,  [r9 + 32]    /* p_j */
    vmovsd  xmm10, [r9 + 40]    /* gamma_j */
    vmulsd  xmm14, xmm10, xmm9  /* gamma_j * p_j */
    vdivsd  xmm14, xmm11, xmm14 /* z = d1 / (gamma_j * p_j) */

    vsubsd  xmm15, xmm1, xmm13  /* 0.85 - beta */
    vdivsd  xmm15, xmm15, xmm6  /* (0.85 - beta) / 0.1 */
    vmaxsd  xmm15, xmm15, xmm5  /* max(0, ...) */
    vminsd  xmm15, xmm15, xmm4  /* min(1, ...) -> f1 */

    vmovsd  xmm9,  [r9 - 48]    /* u_{j-1} */
    vmovsd  xmm10, [r9 + 64]    /* u_{j+1} */
    vucomisd xmm10, xmm9
    jb      \suffix\u_less

    vmovsd  xmm15, xmm4         /* f = 1.0 */
    jmp     \suffix\f_done

\suffix\u_less:
    vsubsd  xmm9, xmm2, xmm14   /* 0.75 - z */
    vdivsd  xmm9, xmm9, xmm7    /* (0.75 - z) / 0.5 */
    vmaxsd  xmm9, xmm9, xmm5    /* max(0, ...) */
    vminsd  xmm9, xmm9, xmm4    /* min(1, ...) -> f2 */
    vmaxsd  xmm15, xmm15, xmm9  /* f = max(f1, f2) */

\suffix\f_done:
    vminsd  xmm8, xmm8, xmm15   /* m = min(m, f) */
.endm

spark_flattening:
    /* Load constants into XMM registers */
    vmovsd  xmm0, const_1e_99(%rip)
    vmovsd  xmm1, const_0p85(%rip)
    vmovsd  xmm2, const_0p75(%rip)
    vmovsd  xmm4, const_1(%rip)
    vmovsd  xmm5, const_0(%rip)
    vmovsd  xmm6, const_0p1(%rip)
    vmovsd  xmm7, const_0p5(%rip)
    vmovdqa xmm3, abs_mask(%rip)   /* absolute value mask */

    /* Arguments: rdi = n, rsi = q, rdx = flat */
    mov     rcx, rdi            /* rcx = n (loop counter) */
    mov     rdi, rdx            /* rdi = flat (output pointer) */
    lea     r8, [rsi + 168]     /* r8 = base_i = q + 56*0 + 168 (cell 0) */

    test    rcx, rcx
    jle     .L_end              /* n <= 0 (should not happen per spec) */

.L_outer_loop:
    vmovsd  xmm8, xmm4          /* m = 1.0 */

    /* j = i-1 */
    lea     r9, [r8 - 56]
    COMPUTE_F j1

    /* j = i */
    add     r9, 56
    COMPUTE_F j2

    /* j = i+1 */
    add     r9, 56
    COMPUTE_F j3

    /* Store result */
    vmovsd  [rdi], xmm8

    /* Advance to next cell */
    add     r8, 56              /* base_i += 56 */
    add     rdi, 8              /* flat += 8 */
    dec     rcx
    jnz     .L_outer_loop

.L_end:
    ret

.size spark_flattening, . - spark_flattening
