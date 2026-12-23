# -----------------------------------------------------------------------------
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   for (i = 0; i < n; i++)
#     for (j = 0; j < n; j++) x1[i] += A[i*n + j] * y_1[j];
#   for (i = 0; i < n; i++)
#     for (j = 0; j < n; j++) x2[i] += A[j*n + i] * y_2[j];
#
# The accumulation follows the C program's exact order of operations:
# each product and each sum is an individually rounded IEEE-754 double
# operation, executed for ascending j (mulsd/addsd), so results are
# bit-exact with a straightforward C build.  Only SSE2 scalar-double
# instructions are used (SSE2/AVX/AVX2 permitted).  Leaf function: no calls.
#
# System V AMD64 args:   n=rdi  x1=rsi  x2=rdx  y_1=rcx  y_2=r8  A=r9
# A is row-major: element (i,j) = A[(i*n + j)*8] bytes from A.
# -----------------------------------------------------------------------------

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Move arguments into callee-saved registers. */
        movq    %rdi, %rbx          /* n   */
        movq    %rsi, %r12          /* x1  */
        movq    %rdx, %r13          /* x2  */
        movq    %rcx, %r14          /* y_1 */
        movq    %r8,  %r15          /* y_2 */
        movq    %r9,  %rbp          /* A   */

        movq    %rbx, %r9
        shlq    $3,   %r9           /* r9 = 8*n : row stride of A in bytes */

/* ===================== first loop ===================================== */
/* x1[i] += sum over j of A[i*n + j] * y_1[j]  (row of A, sequential y_1) */

        movq    %rbp, %r10          /* r10 = &A[i*n] : current row base    */
        xorl    %eax, %eax          /* i = 0                               */
.L1_outer:
        movsd   (%r12,%rax,8), %xmm0 /* acc = x1[i]                        */
        movq    %r14, %rdi          /* rdi walks y_1                       */
        movq    %r10, %rsi          /* rsi walks the row of A              */
        movq    %rbx, %rcx          /* j = n                               */
        cmpq    $4,   %rcx
        jb      .L1_tail
.L1_block:
        movsd   0(%rsi),  %xmm1
        mulsd   0(%rdi),  %xmm1     /* A[i][j]   * y_1[j]                  */
        addsd   %xmm1,    %xmm0
        movsd   8(%rsi),  %xmm1
        mulsd   8(%rdi),  %xmm1     /* A[i][j+1] * y_1[j+1]                */
        addsd   %xmm1,    %xmm0
        movsd   16(%rsi), %xmm1
        mulsd   16(%rdi), %xmm1     /* A[i][j+2] * y_1[j+2]                */
        addsd   %xmm1,    %xmm0
        movsd   24(%rsi), %xmm1
        mulsd   24(%rdi), %xmm1     /* A[i][j+3] * y_1[j+3]                */
        addsd   %xmm1,    %xmm0
        addq    $32,  %rsi
        addq    $32,  %rdi
        subq    $4,   %rcx
        cmpq    $4,   %rcx
        jae     .L1_block
.L1_tail:
        testq   %rcx, %rcx
        je      .L1_store
.L1_rest:
        movsd   (%rsi),   %xmm1
        mulsd   (%rdi),   %xmm1
        addsd   %xmm1,    %xmm0
        addq    $8,   %rsi
        addq    $8,   %rdi
        decq    %rcx
        jne     .L1_rest
.L1_store:
        movsd   %xmm0, (%r12,%rax,8) /* x1[i] = acc                        */
        addq    %r9,  %r10           /* next row of A                      */
        incq    %rax                 /* ++i                                */
        cmpq    %rbx, %rax
        jb      .L1_outer

/* ===================== second loop ==================================== */
/* x2[i] += sum over j of A[j*n + i] * y_2[j]                             */
/* Column access: element (j, i) lies at A + 8*i + j*(8*n) bytes,
   i.e. base pointer A + 8*i with stride r9 = 8*n bytes per step in j.   */

        xorl    %eax, %eax          /* i = 0                               */
.L2_outer:
        movsd   (%r13,%rax,8), %xmm0 /* acc = x2[i]                        */
        leaq    (%rbp,%rax,8), %rsi /* rsi walks down the column of A      */
        movq    %r15, %rdi          /* rdi walks y_2                       */
        movq    %rbx, %rcx          /* j = n                               */
        cmpq    $4,   %rcx
        jb      .L2_tail
.L2_block:
        leaq    (%rsi,%r9,2), %r8   /* &A[(j+2)*n + i]                     */
        leaq    (%r8,%r9,1),  %r11  /* &A[(j+3)*n + i]                     */
        movsd   0(%rsi),      %xmm1
        mulsd   0(%rdi),      %xmm1 /* A[j][i]     * y_2[j]                */
        addsd   %xmm1, %xmm0
        movsd   (%rsi,%r9,1), %xmm1 /* &A[(j+1)*n + i]                     */
        mulsd   8(%rdi),      %xmm1 /* A[j+1][i]   * y_2[j+1]              */
        addsd   %xmm1, %xmm0
        movsd   0(%r8),       %xmm1 /* A[j+2][i]                           */
        mulsd   16(%rdi),     %xmm1
        addsd   %xmm1, %xmm0
        movsd   0(%r11),      %xmm1 /* A[j+3][i]                           */
        mulsd   24(%rdi),     %xmm1
        addsd   %xmm1, %xmm0
        leaq    (%rsi,%r9,4), %rsi  /* advance 4 rows down the column      */
        addq    $32,  %rdi
        subq    $4,   %rcx
        cmpq    $4,   %rcx
        jae     .L2_block
.L2_tail:
        testq   %rcx, %rcx
        je      .L2_store
.L2_rest:
        movsd   (%rsi),   %xmm1
        mulsd   (%rdi),   %xmm1
        addsd   %xmm1,    %xmm0
        addq    %r9,  %rsi
        addq    $8,   %rdi
        decq    %rcx
        jne     .L2_rest
.L2_store:
        movsd   %xmm0, (%r13,%rax,8) /* x2[i] = acc                        */
        incq    %rax                 /* ++i                                */
        cmpq    %rbx, %rax
        jb      .L2_outer

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
