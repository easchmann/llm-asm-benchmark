    .text
    .globl jacobi1d
    .type  jacobi1d, @function

/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */
jacobi1d:
    movq  %rsi, %r8
    subq  $2, %r8            /* r8 = number of interior points = n - 2 */
    movq  %r8, %r9
    andq  $-4, %r9           /* r9 = interior count rounded down to multiple of 4 */

    vbroadcastsd .LC3(%rip), %ymm5   /* ymm5 = { 3.0, 3.0, 3.0, 3.0 } */

.Ltloop:
    /* pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2
     * rax = j = i-1, so i = j+1 */
    xorl  %eax, %eax
.Lbv:
    cmpq  %r9, %rax
    jge   .Lbs
    vmovupd   (%rdx,%rax,8), %ymm0    /* A[i-1 .. i+2] */
    vmovupd  8(%rdx,%rax,8), %ymm1    /* A[i   .. i+3] */
    vmovupd 16(%rdx,%rax,8), %ymm2    /* A[i+1 .. i+4] */
    vaddpd %ymm1, %ymm0, %ymm0        /* A[i-1] + A[i] */
    vaddpd %ymm2, %ymm0, %ymm0        /* ... + A[i+1]  */
    vdivpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%rax,8)     /* B[i .. i+3] */
    addq  $4, %rax
    jmp   .Lbv
.Lbs:                                 /* scalar tail for pass 1 */
    cmpq  %r8, %rax
    jge   .Lav0
    vmovsd   (%rdx,%rax,8), %xmm0     /* A[i-1] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vaddsd 16(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, 8(%rcx,%rax,8)      /* B[i] */
    addq  $1, %rax
    jmp   .Lbs

    /* pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2 */
.Lav0:
    xorl  %eax, %eax
.Lav:
    cmpq  %r9, %rax
    jge   .Las
    vmovupd   (%rcx,%rax,8), %ymm0    /* B[i-1 .. i+2] */
    vmovupd  8(%rcx,%rax,8), %ymm1    /* B[i   .. i+3] */
    vmovupd 16(%rcx,%rax,8), %ymm2    /* B[i+1 .. i+4] */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%rax,8)     /* A[i .. i+3] */
    addq  $4, %rax
    jmp   .Lav
.Las:                                 /* scalar tail for pass 2 */
    cmpq  %r8, %rax
    jge   .Lnext
    vmovsd   (%rcx,%rax,8), %xmm0     /* B[i-1] */
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vaddsd 16(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, 8(%rdx,%rax,8)      /* A[i] */
    addq  $1, %rax
    jmp   .Las

.Lnext:
    decq  %rdi
    jg    .Ltloop

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
