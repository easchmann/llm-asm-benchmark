    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    mov     %rdi, %r11
    shl     $3, %r11            # row stride in bytes
    mov     %rsi, %rdx          # pointer to row i
    xor     %r8d, %r8d          # i = 0
.Li:
    cmp     %rdi, %r8
    jge     .Ldone
    mov     %rsi, %r10          # pointer to row j
    xor     %r9d, %r9d          # j = 0
.Lj:
    movsd   (%rdx,%r9,8), %xmm0
    xor     %ecx, %ecx          # k = 0
.Lk:
    cmp     %r9, %rcx
    jge     .Lkd
    movsd   (%rdx,%rcx,8), %xmm1
    mulsd   (%r10,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Lk
.Lkd:
    cmp     %r8, %r9
    jne     .Loff
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfail              # s <= 0 or NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rdx,%r9,8)
    jmp     .Lnext
.Loff:
    divsd   (%r10,%r9,8), %xmm0
    movsd   %xmm0, (%rdx,%r9,8)
.Lnext:
    add     %r11, %r10
    inc     %r9
    cmp     %r8, %r9
    jle     .Lj
    add     %r11, %rdx
    inc     %r8
    jmp     .Li
.Ldone:
    xor     %eax, %eax
    ret
.Lfail:
    lea     1(%r8), %rax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
