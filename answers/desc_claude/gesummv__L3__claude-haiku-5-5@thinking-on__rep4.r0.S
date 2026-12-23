# gesummv: y = alpha * (A * x) + beta * (B * x)
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# SysV AMD64 arguments:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp (unused), r8 = x, r9 = y
#
# Only caller-saved registers are used (rax, rcx, r10, xmm2-xmm6),
# so nothing needs to be preserved. tmp is not used as scratch.

        .text
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        testq   %rdi, %rdi              # if n <= 0, nothing to do
        jle     .Ldone

        movq    %rdi, %rcx              # rcx = rows remaining (n)
        movq    %rdi, %r10
        shlq    $3, %r10                # r10 = row stride in bytes (n*8)

.Lrow:
        xorpd   %xmm2, %xmm2            # t = 0   (A row dot x)
        xorpd   %xmm3, %xmm3            # u = 0   (B row dot x)
        xorl    %eax, %eax              # j = 0

.Lcol:
        movsd   (%r8,%rax,8), %xmm4     # xj = x[j]
        movsd   (%rsi,%rax,8), %xmm5    # A[i][j]
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm2            # t += A[i][j] * x[j]
        movsd   (%rdx,%rax,8), %xmm6    # B[i][j]
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm3            # u += B[i][j] * x[j]
        incq    %rax
        cmpq    %rdi, %rax
        jne     .Lcol

        mulsd   %xmm0, %xmm2            # t = alpha * t
        mulsd   %xmm1, %xmm3            # u = beta * u
        addsd   %xmm3, %xmm2            # y[i] = alpha*t + beta*u
        movsd   %xmm2, (%r9)

        addq    %r10, %rsi              # advance A to next row
        addq    %r10, %rdx              # advance B to next row
        addq    $8, %r9                 # advance y to next element
        decq    %rcx
        jnz     .Lrow

.Ldone:
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
