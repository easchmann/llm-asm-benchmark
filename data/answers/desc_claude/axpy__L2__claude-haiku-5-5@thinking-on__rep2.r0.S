/* void axpy(long n, double a, const double *x, double *y)
 *   y[i] = a * x[i] + y[i]   for i in [0, n)
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * Uses SSE2 only. Multiply and add are separate (no FMA), so each
 * element is rounded the same way as the C expression a*x[i] + y[i].
 */

        .text
        .globl  axpy
        .type   axpy, @function

axpy:
        testq   %rdi, %rdi              # n <= 0 ?
        jle     .Ldone

        unpcklpd %xmm0, %xmm0           # xmm0 = [a, a]

        xorq    %rcx, %rcx              # i = 0
        movq    %rdi, %r8
        andq    $-4, %r8                # r8 = n rounded down to multiple of 4
        jz      .Ltail                  # fewer than 4 elements

.Lloop4:
        movupd  (%rsi,%rcx,8), %xmm1    # x[i], x[i+1]
        movupd  16(%rsi,%rcx,8), %xmm2  # x[i+2], x[i+3]
        mulpd   %xmm0, %xmm1            # a*x
        mulpd   %xmm0, %xmm2

        movupd  (%rdx,%rcx,8), %xmm3    # y[i], y[i+1]
        movupd  16(%rdx,%rcx,8), %xmm4  # y[i+2], y[i+3]
        addpd   %xmm3, %xmm1            # a*x + y
        addpd   %xmm4, %xmm2

        movupd  %xmm1, (%rdx,%rcx,8)
        movupd  %xmm2, 16(%rdx,%rcx,8)

        addq    $4, %rcx
        cmpq    %r8, %rcx
        jb      .Lloop4

.Ltail:
        cmpq    %rdi, %rcx
        jae     .Ldone

.Lscalar:
        movsd   (%rsi,%rcx,8), %xmm1    # x[i]
        mulsd   %xmm0, %xmm1            # a*x[i]
        addsd   (%rdx,%rcx,8), %xmm1    # + y[i]
        movsd   %xmm1, (%rdx,%rcx,8)

        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar

.Ldone:
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
