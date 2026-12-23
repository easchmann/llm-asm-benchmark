    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* Constants */
    .section .rodata
    .align 32
three:
    .double 3.0, 3.0, 3.0, 3.0

    .text

jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Convert tsteps to number of half-steps (2 * tsteps) */
    addq %rdi, %rdi            /* rdi = 2 * tsteps */

    /* Precompute vector end: r8 = 1 + ((n - 2) & -4) */
    leaq -2(%rsi), %rax        /* rax = n - 2 */
    andq $-4, %rax             /* rax = (n-2) & ~3 */
    leaq 1(%rax), %r8          /* r8 = 1 + ((n-2)&-4) */

    /* r9 = n - 1 (end of interior) */
    leaq -1(%rsi), %r9

    /* Load 3.0 into ymm2 */
    vmovupd three(%rip), %ymm2

.halfstep_loop:
    /* Process one half-step: dst[1..n-2] = (src[i-1]+src[i]+src[i+1])/3 */
    movq $1, %rax              /* i = 1 */

    /* Vector part */
    cmpq %r8, %rax
    jge .scalar_loop

.vector_loop:
    /* Load src[i-1..i+2], src[i..i+3], src[i+1..i+4] */
    vmovupd -8(%rdx,%rax,8), %ymm0   /* src[i-1..i+2] */
    vmovupd (%rdx,%rax,8), %ymm1     /* src[i..i+3]   */
    vaddpd %ymm1, %ymm0, %ymm0       /* tmp = src[i-1] + src[i] */

    vmovupd 8(%rdx,%rax,8), %ymm1    /* src[i+1..i+4] */
    vaddpd %ymm1, %ymm0, %ymm0       /* tmp = sum of three */

    vdivpd %ymm2, %ymm0, %ymm0       /* divide by 3.0 */
    vmovupd %ymm0, (%rcx,%rax,8)     /* store to dst[i..i+3] */

    addq $4, %rax
    cmpq %r8, %rax
    jl .vector_loop

.scalar_loop:
    cmpq %r9, %rax
    jge .halfstep_done

    /* Scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
    vmovsd -8(%rdx,%rax,8), %xmm0
    vaddsd (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd %xmm2, %xmm0, %xmm0        /* lower 64 bits of ymm2 = 3.0 */
    vmovsd %xmm0, (%rcx,%rax,8)

    incq %rax
    jmp .scalar_loop

.halfstep_done:
    /* Swap source and destination */
    xchgq %rdx, %rcx

    decq %rdi
    jnz .halfstep_loop

    /* Clear upper parts of YMM registers before returning */
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
