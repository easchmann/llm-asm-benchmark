    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    mov     %rdi, %rdx
    shl     $3, %rdx            # row stride in bytes
    xor     %r8d, %r8d          # i
    mov     %rsi, %r11          # pointer to row i
    xorpd   %xmm3, %xmm3        # zero
.Li:
    cmp     %rdi, %r8
    jae     .Ldone
    xor     %r9d, %r9d          # j
    mov     %rsi, %rcx          # pointer to row j
.Lj:
    movsd   (%r11,%r9,8), %xmm0
    xor     %r10d, %r10d        # k
.Lk:
    cmp     %r9, %r10
    jae     .Lkd
    movsd   (%r11,%r10,8), %xmm1
    mulsd   (%rcx,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
    inc     %r10
    jmp     .Lk
.Lkd:
    cmp     %r8, %r9
    je      .Ldiag
    divsd   (%rcx,%r9,8), %xmm0
    movsd   %xmm0, (%r11,%r9,8)
    inc     %r9
    add     %rdx, %rcx
    jmp     .Lj
.Ldiag:
    ucomisd %xmm3, %xmm0
    jbe     .Lfail              # s <= 0 or NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r8,8)
    inc     %r8
    add     %rdx, %r11
    jmp     .Li
.Lfail:
    lea     1(%r8), %rax
    ret
.Ldone:
    xor     %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
