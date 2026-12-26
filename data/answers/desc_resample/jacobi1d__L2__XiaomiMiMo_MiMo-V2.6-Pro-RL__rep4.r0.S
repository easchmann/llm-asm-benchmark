/* ------------------------------------------------------------------
 *  jacobi1d(tsteps, n, A, B)          x86-64 / AVX  (GNU as, AT&T)
 *
 *  void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *  System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *  For each of the tsteps iterations:
 *      for i = 1 .. n-2 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *      for i = 1 .. n-2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 *  Elements 0 and n-1 of both arrays are never written.
 *  The accumulation order ((x0 + x1) + x2) / 3.0 and a true division by
 *  3.0 are kept so results are bit-identical to a plain scalar C loop.
 * ------------------------------------------------------------------ */

        /* ------------------------------------------------------------
         *  SWEEP src, dst
         *      dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
         *      for i = 1 .. n-2
         *  clobbers: r8, r9, r10, r11, ymm0-2 / xmm0 (and nothing else)
         * ---------------------------------------------------------- */
        .macro  SWEEP  src, dst
        movq    %rsi, %r8                  /* r8 = n                       */
        subq    $2, %r8                    /* r8 = n-2  (interior count)   */
        movq    %r8, %r9
        andq    $-4, %r9                   /* elements done with AVX       */
        leaq    8(\src), %r10              /* r10 = &src[1]                */
        leaq    8(\dst), %r11              /* r11 = &dst[1]                */
        testq   %r8, %r8
        jle     4f
        testq   %r9, %r9
        jz      2f                         /* no full vector: tail only    */
        .p2align 4
1:      /* ---- 4 interior points per iteration ---- */
        vmovupd -8(%r10), %ymm0            /* src[i-1 .. i+2]              */
        vmovupd  0(%r10), %ymm1            /* src[i   .. i+3]              */
        vmovupd  8(%r10), %ymm2            /* src[i+1 .. i+4]              */
        vaddpd  %ymm1, %ymm0, %ymm0        /* (a + b)                      */
        vaddpd  %ymm2, %ymm0, %ymm0        /* ((a + b) + c)                */
        vdivpd  %ymm15, %ymm0, %ymm0       /* / 3.0                        */
        vmovupd %ymm0,  0(%r11)            /* dst[i .. i+3]                */
        addq    $32, %r10                  /* next i (4 doubles)           */
        addq    $32, %r11
        subq    $4, %r9
        jnz     1b
2:      /* ---- leftover 0..3 points, scalar ---- */
        andq    $3, %r8
        jz      4f
3:      vmovsd   -8(%r10), %xmm0           /* src[i-1]                     */
        vaddsd    0(%r10), %xmm0, %xmm0    /* + src[i]                     */
        vaddsd    8(%r10), %xmm0, %xmm0    /* + src[i+1]                   */
        vdivsd   %xmm15,   %xmm0, %xmm0    /* / 3.0                        */
        vmovsd   %xmm0,    0(%r11)         /* dst[i]                       */
        addq    $8, %r10
        addq    $8, %r11
        decq    %r8
        jnz     3b
4:
        .endm


        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        testq   %rdi, %rdi                 /* tsteps < 1 -> nothing to do  */
        jle     .Ldone
        cmpq    $3, %rsi                   /* n < 3   -> nothing to do     */
        jl      .Ldone

        vbroadcastsd .LC0(%rip), %ymm15    /* ymm15 = 3.0 (lane 0 used)    */

        .p2align 4
.Lstep:
        SWEEP   %rdx, %rcx                 /* A -> B                       */
        SWEEP   %rcx, %rdx                 /* B -> A                       */
        decq    %rdi
        jnz     .Lstep

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d


        .section .rodata
        .p2align 3
.LC0:
        .quad   0x4008000000000000          /* 3.0 */

        .section .note.GNU-stack,"",@progbits
