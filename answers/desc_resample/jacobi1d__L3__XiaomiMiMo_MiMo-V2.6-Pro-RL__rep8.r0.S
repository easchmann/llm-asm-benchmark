/*
 *  jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *  System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *  Each time step:
 *      B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ,  i = 1 .. n-2
 *      A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ,  i = 1 .. n-2
 *  Elements 0 and n-1 of both arrays are never touched.
 *
 *  Vectorisation: 4-wide AVX/AVX2, unaligned loads/stores.  A vector
 *  chunk starting at index i reads A[i-1 .. i+4], so it is only used
 *  while i + 4 <= n-1, i.e. i <= n-5; the remaining interior elements
 *  (at most 3) are handled by a scalar tail loop.
 */

        .section .rodata
        .p2align 3
.Lc3:   .double 3.0

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        cmpq    $1, %rdi                /* tsteps >= 1                */
        jl      .Lexit
        cmpq    $3, %rsi                /* n >= 3                     */
        jl      .Lexit

        leaq    -1(%rsi), %rax          /* rax = n-1  (loop limit)    */
        vbroadcastsd .Lc3(%rip), %ymm15 /* ymm15 = 3.0                */

        .p2align 4
.Ltsteps:

        /* ---- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---- */
        movq    %rdx, %r8               /* r8 = &A[0]   (source)      */
        movq    %rcx, %r9               /* r9 = &B[0]   (destination) */
        movq    %rsi, %r10
        subq    $6, %r10                /* r10 = n-6                  */
        movl    $1, %r11d               /* i = 1                      */
        js      .Lp1_scalar             /* n < 6  ->  no vector part  */
        shrq    $2, %r10
        incq    %r10                    /* # of 4-wide chunks         */
        .p2align 4
.Lp1_vec:
        vmovupd -8(%r8,%r11,8), %ymm0   /* A[i-1 .. i+2]              */
        vmovupd   (%r8,%r11,8), %ymm1   /* A[i   .. i+3]              */
        vmovupd  8(%r8,%r11,8), %ymm2   /* A[i+1 .. i+4]              */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0     /* lane k: A[i+k-1]+A[i+k]+A[i+k+1] */
        vdivpd  %ymm15, %ymm0, %ymm0    /* / 3.0                      */
        vmovupd %ymm0, (%r9,%r11,8)     /* B[i .. i+3]                */
        addq    $4, %r11
        decq    %r10
        jnz     .Lp1_vec
.Lp1_scalar:
        cmpq    %rax, %r11              /* while (i <= n-2)           */
        jae     .Lp1_done
        .p2align 4
.Lp1_sloop:
        vmovsd  -8(%r8,%r11,8), %xmm0   /* A[i-1]                     */
        vaddsd    (%r8,%r11,8), %xmm0, %xmm0
        vaddsd   8(%r8,%r11,8), %xmm0, %xmm0
        vdivsd  .Lc3(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%r11,8)     /* B[i]                       */
        incq    %r11
        cmpq    %rax, %r11
        jb      .Lp1_sloop
.Lp1_done:

        /* ---- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---- */
        movq    %rcx, %r8               /* r8 = &B[0]   (source)      */
        movq    %rdx, %r9               /* r9 = &A[0]   (destination) */
        movq    %rsi, %r10
        subq    $6, %r10
        movl    $1, %r11d
        js      .Lp2_scalar
        shrq    $2, %r10
        incq    %r10
        .p2align 4
.Lp2_vec:
        vmovupd -8(%r8,%r11,8), %ymm0   /* B[i-1 .. i+2]              */
        vmovupd   (%r8,%r11,8), %ymm1   /* B[i   .. i+3]              */
        vmovupd  8(%r8,%r11,8), %ymm2   /* B[i+1 .. i+4]              */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0    /* / 3.0                      */
        vmovupd %ymm0, (%r9,%r11,8)     /* A[i .. i+3]                */
        addq    $4, %r11
        decq    %r10
        jnz     .Lp2_vec
.Lp2_scalar:
        cmpq    %rax, %r11
        jae     .Lp2_done
        .p2align 4
.Lp2_sloop:
        vmovsd  -8(%r8,%r11,8), %xmm0   /* B[i-1]                     */
        vaddsd    (%r8,%r11,8), %xmm0, %xmm0
        vaddsd   8(%r8,%r11,8), %xmm0, %xmm0
        vdivsd  .Lc3(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%r11,8)     /* A[i]                       */
        incq    %r11
        cmpq    %rax, %r11
        jb      .Lp2_sloop
.Lp2_done:

        decq    %rdi
        jnz     .Ltsteps

.Lexit:
        vzeroupper                      /* avoid AVX->SSE penalties    */
        ret

        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
