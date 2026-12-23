.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Load constant 1.0/3.0 into YMM15 (broadcast to all 4 lanes) */
    vbroadcastsd .LC_one_third(%rip), %ymm15

    /* n_minus_2 = n - 2 (number of updated elements) */
    movq %rsi, %r9
    subq $2, %r9

    /* vector_limit = largest multiple of 4 <= n_minus_2 */
    movq %r9, %r10
    andq $-4, %r10

    /* Guard against tsteps == 0 (not needed per spec, but harmless) */
    testq %rdi, %rdi
    jz .Ldone

.Ltime_loop:
    /* ========== First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3 ========== */
    movq $1, %r8                 /* i = 1 */
    cmpq %r10, %r8
    jg .Lscalar_B                /* skip vector part if n_minus_2 < 4 */

.Lvector_B_loop:
    /* Vectorized stencil for 4 consecutive elements */
    vmovupd -8(%rdx,%r8,8), %ymm0     /* A[i-1 .. i+2] */
    vmovupd (%rdx,%r8,8), %ymm1       /* A[i   .. i+3] */
    vmovupd 8(%rdx,%r8,8), %ymm2      /* A[i+1 .. i+4] */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0       /* multiply by 1/3 */
    vmovupd %ymm0, (%rcx,%r8,8)       /* store to B[i .. i+3] */

    addq $4, %r8
    cmpq %r10, %r8
    jle .Lvector_B_loop

.Lscalar_B_loop:
    cmpq %r9, %r8
    jg .Lend_B_loop
    /* Scalar fallback for remainder elements */
    vmovsd -8(%rdx,%r8,8), %xmm0
    vaddsd (%rdx,%r8,8), %xmm0, %xmm0
    vaddsd 8(%rdx,%r8,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0       /* low lane of YMM15 holds 1/3 */
    vmovsd %xmm0, (%rcx,%r8,8)
    incq %r8
    jmp .Lscalar_B_loop

.Lend_B_loop:

    /* ========== Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3 ========== */
    movq $1, %r8
    cmpq %r10, %r8
    jg .Lscalar_A

.Lvector_A_loop:
    vmovupd -8(%rcx,%r8,8), %ymm0     /* B[i-1 .. i+2] */
    vmovupd (%rcx,%r8,8), %ymm1       /* B[i   .. i+3] */
    vmovupd 8(%rcx,%r8,8), %ymm2      /* B[i+1 .. i+4] */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)       /* store to A[i .. i+3] */

    addq $4, %r8
    cmpq %r10, %r8
    jle .Lvector_A_loop

.Lscalar_A_loop:
    cmpq %r9, %r8
    jg .Lend_A_loop
    vmovsd -8(%rcx,%r8,8), %xmm0
    vaddsd (%rcx,%r8,8), %xmm0, %xmm0
    vaddsd 8(%rcx,%r8,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%r8,8)
    incq %r8
    jmp .Lscalar_A_loop

.Lend_A_loop:

    /* Next time step */
    decq %rdi
    jnz .Ltime_loop

.Ldone:
    ret

.section .rodata
.align 8
.LC_one_third:
    .long 0x55555555      /* low 32 bits of 1.0/3.0 */
    .long 0x3FD55555      /* high 32 bits */
