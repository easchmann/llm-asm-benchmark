    .macro COMPUTE_F
    /* Delta p_j = |p_{j+1} - p_{j-1}|. */
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   .L_abs_mask(%rip), %xmm0
    movapd  %xmm0, %xmm2              /* Preserve Delta p_j. */

    /* b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|). */
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   .L_abs_mask(%rip), %xmm1
    maxsd   .L_eta(%rip), %xmm1
    divsd   %xmm1, %xmm0              /* xmm0 = b_j */

    /* a_j = max(0, min(1, (0.85 - b_j) / 0.1)). */
    movsd   .L_c085(%rip), %xmm1
    subsd   %xmm0, %xmm1
    divsd   .L_a_den(%rip), %xmm1
    minsd   .L_one(%rip), %xmm1
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm1              /* xmm1 = a_j */

    /* The Z_j correction applies only when u_{j+1} < u_{j-1}. */
    movsd   64(%r8), %xmm0            /* u_{j+1} */
    ucomisd -48(%r8), %xmm0           /* Compare with u_{j-1}. */
    jp      .L_not_compressed\@
    jae     .L_not_compressed\@

    /* Z_j = Delta p_j / (gamma_j * p_j). */
    movsd   32(%r8), %xmm4
    mulsd   40(%r8), %xmm4
    movapd  %xmm2, %xmm0
    divsd   %xmm4, %xmm0              /* xmm0 = Z_j */

    /* f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5)). */
    movsd   .L_c075(%rip), %xmm4
    subsd   %xmm0, %xmm4
    divsd   .L_z_den(%rip), %xmm4
    minsd   .L_one(%rip), %xmm4
    maxsd   %xmm4, %xmm1
    movapd  %xmm1, %xmm0
    jmp     .L_f_done\@

.L_not_compressed\@:
    movsd   .L_one(%rip), %xmm0
.L_f_done\@:
    .endm

    .text
    .p2align 4
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    /*
     * r8 points at the density of cell j.  Cell -1 starts 112 bytes
     * after q, since q itself points at cell -3.
     */
    leaq    112(%rsi), %r8

    /* Compute f_{-1} and f_0 to initialize the three-value window. */
    COMPUTE_F
    movapd  %xmm0, %xmm8              /* xmm8 = f_{i-1} */

    addq    $56, %r8
    COMPUTE_F
    movapd  %xmm0, %xmm9              /* xmm9 = f_i */

    movq    %rdi, %rcx

.L_output_loop:
    /* Advance to cell i+1 and compute the new right-hand value. */
    addq    $56, %r8
    COMPUTE_F                         /* xmm0 = f_{i+1} */

    /* flat[i] = min(f_{i-1}, f_i, f_{i+1}). */
    movapd  %xmm8, %xmm1
    minsd   %xmm9, %xmm1
    minsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    /* Shift the window for the next output cell. */
    movapd  %xmm9, %xmm8
    movapd  %xmm0, %xmm9

    addq    $8, %rdx
    decq    %rcx
    jne     .L_output_loop

    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.L_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.L_eta:
    .double 1.0e-99
.L_c085:
    .double 0.85
.L_c075:
    .double 0.75
.L_a_den:
    .double 0.1                       /* 0.85 - 0.75 */
.L_z_den:
    .double 0.5                       /* 0.75 - 0.25 */
.L_one:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
