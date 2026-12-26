    .text
    .globl jacobi1d
    .type jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps
 * rsi = n
 * rdx = A
 * rcx = B
 */
jacobi1d:
    /* Combine two half-steps per tstep */
    shlq    $1, %rdi                  /* rdi = 2 * tsteps */

    /* Build constant 3.0 in ymm2 */
    vbroadcastsd .LC0(%rip), %ymm2

    /* Compute vector end index: r8 = 1 + ((n - 2) & -4) */
    leaq    -2(%rsi), %rax            /* rax = n - 2 */
    andq    $-4, %rax                 /* rax &= ~3 */
    addq    $1, %rax                  /* rax = 1 + that */
    movq    %rax, %r8

    /* End index for scalar tail: r9 = n - 1 */
    leaq    -1(%rsi), %r9

.Lloop_halfsteps:
    testq   %rdi, %rdi
    jle     .Ldone

    /* ----- vector part: i = 1 to r8-1, step 4 ----- */
    movq    $1, %rax                  /* i = 1 */
    cmpq    %r8, %rax
    jge     .Lscalar_start

.Lvector_loop:
    /* Load src[i-1 .. i+2], src[i .. i+3], src[i+1 .. i+4] */
    vmovupd -8(%rdx,%rax,8), %ymm0    /* ymm0 = src[i-1], src[i], src[i+1], src[i+2] */
    vmovupd (%rdx,%rax,8), %ymm1      /* ymm1 = src[i],   src[i+1], src[i+2], src[i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0       /* ymm0 += ymm1 */

    vmovupd 8(%rdx,%rax,8), %ymm1     /* ymm1 = src[i+1], src[i+2], src[i+3], src[i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0       /* ymm0 = (src[i-1]+src[i]+src[i+1]) ... */

    vdivpd  %ymm2, %ymm0, %ymm0       /* divide by 3.0 */

    vmovupd %ymm0, (%rcx,%rax,8)      /* store to dst[i..i+3] */

    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvector_loop

.Lscalar_start:
    /* ----- scalar tail: i = r8 .. n-2 ----- */
    cmpq    %r9, %rax
    jge     .Lpointers_swap

.Lscalar_loop:
    movsd   -8(%rdx,%rax,8), %xmm0    /* src[i-1] */
    addsd   (%rdx,%rax,8), %xmm0      /* + src[i] */
    addsd   8(%rdx,%rax,8), %xmm0     /* + src[i+1] */
    divsd   %xmm2, %xmm0              /* /3.0 */
    movsd   %xmm0, (%rcx,%rax,8)      /* store dst[i] */

    incq    %rax
    cmpq    %r9, %rax
    jl      .Lscalar_loop

.Lpointers_swap:
    /* swap rdx and rcx */
    xchgq   %rdx, %rcx

    decq    %rdi
    jmp     .Lloop_halfsteps

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
.LC0:
    .double 3.0
