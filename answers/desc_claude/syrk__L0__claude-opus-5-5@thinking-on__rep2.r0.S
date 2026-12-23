# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        xorq    %r8, %r8                # i = 0
        movq    %rcx, %r10              # r10 = &A[i*m]
        # rdx = &C[i*n]
.Li:
        xorq    %r9, %r9                # j = 0
        movq    %rcx, %r11              # r11 = &A[j*m]
.Lj:
        movsd   (%rdx,%r9,8), %xmm2     # c = C[i*n+j]
        mulsd   %xmm1, %xmm2            # c *= beta
        xorq    %rax, %rax              # k = 0
.Lk:
        movsd   (%r10,%rax,8), %xmm3    # t = A[i*m+k]
        mulsd   %xmm0, %xmm3            # t = alpha * A[i*m+k]
        mulsd   (%r11,%rax,8), %xmm3    # t *= A[j*m+k]
        addsd   %xmm3, %xmm2            # c += t
        incq    %rax
        cmpq    %rsi, %rax
        jl      .Lk
        movsd   %xmm2, (%rdx,%r9,8)     # C[i*n+j] = c
        leaq    (%r11,%rsi,8), %r11     # next row j of A
        incq    %r9
        cmpq    %r8, %r9
        jle     .Lj
        leaq    (%rdx,%rdi,8), %rdx     # next row of C
        leaq    (%r10,%rsi,8), %r10     # next row i of A
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Li
        ret
        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
