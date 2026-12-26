    .text
    .globl cholesky
    .type cholesky, @function
# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    xorq    %r8, %r8                # j = 0
    leaq    (,%rdi,8), %r11         # row stride in bytes
    movq    %rsi, %rdx              # rdx = &A[j][0]
.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Ldone
    # d = A[j][j] - sum_{k<j} A[j][k]^2
    xorpd   %xmm0, %xmm0
    xorq    %r10, %r10
.Lk1:
    cmpq    %r8, %r10
    jge     .Lk1_end
    movsd   (%rdx,%r10,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .Lk1
.Lk1_end:
    movsd   (%rdx,%r8,8), %xmm2
    subsd   %xmm0, %xmm2            # xmm2 = d
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    ja      .Lpos
    leaq    1(%r8), %rax
    ret
.Lpos:
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, (%rdx,%r8,8)     # A[j][j] = sqrt(d)
    # rows i = j+1 .. n-1
    leaq    1(%r8), %r9
    leaq    (%rdx,%r11), %rcx       # rcx = &A[i][0]
.Li_loop:
    cmpq    %rdi, %r9
    jge     .Li_end
    xorpd   %xmm0, %xmm0
    xorq    %r10, %r10
.Lk2:
    cmpq    %r8, %r10
    jge     .Lk2_end
    movsd   (%rcx,%r10,8), %xmm1
    mulsd   (%rdx,%r10,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .Lk2
.Lk2_end:
    movsd   (%rcx,%r8,8), %xmm1
    subsd   %xmm0, %xmm1
    divsd   %xmm2, %xmm1
    movsd   %xmm1, (%rcx,%r8,8)
    incq    %r9
    addq    %r11, %rcx
    jmp     .Li_loop
.Li_end:
    incq    %r8
    addq    %r11, %rdx
    jmp     .Lj_loop
.Ldone:
    xorl    %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
