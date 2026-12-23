/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:
 *      %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Matrices are stored row-major: element (i,j) lives at index i*n+j.
 * Each time step performs two sweeps:
 *      A -> B , then B -> A
 * only over the interior  1 <= i,j <= n-2 .
 *
 * Registers used (all of them are either caller-saved, or saved in the
 * prologue):
 *      %rdi : time-step counter
 *      %rsi : n
 *      %rdx : base address of A
 *      %rcx : base address of B
 *      %rbx : n-2        (rows/columns of the interior, constant)
 *      %r8  : source row i       %r10 : source row i-1
 *      %r11 : source row i+1     %r9  : destination row i
 *      %r12 : rows left          %r13 : 4-wide blocks left
 *      %r14 : scalar columns left    %r15 : byte offset inside the row
 *      %ymm15: 0.2 broadcast (vector)   %xmm14: 0.2 (scalar)
 */

        .section        .rodata
        .align          32
.Lk02:
        .double         0.2
        .double         0.2
        .double         0.2
        .double         0.2

        .text
        .globl          jacobi2d
        .type           jacobi2d, @function


/* --------------------------------------------------------------------- *
 *  SWEEP SW_SRC, SW_DST
 *    dst[i*n + j] = 0.2 * (src[i*n + j] + src[i*n + j - 1]
 *                        + src[i*n + j + 1] + src[(i+1)*n + j]
 *                        + src[(i-1)*n + j])
 *   for 1 <= i, j <= n-2.
 *
 *   In:  SW_SRC / SW_DST = base addresses (already in registers),
 *        %rsi = n, %rbx = n-2.
 *   Out: nothing (all interior elements of dst updated).
 * --------------------------------------------------------------------- */
        .macro          SWEEP SW_SRC, SW_DST

        /* row pointers for the first interior row i = 1            */
        movq            \SW_SRC, %r10                   /* row i-1 = 0 */
        leaq            (\SW_SRC,%rsi,8), %r8           /* row i   = 1 */
        leaq            (%r8,%rsi,8), %r11              /* row i+1 = 2 */
        leaq            (\SW_DST,%rsi,8), %r9           /* dst row 1   */
        movq            %rbx, %r12                      /* n-2 rows    */

        .p2align        4
1:      /* ---------------- one interior row ---------------- */
        movq            %rbx, %r13
        shrq            $2, %r13                        /* # of 4-column blocks */
        movq            $8, %r15                        /* offset of column 1   */
        testq           %r13, %r13
        je              3f

2:      /* ---- 4 columns per pass (AVX2) ---- */
        vmovupd         0(%r8,%r15), %ymm0              /* t0 : src[i][j..j+3]     */
        vmovupd         -8(%r8,%r15), %ymm1             /* t1 : src[i][j-1..j+2]   */
        vaddpd          %ymm1, %ymm0, %ymm0
        vmovupd         8(%r8,%r15), %ymm2              /* t2 : src[i][j+1..j+4]   */
        vaddpd          %ymm2, %ymm0, %ymm0
        vmovupd         0(%r11,%r15), %ymm3             /* t3 : row i+1            */
        vaddpd          %ymm3, %ymm0, %ymm0
        vmovupd         0(%r10,%r15), %ymm4             /* t4 : row i-1            */
        vaddpd          %ymm4, %ymm0, %ymm0
        vmulpd          %ymm15, %ymm0, %ymm0            /* * 0.2                   */
        vmovupd         %ymm0, 0(%r9,%r15)
        addq            $32, %r15
        decq            %r13
        jnz             2b

3:      /* ---- (n-2) & 3 leftover columns ---- */
        movq            %rbx, %r14
        andq            $3, %r14
        je              4f
5:      vmovsd          0(%r8,%r15), %xmm0              /* t0 */
        vaddsd          -8(%r8,%r15), %xmm0, %xmm0      /* + t1 */
        vaddsd          8(%r8,%r15), %xmm0, %xmm0       /* + t2 */
        vaddsd          0(%r11,%r15), %xmm0, %xmm0      /* + t3 (row i+1) */
        vaddsd          0(%r10,%r15), %xmm0, %xmm0      /* + t4 (row i-1) */
        vmulsd          %xmm14, %xmm0, %xmm0            /* * 0.2 */
        vmovsd          %xmm0, 0(%r9,%r15)
        addq            $8, %r15
        decq            %r14
        jnz             5b

4:      /* ---- next row ---- */
        leaq            (%r8,%rsi,8), %r8
        leaq            (%r9,%rsi,8), %r9
        leaq            (%r10,%rsi,8), %r10
        leaq            (%r11,%rsi,8), %r11
        decq            %r12
        jnz             1b

        .endm


jacobi2d:
        pushq           %rbx
        pushq           %r12
        pushq           %r13
        pushq           %r14
        pushq           %r15

        testq           %rdi, %rdi
        jle             .Lret
        cmpq            $3, %rsi
        jl              .Lret

        leaq            -2(%rsi), %rbx                  /* rbx = n - 2 */

        vbroadcastsd    .Lk02(%rip), %ymm15             /* 0.2 x 4 */
        vmovsd          .Lk02(%rip), %xmm14             /* 0.2     */

.Ltstep:
        SWEEP           %rdx, %rcx                      /* A -> B */
        SWEEP           %rcx, %rdx                      /* B -> A */

        decq            %rdi
        jnz             .Ltstep

.Lret:
        vzeroupper
        popq            %r15
        popq            %r14
        popq            %r13
        popq            %r12
        popq            %rbx
        ret

        .size           jacobi2d, .-jacobi2d

        .section        .note.GNU-stack,"",@progbits
