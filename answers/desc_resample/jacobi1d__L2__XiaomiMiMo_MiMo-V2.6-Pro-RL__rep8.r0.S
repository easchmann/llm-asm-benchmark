/*
 *   void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; ++t) {
 *       for (i = 1; i <= n-2; ++i) B[i] = (A[i-1] + A[i] + A[i+1]) / 3;
 *       for (i = 1; i <= n-2; ++i) A[i] = (B[i-1] + B[i] + B[i+1]) / 3;
 *   }
 *
 *   System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx                    /* one callee-saved register used */

        movq    %rdx, %r8               /* r8  = current src array          */
        movq    %rcx, %r9               /* r9  = current dst array          */

        leaq    -2(%rsi), %rax          /* rax = c = n-2  (#interior pts)   */
        movq    %rax, %rbx
        andq    $3, %rbx                /* rbx = rem  = c & 3               */
        shrq    $2, %rax                /* rax = vecn = c >> 2              */

        addq    %rdi, %rdi              /* rdi = 2*tsteps half-steps left   */
        testq   %rdi, %rdi
        jz      .Ldone

        .p2align 4
.Lhalfstep:
        /* set up working pointers for outputs i = 1,5,9,...                  */
        movq    %r8, %rsi               /* rsi  = p1 = &src[0]  (src[i-1])  */
        leaq    8(%r8), %r10            /* r10  = p2 = &src[1]  (src[i])    */
        leaq    16(%r8), %r11           /* r11  = p3 = &src[2]  (src[i+1])  */
        leaq    8(%r9), %rdx            /* rdx  = pd = &dst[1]              */

        movq    %rax, %rcx              /* vector iteration counter         */
        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lvec:                                  /* 4 interior points per iteration  */
        vmovupd (%rsi),  %ymm0          /* src[i-1 .. i+2]                  */
        vmovupd (%r10),  %ymm1          /* src[i   .. i+3]                  */
        vmovupd (%r11),  %ymm2          /* src[i+1 .. i+4]                  */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0     /* sum of the three neighbours      */
        vdivpd  .LC3(%rip), %ymm0, %ymm0    /* / 3.0                        */
        vmovupd %ymm0, (%rdx)           /* dst[i .. i+3]                    */
        addq    $32, %rsi
        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec

.Ltail:                                 /* rem scalar points (if any)       */
        movq    %rbx, %rcx
        testq   %rcx, %rcx
        jz      .Lnext
        vmovsd  .LC4(%rip), %xmm3       /* 3.0                              */
        .p2align 4
.Ltail_loop:
        vmovsd  (%rsi), %xmm0           /* src[i-1]                         */
        vaddsd  (%r10), %xmm0, %xmm0    /* + src[i]                         */
        vaddsd  (%r11), %xmm0, %xmm0    /* + src[i+1]                       */
        vdivsd  %xmm3, %xmm0, %xmm0     /* / 3.0                            */
        vmovsd  %xmm0, (%rdx)           /* dst[i] = ...                     */
        addq    $8, %rsi
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail_loop

.Lnext:                                 /* next half-step: swap A and B     */
        xchgq   %r8, %r9
        decq    %rdi
        jnz     .Lhalfstep

.Ldone:
        vzeroupper                      /* avoid AVX/SSE transition penalty */
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.LC3:
        .double 3.0, 3.0, 3.0, 3.0
        .p2align 3
.LC4:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
