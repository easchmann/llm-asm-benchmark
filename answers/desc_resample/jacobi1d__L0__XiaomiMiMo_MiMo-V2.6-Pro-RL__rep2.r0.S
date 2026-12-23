/* jacobi1d(tsteps, n, A, B)  --  x86-64, System V ABI, AVX2
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * Vectorised with 256-bit AVX (4 doubles at a time).  For a 4-wide group
 * starting at index i the routine reads A[i-1 .. i+4] and writes B[i .. i+3].
 * The vector loop only runs while i+3 <= n-2, therefore the widest read
 * (index i+4) never exceeds n-1 and the widest write never exceeds n-2:
 * both the read and the write range stay inside the allocated arrays, and
 * the boundary elements 0 and n-1 are never stored to.
 * At most 3 trailing elements are finished with scalar SSE2 code.
 *
 * The division is performed with a real division by 3.0 (not a multiply by
 * 1/3) so that the results are bit-identical to the C reference.
 */

        .section .rodata
        .align  32
.Lthree:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function

jacobi1d:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        vzeroupper

        movq    %rsi, %r12                /* r12 = n                         */
        movq    %rdx, %r13                /* r13 = A                         */
        movq    %rcx, %r14                /* r14 = B                         */
        movq    %rdi, %r15                /* r15 = tsteps                    */

        vmovapd .Lthree(%rip), %ymm3      /* ymm3 = {3,3,3,3}                */

        testq   %r15, %r15
        jle     .Ldone

        .p2align 4
.Ltloop:

        /* ==================================================================
         * phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ,  i = 1 .. n-2
         * ================================================================== */
        movq    %r12, %r10
        subq    $2, %r10                  /* r10 = n-2 = #output elements    */
        movq    %r10, %rcx
        shrq    $2, %rcx                  /* rcx  = #full 4-wide chunks      */
        andq    $3, %r10                  /* r10  = leftover scalar count    */

        movq    %r13, %r8                 /* r8  = &A[i-1]   (read cursor)   */
        leaq    8(%r14), %r9              /* r9  = &B[i]     (write cursor)  */

        testq   %rcx, %rcx
        jz      .Lp1_tail

        .p2align 4
.Lp1_vec:
        vmovupd 0(%r8),  %ymm0            /* A[i-1 .. i+2]                   */
        vmovupd 8(%r8),  %ymm1            /* A[i   .. i+3]                   */
        vmovupd 16(%r8), %ymm2            /* A[i+1 .. i+4]                   */
        vaddpd  %ymm1, %ymm0, %ymm0       /* (A[i-1] + A[i])  for i..i+3     */
        vaddpd  %ymm2, %ymm0, %ymm0       /* + A[i+1]                        */
        vdivpd  %ymm3, %ymm0, %ymm0       /* / 3.0                           */
        vmovupd %ymm0, 0(%r9)             /* B[i   .. i+3]                   */
        addq    $32, %r8
        addq    $32, %r9
        decq    %rcx
        jnz     .Lp1_vec

.Lp1_tail:
        testq   %r10, %r10
        jz      .Lp1_done

        .p2align 4
.Lp1_scalar:
        vmovsd  0(%r8),  %xmm0            /* A[i-1]                          */
        vmovsd  8(%r8),  %xmm1            /* A[i]                            */
        vmovsd  16(%r8), %xmm2            /* A[i+1]                          */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %r10
        jnz     .Lp1_scalar
.Lp1_done:

        /* ==================================================================
         * phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ,  i = 1 .. n-2
         * ================================================================== */
        movq    %r12, %r10
        subq    $2, %r10                  /* r10 = n-2 = #output elements    */
        movq    %r10, %rcx
        shrq    $2, %rcx                  /* rcx  = #full 4-wide chunks      */
        andq    $3, %r10                  /* r10  = leftover scalar count    */

        movq    %r14, %r8                 /* r8  = &B[i-1]   (read cursor)   */
        leaq    8(%r13), %r9              /* r9  = &A[i]     (write cursor)  */

        testq   %rcx, %rcx
        jz      .Lp2_tail

        .p2align 4
.Lp2_vec:
        vmovupd 0(%r8),  %ymm0            /* B[i-1 .. i+2]                   */
        vmovupd 8(%r8),  %ymm1            /* B[i   .. i+3]                   */
        vmovupd 16(%r8), %ymm2            /* B[i+1 .. i+4]                   */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, 0(%r9)             /* A[i   .. i+3]                   */
        addq    $32, %r8
        addq    $32, %r9
        decq    %rcx
        jnz     .Lp2_vec

.Lp2_tail:
        testq   %r10, %r10
        jz      .Lp2_done

        .p2align 4
.Lp2_scalar:
        vmovsd  0(%r8),  %xmm0            /* B[i-1]                          */
        vmovsd  8(%r8),  %xmm1            /* B[i]                            */
        vmovsd  16(%r8), %xmm2            /* B[i+1]                          */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %r10
        jnz     .Lp2_scalar
.Lp2_done:

        decq    %r15
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
