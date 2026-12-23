    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    mov     %rdi, %r10
    shl     $3, %r10                # row stride in bytes
    mov     %rsi, %r11              # pointer to row i
    xor     %r8d, %r8d              # i = 0
.Li:
    cmp     %rdi, %r8
    jge     .Ldone
    mov     %rsi, %rdx              # pointer to row j
    xor     %r9d, %r9d              # j = 0
.Lj:
    movsd   (%r11,%r9,8), %xmm0     # s = A[i][j]
    xor     %ecx, %ecx              # k = 0
.Lk:
    cmp     %r9, %rcx
    jge     .Lkdone
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Lk
.Lkdone:
    cmp     %r8, %r9
    je      .Ldiag
    divsd   (%rdx,%r9,8), %xmm0
    movsd   %xmm0, (%r11,%r9,8)
    inc     %r9
    add     %r10, %rdx
    jmp     .Lj
.Ldiag:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfail                  # s <= 0 or NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r9,8)
    add     %r10, %r11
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
