/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * Alternating in-place 2-D Jacobi stencil on row-major n x n matrices:
 *
 *   for t < tsteps:
 *     B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])   (1 <= i,j <= n-2)
 *     A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])   (1 <= i,j <= n-2)
 *
 * Only interior points are written; the borders of A and B are untouched.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX / AVX2 (256-bit packed doubles, 4 elements per vector);
 * no AVX-512, no external calls.
 *
 * Register usage (inside the sweeps):
 *   r12 = remaining tsteps          r13 = n
 *   r14 = A base                    r15 = B base
 *    r8 = 8*n   (row stride in bytes)
 *   rcx = 8*(n-5)  = last byte offset at which a full 4-wide vector starts
 *   rdi = 8*(n-2)  = last byte offset of a writable element
 *   r10 = base of source row i      r11 = base of dest row i
 *    rdx= base of source row i-1     r9 = base of source row i+1
 *   rax = 8*j   (column byte offset)  rsi = row index i
 *   ymm5 = 0.2 broadcast, ymm0/xmm0 = accumulator
 */

        .text

        /* ------------------------------------------------------------
         * One half-step: every interior cell of \dst is recomputed from
         * the current contents of \src.  Constants rcx/rdi/r8 must be
         * set up beforehand.  Argument order of the additions is kept
         * identical to the C code so results are bit-for-bit identical.
         * ------------------------------------------------------------ */
        .macro  JACOBI_SWEEP  src, dst
        movq    \src, %r10
        addq    %r8,  %r10              /* src row i=1                */
        movq    \dst, %r11
        addq    %r8,  %r11              /* dst row i=1                */
        movq    $1,   %rsi              /* i = 1                      */

2:      movq    %r10, %rdx
        subq    %r8,  %rdx              /* row i-1                    */
        movq    %r10, %r9
        addq    %r8,  %r9               /* row i+1                    */

        movq    $8,   %rax              /* j = 1  (as byte offset)    */

        /* ---- 4 columns at a time --------------------------------- */
        .p2align 4
3:      cmpq    %rcx, %rax
        jg      5f                      /* no full vector left        */

        vmovupd (%r10,%rax),     %ymm0          /* + A[i][j]        */
        vaddpd  -8(%r10,%rax),   %ymm0, %ymm0   /* + A[i][j-1]      */
        vaddpd   8(%r10,%rax),   %ymm0, %ymm0   /* + A[i][j+1]      */
        vaddpd  (%r9,%rax),      %ymm0, %ymm0   /* + A[i+1][j]      */
        vaddpd  (%rdx,%rax),     %ymm0, %ymm0   /* + A[i-1][j]      */
        vmulpd  %ymm5, %ymm0, %ymm0             /* * 0.2            */
        vmovupd %ymm0, (%r11,%rax)
        addq    $32, %rax
        jmp     3b

        /* ---- scalar tail (0..3 columns) -------------------------- */
5:      cmpq    %rdi, %rax
        jg      7f

        vmovsd  (%r10,%rax),     %xmm0
        vaddsd  -8(%r10,%rax),   %xmm0, %xmm0
        vaddsd   8(%r10,%rax),   %xmm0, %xmm0
        vaddsd  (%r9,%rax),      %xmm0, %xmm0
        vaddsd  (%rdx,%rax),     %xmm0, %xmm0
        vmulsd  .LC0(%rip),      %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rax)
        addq    $8, %rax
        jmp     5b

        /* ---- next row -------------------------------------------- */
7:      addq    %r8,  %r10
        addq    %r8,  %r11
        addq    $1,   %rsi
        leaq    -1(%r13), %rdx          /* n-1                        */
        cmpq    %rdx, %rsi
        jl      2b                      /* while i <= n-2             */
        .endm


        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* tsteps                     */
        movq    %rsi, %r13              /* n                          */
        movq    %rdx, %r14              /* A                          */
        movq    %rcx, %r15              /* B                          */

        testq   %r12, %r12
        jz      .Ldone

        vbroadcastsd .LC0(%rip), %ymm5  /* 4 doubles of 0.2           */

        movq    %r13, %r8
        shlq    $3,  %r8                /* row stride = 8*n           */
        leaq    -40(%r8), %rcx          /* 8*(n-5) : vector bound     */
        leaq    -16(%r8), %rdi          /* 8*(n-2) : scalar bound     */

        .p2align 4
.Ltloop:
        JACOBI_SWEEP    %r14, %r15      /* B from A                   */
        JACOBI_SWEEP    %r15, %r14      /* A from B                   */
        decq    %r12
        jnz     .Ltloop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   jacobi2d, .-jacobi2d


        .section        .rodata
        .align  8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
