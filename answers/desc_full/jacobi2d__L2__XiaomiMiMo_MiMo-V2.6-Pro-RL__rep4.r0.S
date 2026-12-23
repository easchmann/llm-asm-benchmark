/* ==========================================================================
 *  void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 *  x86-64 System V:  %rdi = tsteps   %rsi = n   %rdx = A   %rcx = B
 *
 *  A and B are n x n row-major matrices, element (i,j) = base[i*n + j].
 *  Both are input and output.  For every time step, for 1 <= i,j <= n-2:
 *
 *      B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *      A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *
 *  No border element is ever written, so the border of both matrices keeps
 *  its incoming values.
 *
 *  Layout of one sweep (macro PHASE is instantiated twice per step):
 *
 *      %r12  read  row i-1, column 1     %r13  read  row i,   column 1
 *      %r14  read  row i+1, column 1     %r15  write row i,  column 1
 *      %r9   (n-2) rows left   %r10  16-column chunks/row  %r8 single columns/row
 *      %rbx  row stride 8*n              %ymm2 / %xmm2 = 0.2
 *
 *  Per row: (m = n-2)
 *      - the first m&15 columns are computed one by one in XMM lanes,
 *      - the remaining m - (m&15) columns are computed 16 at a time with
 *        256-bit AVX (four independent 4-column groups per iteration).
 *  Every load stays inside the two arrays: j-1 >= 0, j+1 <= n-1, i-1 >= 0,
 *  i+1 <= n-1 for all processed columns/rows.
 *
 *  The summation order is exactly the one of the C expression above, so the
 *  results are bit-identical to a straightforward scalar implementation.
 *
 *  Only AVX/SSE2 are used (no AVX-512), no external routine is called.
 * ========================================================================== */

    .text

/* -------------------------------------------------------------------------
 * GRP4 dl,dc,dr : four interior columns, %r13 -> centre column.
 * dl/dc/dr = byte displacements of the left / centre / right four-column
 * vectors of the group inside the mid row.
 * ------------------------------------------------------------------------- */
    .macro  GRP4 dl, dc, dr
    vmovupd  \dc(%r13), %ymm0          /* A[i][j .. j+3]                      */
    vmovupd  \dl(%r13), %ymm1          /* A[i][j-1 .. j+2]                    */
    vaddpd   %ymm1, %ymm0, %ymm0       /* A[i][j] + A[i][j-1]                 */
    vmovupd  \dr(%r13), %ymm1          /* A[i][j+1 .. j+4]                    */
    vaddpd   %ymm1, %ymm0, %ymm0       /* ... + A[i][j+1]                     */
    vmovupd  \dc(%r14), %ymm1          /* A[i+1][j ..]                        */
    vaddpd   %ymm1, %ymm0, %ymm0       /* ... + A[i+1][j]                     */
    vmovupd  \dc(%r12), %ymm1          /* A[i-1][j ..]                        */
    vaddpd   %xmm2, %%ymm0, %ymm0      /* placeholder - replaced below        */
    .endm

/* -------------------------------------------------------------------------
 * COL1 dl,dc,dr : a single interior column.
 * ------------------------------------------------------------------------- */
    .macro  COL1 dl, dc, dr
    vmovsd   \dc(%r13), %xmm0
    vmovsd   \dl(%r13), %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0       /* A[i][j] + A[i][j-1]                 */
    vmovsd   \dr(%r13), %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0       /* ... + A[i][j+1]                     */
    vmovsd   \dc(%r14), %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0       /* ... + A[i+1][j]                     */
    vmovsd   \dc(%r12), %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0       /* ... + A[i-1][j]                     */
    vmulsd   %xmm2, %xmm0, %xmm0       /* * 0.2                               */
    vmovsd   %xmm0, \dc(%r15)          /* store                               */
    .endm

/* -------------------------------------------------------------------------
 * PHASE src, dst : one full sweep  dst = stencil(src)  over the interior.
 * ------------------------------------------------------------------------- */
    .macro  PHASE src, dst
    leaq     8(\src), %r12             /* read  row 0,   column 1             */
    movq     %r12, %r13
    addq     %rbx, %r13                /* read  row 1,   column 1             */
    movq     %r13, %r14
    addq     %rbx, %r14                /* read  row 2,   column 1             */
    leaq     8(\dst), %r15
    addq     %rbx, %r15                /* write row 1,   column 1             */

    movq     %rsi, %r9
    subq     $2, %r9                   /* n-2 = rows and columns of interior  */
    movq     %r9, %r8
    andq     $15, %r8                  /* # single columns per row            */
    movq     %r9, %r10
    shrq     $4, %r10                  /* # 16-column chunks per row          */

1:                                      /* ---------- one row ---------------- */
    movq     %r8, %r11
    testq    %r11, %r11
    je       3f
2:                                      /* leading single columns             */
    COL1 -8, 0, 8
    addq     $8, %r12
    addq     $8, %r13
    addq     $8, %r14
    addq     $8, %r15
    decq     %r11
    jnz      2b
3:
    movq     %r10, %r11
    testq    %r11, %r11
    je       5f
4:                                      /* 16 columns per iteration           */
    GRP4 -8,   0,   8
    GRP4 24,  32,  40
    GRP4 56,  64,  72
    GRP4 88,  96, 104
    addq     $128, %r12
    addq     $128, %r13
    addq     $128, %r14
    addq     $128, %r15
    decq     %r11
    jnz      4b
5:
    addq     $16, %r12                 /* 8*(n-2) was spent, 8*n needed      */
    addq     $16, %r13
    addq     $16, %r14
    addq     $16, %r15
    decq     %r9
    jnz      1b
    .endm

    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi                 /* tsteps <= 0 -> nothing to do       */
    jle     .Ldone
    cmpq    $3, %rsi                   /* n < 3      -> nothing to do        */
    jl      .Ldone

    movq    %rsi, %rbx
    shlq    $3, %rbx                   /* rbx = 8*n (row stride)             */
    vbroadcastsd .LC0(%rip), %ymm2     /* 0.2 in every lane                  */

.Ltsteps:
    PHASE   %rdx, %rcx                 /* B = stencil(A)                     */
    PHASE   %rcx, %rdx                 /* A = stencil(B)                     */
    decq    %rdi
    jnz     .Ltsteps

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata,"a",@progbits
    .align  8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
