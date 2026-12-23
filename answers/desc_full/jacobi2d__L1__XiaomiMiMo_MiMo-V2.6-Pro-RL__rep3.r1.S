/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU assembler, AT&T syntax, x86-64 System V AMD64 ABI.
 * A and B are n x n matrices stored row-major (row stride = 8n bytes).
 *
 * Per time step (1 <= i,j <= n-2):
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * Border rows/columns are never written and always read from the given arrays.
 *
 * Fix relative to the previous version: the column offset now starts at 8
 * (the first *interior* column, j = 1) instead of 0, so that
 *   * the left neighbour load (-8(%r9,%rsi)) is column j-1 of the same row,
 *   * the store goes to column j (not to the border column 0),
 *   * every interior element uses the correct centre/left/right/up/down.
 *
 * Register allocation inside the SWEEP macro:
 *   r8  = src row i-1, r9 = src row i, r10 = src row i+1, r11 = dst row i
 *   rcx = rows left, rdx = 4-wide vector chunks left, rdi = scalar tail left
 *   rsi = byte offset of the current element within the row (starts at 8)
 *
 * Vectorisation: 492 columns per iteration with 256-bit AVX loads
 * (unaligned), remaining ((n-2) & 3) columns handled scalar with SSE2-style
 * doubles.  All loads cover only columns 0..n-1 of the given rows, i.e. the
 * memory accesses stay inside the two matrices.
 */

        /* ---------------------------------------------------------------
         * SWEEP src, dst : one full sweep  src -> dst  over the interior
         * --------------------------------------------------------------- */
        .macro  SWEEP   src, dst
        movq    \src, %r8                /* row i-1 of src (i starts at 1)  */
        leaq    (\src,%r15), %r9         /* row i   of src                  */
        leaq    (\src,%r15,2), %r10      /* row i+1 of src                  */
        leaq    (\dst,%r15), %r11        /* row i   of dst                  */
        movq    %rbx, %rcx               /* rows left = n-2                 */

1:      /* -------- vector part: 4 interior columns per iteration ------- */
        movq    %rbx, %rdx
        shrq    $2, %rdx                 /* number of 4-wide chunks         */
        movl    $8, %esi                 /* byte offset of column 1         */
        testq   %rdx, %rdx
        je      3f

2:      vmovupd  (%r9,%rsi),%ymm0        /* src[i][j   ... j+3]             */
        vmovupd  -8(%r9,%rsi),%ymm1      /* src[i][j-1 ... j+2]             */
        vaddpd   %ymm1,%ymm0,%ymm0
        vmovupd  8(%r9,%rsi),%ymm1       /* src[i][j+1 ... j+4]             */
        vaddpd   %ymm1,%ymm0,%ymm0
        vmovupd  (%r10,%rsi),%ymm1       /* src[i+1][j ... j+3]             */
        vaddpd   %ymm1,%ymm0,%ymm0
        vmovupd  (%r8,%rsi),%ymm1        /* src[i-1][j ... j+3]             */
        vaddpd   %ymm1,%ymm0,%ymm0
        vmulpd   %ymm5,%ymm0,%ymm0       /* * 0.2                           */
        vmovupd  %ymm0,(%r11,%rsi)       /* dst[i][j ... j+3]               */
        addq    $32, %rsi
        decq    %rdx
        jne     2b

3:      /* -------- scalar tail: (n-2) & 3 interior columns -------------- */
        movq    %rbx, %rdi
        andq    $3, %rdi
        je      5f

4:      vmovsd   (%r9,%rsi),%xmm0         /* src[i][j]                       */
        vmovsd   -8(%r9,%rsi),%xmm1       /* src[i][j-1]                     */
        vaddsd   %xmm1,%xmm0,%xmm0
        vmovsd   8(%r9,%rsi),%xmm1        /* src[i][j+1]                     */
        vaddsd   %xmm1,%xmm0,%xmm0
        vmovsd   (%r10,%rsi),%xmm1        /* src[i+1][j]                     */
        vaddsd   %xmm1,%xmm0,%xmm0
        vmovsd   (%r8,%rsi),%xmm1         /* src[i-1][j]                     */
        vaddsd   %xmm1,%xmm0,%xmm0
        vmulsd   %xmm5,%xmm0,%xmm0        /* * 0.2                           */
        vmovsd   %xmm0,(%r11,%rsi)        /* dst[i][j]                       */
        addq    $8, %rsi
        decq    %rdi
        jne     4b

5:      /* -------- advance to the next row ----------------------------- */
        addq    %r15, %r8
        addq    %r15, %r9
        addq    %r15, %r10
        addq    %r15, %r11
        decq    %rcx
        jne     1b
        .endm

        /* ---------------------------------------------------------------
         * jacobi2d
         * --------------------------------------------------------------- */
        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d,@function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vmovupd .LC0(%rip),%ymm5         /* {0.2, 0.2, 0.2, 0.2}            */

        movq    %rdi,%r14                /* tsteps                          */
        movq    %rsi,%rbx                /* n                               */
        leaq    -2(%rbx),%rbx            /* n-2 interior rows/columns       */
        shlq    $3,%rsi                  /* 8n = row stride in bytes        */
        movq    %rsi,%r15
        movq    %rdx,%r12                /* A                               */
        movq    %rcx,%r13                /* B                               */

        testq   %r14,%r14
        je      8f

7:      SWEEP   %r12,%r13                /* B <- f(A)                       */
        SWEEP   %r13,%r12                /* A <- f(B)                       */
        decq    %r14
        jne     7b

8:      vzeroupper                       /* avoid AVX/SSE transition costs   */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d,.-jacobi2d

        /* ---------------------------------------------------------------
         * constants
         * --------------------------------------------------------------- */
        .section .rodata
        .p2align 5
.LC0:   .double 0.2
        .double 0.2
        .double 0.2
        .double 0.2

        .section .note.GNU-stack,"",@progbits
