/*
 * jacobi1d(tsteps, n, double *A, double *B)  —  x86-64, System V ABI
 *
 * repeat tsteps times:
 *     for i = 1 .. n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i = 1 .. n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * A and B are disjoint.  Elements 0 and n-1 of both arrays are boundary
 * values and are never written.  Implementation: AVX2 (4 doubles per ymm)
 * vector core with an SSE scalar tail; exact IEEE semantics preserved by
 * using vdivpd/vdivsd with the exactly representable constant 3.0.
 */

        .text

        /* --------------------------------------------------------------
         * sweep src, dst:
         *   out[i] = (in[i-1] + in[i] + in[i+1]) / 3,  i = 1 .. n-2
         * \src / \dst are registers holding the two array base addresses.
         * Uses: rax, r9, r10, r11, ymm1-3, xmm1.
         * Leaves rdi, rsi, rdx, rcx, r8 untouched.
         * -------------------------------------------------------------- */
        .macro  sweep src, dst
        movq    %r8, %r9                /* r9  = m = n-2               */
        andq    $-4, %r9                /* r9  = m & ~3 (elem count)   */
        shlq    $3, %r9                 /* r9  = vector byte count     */
        movq    %r8, %r10               /* r10 = m                     */
        andq    $3, %r10                /* r10 = scalar tail count     */

        movq    \src, %rax              /* rax = &in[0]  = &in[i-1]    */
        leaq    8(\dst), %r11           /* r11 = &out[1] = &out[i]     */

        testq   %r9, %r9
        jz      .Lvec_end\@

        .align  16
.Lvec\@:
        vmovupd         (%rax), %ymm1   /* in[i-1 .. i+2]              */
        vmovupd         8(%rax), %ymm2  /* in[i   .. i+3]              */
        vmovupd        16(%rax), %ymm3  /* in[i+1 .. i+4]              */
        vaddpd          %ymm2, %ymm1, %ymm1     /* (in[i-1]+in[i])     */
        vaddpd          %ymm3, %ymm1, %ymm1     /* ... +in[i+1]        */
        vdivpd          %ymm15, %ymm1, %ymm1    /* / 3.0               */
        vmovupd         %ymm1, (%r11)           /* out[i .. i+3]       */
        addq            $32, %rax
        addq            $32, %r11
        subq            $32, %r9
        jnz             .Lvec\@

.Lvec_end\@:
        testq   %r10, %r10
        jz      .Lscalar_end\@

        .align  16
.Lscalar\@:
        vmovsd          (%rax), %xmm1   /* in[i-1]                     */
        vaddsd          8(%rax), %xmm1, %xmm1
        vaddsd         16(%rax), %xmm1, %xmm1
        vdivsd          %xmm15, %xmm1, %xmm1    /* / 3.0               */
        vmovsd          %xmm1, (%r11)           /* out[i]              */
        addq            $8, %rax
        addq            $8, %r11
        decq            %r10
        jnz             .Lscalar\@

.Lscalar_end\@:
        .endm

        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing      */
        jle     .Ldone
        cmpq    $3, %rsi                /* n < 3 -> empty update range */
        jl      .Ldone

        vbroadcastsd    .LC_three(%rip), %ymm15 /* 3.0 in all 4 lanes  */
        leaq    -2(%rsi), %r8           /* m = n - 2                   */

.Lsteps:
        sweep   %rdx, %rcx              /* B[i] from A                 */
        sweep   %rcx, %rdx              /* A[i] from B                 */
        decq    %rdi
        jnz     .Lsteps

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section        .rodata
        .align          32
.LC_three:
        .double         3.0

        .section        .note.GNU-stack,"",@progbits
