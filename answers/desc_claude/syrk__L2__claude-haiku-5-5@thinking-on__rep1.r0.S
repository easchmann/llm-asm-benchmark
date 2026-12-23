# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# SysV AMD64 arguments:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Computes, for each j <= i:
#   C[i][j] = beta * C[i][j] + alpha * dot(A[i,0:m], A[j,0:m])
# Entries above the diagonal are not touched.
#
# Uses only SSE2 scalar instructions. No calls are made.

        .text
        .globl  syrk
        .type   syrk, @function

syrk:
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r13
        shlq    $3, %r13                # r13 = m * 8   (byte stride of a row of A)
        movq    %rdi, %rbp
        shlq    $3, %rbp                # rbp = n * 8   (byte stride of a row of C)

        xorl    %r8d, %r8d              # r8  = i
        movq    %rcx, %r9               # r9  = &A[i][0]
        movq    %rdx, %r10              # r10 = &C[i][0]

.Li:
        cmpq    %rdi, %r8               # i >= n ?
        jge     .Ldone

        xorl    %r14d, %r14d            # r14 = j
        movq    %rcx, %r11              # r11 = &A[j][0]

.Lj:
        cmpq    %r8, %r14               # j > i ?
        jg      .Lnexti

        # dot = sum_k A[i][k] * A[j][k]
        xorpd   %xmm2, %xmm2
        xorl    %r12d, %r12d            # r12 = k
.Lk:
        cmpq    %rsi, %r12              # k >= m ?
        jge     .Lkdone
        movsd   (%r9,%r12,8), %xmm3
        mulsd   (%r11,%r12,8), %xmm3
        addsd   %xmm3, %xmm2
        incq    %r12
        jmp     .Lk
.Lkdone:
        # xmm2 = alpha * dot
        mulsd   %xmm0, %xmm2

        # C[i][j] = beta * C[i][j] + alpha * dot
        movsd   (%r10,%r14,8), %xmm3
        mulsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, (%r10,%r14,8)

        incq    %r14
        addq    %r13, %r11              # next row of A
        jmp     .Lj

.Lnexti:
        incq    %r8
        addq    %r13, %r9               # next row of A
        addq    %rbp, %r10              # next row of C
        jmp     .Li

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
