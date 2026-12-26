    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    xorl    %ecx, %ecx
    leaq    112(%rsi), %r8
    movsd   .Labs(%rip), %xmm8
    movddup %xmm8, %xmm8
    movsd   .Ltiny(%rip), %xmm9
    movsd   .C085(%rip), %xmm10
    movsd   .C075(%rip), %xmm11
    movapd  %xmm10, %xmm12
    subsd   %xmm11, %xmm12
    movsd   .C05(%rip), %xmm13
    movsd   .C1(%rip), %xmm14
    xorpd   %xmm15, %xmm15

    .macro CELL off
    leaq    \off(%r8), %r9
    movsd   88(%r9), %xmm0
    subsd   -24(%r9), %xmm0
    andpd   %xmm8, %xmm0
    movsd   144(%r9), %xmm1
    subsd   -80(%r9), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movapd  %xmm10, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm12, %xmm3
    minsd   %xmm14, %xmm3
    maxsd   %xmm15, %xmm3
    movsd   40(%r9), %xmm4
    mulsd   32(%r9), %xmm4
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5
    movapd  %xmm11, %xmm6
    subsd   %xmm5, %xmm6
    divsd   %xmm13, %xmm6
    minsd   %xmm14, %xmm6
    maxsd   %xmm6, %xmm3
    movsd   64(%r9), %xmm2
    cmpltsd -48(%r9), %xmm2
    andpd   %xmm2, %xmm3
    andnpd  %xmm14, %xmm2
    orpd    %xmm2, %xmm3
    minsd   %xmm3, %xmm7
    .endm

.Lloop:
    movsd   .C1(%rip), %xmm7
    CELL 0
    CELL 56
    CELL 112
    movsd   %xmm7, (%rdx,%rcx,8)
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.Labs:  .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
.Ltiny: .double 1e-99
.C085:  .double 0.85
.C075:  .double 0.75
.C05:   .double 0.5
.C1:    .double 1.0
    .section .note.GNU-stack,"",@progbits
