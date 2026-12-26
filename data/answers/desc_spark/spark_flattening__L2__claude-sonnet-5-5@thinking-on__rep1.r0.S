        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

        .macro FLAT base, dst
        movsd   64(\base), %xmm0        # u_{j+1}
        movsd   -48(\base), %xmm1       # u_{j-1}
        ucomisd %xmm0, %xmm1
        ja      1f
        movapd  %xmm13, \dst            # f = 1
        jmp     2f
1:
        movsd   88(\base), %xmm0        # p_{j+1}
        subsd   -24(\base), %xmm0       # - p_{j-1}
        andpd   %xmm11, %xmm0           # dp
        movsd   144(\base), %xmm1       # p_{j+2}
        subsd   -80(\base), %xmm1
        andpd   %xmm11, %xmm1
        maxsd   %xmm12, %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # b
        movapd  %xmm14, %xmm3
        subsd   %xmm2, %xmm3
        divsd   %xmm9, %xmm3
        minsd   %xmm13, %xmm3
        maxsd   %xmm4, %xmm3            # a
        movsd   40(\base), %xmm1        # gamma
        mulsd   32(\base), %xmm1        # gamma*p
        divsd   %xmm1, %xmm0            # Z
        movapd  %xmm15, %xmm1
        subsd   %xmm0, %xmm1
        divsd   %xmm5, %xmm1
        minsd   %xmm13, %xmm1
        maxsd   %xmm3, %xmm1
        movapd  %xmm1, \dst
2:
        .endm

spark_flattening:
        movq    %rdi, %r9               # n
        movq    %rdx, %r10              # flat
        movsd   .Lmask(%rip), %xmm11
        movsd   .Leta(%rip), %xmm12
        movsd   .Lone(%rip), %xmm13
        movsd   .L085(%rip), %xmm14
        movsd   .L075(%rip), %xmm15
        movapd  %xmm14, %xmm9
        subsd   %xmm15, %xmm9           # 0.85-0.75
        movsd   .L025(%rip), %xmm5
        movapd  %xmm15, %xmm1
        subsd   %xmm5, %xmm1
        movapd  %xmm1, %xmm5            # 0.75-0.25
        xorpd   %xmm4, %xmm4
        leaq    168(%rsi), %rax         # address of cell 0
        xorl    %r8d, %r8d
.Lloop:
        leaq    -56(%rax), %rdx
        leaq    56(%rax), %rcx
        FLAT    %rdx, %xmm6
        FLAT    %rax, %xmm7
        FLAT    %rcx, %xmm8
        minsd   %xmm7, %xmm6
        minsd   %xmm8, %xmm6
        movsd   %xmm6, (%r10,%r8,8)
        addq    $56, %rax
        incq    %r8
        cmpq    %r9, %r8
        jb      .Lloop
        ret

        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.Lmask: .quad   0x7fffffffffffffff
        .quad   0
.Leta:  .double 1e-99
.Lone:  .double 1.0
.L085:  .double 0.85
.L075:  .double 0.75
.L025:  .double 0.25
        .section .note.GNU-stack,"",@progbits
