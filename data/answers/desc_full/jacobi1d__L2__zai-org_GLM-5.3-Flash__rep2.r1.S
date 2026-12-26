/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * tsteps iterations of the 3-point Jacobi stencil:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0    for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0    for 1 <= i <= n-2
 * Elements 0 and n-1 of both arrays are never written.
 *
 * GNU assembler, AT&T syntax, System V x86-64.
 * Uses AVX (256-bit) for full blocks of 4 and scalar SSE2/AVX for the tail.
 */

        .text

/*
 * One half-step of the stencil:
 *   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0,   1 <= i <= n-2
 *
 * Inputs kept scratch across the macro: %rsi = n, \src, \dst (pointers
 * are read-only here, registers are preserved).
 * Clobbers: %rax, %r8, %r9, %r10, %r11, %xmm0-%xmm2, %ymm0-%ymm2.
 */
.macro  STENCIL src, dst
        mov     %rsi, %r10
        sub     $2, %r10                /* interior point count = n - 2   */
        mov     %r10, %rax
        and     $3, %rax                /* scalar remainder count         */
        and     $-4, %r10               /* points processed 4 at a time   */
        mov     %r10, %r8
        shl     $3, %r8                 /* same count in bytes            */

        test    %r10, %r10
        jz      902f                    /* no full 4-element blocks       */

        mov     \src, %r11              /* r11 points at src[i-1]         */
        lea     8(\dst), %r9            /* store pointer, dst[i] = dst+8  */
901:
        vmovupd (%r11), %ymm0           /* src[i-1 .. i+2]                */
        vmovupd 8(%r11), %ymm1          /* src[i   .. i+3]                */
        vmovupd 16(%r11), %ymm2         /* src[i+1 .. i+4]                */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  .Lthird4(%rip), %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        add     $32, %r11
        add     $32, %r9
        sub     $4, %r10
        jnz     901b

902:    test    %rax, %rax
        jz      904f

        /* continue at i = full + 1 : r11 = &src[full] so that
           (%r11) is src[i-1], 8(%r11) is src[i], 16(%r11) is src[i+1] */
        lea     (\src,%r8), %r11
        lea     8(\dst,%r8), %r9        /* &dst[full+1]                   */
903:
        vmovsd  (%r11), %xmm0           /* src[i-1]                       */
        vmovsd  8(%r11), %xmm1          /* src[i]                         */
        vmovsd  16(%r11), %xmm2         /* src[i+1]                       */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  .Lthird(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        add     $8, %r9
        add     $8, %r11
        dec     %rax
        jnz     903b
904:
.endm

        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
.Lloop:
        STENCIL %rdx, %rcx              /* B[1..n-2] <- stencil over A     */
        STENCIL %rcx, %rdx              /* A[1..n-2] <- stencil over B     */
        dec     %rdi
        jnz     .Lloop
        ret
        .size   jacobi1d, .-jacobi1d

        .section        .rodata
        .p2align 5
.Lthird4:
        .double 3.0, 3.0, 3.0, 3.0      /* vector divisor (4 lanes) */
.Lthird:
        .double 3.0                     /* scalar divisor           */
