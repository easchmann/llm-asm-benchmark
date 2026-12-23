/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]          (A * y_1)
 *   x2[k] += sum_j A[j*n + k] * y_2[j]          (A^T * y_2)
 *
 * A is row-major n x n.  Argument registers (SysV):
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * The two products are computed together in one outer loop over the rows
 * of A (row i is streamed once and used for both):
 *   - dot(row_i, y_1)  ->  x1[i]
 *   - x2[j] += row_i[j] * y_2[i]     for all j  (SAXPY)
 * All inner loops are SSE2 vectorised (2 doubles per iteration) with an
 * unrolled-by-2 (4 doubles) main body and scalar epilogue.
 *
 * SSE2 only: guaranteed present on every x86-64 CPU (no AVX/AVX-512,
 * no FMA, no calls).  Unaligned loads/stores are used throughout.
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

        movq    %rdi, %r12              /* r12 = n           */
        movq    %rsi, %r13              /* r13 = x1          */
        movq    %rdx, %r14              /* r14 = x2          */
        movq    %rcx, %r15              /* r15 = y_1         */
        /* r8 = y_2, r9 = A (never modified) */

        movq    %r9, %r10               /* r10 = pointer to current row of A */
        xorq    %rbx, %rbx              /* rbx = i (row index) */

        .p2align 4
.Lrow:
        movq    %r15, %rcx              /* rcx = cursor over y_1   */
        movq    %r14, %rdi              /* rdi = cursor over x2    */
        movq    %r10, %rsi              /* rsi = cursor over row i */
        movq    %r12, %rax              /* rax = elements left     */

        /* broadcast y_2[i] into both lanes of xmm5 */
        movsd   (%r8,%rbx,8), %xmm5
        unpcklpd %xmm5, %xmm5

        /* dot-product accumulators */
        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1

        /* ---- main vector body: 4 doubles / iteration ---- */
        cmpq    $4, %rax
        jb      .Lpair_check
        .p2align 4
.Lvec4:
        movupd  (%rsi), %xmm2           /* row[j..j+1]              */
        movapd  %xmm2, %xmm3
        mulpd   (%rcx), %xmm2           /* row * y_1                */
        addpd   %xmm2, %xmm0
        mulpd   %xmm5, %xmm3            /* row * y_2[i]             */
        addpd   %xmm3, (%rdi)           /* x2[j..j+1] += ...        */

        movupd  16(%rsi), %xmm4         /* row[j+2..j+3]            */
        movapd  %xmm4, %xmm6
        mulpd   16(%rcx), %xmm4         /* row * y_1                */
        addpd   %xmm4, %xmm1
        mulpd   %xmm5, %xmm6            /* row * y_2[i]             */
        addpd   %xmm6, 16(%rdi)         /* x2[j+2..j+3] += ...      */

        addq    $32, %rsi
        addq    $32, %rcx
        addq    $32, %rdi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lvec4

        /* ---- 2-element body for a leftover pair ---- */
.Lpair_check:
        cmpq    $2, %rax
        jb      .Lscalar_tail
        .p2align 4
.Lvec2:
        movupd  (%rsi), %xmm2
        movapd  %xmm2, %xmm3
        mulpd   (%rcx), %xmm2
        addpd   %xmm2, %xmm0
        mulpd   %xmm5, %xmm3
        addpd   %xmm3, (%rdi)

        addq    $16, %rsi
        addq    $16, %rcx
        addq    $16, %rdi
        subq    $2, %rax
        cmpq    $2, %rax
        jae     .Lvec2

        /* ---- single leftover element (odd n) ---- */
.Lscalar_tail:
        testq   %rax, %rax
        jz      .Lrow_end
        movsd   (%rsi), %xmm2
        movapd  %xmm2, %xmm3
        mulsd   (%rcx), %xmm2
        addsd   %xmm2, %xmm0
        mulsd   %xmm5, %xmm3
        addsd   %xmm3, (%rdi)

        /* ---- horizontal sum of the two accumulator vectors ---- */
.Lrow_end:
        addpd   %xmm1, %xmm0
        movhlps %xmm0, %xmm3
        addsd   %xmm3, %xmm0            /* xmm0[0] = row i . y_1    */

        addsd   (%r13,%rbx,8), %xmm0    /* x1[i] += dot             */
        movsd   %xmm0, (%r13,%rbx,8)

        /* next row of A: row += 8*n bytes */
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
