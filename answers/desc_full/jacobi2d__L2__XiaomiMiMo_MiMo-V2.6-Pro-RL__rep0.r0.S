/*
 * jacobi2d.s
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  tsteps -> %rdi, n -> %rsi, A -> %rdx, B -> %rcx
 *
 * A and B are n x n double matrices in row-major order (element (i,j)
 * lives at base[i*n + j]).  Every time step performs two full sweeps over
 * the interior points 1 <= i,j <= n-2:
 *
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]);
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]);
 *
 * The border of both arrays is never written.
 *
 * Implementation:
 *  - 4 doubles per iteration with VEX-encoded AVX instructions
 *    (vmovupd, so no alignment of A or B is needed), plus a scalar
 *    loop for the 1..3 remaining columns of each row;
 *  - the five terms are summed in exactly the order of the C source,
 *    therefore the floating point results are bit identical to a
 *    straightforward C evaluation of the reference expression;
 *  - no external calls, no AVX-512.
 */

        .text

        /*
         * One 4-wide iteration.
         *   %r8  = &src[i][0]     %r9  = &dst[i][0]
         *   %r10 = &src[i-1][0]   %r11 = &src[i+1][0]
         *   %rdx = byte offset in the row (multiple of 32)
         *   %ymm5 = 0.2 broadcast to four doubles
         * Columns covered: j .. j+3 with j = rdx/8 + 1.
         */
        .macro  VECSTEP
        vmovupd  8(%r8,%rdx), %ymm0        /* src[i][j .. j+3]        */
        vaddpd   (%r8,%rdx), %ymm0, %ymm0  /* + src[i][j-1 .. j+2]    */
        vaddpd   16(%r8,%rdx), %ymm0, %ymm0/* + src[i][j+1 .. j+4]    */
        vaddpd   8(%r11,%rdx), %ymm0, %ymm0/* + src[i+1][j .. j+3]    */
        vaddpd   8(%r10,%rdx), %ymm0, %ymm0/* + src[i-1][j .. j+3]    */
        vmulpd   %ymm5, %ymm0, %ymm0
        vmovupd  %ymm0, 8(%r9,%rdx)        /* dst[i][j .. j+3]        */
        addq     $32, %rdx
        .endm

        /*
         * One scalar iteration for the tail columns.
         * Same register roles, %rdx is the byte offset of the element.
         */
        .macro  SCALSTEP
        vmovsd   (%r8,%rdx), %xmm0
        vaddsd   -8(%r8,%rdx), %xmm0, %xmm0
        vaddsd   8(%r8,%rdx), %xmm0, %xmm0
        vaddsd   (%r11,%rdx), %xmm0, %xmm0
        vaddsd   (%r10,%rdx), %xmm0, %xmm0
        vmulsd   %xmm5, %xmm0, %xmm0
        vmovsd   %xmm0, (%r9,%rdx)
        addq     $8, %rdx
        .endm

        /*
         * One complete sweep: dst[i][j] = f(src(i,j)) for 1 <= i,j <= n-2.
         * Uses %rax,%rcx,%rdx,%rsi,%r8-%r11; keeps %rbx,%r12-%r15.
         */
        .macro  SWEEP   src, dst
        movq     $1, %rax
.Lr\@:
        cmpq     %rbx, %rax
        jge      .Lre\@

        leaq     (\src, %rax, 8), %r8       /* &src[i][0]   */
        leaq     (\dst, %rax, 8), %r9       /* &dst[i][0]   */
        leaq     (%r8,%r15), %r11           /* &src[i+1][0] */
        movq     %r8, %r10
        subq     %r15, %r10                 /* &src[i-1][0] */

        movq     %rbx, %rcx
        subq     $2, %rcx
        shrq     $2, %rcx                   /* number of 4-wide chunks */
        xorq     %rdx, %rdx
        leaq     -16(%r15), %rsi            /* byte offset of column n-2 */

        cmpq     $2, %rcx
        jl       .Lv1\@
.Lv2\@:
        VECSTEP
        VECSTEP
        subq     $2, %rcx
        cmpq     $2, %rcx
        jge      .Lv2\@
.Lv1\@:
        testq    %rcx, %rcx
        jz       .Lts\@
        VECSTEP
.Lts\@:
        addq     $8, %rdx
        cmpq     %rsi, %rdx
        jg       .Ln\@
.Lsc\@:
        SCALSTEP
        cmpq     %rsi, %rdx
        jle      .Lsc\@
.Ln\@:
        incq     %rax
        jmp      .Lr\@
.Lre\@:
        .endm


        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14                 /* tsteps              */
        movq    %rsi, %rbx                 /* n                   */
        movq    %rdx, %r12                 /* A                   */
        movq    %rcx, %r13                 /* B                   */

        cmpq    $3, %rbx
        jl      .Lexit
        testq   %r14, %r14
        jle     .Lexit

        leaq    (,%rbx,8), %r15            /* row stride in bytes */
        vbroadcastsd .Lc02(%rip), %ymm5    /* 0.2, 0.2, 0.2, 0.2  */

        .p2align 4
.Ltstep:
        SWEEP   %r12, %r13                 /* B = f(A) */
        SWEEP   %r13, %r12                 /* A = f(B) */
        decq    %r14
        jnz     .Ltstep

.Lexit:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.Lc02:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
