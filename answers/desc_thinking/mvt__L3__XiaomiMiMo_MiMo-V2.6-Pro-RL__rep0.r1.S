/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]        (x1 += A   * y_1)
 *   x2[k] += sum_j A[j*n + k] * y_2[j]        (x2 += A^T * y_2)
 *
 * A is row-major n x n;  n >= 1;  the arrays do not overlap.
 *
 * SysV ABI arguments:  rdi = n, rsi = x1, rdx = x2,
 *                      rcx = y_1, r8 = y_2, r9 = A
 *
 * One common outer loop over the rows of A; row i is streamed once and
 * used for both products:
 *   - dot(row_i, y_1)   -> x1[i]
 *   - x2[j] += row_i[j] * y_2[i]      (vector SAXPY)
 *
 * Inner loops are SSE2 (2 doubles per operation).  The main body is
 * unrolled 4x (8 doubles per iteration, 4 independent dot accumulators),
 * with a 2-wide loop and a scalar epilogue for the remainder.
 * Every SSE instruction keeps its destination in a register (explicit
 * load / compute / store for the x2 update) so that the code assembles
 * with any GNU as version.
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n            */
        movq    %rsi, %r13              /* r13 = x1           */
        movq    %rdx, %r14              /* r14 = x2           */
        movq    %rcx, %r15              /* r15 = y_1          */
        /* r8 = y_2, r9 = A (never modified) */

        movq    %r9, %r10               /* r10 = current row of A */
        xorq    %rbx, %rbx              /* rbx = i (row index)    */

        .p2align 4
.Lrow:
        /* broadcast y_2[i] into both lanes of xmm5 */
        movsd   (%r8,%rbx,8), %xmm5
        unpcklpd %xmm5, %xmm5

        movq    %r15, %rcx              /* rcx = cursor over y_1  */
        movq    %r14, %rdi              /* rdi = cursor over x2   */
        movq    %r10, %rsi              /* rsi = cursor over A[i] */
        movq    %r12, %rax              /* rax = elements left    */

        /* dot-product accumulators */
        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        /* ---------- main body: 8 doubles / iteration ---------- */
        cmpq    $8, %rax
        jb      .Lcheck2
        .p2align 4
.Lvec8:
        /* j+0, j+1 */
        movupd  (%rsi), %xmm6
        movapd  %xmm6, %xmm7
        mulpd   (%rcx), %xmm6           /* row * y_1               */
        addpd   %xmm6, %xmm0
        mulpd   %xmm5, %xmm7            /* row * y_2[i]            */
        movupd  (%rdi), %xmm6
        addpd   %xmm7, %xmm6
        movupd  %xmm6, (%rdi)           /* x2[j..j+1] += ...       */

        /* j+2, j+3 */
        movupd  16(%rsi), %xmm6
        movapd  %xmm6, %xmm7
        mulpd   16(%rcx), %xmm6
        addpd   %xmm6, %xmm1
        mulpd   %xmm5, %xmm7
        movupd  16(%rdi), %xmm6
        addpd   %xmm7, %xmm6
        movupd  %xmm6, 16(%rdi)

        /* j+4, j+5 */
        movupd  32(%rsi), %xmm6
        movapd  %xmm6, %xmm7
        mulpd   32(%rcx), %xmm6
        addpd   %xmm6, %xmm2
        mulpd   %xmm5, %xmm7
        movupd  32(%rdi), %xmm6
        addpd   %xmm7, %xmm6
        movupd  %xmm6, 32(%rdi)

        /* j+6, j+7 */
        movupd  48(%rsi), %xmm6
        movapd  %xmm6, %xmm7
        mulpd   48(%rcx), %xmm6
        addpd   %xmm6, %xmm3
        mulpd   %xmm5, %xmm7
        movupd  48(%rdi), %xmm6
        addpd   %xmm7, %xmm6
        movupd  %xmm6, 48(%rdi)

        addq    $64, %rsi
        addq    $64, %rcx
        addq    $64, %rdi
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lvec8

        /* ---------- 2 doubles / iteration for the remainder ---------- */
.Lcheck2:
        cmpq    $2, %rax
        jb      .Ltail1
        .p2align 4
.Lvec2:
        movupd  (%rsi), %xmm6
        movapd  %xmm6, %xmm7
        mulpd   (%rcx), %xmm6
        addpd   %xmm6, %xmm0
        mulpd   %xmm5, %xmm7
        movupd  (%rdi), %xmm6
        addpd   %xmm7, %xmm6
        movupd  %xmm6, (%rdi)

        addq    $16, %rsi
        addq    $16, %rcx
        addq    $16, %rdi
        subq    $2, %rax
        cmpq    $2, %rax
        jae     .Lvec2

        /* ---------- single leftover element (odd n) ---------- */
.Ltail1:
        testq   %rax, %rax
        jz      .Lrow_end

        movsd   (%rsi), %xmm6
        movapd  %xmm6, %xmm7
        mulsd   (%rcx), %xmm6
        addsd   %xmm6, %xmm0
        mulsd   %xmm5, %xmm7
        movsd   (%rdi), %xmm6
        addsd   %xmm7, %xmm6
        movsd   %xmm6, (%rdi)

        /* ---------- horizontal sum -> x1[i] ---------- */
.Lrow_end:
        addpd   %xmm1, %xmm0
        addpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm0
        movhlps %xmm0, %xmm2
        addsd   %xmm2, %xmm0            /* xmm0[0] = row_i . y_1   */

        movsd   (%r13,%rbx,8), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r13,%rbx,8)    /* x1[i] += dot            */

        /* advance to the next row of A: row += 8*n bytes */
        leaq    (,%r12,8), %rax
        addq    %rax, %r10

        incq    %rbx
        cmpq    %r12, %rbx
        jb      .Lrow

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
