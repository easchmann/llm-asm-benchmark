    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Lreturn

    /* Point %rsi at the beginning of cell 0 (originally cell -2). */
    addq    $112, %rsi

    movdqa  .LC_abs_mask(%rip), %xmm15
    movsd   .LC_eta(%rip), %xmm14
    movsd   .LC_085(%rip), %xmm13
    movsd   .LC_01(%rip), %xmm12
    movsd   .LC_one(%rip), %xmm11
    movsd   .LC_075(%rip), %xmm10
    movsd   .LC_05(%rip), %xmm9
    pxor    %xmm8, %xmm8                 /* 0.0 */

.Lloop:
    /* xmm0 = |p_{i+1} - p_{i-1}| = Delta p_i. */
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   %xmm15, %xmm0

    /* xmm1 = max(eta, |p_{i+2} - p_{i-2}|). */
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm14, %xmm1

    /* xmm2 = b_i. */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* xmm4 = Z_i = Delta p_i / (gamma_i * p_i). */
    movsd   32(%rsi), %xmm3
    mulsd   40(%rsi), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4

    /* xmm5 = a_i = max(0, min(1, (0.85-b_i)/0.1)). */
    movapd  %xmm13, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm12, %xmm5
    minsd   %xmm11, %xmm5
    maxsd   %xmm8, %xmm5

    /* Unless u_{i+1} < u_i, the result is exactly 1. */
    movsd   64(%rsi), %xmm0
    ucomisd 8(%rsi), %xmm0
    jp      .Lset_one
    jnb     .Lset_one

    /* max(a_i, min(1, (0.75-Z_i)/0.5)). */
    movapd  %xmm10, %xmm0
    subsd   %xmm4, %xmm0
    divsd   %xmm9, %xmm0
    minsd   %xmm11, %xmm0
    maxsd   %xmm0, %xmm5
    jmp     .Lstore

.Lset_one:
    movapd  %xmm11, %xmm5

.Lstore:
    movsd   %xmm5, (%rdx)
    addq    $8, %rdx
    addq    $56, %rsi
    decq    %rdi
    jne     .Lloop

.Lreturn:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_eta:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_01:
    .double 0.1
.LC_one:
    .double 1.0
.LC_075:
    .double 0.75
.LC_05:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
