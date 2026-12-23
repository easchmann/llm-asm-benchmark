    .text
    .globl spark_flattening
    .type spark_flattening, @function

.macro FCELL
    movsd   88(%rax), %xmm1
    subsd   -24(%rax), %xmm1
    andpd   %xmm13, %xmm1            # dp
    movsd   144(%rax), %xmm2
    subsd   -80(%rax), %xmm2
    andpd   %xmm13, %xmm2
    maxsd   %xmm14, %xmm2            # max(eta, d2)
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3             # b
    movsd   40(%rax), %xmm4
    mulsd   32(%rax), %xmm4          # gamma*p
    divsd   %xmm4, %xmm1             # Z
    movapd  %xmm8, %xmm0
    subsd   %xmm3, %xmm0
    divsd   %xmm10, %xmm0
    minsd   %xmm12, %xmm0
    maxsd   %xmm15, %xmm0            # a
    movapd  %xmm9, %xmm2
    subsd   %xmm1, %xmm2
    divsd   %xmm11, %xmm2
    minsd   %xmm12, %xmm2            # c
    maxsd   %xmm2, %xmm0             # f
    movsd   64(%rax), %xmm5
    cmpltsd -48(%rax), %xmm5         # u+1 < u-1
    andpd   %xmm5, %xmm0
    andnpd  %xmm12, %xmm5
    orpd    %xmm5, %xmm0
.endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Lc085(%rip), %xmm8
    movsd   .Lc075(%rip), %xmm9
    movsd   .Lc025(%rip), %xmm11
    movsd   .Lc1(%rip), %xmm12
    movsd   .Lceta(%rip), %xmm14
    movapd  .Labs(%rip), %xmm13
    xorpd   %xmm15, %xmm15
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10            # 0.85-0.75
    movapd  %xmm9, %xmm4
    subsd   %xmm11, %xmm4
    movapd  %xmm4, %xmm11            # 0.75-0.25
    leaq    112(%rsi), %rax          # cell -1
    FCELL
    movapd  %xmm0, %xmm6
    addq    $56, %rax
    FCELL
    movapd  %xmm0, %xmm7
    addq    $56, %rax
    xorl    %ecx, %ecx
.Lloop:
    FCELL
    movapd  %xmm6, %xmm1
    minsd   %xmm7, %xmm1
    minsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)
    movapd  %xmm7, %xmm6
    movapd  %xmm0, %xmm7
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labs:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lc085: .double 0.85
.Lc075: .double 0.75
.Lc025: .double 0.25
.Lc1:   .double 1.0
.Lceta: .double 1e-99

    .section .note.GNU-stack,"",@progbits
