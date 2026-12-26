# ---------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Reference computation:
#     for (long j = 0; j < n; j++) y[j] = 0.0;
#     for (long i = 0; i < m; i++) {
#         tmp[i] = 0.0;
#         for (long j = 0; j < n; j++)
#             tmp[i] += A[i*n + j] * x[j];
#         for (long j = 0; j < n; j++)
#             y[j] += A[i*n + j] * tmp[i];
#     }
#
# System V AMD64 arguments:
#     %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
#
# Notes on the implementation:
#   * Row layout: element (i, j) lives at A[i*n + j]; all accesses are
#     computed from the runtime sizes m and n only.
#   * The dot-product reduction tmp[i] is accumulated strictly in loop
#     order (j = 0, 1, 2, ...) with plain scalar multiply/add, giving
#     bit-identical results to the reference loop.
#   * Zeroing of y and the y-update are vectorised with 256-bit AVX
#     operations.  Per element they perform exactly one multiply and one
#     add in the same order as the reference, so each y[j] accumulates
#     identically; only whole-vector loads/stores are used (no AVX-512,
#     no FMA contraction, no function calls).
#   * The contents of y and tmp on entry are never read.
# ---------------------------------------------------------------------------

        .text
        .globl  atax
        .type   atax, @function

atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Fetch arguments into callee-saved registers.
        movq    %rdi, %rbx          # %rbx = m  (rows left to process)
        movq    %rsi, %rbp          # %rbp = n  (row length in doubles)
        movq    %rdx, %r12          # %r12 = A  (current row pointer)
        movq    %rcx, %r13          # %r13 = x
        movq    %r8,  %r14          # %r14 = y
        movq    %r9,  %r15          # %r15 = tmp (current element pointer)

        vxorpd  %xmm0, %xmm0, %xmm0 # packed zero (upper ymm0 also zeroed)

        # -------------------- y[0 .. n-1] = 0.0 --------------------
        movq    %r14, %r11
        movq    %rbp, %r10
        cmpq    $4, %r10
        jb      .Lzero2
.Lzero4:
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .Lzero4
.Lzero2:
        cmpq    $2, %r10
        jb      .Lzero1
        vmovupd %xmm0, (%r11)
        addq    $16, %r11
        subq    $2, %r10
.Lzero1:
        testq   %r10, %r10
        jz      .Lzero_end
.Lzero_tail:
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11
        decq    %r10
        jnz     .Lzero_tail
.Lzero_end:

        # --------------------- loop over rows ----------------------
        testq   %rbx, %rbx
        jz      .Lexit
.Lrow:
        # ---- tmp[i] = 0.0;  tmp[i] += A[i*n+j] * x[j], j = 0 .. n-1
        # Strict left-to-right accumulation (exact reference order).
        vxorpd  %xmm1, %xmm1, %xmm1 # %xmm1 = acc = 0.0
        movq    %r12, %r11          # %r11 -> current A row
        movq    %r13, %r10          # %r10 -> x
        movq    %rbp, %rax          # %rax = j counter
        testq   %rax, %rax
        jz      .Ldot_done
.Ldot:
        vmovsd  (%r11), %xmm2       # A[i*n + j]
        vmulsd  (%r10), %xmm2, %xmm2    # * x[j]
        vaddsd  %xmm2, %xmm1, %xmm1 # acc += product
        addq    $8, %r11
        addq    $8, %r10
        decq    %rax
        jnz     .Ldot
.Ldot_done:
        vmovsd  %xmm1, (%r15)       # tmp[i] = acc
        addq    $8, %r15
        vbroadcastsd %xmm1, %ymm2   # %ymm2 = { acc, acc, acc, acc }

        # ---- y[j] += A[i*n+j] * tmp[i], j = 0 .. n-1
        movq    %rbp, %rax
        movq    %r12, %r11          # %r11 -> current A row
        movq    %r14, %r10          # %r10 -> y
        cmpq    $4, %rax
        jb      .Laxpy2
.Laxpy4:
        vmovupd (%r11), %ymm3       # A[i*n+j .. j+3]
        vmulpd  %ymm2, %ymm3, %ymm3 # tmp[i] * A[...]
        vmovupd (%r10), %ymm4       # y[j .. j+3]
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r10)
        addq    $32, %r11
        addq    $32, %r10
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Laxpy4
.Laxpy2:
        cmpq    $2, %rax
        jb      .Laxpy1
        vmovupd (%r11), %xmm3
        vmulpd  %xmm2, %xmm3, %xmm3
        vmovupd (%r10), %xmm4
        vaddpd  %xmm3, %xmm4, %xmm4
        vmovupd %xmm4, (%r10)
        addq    $16, %r11
        addq    $16, %r10
        subq    $2, %rax
.Laxpy1:
        testq   %rax, %rax
        jz      .Laxpy_end
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r10), %xmm3, %xmm3
        vmovsd  %xmm3, (%r10)
.Laxpy_end:
        leaq    (%r12,%rbp,8), %r12 # advance A to the next row (row n*8 bytes)
        decq    %rbx
        jnz     .Lrow

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
