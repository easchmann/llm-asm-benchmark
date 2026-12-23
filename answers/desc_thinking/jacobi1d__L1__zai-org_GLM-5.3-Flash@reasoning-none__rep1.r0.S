/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Jacobi 1-D stencil kernel (GNU as, AT&T syntax, System V AMD64).
 *
 * Register map on entry (SysV):  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each time step:
 *     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 * Elements 0 and n-1 of both arrays are never written (fixed boundaries).
 * B must be fully recomputed from the old A before A is recomputed
 * from the new B (classic Jacobi semantics).
 *
 * The computation loops are vectorized with AVX (4 doubles per ymm).
 * Full 4-element blocks are handled with vector instructions and any
 * leftover 1-3 elements with scalar instructions, so arbitrary runtime
 * values of n and tsteps work correctly.
 */

        .macro  STENCIL
        /* Vector part: %r8 = &src[k*4], %r9 = &dst[k*4+1],
           %r10 = number of full 4-element blocks remaining. */
        testq   %r10, %r10
        jz      2f
1:      vmovupd (%r8), %ymm0            /* src[i-1 .. i+2]   */
        vmovupd 8(%r8), %ymm1           /* src[i   .. i+3]   */
        vmovupd 16(%r8), %ymm2          /* src[i+1 .. i+4]   */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0     /* divide by 3.0     */
        vmovupd %ymm0, (%r9)
        addq    $32, %r8
        addq    $32, %r9
        decq    %r10
        jnz     1b
        /* Scalar part: %r8 = &src[4*full], %r9 = &dst[4*full+1],
           %r11 = number of leftover elements (0..3). */
2:      testq   %r11, %r11
        jz      4f
3:      vmovsd  (%r8), %xmm0            /* src[i-1] */
        vaddsd  8(%r8), %xmm0, %xmm0    /* + src[i]   */
        vaddsd  16(%r8), %xmm0, %xmm0   /* + src[i+1] */
        vdivsd  .Lconst3(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %r11
        jnz     3b
4:
        .endm

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        pushq   %r15
        pushq   %r14
        pushq   %r13
        pushq   %r12

        movq    %rdx, %r12              # r12 = A (base of first array)
        movq    %rcx, %r13              # r13 = B (base of second array)

        leaq    -2(%rsi), %r14          # r14 = m = n - 2 (interior elements)
        movq    %r14, %r15
        shrq    $2, %r14                # r14 = number of full 4-element blocks
        andq    $3, %r15                # r15 = leftover elements (0..3)

        vbroadcastsd .Lconst3(%rip), %ymm3   # ymm3 = {3.0, 3.0, 3.0, 3.0}

.Ltime_loop:
        /* B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  i = 1 .. n-2 */
        movq    %r12, %r8               # src = A
        leaq    8(%r13), %r9            # dst = B + 1 element (first output)
        movq    %r14, %r10
        movq    %r15, %r11
        STENCIL

        /* A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  i = 1 .. n-2 */
        movq    %r13, %r8               # src = B (just updated)
        leaq    8(%r12), %r9            # dst = A + 1 element
        movq    %r14, %r10
        movq    %r15, %r11
        STENCIL

        decq    %rdi                    # one time step done
        jnz     .Ltime_loop

        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        ret

        .section .rodata
        .p2align 5
.Lconst3:
        .double 3.0, 3.0, 3.0, 3.0
