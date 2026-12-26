    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */

    testq   %rdi, %rdi
    jle     .Ldone                  /* defensive: tsteps <= 0 -> return */

    leaq    -2(%rsi), %r8           /* r8 = n - 2 : last interior index (scalar bound)   */
    leaq    -5(%rsi), %r9           /* r9 = n - 5 : max start index of a full 4-vector   */
    vbroadcastsd .LC3(%rip), %ymm6  /* ymm6 = {3.0, 3.0, 3.0, 3.0} (xmm6 low lane = 3.0) */

.Ltstep:
    /* ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2 ---- */
    movq    $1, %rax
1:
    cmpq    %r9, %rax               /* signed: r9 may be negative for small n            */
    jg      2f
    vmovupd -8(%rdx,%rax,8), %ymm0  /* A[i-1 .. i+2] */
    vmovupd (%rdx,%rax,8), %ymm1    /* A[i   .. i+3] */
    vmovupd 8(%rdx,%rax,8), %ymm2   /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm3     /* (left + center) */
    vaddpd  %ymm2, %ymm3, %ymm3     /*      + right    */
    vdivpd  %ymm6, %ymm3, %ymm3     /*      / 3.0      */
    vmovupd %ymm3, (%rcx,%rax,8)    /* B[i .. i+3]     */
    addq    $4, %rax
    jmp     1b
2:
    cmpq    %r8, %rax               /* scalar remainder: while i <= n-2                  */
    jg      3f
    vmovsd  -8(%rdx,%rax,8), %xmm0  /* A[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)    /* B[i] */
    incq    %rax
    jmp     2b
3:
    /* ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2 ---- */
    movq    $1, %rax
4:
    cmpq    %r9, %rax
    jg      5f
    vmovupd -8(%rcx,%rax,8), %ymm0  /* B[i-1 .. i+2] */
    vmovupd (%rcx,%rax,8), %ymm1    /* B[i   .. i+3] */
    vmovupd 8(%rcx,%rax,8), %ymm2   /* B[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vdivpd  %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rax,8)    /* A[i .. i+3]   */
    addq    $4, %rax
    jmp     4b
5:
    cmpq    %r8, %rax
    jg      6f
    vmovsd  -8(%rcx,%rax,8), %xmm0  /* B[i-1] */
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)    /* A[i] */
    incq    %rax
    jmp     5b
6:
    decq    %rdi
    jnz     .Ltstep

.Ldone:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8, "aM", @progbits, 8
    .align 8
.LC3:
    .double 3.0
