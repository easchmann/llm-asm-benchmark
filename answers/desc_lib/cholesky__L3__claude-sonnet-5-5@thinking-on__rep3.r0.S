    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    mov     %rdi, %rdx
    shl     $3, %rdx            # row stride in bytes
    mov     %rsi, %rax          # pointer to row i
    xor     %r8d, %r8d          # i = 0
.Li:
    cmp     %rdi, %r8
    jge     .Ldone
    mov     %rsi, %rcx          # pointer to row j
    xor     %r9d, %r9d          # j = 0
.Lj:
    movsd   (%rax,%r9,8), %xmm0
    xor     %r10d, %r10d        # k = 0
.Lk:
    cmp     %r9, %r10
    jge     .Lkend
    movsd   (%rax,%r10,8), %xmm1
    mulsd   (%rcx,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
    inc     %r10
    jmp     .Lk
.Lkend:
    cmp     %r8, %r9
    jge     .Ldiag
    divsd   (%rcx,%r9,8), %xmm0
    movsd   %xmm0, (%rax,%r9,8)
    add     %rdx, %rcx
    inc     %r9
    jmp     .Lj
.Ldiag:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfail              # s <= 0 or NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rax,%r8,8)
    add     %rdx, %rax
    inc     %r8
    jmp     .Li
.Lfail:
    lea     1(%r8), %rax
    ret
.Ldone:
    xor     %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
