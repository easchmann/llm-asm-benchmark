# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12

        xorq    %r8, %r8                # i = 0
.Louter:
        cmpq    %rdi, %r8
        jge     .Ldone

        movq    %r8, %rax
        imulq   %rdi, %rax              # i*n
        leaq    (%rdx,%rax,8), %r9      # r9 = &C[i*n]

        movq    %r8, %rax
        imulq   %rsi, %rax              # i*m
        leaq    (%rcx,%rax,8), %r10     # r10 = &A[i*m]

        xorq    %r11, %r11              # j = 0
        movq    %rcx, %r12              # r12 = &A[j*m]
.Ljloop:
        cmpq    %r8, %r11
        jg      .Lnexti

        movsd   (%r9,%r11,8), %xmm2
        mulsd   %xmm1, %xmm2            # c = C[i][j] * beta

        xorq    %rbx, %rbx              # k = 0
.Lkloop:
        cmpq    %rsi, %rbx
        jge     .Lkend
        movsd   (%r10,%rbx,8), %xmm3    # A[i*m+k]
        mulsd   %xmm0, %xmm3            # alpha * A[i*m+k]
        mulsd   (%r12,%rbx,8), %xmm3    # * A[j*m+k]
        addsd   %xmm3, %xmm2            # c += ...
        incq    %rbx
        jmp     .Lkloop
.Lkend:
        movsd   %xmm2, (%r9,%r11,8)     # store C[i][j]

        incq    %r11
        leaq    (%r12,%rsi,8), %r12     # next row of A
        jmp     .Ljloop

.Lnexti:
        incq    %r8
        jmp     .Louter

.Ldone:
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
