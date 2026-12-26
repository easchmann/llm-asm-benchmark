    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    shlq    $3, %rdi            # rdi = n*8  (C row stride in bytes)
    shlq    $3, %rsi            # rsi = m*8  (A row stride in bytes)
    xorq    %r8, %r8            # i = 0
    movq    %rcx, %r9           # r9 = &A[i*m]
.Li:
    xorq    %r11, %r11          # j = 0
    movq    %rcx, %rax          # rax = &A[j*m]
.Lj:
    movsd   (%rdx,%r11,8), %xmm2
    mulsd   %xmm1, %xmm2        # c = C[i][j] * beta
    xorq    %r10, %r10          # k offset = 0
.Lk:
    movsd   (%r9,%r10), %xmm3   # A[i][k]
    mulsd   %xmm0, %xmm3        # alpha * A[i][k]
    mulsd   (%rax,%r10), %xmm3  # * A[j][k]
    addsd   %xmm3, %xmm2        # c += ...
    addq    $8, %r10
    cmpq    %rsi, %r10
    jb      .Lk
    movsd   %xmm2, (%rdx,%r11,8)
    addq    %rsi, %rax          # next row j of A
    incq    %r11
    cmpq    %r8, %r11
    jbe     .Lj                 # while j <= i
    addq    %rdi, %rdx          # next row of C
    addq    %rsi, %r9           # next row i of A
    incq    %r8
    movq    %rdi, %r10
    shrq    $3, %r10            # n
    cmpq    %r10, %r8
    jb      .Li
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
