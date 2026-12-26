    .text
    .globl spark_flattening
    .type spark_flattening, @function

.macro VAL
    movsd   64(%r8), %xmm0          # u(j+1)
    movsd   -48(%r8), %xmm1         # u(j-1)
    movapd  %xmm11, %xmm2           # default 1.0
    comisd  %xmm1, %xmm0
    jae     1f
    movsd   88(%r8), %xmm3          # p(j+1)
    subsd   -24(%r8), %xmm3         # - p(j-1)
    andpd   %xmm7, %xmm3            # d
    movsd   144(%r8), %xmm4         # p(j+2)
    subsd   -80(%r8), %xmm4         # - p(j-2)
    andpd   %xmm7, %xmm4
    maxsd   %xmm12, %xmm4           # max(den, 1e-99)
    movapd  %xmm3, %xmm6
    divsd   %xmm4, %xmm6            # beta
    movapd  %xmm13, %xmm0
    subsd   %xmm6, %xmm0
    divsd   %xmm8, %xmm0
    maxsd   %xmm10, %xmm0
    minsd   %xmm11, %xmm0           # a
    movsd   40(%r8), %xmm1
    mulsd   32(%r8), %xmm1          # gamma*p(j)
    movapd  %xmm3, %xmm6
    divsd   %xmm1, %xmm6            # z
    movapd  %xmm14, %xmm1
    subsd   %xmm6, %xmm1
    divsd   %xmm9, %xmm1
    minsd   %xmm11, %xmm1           # b
    maxsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm2
1:
    minsd   %xmm2, %xmm5
.endm

spark_flattening:
    pcmpeqd %xmm7, %xmm7
    psrlq   $1, %xmm7               # abs mask
    movsd   c085(%rip), %xmm13
    movsd   c075(%rip), %xmm14
    movapd  %xmm13, %xmm8
    subsd   %xmm14, %xmm8           # 0.85-0.75
    movsd   c05(%rip), %xmm9        # 0.75-0.25
    xorpd   %xmm10, %xmm10
    movsd   cone(%rip), %xmm11
    movsd   c1e99(%rip), %xmm12
    testq   %rdi, %rdi
    jle     3f
    leaq    112(%rsi), %r8
    xorl    %ecx, %ecx
2:
    movapd  %xmm11, %xmm5
    VAL
    addq    $56, %r8
    VAL
    addq    $56, %r8
    VAL
    subq    $112, %r8
    movsd   %xmm5, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      2b
3:
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
c085:  .double 0.85
c075:  .double 0.75
c05:   .double 0.5
cone:  .double 1.0
c1e99: .double 1e-99
    .section .note.GNU-stack,"",@progbits
