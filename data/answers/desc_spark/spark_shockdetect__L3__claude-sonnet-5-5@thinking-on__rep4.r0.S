    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

.macro SC off, dst
    movsd   \off(%r8), \dst
    maxsd   %xmm0, \dst
    movsd   \off+40(%r8), %xmm7
    mulsd   \off+32(%r8), %xmm7
    divsd   \dst, %xmm7
    sqrtsd  %xmm7, \dst
.endm

spark_shockdetect:
    movq    %rsi, %r8
    xorq    %rcx, %rcx
    testq   %rdi, %rdi
    jle     3f
1:
    SC      0, %xmm1
    SC      56, %xmm2
    SC      112, %xmm3
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1          # min sound speed

    movsd   32(%r8), %xmm4
    movsd   88(%r8), %xmm5
    movsd   144(%r8), %xmm6
    movsd   %xmm6, %xmm2
    subsd   %xmm4, %xmm2
    andpd   absmask(%rip), %xmm2
    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4          # min pressure
    mulsd   half(%rip), %xmm2
    mulsd   half(%rip), %xmm4
    ucomisd %xmm4, %xmm2
    setae   %al

    movsd   120(%r8), %xmm3
    subsd   8(%r8), %xmm3
    mulsd   half(%rip), %xmm3
    mulsd   negtenth(%rip), %xmm1
    ucomisd %xmm3, %xmm1
    setae   %dl

    andb    %dl, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      1b
3:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .balign 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
half:
    .double 0.5
negtenth:
    .double -0.1
    .section .note.GNU-stack,"",@progbits
