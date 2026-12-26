/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * For t = 1..tsteps:
 *     for i = 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *     for i = 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 * System V AMD64 ABI:  tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx
 *
 * Vectorisation of one sweep (4 interior elements per block):
 *     block j covers interior indices [1+4j, 4+4j]
 *     lo  load at p-8 : SRC[4j  .. 3+4j]   (left neighbours)
 *     mid load at p   : SRC[1+4j.. 4+4j]
 *     hi  load at p+8 : SRC[2+4j.. 5+4j]   (right neighbours)
 *   All reads stay inside [0, n-1] because 5+4j <= n-1 whenever
 *   4+4j <= n-2.  The remaining 0..3 interior elements are done in
 *   scalar code, which needs no out-of-range access either.
 *
 * Registers used by the sweeps: r8-r11, ymm0,1,2,4,5,6, xmm0.
 * Constants kept resident: ymm3 = 3.0 (broadcast), xmm7 = 3.0.
 * No callee-saved registers are touched, no stack is used, no calls.
 */

        .text

/*
 * SWEEP SRC, DST
 *   for i = 1 .. n-2:  DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3.0
 *   SRC/DST are register operands (%rdx / %rcx in the two call-sites).
 */
        .macro  SWEEP   SRC, DST

        lea     8(\SRC), %r8            /* p = &SRC[1]                */
        lea     8(\DST), %r10           /* q = &DST[1]                */
        mov     %rsi, %r9
        sub     $2, %r9                 /* r9  = n - 2                */
        mov     %r9, %r11
        shr     $2, %r11                /* r11 = full 4-wide blocks   */
        and     $3, %r9                 /* r9  = scalar tail count    */
        test    %r11, %r11
        je      .Ltail\@

        .p2align 4
.Lv2\__:                                /* two blocks per pass        */
        cmp     $2, %r11
        jb      .Lv1\@

        vmovupd -8(%r8), %ymm0          /* src[i-1 .. i+2]            */
        vmovupd   (%r8), %ymm1          /* src[i   .. i+3]            */
        vmovupd  8(%r8), %ymm2          /* src[i+1 .. i+4]            */
        vmovupd 24(%r8), %ymm4
        vmovupd 32(%r8), %ymm5
        vmovupd 40(%r8), %ymm6

        vaddpd  %ymm1, %ymm0, %ymm0     /* (a[i-1] + a[i]) + a[i+1]   */
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                      */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vdivpd  %ymm3, %ymm4, %ymm4

        vmovupd %ymm0,   (%r10)
        vmovupd %ymm4, 32(%r10)

        add     $64, %r8
        add     $64, %r10
        sub     $2, %r11
        jmp     .Lv2\__

.Lv1\__:                                /* leftover single block      */
        test    %r11, %r11
        je      .Ltail\@
        vmovupd -8(%r8), %ymm0
        vmovupd   (%r8), %ymm1
        vmovupd  8(%r8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        add     $32, %r8
        add     $32, %r10

.Ltail\__:                              /* 0..3 remaining elements    */
        test    %r9, %r9
        je      .Lsdone\__
.Ls\__:
        vmovsd  -8(%r8), %xmm0
        vaddsd   (%r8), %xmm0, %xmm0
        vaddsd  8(%r8), %xmm0, %xmm0
        vdivsd   %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        add     $8, %r8
        add     $8, %r10
        dec     %r9
        jne     .Ls\__
.Lsdone\__:
        .endm

        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:

        vbroadcastsd    .LC0(%rip), %ymm3       /* ymm3 = 3.0 x 4     */
        vmovsd          .LC0(%rip), %xmm7       /* xmm7 = 3.0         */

        test    %rdi, %rdi
        jle     .Ldone__

        .p2align 4
.Ltsteps:
        SWEEP   %rdx, %rcx              /* B[f] = avg of A neighbours */
        SWEEP   %rcx, %rdx              /* A[f] = avg of B neighbours */
        dec     %rdi
        jne     .Ltsteps__

.Ldone__:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section        .rodata
        .p2align 3
.LC0:
        .double 3.0

        .section        .note.GNU-stack,"",@progbits
