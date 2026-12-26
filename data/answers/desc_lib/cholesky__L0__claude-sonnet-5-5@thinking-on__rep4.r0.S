    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorl    %r8d, %r8d              # j = 0
    movq    %rdi, %rdx
    shlq    $3, %rdx                # row stride in bytes
    movq    %rsi, %r11              # pointer to row j
.Ljloop:
    cmpq    %rdi, %r8
    jge     .Ldone
    movsd   (%r11,%r8,8), %xmm0     # d = A[j][j]
    xorl    %r9d, %r9d
.Lk1:
    cmpq    %r8, %r9
    jge     .Lk1end
    movsd   (%r11,%r9,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %r9
    jmp     .Lk1
.Lk1end:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfail                  # !(d > 0), including NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r8,8)
    leaq    (%r11,%rdx), %rcx       # row i pointer
    leaq    1(%r8), %r10            # i = j+1
.Liloop:
    cmpq    %rdi, %r10
    jge     .Linext
    movsd   (%rcx,%r8,8), %xmm1
    xorl    %r9d, %r9d
.Lk2:
    cmpq    %r8, %r9
    jge     .Lk2end
    movsd   (%rcx,%r9,8), %xmm2
    mulsd   (%r11,%r9,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %r9
    jmp     .Lk2
.Lk2end:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx,%r8,8)
    addq    %rdx, %rcx
    incq    %r10
    jmp     .Liloop
.Linext:
    addq    %rdx, %r11
    incq    %r8
    jmp     .Ljloop
.Ldone:
    xorl    %eax, %eax
    ret
.Lfail:
    leaq    1(%r8), %rax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
