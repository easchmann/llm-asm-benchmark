    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lone:
    .double 1.0
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lhalf:
    .double 0.5
.Ltiny:
    .double 1.0e-99

    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Common constants used by every scalar operation. */
    xorpd   %xmm12, %xmm12               /* 0.0 */
    movsd   .Lone(%rip), %xmm13          /* 1.0 */
    movsd   .Lc085(%rip), %xmm14
    subsd   .Lc075(%rip), %xmm14         /* 0.85 - 0.75 */

    xorl    %r11d, %r11d                 /* i = 0 */

.Lcell_loop:
    /* Let rax be the base address for cell j = i - 1.
       Successive inner loops add 56, yielding cells i and i + 1. */
    imulq   $56, %r11, %rax
    leaq    112(%rsi,%rax), %rax

    movsd   .Lone(%rip), %xmm9           /* minimum of three values */
    movl    $3, %ecx

.Lneighbor_loop:
    /* Test vx[j+1] < vx[j-1]. */
    movsd   -48(%rax), %xmm8
    ucomisd 64(%rax), %xmm8
    ja      .Lvelocity_decreases

    /* Otherwise the value for this j is 1.0. */
    movsd   %xmm13, %xmm5
    jmp     .Lmerge_value

.Lvelocity_decreases:
    /* d = fabs(p[j+1] - p[j-1]) */
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   .Labs_mask(%rip), %xmm0

    /* denominator = max(fabs(p[j+2] - p[j-2]), 1e-99) */
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    maxsd   .Ltiny(%rip), %xmm1

    /* beta = d / denominator */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* z = d / (gamma[j] * p[j]) */
    movsd   32(%rax), %xmm3
    mulsd   40(%rax), %xmm3
    divsd   %xmm3, %xmm0

    /* First value:
       clamp((0.85 - beta) / (0.85 - 0.75), 0, 1). */
    movsd   .Lc085(%rip), %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm14, %xmm4
    minsd   %xmm13, %xmm4
    maxsd   %xmm12, %xmm4

    /* Second value:
       min((0.75 - z) / (0.75 - 0.25), 1). */
    movsd   .Lc075(%rip), %xmm5
    subsd   %xmm0, %xmm5
    divsd   .Lhalf(%rip), %xmm5
    minsd   %xmm13, %xmm5

    /* Larger of the two. */
    maxsd   %xmm4, %xmm5

.Lmerge_value:
    minsd   %xmm5, %xmm9

    addq    $56, %rax
    decl    %ecx
    jne     .Lneighbor_loop

    movsd   %xmm9, (%rdx,%r11,8)

    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lcell_loop

.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
