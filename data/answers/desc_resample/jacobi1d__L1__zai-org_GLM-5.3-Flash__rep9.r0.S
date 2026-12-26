/*
 * jacobi1d.s — 1-D Jacobi stencil (5-point smoothing), AVX implementation.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Per time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
 *
 * Elements 0 and n-1 of both arrays keep their initial (boundary) values.
 * GNU as, AT&T syntax, x86-64 System V. Uses AVX (256-bit), no AVX-512.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

        .section .rodata
        .align 32
.Lthree:
        .quad   0x4008000000000000      /* double 3.0, broadcast source */

        .text
/*
 * SWEEP src, dst
 * dst[i] = (src[i-1] + src[i] + src[i+1]) / 3  for i = 1 .. n-2
 *
 * Register conventions inside macro:
 *   \src, \dst : base pointers (only read)
 *   %rbx       : n                (read only)
 *   %ymm8      : {3.0 x 4}        (read only)
 *   %r8        : &src[i-1]
 *   %r9        : &src[i]
 *   %rdx       : &src[i+1]
 *   %rsi       : &dst[i]
 *   %rax/%rcx  : loop limits
 *   %ymm0-2    : data
 */
        .macro  SWEEP src, dst
        movq    \src, %r8               /* p0 = &src[0]  (i-1, i starts at 1) */
        leaq    8(\src), %r9            /* p1 = &src[1]                      */
        leaq    16(\src), %rdx          /* p2 = &src[2]                      */
        leaq    8(\dst), %rsi           /* pd = &dst[1]                      */

        /* vector limit: last 4-lane block must end at index <= n-2
           -> store base index i <= n-5 -> pd <= dst + 8*(n-5)             */
        movq    %rbx, %rax
        subq    $5, %rax
        shlq    $3, %rax
        addq    \dst, %rax              /* limit = dst + 8*(n-5)             */
.Lv\@:
        cmpq    %rax, %rsi
        ja      .Lvd\@
        vmovupd (%r8),  %ymm0           /* src[i-1 .. i+2] */
        vmovupd (%r9),  %ymm1           /* src[i   .. i+3] */
        vmovupd (%rdx), %ymm2           /* src[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* A[i-1+k] + A[i+k] */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + A[i+1+k] */
        vdivpd  %ymm8, %ymm0, %ymm0     /* / 3.0 */
        vmovupd %ymm0, (%rsi)           /* dst[i .. i+3] */
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %rdx
        addq    $32, %rsi
        jmp     .Lv\@
.Lvd\@:
        /* scalar remainder: indices i = 1 + 4*nv .. n-2
           r8 = &src[i-1], rsi = &dst[i] continue from vector loop state */
        movq    %rbx, %rcx
        subq    $2, %rcx
        shlq    $3, %rcx
        addq    \dst, %rcx              /* end = dst + 8*(n-2), inclusive */
.Ls\@:
        cmpq    %rcx, %rsi
        ja      .Lsd\@
        vmovsd  (%r8),  %xmm0           /* src[i-1] */
        vaddsd  8(%r8), %xmm0, %xmm0    /* + src[i]   */
        vaddsd  16(%r8), %xmm0, %xmm0   /* + src[i+1] */
        vdivsd  %xmm8,  %xmm0, %xmm0    /* / 3.0 */
        vmovsd  %xmm0, (%rsi)
        addq    $8, %r8
        addq    $8, %rsi
        jmp     .Ls\@
.Lsd\@:
        .endm

/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *   %rdi = tsteps   %rsi = n   %rdx = A   %rcx = B
 */
jacobi1d:
        pushq   %rbx
        pushq   %r12

        movq    %rdi, %r12              /* tsteps counter */
        movq    %rsi, %rbx              /* n              */
        movq    %rdx, %r10              /* A              */
        movq    %rcx, %r11              /* B              */

        vbroadcastsd .Lthree(%rip), %ymm8   /* ymm8 = {3.0,3.0,3.0,3.0} */

.Ltime:
        SWEEP   %r10, %r11              /* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
        SWEEP   %r11, %r10              /* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
        decq    %r12
        jne     .Ltime

        popq    %r12
        popq    %rbx
        ret

        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
