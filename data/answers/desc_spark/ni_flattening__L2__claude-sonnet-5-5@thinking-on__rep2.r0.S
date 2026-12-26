    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    lea     112(%rsi), %r8
    xor     %ecx, %ecx
    movsd   c085(%rip), %xmm9
    subsd   c075(%rip), %xmm9      # 0.85-0.75
    movsd   c075(%rip), %xmm10
    subsd   c025(%rip), %xmm10     # 0.75-0.25
    movsd   one(%rip), %xmm11
    movsd   eta(%rip), %xmm12
    movapd  absmask(%rip), %xmm13
    xorpd   %xmm14, %xmm14
1:
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   %xmm13, %xmm0          # dp
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   %xmm13, %xmm1
    maxsd   %xmm12, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2           # b
    movsd   c085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm9, %xmm3
    minsd   %xmm11, %xmm3
    maxsd   %xmm14, %xmm3          # a
    movsd   40(%r8), %xmm4
    mulsd   32(%r8), %xmm4
    divsd   %xmm4, %xmm0           # Z
    movsd   c075(%rip), %xmm5
    subsd   %xmm0, %xmm5
    divsd   %xmm10, %xmm5
    minsd   %xmm11, %xmm5
    maxsd   %xmm3, %xmm5           # f
    movsd   64(%r8), %xmm6
    ucomisd 8(%r8), %xmm6
    jb      2f
    movapd  %xmm11, %xmm5
2:
    movsd   %xmm5, (%rdx,%rcx,8)
    add     $56, %r8
    inc     %rcx
    cmp     %rdi, %rcx
    jl      1b
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
c085: .double 0.85
c075: .double 0.75
c025: .double 0.25
one:  .double 1.0
eta:  .double 1e-99
    .section .note.GNU-stack,"",@progbits
