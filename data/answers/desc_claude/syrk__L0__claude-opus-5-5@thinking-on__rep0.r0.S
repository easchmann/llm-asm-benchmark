    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    testq   %rdi, %rdi
    jle     .Ldone
    movq    %rcx, %r9          # r9  = &A[i*m]   (row i of A)
    movq    %rdx, %r10         # r10 = &C[i*n]   (row i of C)
    xorl    %r8d, %r8d         # i = 0
.Li:
    xorl    %r11d, %r11d       # j = 0
    movq    %r9, %rdx          # placeholder (rdx no longer needed as C base)
    movq    %rcx, %rdx         # rdx = &A[j*m]  (row j of A), start at A
.Lj:
    movsd   (%r10,%r11,8), %xmm2
    mulsd   %xmm1, %xmm2       # c = C[i][j] * beta
    xorl    %eax, %eax         # k = 0
.Lk:
    movsd   (%r9,%rax,8), %xmm3
    mulsd   %xmm0, %xmm3       # alpha * A[i][k]
    mulsd   (%rdx,%rax,8), %xmm3   # * A[j][k]
    addsd   %xmm3, %xmm2       # c += ...
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lk
    movsd   %xmm2, (%r10,%r11,8)
    leaq    (%rdx,%rsi,8), %rdx    # next row j of A
    incq    %r11
    cmpq    %r8, %r11
    jle     .Lj
    leaq    (%r9,%rsi,8), %r9      # next row i of A
    leaq    (%r10,%rdi,8), %r10    # next row i of C
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li
.Ldone:
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
