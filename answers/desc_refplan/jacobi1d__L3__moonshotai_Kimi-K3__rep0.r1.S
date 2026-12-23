/* ---------------------------------------------------------------------
   jacobi1d.S -- 1D Jacobi stencil kernel, x86-64 Linux, System V ABI

   void jacobi1d(long tsteps, long n, double *A, double *B)

   Arguments per the System V calling convention:
     rdi = tsteps, rsi = n, rdx = A, rcx = B

   The computation is executed as 2 * tsteps half-steps.  Each half-step
   reads the source array in rdx and writes the destination array in rcx
   for the interior indices 1 .. n-2, then the two pointers are swapped:
     half-step 1: A is read, B is written
     half-step 2: B is read, A is written
     ... and so on ...
   The total number of half-steps is even, so at the end rdx and rcx name
   A and B again and both arrays hold the values the specification asks
   for.  Boundary elements 0 and n-1 of both arrays are never written.

   Register use:
     rdi  = number of half-steps still to do (starts at 2 * tsteps)
     rdx  = source pointer, rcx = destination pointer (swapped each step)
     rax  = index i
     r8   = end of the vector part: 1 + ((n - 2) & -4)
     r9   = end of the interior: n - 1
     ymm2 = 3.0 broadcast to all four lanes
     ymm0 = vector temporary, xmm0 = scalar temporary
   Only caller-saved registers are used; nothing is saved or restored.

   The highest index ever read is i+1 for i = n-2, i.e. n-1, and the
   vector part stops at least 4 elements before that bound.  Loads and
   stores are unaligned.  The vector code performs the same additions and
   division as the scalar code, so both parts produce identical results.
   --------------------------------------------------------------------- */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    addq    %rdi, %rdi                  /* rdi = half-step count = 2*tsteps */
    leaq    -2(%rsi), %r8
    andq    $-4, %r8
    incq    %r8                         /* r8 = 1 + ((n-2) & -4) */
    leaq    -1(%rsi), %r9               /* r9 = n-1, end of interior */
    vbroadcastsd .Lthree(%rip), %ymm2   /* ymm2 = 3.0 in all four lanes */

.Louter:                                /* one half-step per iteration */
    movq    $1, %rax                    /* i = 1 */
    cmpq    %r8, %rax
    jge     .Lscatest                   /* fewer than 4 interior elements */

    /* Vector loop:
       dst[i .. i+3] = (src[i-1 .. i+2] + src[i .. i+3]
                        + src[i+1 .. i+4]) / 3.0 */
.Lvec:
    vmovupd -8(%rdx,%rax,8), %ymm0      /* src[i-1] .. src[i+2] */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0 /* add src[i] .. src[i+3] */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0    /* add src[i+1] .. src[i+4] */
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)        /* dst[i] .. dst[i+3] */
    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvec

.Lscatest:                              /* scalar remainder: 1 <= i < n-1 */
    cmpq    %r9, %rax
    jge     .Lswap
.Lscal:
    vmovsd  -8(%rdx,%rax,8), %xmm0      /* src[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0 /* add src[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    /* add src[i+1] */
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)        /* dst[i] */
    incq    %rax
    cmpq    %r9, %rax
    jl      .Lscal

.Lswap:                                 /* destination becomes next source */
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Louter

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
