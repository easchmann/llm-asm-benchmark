    .text
    .globl spark_flattening
    .type spark_flattening, @function

# Computes f_j for the cell whose base pointer is in %rax. Result in %xmm4.
    .macro FLATCOEF
    movsd   88(%rax), %xmm1
    subsd   -24(%rax), %xmm1
    andpd   %xmm8, %xmm1            # dp
    movsd   144(%rax), %xmm2
    subsd   -80(%rax), %xmm2
    andpd   %xmm8, %xmm2
    maxsd   %xmm9, %xmm2            # max(eta, |p+2 - p-2|)
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3            # b
    movapd  %xmm10, %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm12, %xmm4
    minsd   %xmm13, %xmm4
    maxsd   %xmm14, %xmm4           # a
    movsd   40(%rax), %xmm5
    mulsd   32(%rax), %xmm5         # gamma * p
    divsd   %xmm5, %xmm1            # Z
    movapd  %xmm11, %xmm2
    subsd   %xmm1, %xmm2
    divsd   %xmm7, %xmm2
    minsd   %xmm13, %xmm2
    maxsd   %xmm2, %xmm4            # f
    movsd   64(%rax), %xmm0
    ucomisd -48(%rax), %xmm0        # u_{j+1} < u_{j-1} ?
    jb      1f
    movapd  %xmm13, %xmm4
1:
    .endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Labsmask(%rip), %xmm8
    movsd   .Leta(%rip), %xmm9
    movsd   .L085(%rip), %xmm10
    movsd   .L075(%rip), %xmm11
    movapd  %xmm10, %xmm12
    subsd   %xmm11, %xmm12          # 0.85 - 0.75
    movsd   .Lone(%rip), %xmm13
    xorpd   %xmm14, %xmm14
    movapd  %xmm11, %xmm7
    subsd   .L025(%rip), %xmm7      # 0.75 - 0.25
    leaq    168(%rsi), %r8          # base of cell 0
    xorl    %ecx, %ecx
.Lloop:
    leaq    -56(%r8), %rax
    FLATCOEF
    movapd  %xmm4, %xmm6
    movq    %r8, %rax
    FLATCOEF
    minsd   %xmm4, %xmm6
    leaq    56(%r8), %rax
    FLATCOEF
    minsd   %xmm4, %xmm6
    movsd   %xmm6, (%rdx,%rcx,8)
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0
.Leta:
    .double 1e-99
.L085:
    .double 0.85
.L075:
    .double 0.75
.L025:
    .double 0.25
.Lone:
    .double 1.0
    .section .note.GNU-stack,"",@progbits
