    .text
    .globl spark_flattening
    .type spark_flattening, @function

/* Computes f_j for the cell whose base address is in %rax; result in %xmm5. */
.macro FJ
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm8, %xmm0            /* dp */
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            /* b */
    movapd  %xmm10, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm14, %xmm3
    minsd   %xmm12, %xmm3
    maxsd   %xmm13, %xmm3           /* a */
    movsd   40(%rax), %xmm4
    mulsd   32(%rax), %xmm4
    divsd   %xmm4, %xmm0            /* Z */
    movapd  %xmm11, %xmm5
    subsd   %xmm0, %xmm5
    divsd   %xmm15, %xmm5
    minsd   %xmm12, %xmm5
    maxsd   %xmm3, %xmm5            /* f candidate */
    movsd   64(%rax), %xmm6
    cmpltsd -48(%rax), %xmm6        /* u[+1] < u[-1] */
    andpd   %xmm6, %xmm5
    andnpd  %xmm12, %xmm6
    orpd    %xmm6, %xmm5
.endm

spark_flattening:
    testq   %rdi, %rdi
    jle     2f
    movsd   .Lmask(%rip), %xmm8
    movsd   .Leta(%rip), %xmm9
    movsd   .L085(%rip), %xmm10
    movsd   .L075(%rip), %xmm11
    movsd   .Lone(%rip), %xmm12
    xorpd   %xmm13, %xmm13
    movapd  %xmm10, %xmm14
    subsd   %xmm11, %xmm14          /* 0.85 - 0.75 */
    movsd   .L025(%rip), %xmm15
    movapd  %xmm11, %xmm0
    subsd   %xmm15, %xmm0
    movapd  %xmm0, %xmm15           /* 0.75 - 0.25 */
    leaq    168(%rsi), %rsi
    xorl    %ecx, %ecx
1:
    leaq    -56(%rsi), %rax
    FJ
    movapd  %xmm5, %xmm7
    movq    %rsi, %rax
    FJ
    minsd   %xmm5, %xmm7
    leaq    56(%rsi), %rax
    FJ
    minsd   %xmm5, %xmm7
    movsd   %xmm7, (%rdx,%rcx,8)
    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      1b
2:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Lmask: .quad 0x7fffffffffffffff, 0
.Leta:  .double 1e-99
.L085:  .double 0.85
.L075:  .double 0.75
.L025:  .double 0.25
.Lone:  .double 1.0
    .section .note.GNU-stack,"",@progbits
