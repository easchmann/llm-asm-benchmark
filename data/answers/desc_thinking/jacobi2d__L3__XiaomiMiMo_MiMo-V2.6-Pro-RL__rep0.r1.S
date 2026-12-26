/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   A and B are n x n row-major matrices: element (i,j) is base[i*n + j].
 *   Both are read and written; only the interior (1 <= i,j <= n-2) is
 *   updated, the border rows/columns are never touched.
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i <= n-2; i++)
 *           for (j = 1; j <= n-2; j++)
 *               B[i*n+j] = 0.2 * ( A[i*n+j] + A[i*n+j-1] + A[i*n+j+1]
 *                                + A[(i-1)*n+j] + A[(i+1)*n+j] );
 *       ... the same from B back into A ...
 *   }
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 * Callee-saved registers used and preserved: rbx, rbp, r12..r15
 *
 * NOTE ON THE PREVIOUS VERSION: the row pointers were set up at column 0
 * of each row instead of column 1, so every row was computed one column
 * too far to the left (border column 0 was written and the last interior
 * column was never computed).  All interior pointers here start at
 * column 1 and the row bump is 8*n - 8*(n-2) = 16 bytes.
 *
 * Inner loop: 4 doubles at a time with AVX; scalar tail for the remaining
 * 0..3 columns.  The summands are added in the same order as the C
 * expression above, so results are bit-identical to a naive scalar
 * reference (addition of each pair is exact-commutative and the grouping
 * is the same).
 */

        .section        .rodata, "a", @progbits
        .p2align 3
.LC0:                                   /* 0.2 rounded to double */
        .double 0.2

        .text

/*
 * PHASE src, dst   --  dst[interior] = 0.2 * stencil(src)
 *
 *   %r14 = n, %r15 = 8*n (row stride in bytes)
 *   %ymm7 = {0.2,0.2,0.2,0.2}, %xmm6 = 0.2
 *
 * Scratch: rax, rcx, rdx, rsi, rdi, r8..r11, rbp
 * r8  = src row i-1 (col 1), r9 = src row i (col 1),
 * r10 = src row i+1 (col 1), r11 = dst row i (col 1)
 */
        .macro  PHASE src, dst

        leaq    -2(%r14), %rax          /* rows = n-2                */
        testq   %rax, %rax
        jle     .Lph_end\@
        movq    %rax, %rbp              /* row counter               */

        leaq    -2(%r14), %rcx          /* cols = n-2                */
        movq    %rcx, %rdx
        andq    $3, %rdx                /* scalar tail count         */
        shrq    $2, %rcx                /* vector chunk count        */

        leaq    8(\src), %r8            /* src row i-1, column 1     */
        leaq    8(\src, %r15), %r9      /* src row i,   column 1     */
        leaq    8(\src, %r15, 2), %r10  /* src row i+1, column 1     */
        leaq    8(\dst, %r15), %r11     /* dst row i,   column 1     */

.Lrow\@:
        movq    %rcx, %rsi
        testq   %rsi, %rsi
        jle     .Ltail\@

        .p2align 4
.Lvec\@:
        vmovupd (%r9), %ymm0            /* cur   j .. j+3            */
        vaddpd  -8(%r9), %ymm0, %ymm0   /* + left  j-1 .. j+2        */
        vaddpd  8(%r9), %ymm0, %ymm0    /* + right j+1 .. j+4        */
        vaddpd  (%r8), %ymm0, %ymm0     /* + up                      */
        vaddpd  (%r10), %ymm0, %ymm0    /* + down                    */
        vmulpd  %ymm7, %ymm0, %ymm0     /* * 0.2                     */
        vmovupd %ymm0, (%r11)

        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        decq    %rsi
        jnz     .Lvec\@

.Ltail\@:
        movq    %rdx, %rsi
        testq   %rsi, %rsi
        jz      .Lrow_next\@

        .p2align 4
.Lsca\@:
        vmovsd  (%r9), %xmm0
        vaddsd  -8(%r9), %xmm0, %xmm0
        vaddsd  8(%r9), %xmm0, %xmm0
        vaddsd  (%r8), %xmm0, %xmm0
        vaddsd  (%r10), %xmm0, %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)

        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        decq    %rsi
        jnz     .Lsca\@

.Lrow_next\@:
        /* loops advanced 8*(n-2) bytes; next row's first interior element
           is one full row (8*n) away  ->  add 8*n - 8*(n-2) = 16 bytes */
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        decq    %rbp
        jnz     .Lrow\@

.Lph_end\@:
        .endm

        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = tsteps              */
        movq    %rsi, %r14              /* r14 = n                   */
        movq    %rdx, %r12              /* r12 = A                   */
        movq    %rcx, %r13              /* r13 = B                   */
        leaq    (,%rsi,8), %r15         /* r15 = 8*n (row stride)    */

        testq   %rbx, %rbx
        jle     .Ldone

        vmovsd          .LC0(%rip), %xmm6
        vbroadcastsd    .LC0(%rip), %ymm7

.Ltstep:
        PHASE   %r12, %r13              /* B[interior] := stencil(A) */
        PHASE   %r13, %r12              /* A[interior] := stencil(B) */
        decq    %rbx
        jnz     .Ltstep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section        .note.GNU-stack, "", @progbits
