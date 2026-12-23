    .text
    .p2align 4, 0x90
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
    movq    %rdi, %rcx
    testq   %rcx, %rcx
    je      .Ldone

    /* Pointers to cells i-1, i, and i+1. */
    movq    %rsi, %r8
    leaq    56(%rsi), %r9
    leaq    112(%rsi), %r10

.Lcell_loop:
    /* c_{i-1}; xmm5 = p_{i-1} */
    movsd   (%r8), %xmm1
    maxsd   %xmm0, %xmm1            /* max(rho, tiny) */
    movsd   32(%r8), %xmm5          /* p */
    movapd  %xmm5, %xmm2
    mulsd   40(%r8), %xmm2          /* gamma * p */
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2            /* c left */

    /* c_i; xmm6 = p_i */
    movsd   (%r9), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   32(%r9), %xmm6
    movapd  %xmm6, %xmm3
    mulsd   40(%r9), %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3            /* c center */

    /* c_{i+1}; xmm7 = p_{i+1} */
    movsd   (%r10), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   32(%r10), %xmm7
    movapd  %xmm7, %xmm4
    mulsd   40(%r10), %xmm4
    divsd   %xmm1, %xmm4
    sqrtsd  %xmm4, %xmm4            /* c right */

    /* c_min */
    movapd  %xmm2, %xmm8
    minsd   %xmm3, %xmm8
    minsd   %xmm4, %xmm8

    /* p_min, then 0.5 * p_min */
    movapd  %xmm5, %xmm11
    minsd   %xmm6, %xmm11
    minsd   %xmm7, %xmm11
    mulsd   .LC_half(%rip), %xmm11

    /* D = 0.5 * (u_right - u_left) */
    movsd   8(%r10), %xmm9
    subsd   8(%r8), %xmm9
    mulsd   .LC_half(%rip), %xmm9

    /* G = |0.5 * (p_right - p_left)| */
    movsd   %xmm7, %xmm10
    subsd   %xmm5, %xmm10
    mulsd   .LC_half(%rip), %xmm10
    andpd   .LC_abs_mask(%rip), %xmm10

    /* Mask for G >= 0.5*p_min. */
    cmplesd %xmm10, %xmm11          /* threshold <= G */

    /* Mask for D <= -0.1*c_min. */
    mulsd   .LC_neg_tenth(%rip), %xmm8
    cmplesd %xmm8, %xmm9            /* D <= threshold */

    /* Both predicates, converted from a 64-bit mask to 0 or 1. */
    pand    %xmm9, %xmm11
    movq    %xmm11, %rax
    andl    $1, %eax
    movq    %rax, (%rdx)

    addq    $56, %r8
    addq    $56, %r9
    addq    $56, %r10
    addq    $8, %rdx
    subq    $1, %rcx
    jne     .Lcell_loop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5
.LC_neg_tenth:
    .double -0.1

    .p2align 4
.LC_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x0000000000000000

    .section .note.GNU-stack,"",@progbits
