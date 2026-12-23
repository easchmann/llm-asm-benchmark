    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    lea     168(%rsi), %rax          # pointer to cell 0
    xor     %ecx, %ecx
    movsd   absmask(%rip), %xmm14
    movsd   tiny(%rip), %xmm13
    movsd   c085(%rip), %xmm12
    subsd   c075(%rip), %xmm12       # 0.85 - 0.75
    movsd   one(%rip), %xmm11
    xorpd   %xmm10, %xmm10
outer:
    movsd   %xmm11, %xmm0            # m = 1
    lea     -56(%rax), %r8           # cell j = i-1
    mov     $3, %r9d
inner:
    movsd   88(%r8), %xmm1
    subsd   -24(%r8), %xmm1
    andpd   %xmm14, %xmm1            # d1
    movsd   144(%r8), %xmm2
    subsd   -80(%r8), %xmm2
    andpd   %xmm14, %xmm2            # d2
    maxsd   %xmm13, %xmm2
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3             # beta
    movsd   c085(%rip), %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm12, %xmm4
    minsd   %xmm11, %xmm4
    maxsd   %xmm10, %xmm4            # f
    movsd   64(%r8), %xmm5
    comisd  -48(%r8), %xmm5
    jae     setone
    movsd   40(%r8), %xmm6
    mulsd   32(%r8), %xmm6
    movsd   %xmm1, %xmm7
    divsd   %xmm6, %xmm7             # z
    movsd   c075(%rip), %xmm6
    subsd   %xmm7, %xmm6
    divsd   c05(%rip), %xmm6
    minsd   %xmm11, %xmm6
    maxsd   %xmm6, %xmm4
    jmp     merge
setone:
    movsd   %xmm11, %xmm4
merge:
    minsd   %xmm4, %xmm0
    add     $56, %r8
    dec     %r9d
    jnz     inner
    movsd   %xmm0, (%rdx,%rcx,8)
    add     $56, %rax
    inc     %rcx
    cmp     %rdi, %rcx
    jl      outer
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
absmask: .quad 0x7fffffffffffffff
tiny:    .double 1e-99
c085:    .double 0.85
c075:    .double 0.75
c05:     .double 0.5
one:     .double 1.0
    .section .note.GNU-stack,"",@progbits
