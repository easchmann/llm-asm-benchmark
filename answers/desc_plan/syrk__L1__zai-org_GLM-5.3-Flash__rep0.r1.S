# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# For the lower triangle (including the diagonal) of the n x n row-major matrix C:
#     C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# A is n x m, row-major. The upper triangle of C is left untouched.
#
# Register map (callee-saved regs saved in prologue):
#   r12 = n, r13 = m, r14 = C, r15 = A
#   rbx = row index i, rbp = pointer to row i of A
#   xmm0 = alpha, xmm1 = beta (kept across the whole function)
# Scratch: r8/r9 (row-j of A / C-element pointers), r10/r11/rdx (k loop),
#          rax/rcx temps, ymm2/ymm3 (vector accumulators), xmm6 (scalar tail acc)

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # m
        movq    %rdx, %r14              # C
        movq    %rcx, %r15              # A

        xorl    %ebx, %ebx              # i = 0

.Lrow_loop:
        # rbp = A + i * m * 8   (pointer to row i of A)
        movq    %rbx, %rax
        imulq   %r13, %rax
        leaq    (%r15,%rax,8), %rbp

        # r9 = C + i * n * 8   (pointer to C[i][0])
        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r14,%rax,8), %r9

        movq    %r15, %r8               # r8 = A + j*m*8, starting at j = 0
        leaq    1(%rbx), %rcx           # column count = i + 1

.Lcol_loop:
        # NOTE: VEX.128 instructions zero the upper 128 bits of their
        # destination YMM register, so the scalar tail must always
        # accumulate into a dedicated XMM register (xmm6), never into
        # xmm2/xmm3. Both vector accumulators are fully combined in the
        # reduction below (both the low and the high 128-bit halves of
        # ymm2 and ymm3 contribute).
        vpxor   %ymm2, %ymm2, %ymm2     # vector accumulator 1
        vpxor   %ymm3, %ymm3, %ymm3     # vector accumulator 2
        vpxor   %xmm6, %xmm6, %xmm6     # scalar tail accumulator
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
        # Accumulate into xmm6 (a scalar VEX.128 add into xmm2 would
        # zero ymm2's upper 128 bits and destroy the vector partials).
.Lphase_c:
        testq   %rdx, %rdx
        jz      .Lreduce
.Ltail:
        vmovsd  (%r10), %xmm4
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdx
        jnz     .Ltail

        # ---- Horizontal reduction of ymm2 (+ ymm3) plus the tail sum ----
.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2     # lane-wise combine both accumulators
        vextractf128 $1, %ymm2, %xmm4   # high pair
        vaddpd  %xmm4, %xmm2, %xmm4     # pairwise lane sums
        vhaddpd %xmm4, %xmm4, %xmm4     # total dot product in low lane
        vaddsd  %xmm6, %xmm4, %xmm4     # add the scalar-tail products

        # ---- Update C[i][j] = beta*C[i][j] + alpha*sum (scalar, 8 bytes) ----
        vmulsd  %xmm0, %xmm4, %xmm4     # alpha * sum
        vmovsd  (%r9), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5     # beta * C[i][j]
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9)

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
