/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *  x1[i] += sum_j A[i][j] * y_1[j]        (row sweep, A is row-major)
 *  x2[i] += sum_j A[j][i] * y_2[j]        (column sweep)
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T syntax), SSE2/AVX/AVX2.
 *
 * Registers:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Algorithm
 *   phase 1:  for every row, a 4-wide AVX dot product of A's row with y_1,
 *             8 doubles per iteration with two accumulators, scalar tail,
 *             horizontal reduction, then x1[i] += s.
 *   phase 2:  walk the matrix in blocks of 4 consecutive columns.  For a
 *             block we stream over the rows and accumulate the 4 column sums
 *             in one ymm register (row j contributes 4 contiguous elements
 *             multiplied by the broadcast of y_2[j]); afterwards the 4 sums
 *             are added to x2.  Remaining 1..3 columns are handled by a
 *             scalar two-accumulator loop.  Every element of A is read
 *             exactly once in each phase.
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          /* n                    */
        movq    %rdx, %r14          /* x2                   */
        movq    %r8,  %r15          /* y_2                  */
        movq    %r9,  %rbx          /* A                    */
        movq    %r12, %r13
        shlq    $3,   %r13          /* row stride = n*8     */

/* ------------------------------------------------------------------ *
 *  x1[i] += sum_j A[i][j] * y_1[j]
 * ------------------------------------------------------------------ */
        testq   %r12, %r12
        je      .Lx2_begin

        movq    %r12, %rdx          /* rows remaining           */
        movq    %rbx, %r9           /* &A[i][0]                 */
        movq    %rsi, %r8           /* &x1[i]                   */

        .p2align 4,,15
.Lx1_row:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %r9,  %r10          /* &A[i][j]                 */
        movq    %rcx, %r11          /* &y_1[j]                  */
        movq    %r12, %rdi          /* j elements remaining     */

        cmpq    $8, %rdi
        jb      .Lx1_vec4

        .p2align 4,,15
.Lx1_vec8:
        vmovupd (%r10),      %ymm2
        vmovupd 32(%r10),    %ymm3
        vmovupd (%r11),      %ymm4
        vmovupd 32(%r11),    %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lx1_vec8

.Lx1_vec4:
        cmpq    $4, %rdi
        jb      .Lx1_tail
        vmovupd (%r10), %ymm2
        vmovupd (%r11), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rdi

.Lx1_tail:
        vaddpd  %ymm1, %ymm0, %ymm0
        vxorpd  %xmm3, %xmm3, %xmm3
        testq   %rdi, %rdi
        jz      .Lx1_reduce

.Lx1_tail_loop:
        vmovsd  (%r10),       %xmm2
        vmulsd  (%r11), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdi
        jnz     .Lx1_tail_loop

.Lx1_reduce:
        vextractf128 $1, %ymm0, %xmm1       /* sum hi/lo halves       */
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1          /* swap lanes             */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0         /* + scalar tail          */
        vaddsd  (%r8), %xmm0, %xmm0         /* + x1[i]                */
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    %r13, %r9
        decq    %rdx
        jnz     .Lx1_row

/* ------------------------------------------------------------------ *
 *  x2[i] += sum_j A[j][i] * y_2[j]
 * ------------------------------------------------------------------ */
.Lx2_begin:
        movq    %rbx, %rcx          /* &A[0][col]               */
        movq    %r14, %r8           /* &x2[col]                 */
        movq    %r12, %rdx          /* columns remaining        */

        .p2align 4,,15
.Lx2_col4:
        cmpq    $4, %rdx
        jb      .Lx2_col1

        vxorpd  %ymm0, %ymm0, %ymm0    /* partial sums col..col+3 */
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rcx, %r9              /* &A[j][col]              */
        movq    %r15, %r10             /* &y_2[j]                 */
        movq    %r12, %r11             /* rows remaining          */
        cmpq    $2, %r11
        jb      .Lx2_col4_row1

        .p2align 4,,15
.Lx2_col4_row2:
        vmovupd (%r9),          %ymm2  /* A[j][col..col+3]        */
        vmovupd (%r9,%r13,1),   %ymm3  /* A[j+1][col..col+3]      */
        vbroadcastsd (%r10),    %ymm4  /* y_2[j]                  */
        vbroadcastsd 8(%r10),   %ymm5  /* y_2[j+1]                */
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        leaq    (%r9,%r13,2), %r9
        addq    $16, %r10
        subq    $2, %r11
        cmpq    $2, %r11
        jae     .Lx2_col4_row2

.Lx2_col4_row1:
        testq   %r11, %r11
        jz      .Lx2_col4_store
        vmovupd (%r9), %ymm2
        vbroadcastsd (%r10), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

.Lx2_col4_store:
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r8), %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %rcx
        addq    $32, %r8
        subq    $4, %rdx
        jmp     .Lx2_col4

.Lx2_col1:
        testq   %rdx, %rdx
        jz      .Ldone

        .p2align 4,,15
.Lx2_col1_loop:
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        movq    %rcx, %r9
        movq    %r15, %r10
        movq    %r12, %r11
        cmpq    $2, %r11
        jb      .Lx2_col1_row1

        .p2align 4,,15
.Lx2_col1_row2:
        vmovsd  (%r9),          %xmm2
        vmovsd  (%r9,%r13,1),   %xmm3
        vmulsd  (%r10),   %xmm2, %xmm2
        vmulsd  8(%r10),  %xmm3, %xmm3
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm1, %xmm1
        leaq    (%r9,%r13,2), %r9
        addq    $16, %r10
        subq    $2, %r11
        cmpq    $2, %r11
        jae     .Lx2_col1_row2

.Lx2_col1_row1:
        testq   %r11, %r11
        jz      .Lx2_col1_store
        vmovsd  (%r9), %xmm2
        vmulsd  (%r10), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

.Lx2_col1_store:
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  (%r8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Lx2_col1_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
