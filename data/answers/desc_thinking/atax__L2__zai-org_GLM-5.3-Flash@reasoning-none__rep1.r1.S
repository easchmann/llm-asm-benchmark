/* call-id: 427762 */
/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * y = A^T (A x),  A: m x n row-major (element (i,j) = A[i*n + j]),
 * x,y: length n, tmp: length m (scratch, holds intermediate A*x).
 *
 *   phase 1:  tmp[i] = sum_j A[i*n+j] * x[j]        (i = 0 .. m-1)
 *   phase 2:  y[j]   = sum_i A[i*n+j] * tmp[i]      (j = 0 .. n-1)
 *             implemented as: zero y, then for each row i
 *             y[j] += tmp[i] * A[i*n+j].
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses only legacy-encoded SSE2 (movupd/movsd/mulpd/addpd/shufpd);
 * all memory ops are unaligned-safe, no FMA, no AVX/AVX-512.
 */

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function

atax:
        endbr64
        pushq   %rbx                     /* callee-saved: rbx, r12-r15     */
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* register map:
           %r12 = m     %rbx = n     %r13 = A     %r14 = x     %r15 = y
           %r9  = tmp   %r11 = n4 = n & ~3 (full 4-element blocks)
           %r10 = pointer to current row of A
           %rcx = i (row index)       %rdx = j (column index)
           %xmm0/%xmm1 = accumulators, %xmm2-%xmm5 = loads,
           %xmm3 = tmp[i] broadcast (phase 2) / load scratch (phase 1) */
        movq    %rdi, %r12
        movq    %rsi, %rbx
        movq    %rdx, %r13
        movq    %rcx, %r14
        movq    %r8,  %r15               /* 5th arg = y; 6th arg tmp in %r9 */
        movq    %rbx, %r11
        andq    $-4, %r11                /* r11 = n4 = largest mul. of 4 <= n */

/* ---------------- phase 1:  tmp = A x ------------------------------- */
        movq    %r13, %r10               /* row pointer = &A[0][0]         */
        xorl    %ecx, %ecx               /* i = 0                          */
        testq   %r12, %r12
        je      .Lp2
.Lp1_row:
        xorpd   %xmm0, %xmm0             /* acc for elements j   .. j+1    */
        xorpd   %xmm1, %xmm1             /* acc for elements j+2 .. j+3    */
        xorl    %edx, %edx               /* j = 0                          */
        testq   %r11, %r11
        je      .Lp1_tail
        .p2align 4
.Lp1_vec:                                /* 4 doubles per iteration        */
        movupd  (%r10,%rdx,8), %xmm2     /* A[i][j .. j+1]                 */
        movupd  (%r14,%rdx,8), %xmm3     /* x[j .. j+1]                    */
        mulpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm0
        movupd  16(%r10,%rdx,8), %xmm4   /* A[i][j+2 .. j+3]               */
        movupd  16(%r14,%rdx,8), %xmm5   /* x[j+2 .. j+3]                  */
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm1
        addq    $4, %rdx
        cmpq    %r11, %rdx
        jb      .Lp1_vec
        addpd   %xmm1, %xmm0             /* merge the two accumulators     */
.Lp1_tail:                               /* scalar tail: j in [n4, n)      */
        cmpq    %rbx, %rdx
        jae     .Lp1_store
.Lp1_tl:
        movsd   (%r10,%rdx,8), %xmm2     /* A[i][j]                        */
        mulsd   (%r14,%rdx,8), %xmm2     /* * x[j]                         */
        addsd   %xmm2, %xmm0
        incq    %rdx
        cmpq    %rbx, %rdx
        jb      .Lp1_tl
.Lp1_store:                              /* reduce xmm0 = [s_lo, s_hi]     */
        movapd  %xmm0, %xmm1             /* copy partial sums              */
        shufpd  $1, %xmm1, %xmm1         /* swapped copy: [s_hi, s_lo]     */
        addpd   %xmm1, %xmm0             /* both lanes = s_lo + s_hi       */
        movsd   %xmm0, (%r9,%rcx,8)      /* tmp[i]                         */
        leaq    (%r10,%rbx,8), %r10      /* advance to next row of A       */
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lp1_row

/* ---------------- phase 2:  y = A^T tmp ----------------------------- */
.Lp2:
        xorpd   %xmm3, %xmm3             /* ymm/xmm3 = 0.0                 */
        xorl    %edx, %edx
        testq   %r11, %r11
        je      .Lp2_ztail
        .p2align 4
.Lp2_zvec:                               /* zero y, 4 doubles per iter     */
        movupd  %xmm3, (%r15,%rdx,8)
        movupd  %xmm3, 16(%r15,%rdx,8)
        addq    $4, %rdx
        cmpq    %r11, %rdx
        jb      .Lp2_zvec
.Lp2_ztail:
        cmpq    %rbx, %rdx
        jae     .Lp2_init
.Lp2_ztl:
        movsd   %xmm3, (%r15,%rdx,8)
        incq    %rdx
        cmpq    %rbx, %rdx
        jb      .Lp2_ztl

.Lp2_init:
        movq    %r13, %r10               /* row pointer back to &A[0][0]   */
        xorl    %ecx, %ecx               /* i = 0                          */
        testq   %r12, %r12
        je      .Ldone
.Lp2_row:
        movsd   (%r9,%rcx,8), %xmm3      /* xmm3 low = tmp[i]              */
        shufpd  $0, %xmm3, %xmm3         /* broadcast tmp[i] to both lanes */
        xorl    %edx, %edx               /* j = 0                          */
        testq   %r11, %r11
        je      .Lp2_tail
        .p2align 4
.Lp2_vec:                                /* y[j..j+3] += tmp[i]*A[i][j..j+3] */
        movupd  (%r10,%rdx,8), %xmm2     /* A[i][j .. j+1]                 */
        mulpd   %xmm3, %xmm2             /* * tmp[i]                       */
        addpd   (%r15,%rdx,8), %xmm2     /* + y[j .. j+1]                  */
        movupd  %xmm2, (%r15,%rdx,8)
        movupd  16(%r10,%rdx,8), %xmm4   /* A[i][j+2 .. j+3]               */
        mulpd   %xmm3, %xmm4
        addpd   16(%r15,%rdx,8), %xmm4   /* + y[j+2 .. j+3]                */
        movupd  %xmm4, 16(%r15,%rdx,8)
        addq    $4, %rdx
        cmpq    %r11, %rdx
        jb      .Lp2_vec
.Lp2_tail:                               /* scalar tail: j in [n4, n)      */
        cmpq    %rbx, %rdx
        jae     .Lp2_next
.Lp2_tl:
        movsd   (%r10,%rdx,8), %xmm2     /* A[i][j]                        */
        mulsd   %xmm3, %xmm2             /* * tmp[i] (low lane of %xmm3)   */
        addsd   (%r15,%rdx,8), %xmm2     /* + y[j]                         */
        movsd   %xmm2, (%r15,%rdx,8)
        incq    %rdx
        cmpq    %rbx, %rdx
        jb      .Lp2_tl
.Lp2_next:
        leaq    (%r10,%rbx,8), %r10      /* advance to next row of A       */
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lp2_row

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
