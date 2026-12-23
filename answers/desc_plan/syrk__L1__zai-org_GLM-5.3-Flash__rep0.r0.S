# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for the lower triangle (including diagonal) of the n x n row-major
# matrix C:
#     C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# where A is an n x m row-major matrix. Upper triangle of C is left untouched.

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        # Save callee-saved registers
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Register map
        # r12 = n, r13 = m, r14 = C, r15 = A
        # rbx = row index i, rbp = pointer to row i of A
        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    %rdx, %r14
        movq    %rcx, %r15

        # alpha stays in xmm0, beta stays in xmm1 for the whole function.
        xorl    %ebx, %ebx              # i = 0

.Lrow_loop:
        # rbp = A + i * m * 8   (pointer to row i of A)
        movq    %rbx, %rax
        imulq   %r13, %rax
        leaq    (%r15,%rax,8), %rbp

        # r9 = C + i * n * 8   (pointer to row i of C)
        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r14,%rax,8), %r9

        movq    %r15, %r8               # r8 = A + j * m * 8, starting at j = 0
        leaq    1(%rbx), %rcx           # column count = i + 1

.Lcol_loop:
        vpxor   %ymm2, %ymm2, %ymm2     # accumulator 1
        vpxor   %ymm3, %ymm3, %ymm3     # accumulator 2
        movq    %rbp, %r10              # k-pointer into row i of A
        movq    %r8,  %r11              # k-pointer into row j of A
        movq    %r13, %rdx              # remaining count k = m

        # ---- Phase a: main strip, 8 doubles per iteration ----
        cmpq    $8, %rdx
        jb      .Lphase_b
.Lstrip:
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 32(%r10), %ymm4
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %rdx
        cmpq    $8, %rdx
        jae     .Lstrip

        # ---- Phase b: cleanup vector, 4 doubles per iteration ----
.Lphase_b:
        cmpq    $4, %rdx
        jb      .Lphase_c
.Lvec4:
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lvec4

        # ---- Phase c: scalar tail, (m mod 4) elements ----
.Lphase_c:
        testq   %rdx, %rdx
        jz      .Lreduce
.Ltail:
        vmovsd  (%r10), %xmm4
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdx
        jnz     .Ltail

        # ---- Horizontal reduction: sum all lanes of ymm2 and ymm3 ----
.Lreduce:
        vextractf128 $1, %ymm2, %xmm4
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm4, %xmm2, %xmm2     # (a0+a2, a1+a3)
        vaddpd  %xmm5, %xmm2, %xmm2     # (+ b0+b2, + b1+b3)
        vpermilpd $1, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2     # total dot product in xmm2 low lane

        # ---- Update C[i][j] with scalar load/store (upper triangle untouched) ----
        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sum
        vmovsd  (%r9), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4     # beta * C[i][j]
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)

        addq    $8, %r9                 # next element of C row i
        leaq    (%r8,%r13,8), %r8       # r8 += m*8 (next row of A)
        decq    %rcx
        jnz     .Lcol_loop

        incq    %rbx
        cmpq    %r12, %rbx
        jb      .Lrow_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
