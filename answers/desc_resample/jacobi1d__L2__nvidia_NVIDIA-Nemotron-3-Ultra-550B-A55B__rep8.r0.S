.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Arguments:
     *   rdi = tsteps (long)
     *   rsi = n      (long)
     *   rdx = A      (double*)
     *   rcx = B      (double*)
     */

    /* Save callee-saved registers if we use them (we don't). */

    /* Copy tsteps to a loop counter. */
    mov     %rdi, %r10            /* r10 = tsteps */

    /* Precompute loop bounds:
     *   interior indices: 1 .. n-2
     *   vector loop (4 doubles at a time) runs while i <= n-5
     */
    mov     %rsi, %r8             /* r8 = n */
    sub     $2, %r8               /* r8 = n-2 (last interior index) */
    mov     %rsi, %r9
    sub     $5, %r9               /* r9 = n-5 (last vector start index) */

    /* Broadcast 1/3 to ymm6 for division via multiplication. */
    vbroadcastsd one_third(%rip), %ymm6

.outer_loop:
    /* ------------------------------------------------------------
     * Kernel 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i=1..n-2
     * Source: A (rdx), Destination: B (rcx)
     * ------------------------------------------------------------ */

    /* Vectorized part (4 doubles per iteration). */
    mov     $1, %rax              /* i = 1 */
    cmp     %r9, %rax
    jg      .kernel1_scalar       /* if n-5 < 1, skip vector loop */

.vec_loop1:
    /* Load A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
    vmovupd (%rdx,%rax,8), %ymm1          /* A[i]   */
    vmovupd -8(%rdx,%rax,8), %ymm0        /* A[i-1] */
    vmovupd 8(%rdx,%rax,8), %ymm2         /* A[i+1] */

    /* Sum three vectors. */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    /* Multiply by 1/3. */
    vmulpd  %ymm6, %ymm0, %ymm0

    /* Store to B[i]. */
    vmovupd %ymm0, (%rcx,%rax,8)

    add     $4, %rax
    cmp     %r9, %rax
    jle     .vec_loop1

.kernel1_scalar:
    /* Scalar remainder for i = rax .. n-2. */
    cmp     %r8, %rax
    jg      .kernel1_done

.scalar_loop1:
    vmovsd  -8(%rdx,%rax,8), %xmm0        /* A[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   /* + A[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  /* + A[i+1] */
    vmulsd  %xmm6, %xmm0, %xmm0           /* * 1/3 */
    vmovsd  %xmm0, (%rcx,%rax,8)          /* B[i] */

    inc     %rax
    cmp     %r8, %rax
    jle     .scalar_loop1

.kernel1_done:

    /* ------------------------------------------------------------
     * Kernel 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i=1..n-2
     * Source: B (rcx), Destination: A (rdx)
     * ------------------------------------------------------------ */

    mov     $1, %rax
    cmp     %r9, %rax
    jg      .kernel2_scalar

.vec_loop2:
    vmovupd (%rcx,%rax,8), %ymm1
    vmovupd -8(%rcx,%rax,8), %ymm0
    vmovupd 8(%rcx,%rax,8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0

    vmovupd %ymm0, (%rdx,%rax,8)

    add     $4, %rax
    cmp     %r9, %rax
    jle     .vec_loop2

.kernel2_scalar:
    cmp     %r8, %rax
    jg      .kernel2_done

.scalar_loop2:
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)

    inc     %rax
    cmp     %r8, %rax
    jle     .scalar_loop2

.kernel2_done:

    /* Decrement tsteps counter and loop. */
    dec     %r10
    jnz     .outer_loop

    ret

.section .rodata
.align 32
one_third:
    .double 1.0/3.0

.size jacobi1d, .-jacobi1d
