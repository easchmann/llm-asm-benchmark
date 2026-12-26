/*  gesummv  --  y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]

    System V AMD64 ABI:   rdi = n, xmm0 = alpha, xmm1 = beta,
                          rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    A, B are n x n row-major (element (i,j) at i*n + j); tmp, x, y have n
    doubles.  tmp is scratch (its final contents are unspecified), y is output.

    Implementation: every row is contiguous in memory, so each row is reduced
    with a 256-bit (4 doubles/lane) vector inner loop over columns plus a
    scalar tail of at most 7 elements; the outer loop over rows is scalar.
    All loads are unaligned (vmovupd / vmovsd); nothing is ever read or
    written outside the given arrays.  No registers are saved/restored, no
    stack is used and no call is made.  Only SSE2/AVX/AVX2 instructions are
    used (no AVX-512).  vzeroupper is issued before returning to avoid
    AVX->legacy-SSE transition penalties in the caller.
*/

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /* rdi = n, xmm0 = alpha, xmm1 = beta
           rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y            */
        movq    %rdi, %r10
        salq    $3, %r10                /* r10 = 8*n = row stride (bytes)    */
        movq    %r10, %rax
        andq    $-64, %rax              /* rax = 8*(n & ~7) = end of vect.   */

/* ------------------------------------------------ outer loop over rows --- */
        .p2align 5
.Lrow:
        xorq    %r11, %r11              /* r11 = column offset in bytes      */
        vxorpd  %ymm2, %ymm2, %ymm2     /* partial sums of A*x               */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4     /* partial sums of B*x               */
        vxorpd  %ymm5, %ymm5, %ymm5

        testq   %rax, %rax              /* n < 8 ? -> only scalar tail       */
        jz      .Lvec_end

/* ------------------------------------------- vector inner loop (8 wide) -- */
        .p2align 5
.Lvec_loop:
        vmovupd (%r8,%r11),   %ymm6     /* x[j]   ... x[j+3]                 */
        vmovupd 32(%r8,%r11), %ymm7     /* x[j+4] ... x[j+7]                 */
        vmovupd (%rsi,%r11),  %ymm8     /* A[i][j]   ... A[i][j+3]           */
        vmovupd 32(%rsi,%r11),%ymm9     /* A[i][j+4] ... A[i][j+7]           */
        vmovupd (%rdx,%r11),  %ymm10    /* B[i][j]   ... B[i][j+3]           */
        vmovupd 32(%rdx,%r11),%ymm11    /* B[i][j+4] ... B[i][j+7]           */

        vmulpd  %ymm8,  %ymm6, %ymm12   /* A * x  (two independent chains)   */
        vaddpd  %ymm12, %ymm2, %ymm2
        vmulpd  %ymm9,  %ymm7, %ymm13
        vaddpd  %ymm13, %ymm3, %ymm3

        vmulpd  %ymm10, %ymm6, %ymm14   /* B * x                             */
        vaddpd  %ymm14, %ymm4, %ymm4
        vmulpd  %ymm11, %ymm7, %ymm15
        vaddpd  %ymm15, %ymm5, %ymm5

        addq    $64, %r11
        cmpq    %rax, %r11
        jb      .Lvec_loop
.Lvec_end:

/* ---------------------------------------- reduce the vectors to scalars -- */
        vaddpd  %ymm3, %ymm2, %ymm2     /* fold the two A partials           */
        vaddpd  %ymm5, %ymm4, %ymm4     /* fold the two B partials           */

        vextractf128 $1, %ymm2, %xmm12
        vaddpd  %xmm12, %xmm2, %xmm2    /* [p0+p2 , p1+p3]                   */
        vpermilpd $1,   %xmm2, %xmm12   /* swap the two lanes                */
        vaddsd  %xmm12, %xmm2, %xmm12   /* xmm12 = sA                        */

        vextractf128 $1, %ymm4, %xmm13
        vaddpd  %xmm13, %xmm4, %xmm4
        vpermilpd $1,   %xmm4, %xmm13
        vaddsd  %xmm13, %xmm4, %xmm13   /* xmm13 = sB                        */

/* ------------------------------------------------ scalar tail (0..7) ----- */
        cmpq    %r10, %r11
        jae     .Ltail_end
        .p2align 4
.Ltail_loop:
        vmovsd  (%r8,%r11),  %xmm14     /* x[j]                              */
        vmovsd  (%rsi,%r11), %xmm15     /* A[i][j]                           */
        vmulsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm12, %xmm12
        vmovsd  (%rdx,%r11), %xmm15     /* B[i][j]                           */
        vmulsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13
        addq    $8, %r11
        cmpq    %r10, %r11
        jb      .Ltail_loop
.Ltail_end:

/* --------------------------------------------------- finish this row ----- */
        vmovsd  %xmm12, (%rcx)          /* tmp[i] = sA                       */
        vmulsd  %xmm0,  %xmm12, %xmm14  /* alpha * tmp[i]                    */
        vmulsd  %xmm1,  %xmm13, %xmm15  /* beta  * y[i]  (sB)                */
        vaddsd  %xmm15, %xmm14, %xmm14  /* alpha*tmp[i] + beta*y[i]          */
        vmovsd  %xmm14, (%r9)           /* y[i]                              */

        addq    %r10, %rsi              /* next A row                        */
        addq    %r10, %rdx              /* next B row                        */
        addq    $8, %rcx                /* next tmp element                  */
        addq    $8, %r9                 /* next y element                    */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section        .note.GNU-stack,"",@progbits
