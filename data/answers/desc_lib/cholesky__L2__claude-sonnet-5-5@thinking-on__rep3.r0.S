    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    mov     %rdi, %rax
    shl     $3, %rax            # rax = row stride in bytes
    mov     %rsi, %r11          # r11 = &A[i*n]
    xor     %r8d, %r8d          # i = 0
.Li:
    cmp     %rdi, %r8
    jge     .Ldone
    mov     %rsi, %rdx          # rdx = &A[j*n], j = 0
    xor     %r9d, %r9d
.Lj:
    xorpd   %xmm0, %xmm0
    xor     %r10d, %r10d
.Lk:
    cmp     %r9, %r10
    jge     .Lkend
    movsd   (%r11,%r10,8), %xmm1
    mulsd   (%rdx,%r10,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .Lk
.Lkend:
    movsd   (%r11,%r9,8), %xmm1
    subsd   %xmm0, %xmm1
    cmp     %r8, %r9
    jne     .Loff
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1        # fail if !(s > 0), incl. NaN
    jbe     .Lfail
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, (%r11,%r9,8)
    jmp     .Lnexti
.Loff:
    divsd   (%rdx,%r9,8), %xmm1
    movsd   %xmm1, (%r11,%r9,8)
    inc     %r9
    add     %rax, %rdx
    jmp     .Lj
.Lnexti:
    inc     %r8
    add     %rax, %r11
    jmp     .Li
.Lfail:
    lea     1(%r8), %rax
    ret
.Ldone:
    xor     %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
