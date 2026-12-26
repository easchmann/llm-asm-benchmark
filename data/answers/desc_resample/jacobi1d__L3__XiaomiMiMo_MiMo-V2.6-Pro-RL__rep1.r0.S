/* jacobi1d(tsteps, n, A, B)
 *
 * Each timestep (repeated tsteps times):
 *   for i = 1 .. n-2 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *   for i = 1 .. n-2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 * Intel x86-64 Linux, System V ABI.  Uses AVX (256-bit FP) + SSE2/AVX
 * scalar instructions.  No calls, no stack usage.
 *
 * Register use:
 *   rdi = tsteps (loop counter), rsi = n, rdx = A, rcx = B
 *   scratch: rax, r8, r10, r11, ymm0-5, xmm0
 *   ymm7 = 3.0 (x4), xmm6 = 3.0
 */

    .text

    /* STAGE src, dst:
     *   for j = 0 .. n-3 :  dst[j+1] = (src[j] + src[j+1] + src[j+2]) / 3.0
     *
     * src / dst are macro arguments containing register names (with '%').
     * rsi (n) is preserved; rax, r8, r10, r11 and ymm0-5, xmm0 are scratch.
     */
    .macro STAGE src, dst
        leaq    -2(%rsi), %rax              /* rax = m = n-2 (interior count) */
        movq    %rax, %r11
        andq    $-8, %r11                   /* r11 = m & ~7 : 8-wide loop limit */
        movq    %rax, %r8
        andq    $-4, %r8                    /* r8  = m & ~3 : 4-wide loop limit */
        xorl    %r10d, %r10d                /* j = 0 */

        cmpq    %r10, %r11
        jle     2f                          /* nothing left for the 8-wide loop */
        .p2align 4
1:
        /* 8 interior elements per iteration (two 4-wide blocks) */
        vmovupd (\src,%r10,8),    %ymm0     /* src[j+0 .. j+3]   */
        vmovupd 8(\src,%r10,8),   %ymm1     /* src[j+1 .. j+4]   */
        vmovupd 16(\src,%r10,8),  %ymm2     /* src[j+2 .. j+5]   */
        vmovupd 32(\src,%r10,8),  %ymm3     /* src[j+4 .. j+7]   */
        vmovupd 40(\src,%r10,8),  %ymm4     /* src[j+5 .. j+8]   */
        vmovupd 48(\src,%r10,8),  %ymm5     /* src[j+6 .. j+9]   */

        vaddpd  %ymm1, %ymm0, %ymm0         /* (a0+a1)           */
        vaddpd  %ymm2, %ymm0, %ymm0         /* ((a0+a1)+a2)      */
        vaddpd  %ymm4, %ymm3, %ymm3         /* (a4+a5)           */
        vaddpd  %ymm5, %ymm3, %ymm3         /* ((a4+a5)+a6)      */

        vdivpd  %ymm7, %ymm0, %ymm0         /* / 3.0             */
        vdivpd  %ymm7, %ymm3, %ymm3         /* / 3.0             */

        vmovupd %ymm0, 8(\dst,%r10,8)       /* dst[j+1 .. j+4]   */
        vmovupd %ymm3, 40(\dst,%r10,8)      /* dst[j+5 .. j+8]   */

        addq    $8, %r10
        cmpq    %r10, %r11
        jg      1b
2:
        cmpq    %r10, %r8
        jle     3f                          /* no full 4-wide block left */
        .p2align 4
4:
        /* 4 interior elements per iteration */
        vmovupd (\src,%r10,8),   %ymm0      /* src[j .. j+3]     */
        vmovupd 8(\src,%r10,8),  %ymm1      /* src[j+1 .. j+4]   */
        vmovupd 16(\src,%r10,8), %ymm2      /* src[j+2 .. j+5]   */

        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm7, %ymm0, %ymm0
        vmovupd %ymm0, 8(\dst,%r10,8)       /* dst[j+1 .. j+4]   */

        addq    $4, %r10
        cmpq    %r10, %r8
        jg      4b
3:
        cmpq    %r10, %rax
        jle     6f                          /* no scalar element left */
        .p2align 4
5:
        /* scalar tail (0-3 elements) */
        vmovsd  (\src,%r10,8),   %xmm0      /* src[j]            */
        vaddsd  8(\src,%r10,8),  %xmm0, %xmm0
        vaddsd  16(\src,%r10,8), %xmm0, %xmm0
        vdivsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%r10,8)       /* dst[j+1]          */

        addq    $1, %r10
        cmpq    %r10, %rax
        jg      5b
6:
    .endm


    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    vmovupd .Lthree(%rip), %ymm7            /* 3.0 packed (4x)   */
    vmovsd  .Lthree(%rip), %xmm6            /* 3.0 scalar        */

    .p2align 4
.Ltstep:
    STAGE   %rdx, %rcx      /* B[] <- average of A[] and its neighbours */
    STAGE   %rcx, %rdx      /* A[] <- average of B[] and its neighbours */

    decq    %rdi
    jg      .Ltstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d


    .section .rodata
    .p2align 5
.Lthree:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0
