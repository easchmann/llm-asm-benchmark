    .text
    .globl spark_flattening
    .type spark_flattening, @function

# Computes f_j for the cell pointed to by %rcx; result in %xmm0.
# Uses xmm1-xmm7. Expects xmm13 = 1.0, xmm14 = (0.85-0.75), xmm15 = abs mask.
.macro FCALC
    movsd   88(%rcx), %xmm1          # p_{j+1}
    subsd   -24(%rcx), %xmm1         # - p_{j-1}
    andpd   %xmm15, %xmm1            # dp = |.|
    movsd   144(%rcx), %xmm2         # p_{j+2}
    subsd   -80(%rcx), %xmm2         # - p_{j-2}
    andpd   %xmm15, %xmm2
    maxsd   .Leta(%rip), %xmm2       # max(eta, |.|)
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3             # b
    movsd   .Lc085(%rip), %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm14, %xmm4
    minsd   %xmm13, %xmm4
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm4             # a
    movsd   40(%rcx), %xmm2          # gamma
    mulsd   32(%rcx), %xmm2          # gamma * p
    divsd   %xmm2, %xmm1             # Z
    movsd   .Lc075(%rip), %xmm0
    subsd   %xmm1, %xmm0
    divsd   .Lc05(%rip), %xmm0
    minsd   %xmm13, %xmm0
    maxsd   %xmm4, %xmm0             # max(a, min(1, ...))
    movsd   64(%rcx), %xmm6          # u_{j+1}
    movsd   -48(%rcx), %xmm7         # u_{j-1}
    cmpltsd %xmm7, %xmm6             # mask = u_{j+1} < u_{j-1}
    andpd   %xmm6, %xmm0
    andnpd  %xmm13, %xmm6
    orpd    %xmm6, %xmm0
.endm

spark_flattening:
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm15
    movsd   .Lone(%rip), %xmm13
    movsd   .Lc085(%rip), %xmm14
    subsd   .Lc075(%rip), %xmm14

    leaq    112(%rsi), %rcx          # cell j = -1
    FCALC
    movapd  %xmm0, %xmm8             # f_{-1}
    addq    $56, %rcx
    FCALC
    movapd  %xmm0, %xmm9             # f_0
    addq    $56, %rcx                # cell j = 1

    xorl    %eax, %eax
.Lloop:
    FCALC                            # f_{i+1}
    movapd  %xmm8, %xmm1
    minsd   %xmm9, %xmm1
    minsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%rax,8)
    movapd  %xmm9, %xmm8
    movapd  %xmm0, %xmm9
    addq    $56, %rcx
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.Lone:  .double 1.0
.Lc085: .double 0.85
.Lc075: .double 0.75
.Lc05:  .double 0.5
.Leta:  .double 1e-99

    .section .note.GNU-stack,"",@progbits
