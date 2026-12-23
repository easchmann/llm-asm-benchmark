/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C is n x n (row major), A is n x m (row major).
 * On the lower triangle of C, including the diagonal (j <= i):
 *
 *      C[i][j] = alpha * sum_k ( A[i][k] * A[j][k] ) + beta * C[i][j]
 *
 * Entries with j > i are never read or written.
 *
 * Registers:
 *   rbx = A base, rbp = C base
 *   r12 = A row stride = 8*m, r13 = C row stride = 8*n
 *   r14 = packed part of a row = 32*(m/4)   (a_stride & ~31)
 *   xmm0 = alpha, xmm1 = beta (preserved)
 *   rdi  = i countdown (n .. 1)
 *   rsi  = &A[i][0], rdx = &C[i][0]
 *   r10  = one past row i of A (bound of the j loop)
 *   r8   = &A[j][0], r9 = &C[i][j]
 *   r11  = byte offset inside a row (0 .. 8*m-1)
 *   ymm3 = 4-lane accumulator, xmm2 = scalar tail accumulator
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rcx, %rbx              # A base
        movq    %rdx, %rbp              # C base
        leaq    (,%rsi,8), %r12         # A row stride = 8*m
        leaq    (,%rdi,8), %r13         # C row stride = 8*n
        movq    %r12, %r14
        andq    $-32, %r14              # packed length = 32*(m/4)

        testq   %rdi, %rdi
        jle     .Lend_of_loops          # defensive: nothing to do for n <= 0

        movq    %rbx, %rsi              # ai = &A[i][0]
        movq    %rbp, %rdx              # ci = &C[i][0]

.Lnext_i:
        leaq    (%rsi,%r12), %r10       # end of row i of A (also j-loop bound)
        movq    %rbx, %r8               # aj = &A[j][0], j = 0
        movq    %rdx, %r9               # &C[i][0]

.Lnext_j:
        vxorpd  %ymm3, %ymm3, %ymm3     # packed accumulators
        vxorpd  %xmm2, %xmm2, %xmm2     # scalar tail accumulator
        xorl    %r11d, %r11d            # byte offset in the row

        # ---- dot product: 4 doubles at a time -------------------------
.Lpack:
        cmpq    %r14, %r11
        jae     .Lrem
        vmovupd (%rsi,%r11), %ymm4
        vmovupd (%r8,%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $32, %r11
        jmp     .Lpack

        # ---- remaining 0..3 doubles ----------------------------------
.Lrem:
        cmpq    %r12, %r11
        jae     .Lreduce
        vmovsd  (%rsi,%r11), %xmm4
        vmovsd  (%r8,%r11), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        addq    $8, %r11
        jmp     .Lrem

        # ---- horizontal reduction and write-back ---------------------
.Lreduce:
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5     # dot = sum_k A[i][k]*A[j][k]

        vmovsd  (%r9), %xmm6            # C[i][j]
        vmulsd  %xmm1, %xmm6, %xmm6     # beta * C[i][j]
        vmulsd  %xmm0, %xmm5, %xmm7     # alpha * dot
        vaddsd  %xmm6, %xmm7, %xmm7     # alpha*dot + beta*C[i][j]
        vmovsd  %xmm7, (%r9)

        # ---- next j in the lower triangle of column row i ------------
        addq    %r12, %r8               # aj += A row stride
        addq    $8, %r9                 # &C[i][j+1]
        cmpq    %r10, %r8
        jb      .Lnext_j                # stops exactly at j == i

        # ---- next i --------------------------------------------------
        addq    %r12, %rsi              # ai += A row stride
        addq    %r13, %rdx              # ci += C row stride
        decq    %rdi
        jnz     .Lnext_i

.Lend_of_loops:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
