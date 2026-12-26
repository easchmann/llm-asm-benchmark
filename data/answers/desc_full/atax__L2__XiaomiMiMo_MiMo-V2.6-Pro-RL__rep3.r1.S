# ---------------------------------------------------------------------------
#  void atax(long m, long n, const double *A, const double *x,
#            double *y, double *tmp);
#
#  System V AMD64 args:  rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp
#
#  Computes y = A^T (A x), with A an m x n row-major matrix.
#
#  Algorithm (single sweep over the rows of A):
#     zero y                                   (y's initial contents are undefined)
#     for i = 0 .. m-1:
#         t      = dot(A[i], x)                (stored in tmp[i])
#         y     += t * A[i]                    (row-major => contiguous axpy)
#
#  Register allocation:
#     rdi  rows left        rsi  n              rcx  x base (fixed)
#     r8   y base (fixed)   r10  tmp cursor     r11  A row cursor
#     rax, rdx, r9  scratch                     ymm0/ymm1 vector dot accumulators
#                                               xmm4  scalar tail accumulator
#
#  Uses AVX / AVX2 only.  Calls nothing.  No callee-saved registers touched.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:
        # ---- quick guards (m, n >= 1 for valid input) ----
        testq   %rdi, %rdi
        jle     .Lexit
        testq   %rsi, %rsi
        jle     .Lexit

        movq    %rdx, %r11              # r11 = A row pointer
        movq    %r9,  %r10              # r10 = tmp pointer

        # ---------------- zero the output vector y ----------------
        movq    %r8,  %rdx              # y cursor
        movq    %rsi, %r9
        shrq    $2,   %r9               # n / 4
        je      .Lzero_tail
        vpxor   %ymm0, %ymm0, %ymm0
        .p2align 4
.Lzero_vec:
        vmovupd %ymm0, (%rdx)
        addq    $32,  %rdx
        decq    %r9
        jne     .Lzero_vec
.Lzero_tail:
        movq    %rsi, %r9
        andq    $3,   %r9               # n % 4
        je      .Lrow
        vpxor   %xmm0, %xmm0, %xmm0     # +0.0
        .p2align 4
.Lzero_s:
        vmovsd  %xmm0, (%rdx)
        addq    $8,   %rdx
        decq    %r9
        jne     .Lzero_s

        # ================= main loop over the rows of A =================
.Lrow:
        # ---------- t = dot(A[i], x) ----------
        movq    %r11, %rax              # A cursor (row i)
        movq    %rcx, %rdx              # x cursor
        vpxor   %ymm0, %ymm0, %ymm0     # vector accumulator 0
        vpxor   %ymm1, %ymm1, %ymm1     # vector accumulator 1
        vpxor   %xmm4, %xmm4, %xmm4     # scalar tail accumulator
        movq    %rsi, %r9
        shrq    $3,   %r9               # n / 8
        je      .Ldot_4
        .p2align 4
.Ldot_8:
        vmovupd (%rax),     %ymm2
        vmovupd (%rdx),     %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rax),  %ymm2
        vmovupd 32(%rdx),  %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $64,  %rax
        addq    $64,  %rdx
        decq    %r9
        jne     .Ldot_8
.Ldot_4:
        testq   $4,   %rsi              # one extra 4-element block?
        je      .Ldot_tail
        vmovupd (%rax),     %ymm2
        vmovupd (%rdx),     %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32,  %rax
        addq    $32,  %rdx
.Ldot_tail:
        movq    %rsi, %r9
        andq    $3,   %r9               # n % 4 scalar elements
        je      .Ldot_red
        .p2align 4
.Ldot_s:
        vmovsd  (%rax),     %xmm2
        vmovsd  (%rdx),     %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        addq    $8,   %rax
        addq    $8,   %rdx
        decq    %r9
        jne     .Ldot_s
.Ldot_red:
        vaddpd      %ymm1,   %ymm0,   %ymm0
        vextractf128 $1,      %ymm0,  %xmm1
        vaddpd      %xmm1,   %xmm0,   %xmm0
        vunpckhpd   %xmm0,   %xmm0,   %xmm1
        vaddsd      %xmm1,   %xmm0,   %xmm0
        vaddsd      %xmm4,   %xmm0,   %xmm0      # t

        # t -> tmp[i], then broadcast to all 4 lanes
        vmovsd      %xmm0, (%r10)
        vbroadcastsd (%r10), %ymm2
        addq    $8, %r10

        # ---------- y += t * A[i] ----------
        movq    %r11, %rax              # A cursor (row i again)
        movq    %r8,  %rdx              # y cursor
        movq    %rsi, %r9
        shrq    $2,   %r9
        je      .Laxpy_tail
        .p2align 4
.Laxpy_vec:
        vmovupd (%rax),     %ymm1
        vmovupd (%rdx),     %ymm3
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32,  %rax
        addq    $32,  %rdx
        decq    %r9
        jne     .Laxpy_vec
.Laxpy_tail:
        movq    %rsi, %r9
        andq    $3,   %r9
        je      .Lrow_next
        .p2align 4
.Laxpy_s:
        vmovsd  (%rax),     %xmm1
        vmovsd  (%rdx),     %xmm3
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)
        addq    $8,   %rax
        addq    $8,   %rdx
        decq    %r9
        jne     .Laxpy_s

.Lrow_next:
        leaq    (%r11, %rsi, 8), %r11   # next row of A
        decq    %rdi
        jne     .Lrow

.Lexit:
        vzeroupper
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
