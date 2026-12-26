/*
 * mvt.s
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]      (row-wise dot products)
 *   x2[i] += sum_j A[j*n + i] * y_2[j]      (transposed general matrix-vector product)
 *
 * A is n x n, row major.  All arrays are disjoint, n >= 1, element size 8 bytes.
 *
 * Calling convention: System V AMD64
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Bit-exactness: every output element accumulates its terms in exactly the
 * order j = 0, 1, ..., n-1, one rounded product at a time (separate mul and
 * add -- never a fused multiply-add), so the results are identical to the C
 * loops.  Phase 2 interchanges the two loops (outer j, inner i) so that A is
 * walked row-wise; since each element of x2 sits in its own lane / gets its
 * own accumulator, the per-element sequence of additions is unchanged.
 */

        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:

        /* ---------- prologue ---------- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp

        movq    %rdi, %rbx              /* rbx = n                     */
        movq    %rsi, %r12              /* r12 = x1                    */
        movq    %rdx, %r13              /* r13 = x2                    */
        movq    %rcx, %r14              /* r14 = y_1                   */
        movq    %r8,  %r15              /* r15 = y_2                   */
        movq    %r9,  %rbp              /* rbp = A  (base, constant)   */
        leaq    (,%rbx,8), %rax         /* rax = 8*n = row stride of A */
        movq    %rbp, %r10              /* r10 = running A row pointer */

        /* ==========================================================
         * Phase 1 :  x1[i] += sum_j A[i*n+j] * y_1[j]
         * Scalar, one accumulator per row seeded from x1[i];
         * the adds are done in increasing j (exact C rounding).
         *   rcx = row counter, r12 = x1 pointer (+8 per row),
         *   r10 = A row pointer (+8*n per row),
         *   rsi = A element pointer, rdi = y_1 element pointer,
         *   rdx = inner counter.
         * ========================================================== */
        movq    %rbx, %rcx              /* i counter = n */
.Lp1_row:
        vmovsd  (%r12), %xmm0           /* acc = x1[i] */

        movq    %r10, %rsi              /* A row element pointer  */
        movq    %r14, %rdi              /* y_1 element pointer    */

        /* groups of 4 j's : j = 0 .. 4*(n>>2)-1, adds issued in order */
        movq    %rbx, %rdx
        shrq    $2, %rdx                /* n >> 2 */
        testq   %rdx, %rdx
        je      .Lp1_tail
.Lp1_group:
        vmovsd   0(%rsi), %xmm1
        vmulsd   0(%rdi), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        vmovsd   8(%rsi), %xmm1
        vmulsd   8(%rdi), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        vmovsd  16(%rsi), %xmm1
        vmulsd  16(%rdi), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        vmovsd  24(%rsi), %xmm1
        vmulsd  24(%rdi), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        addq    $32, %rsi
        addq    $32, %rdi
        decq    %rdx
        jne     .Lp1_group

        /* remaining n & 3 j's */
.Lp1_tail:
        movq    %rbx, %rdx
        andq    $3, %rdx
        je      .Lp1_store
.Lp1_tail_loop:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdi), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rdx
        jne     .Lp1_tail_loop

.Lp1_store:
        vmovsd  %xmm0, (%r12)           /* x1[i] = acc */
        addq    $8, %r12
        addq    %rax, %r10              /* next row of A */
        decq    %rcx
        jne     .Lp1_row

        /* ==========================================================
         * Phase 2 :  x2[i] += sum_j A[j*n+i] * y_2[j]
         * Loop interchanged (outer j, inner i) -> unit stride in A
         * and x2.  Per element of x2 the term order j = 0..n-1 is
         * unchanged, so the result is bit-identical to the C code.
         *   rcx = j counter, r9 = A row pointer, r8 = y_2 pointer,
         *   rsi = x2 element pointer, rdi = A row element pointer,
         *   xmm0/ymm0 = broadcast y_2[j], xmm3 = scalar y_2[j].
         * ========================================================== */
        movq    %rbp, %r9               /* A row pointer = A   */
        movq    %r15, %r8               /* y_2 pointer         */
        movq    %rbx, %rcx              /* j counter = n       */
.Lp2_row:
        vmovsd        (%r8), %xmm3          /* scalar  y_2[j]  */
        vbroadcastsd  (%r8), %ymm0          /* four lanes      */

        movq    %r13, %rsi              /* x2 element pointer   */
        movq    %r9,  %rdi              /* A row element pointer */

        /* --- 8 i's per iteration : n >> 3 chunks of 8 --- */
        movq    %rbx, %rdx
        shrq    $3, %rdx
        testq   %rdx, %rdx
        je      .Lp2_chunk4
.Lp2_chunk8:
        vmovupd  0(%rdi), %ymm1
        vmulpd   %ymm0, %ymm1, %ymm1
        vmovupd  0(%rsi), %ymm2
        vaddpd   %ymm1, %ymm2, %ymm2
        vmovupd  %ymm2, 0(%rsi)
        vmovupd 32(%rdi), %ymm1
        vmulpd   %ymm0, %ymm1, %ymm1
        vmovupd 32(%rsi), %ymm2
        vaddpd   %ymm1, %ymm2, %ymm2
        vmovupd  %ymm2, 32(%rsi)
        addq    $64, %rsi
        addq    $64, %rdi
        decq    %rdx
        jne     .Lp2_chunk8

        /* --- one 4-wide chunk if the number of i's left is 4..7 --- */
.Lp2_chunk4:
        testq   $4, %rbx                /* (n >> 2) & 1 */
        je      .Lp2_tail
        vmovupd  0(%rdi), %ymm1
        vmulpd   %ymm0, %ymm1, %ymm1
        vmovupd  0(%rsi), %ymm2
        vaddpd   %ymm1, %ymm2, %ymm2
        vmovupd  %ymm2, 0(%rsi)
        addq    $32, %rsi
        addq    $32, %rdi

        /* --- scalar tail : the last n & 3 i's --- */
.Lp2_tail:
        movq    %rbx, %rdx
        andq    $3, %rdx
        je      .Lp2_row_end
.Lp2_tail_loop:
        vmovsd  (%rdi), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vmovsd  (%rsi), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rdx
        jne     .Lp2_tail_loop

.Lp2_row_end:
        addq    %rax, %r9               /* next row of A */
        addq    $8, %r8                 /* next y_2[j]   */
        decq    %rcx
        jne     .Lp2_row

        /* ---------- epilogue ---------- */
        vzeroupper
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
