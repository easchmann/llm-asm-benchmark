    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    add %rdi, %rdi              /* rdi = 2*tsteps: number of half-steps */
    lea -2(%rsi), %r8
    and $-4, %r8
    inc %r8                     /* r8 = 1 + ((n-2) & -4): end of vector part */
    lea -1(%rsi), %r9           /* r9 = n - 1: end of interior (exclusive) */
    vbroadcastsd .LC3(%rip), %ymm2   /* four copies of 3.0 */

.Lhalf:                         /* one half-step: read rdx, write rcx */
    mov $1, %eax                /* i = 1 */
    cmp %r8, %rax
    jae .Lsc_test

.Lvloop:                        /* vector part, 4 lanes at a time */
    vmovupd -8(%rdx,%rax,8), %ymm0      /* src[i-1 .. i+2] */
    vaddpd (%rdx,%rax,8), %ymm0, %ymm0  /* + src[i .. i+3] */
    vaddpd 8(%rdx,%rax,8), %ymm0, %ymm0 /* + src[i+1 .. i+4] */
    vdivpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)        /* dst[i .. i+3] */
    add $4, %rax
    cmp %r8, %rax
    jb .Lvloop

.Lsc_test:                      /* scalar remainder, i < n-1 */
    cmp %r9, %rax
    jae .Lswap
.Lsloop:
    vmovsd -8(%rdx,%rax,8), %xmm0
    vaddsd (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rax,8)
    add $1, %rax
    cmp %r9, %rax
    jb .Lsloop

.Lswap:
    xchg %rcx, %rdx             /* swap source and destination */
    sub $1, %rdi
    jnz .Lhalf

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0
