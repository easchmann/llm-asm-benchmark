/* x86-64 AT&T assembly for bicg */
/* Function: void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) */

    .text
    .globl bicg

bicg:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load r (7th argument) from stack */
    movq 8(%rsp), %r10          /* r = r pointer */

    /* Save arguments that will be used across loops */
    movq %rdi, %r12             /* r12 = m */
    movq %rsi, %r13             /* r13 = n */
    /* rdx = A, rcx = s, r8 = q, r9 = p, r10 = r */

    /* Zero the output vector s (m elements) */
    movq %rcx, %rax             /* rax = s */
    movq %r12, %r11             /* r11 = m */
    vxorpd %ymm0, %ymm0, %ymm0  /* ymm0 = 0.0 */
    cmpq $4, %r11
    jl  L_zero_s_tail
L_zero_s_loop:
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    subq $4, %r11
    cmpq $4, %r11
    jge L_zero_s_loop
L_zero_s_tail:
    testq %r11, %r11
    je L_zero_s_done
L_zero_s_tail_loop:
    movq $0, (%rax)             /* store double 0 */
    addq $8, %rax
    decq %r11
    jne L_zero_s_tail_loop
L_zero_s_done:

    /* Main loop over rows i = 0 .. n-1 */
    xorl %r14d, %r14d           /* i = 0 */
    /* rdx points to A[0][0] initially */

L_row_loop:
    cmpq %r13, %r14             /* i < n? */
    jge L_done

    /* Initialize q accumulators: vector and scalar */
    vxorpd %ymm1, %ymm1, %ymm1  /* ymm1 = 0 (for vector part) */
    vxorpd %xmm0, %xmm0, %xmm0  /* xmm0 = 0 (for scalar tail) */

    /* Load r[i] and broadcast */
    movsd (%r10,%r14,8), %xmm2  /* xmm2 = r[i] */
    vbroadcastsd %xmm2, %ymm2   /* ymm2 = r[i] replicated */

    /* j = 0 */
    xorl %eax, %eax

    /* Vectorized loop for j when m >= 4 */
    cmpq $4, %r12
    jl L_row_tail
    movq %r12, %rbp
    subq $4, %rbp               /* rbp = m - 4 (last index for vector) */

L_vec_loop:
    cmpq %rbp, %rax
    jg L_row_tail               /* if j > m-4, stop vector loop */

    /* Load A[i][j..j+3] */
    vmovupd (%rdx,%rax,8), %ymm3
    /* Load p[j..j+3] */
    vmovupd (%r9,%rax,8), %ymm4

    /* q accumulation: ymm1 += A * p */
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    /* s[j..j+3] += A * r[i] */
    vmulpd %ymm2, %ymm3, %ymm6
    vmovupd (%rcx,%rax,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax,8)

    addq $4, %rax
    jmp L_vec_loop

    /* Scalar tail for remaining columns */
L_row_tail:
    cmpq %r12, %rax
    jge L_row_finalize

L_scalar_tail:
    /* q scalar part: qacc += A[i][j] * p[j] */
    movsd (%rdx,%rax,8), %xmm3   /* xmm3 = A[i][j] */
    movsd (%r9,%rax,8), %xmm4    /* xmm4 = p[j] */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm0

    /* s[j] += A[i][j] * r[i] (scalar) */
    movsd (%rdx,%rax,8), %xmm5   /* reload A[i][j] */
    movsd (%rcx,%rax,8), %xmm6   /* load s[j] */
    mulsd %xmm2, %xmm5           /* A * r[i] */
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rcx,%rax,8)

    incq %rax
    jmp L_scalar_tail

L_row_finalize:
    /* Reduce ymm1 (4 doubles) to scalar and add to xmm0 */
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm8   /* ymm8 = [high128, low128] */
    vaddpd %ymm1, %ymm8, %ymm9              /* ymm9 = [a+c, b+d, ...] */
    vmovapd %ymm9, %xmm10                   /* xmm10 = [a+c, b+d] */
    vunpckhpd %xmm10, %xmm10, %xmm11        /* xmm11 = [b+d, b+d] */
    vaddsd %xmm10, %xmm11, %xmm12           /* xmm12 = a+b+c+d */
    vaddsd %xmm0, %xmm12, %xmm0             /* add scalar tail */

    /* Store q[i] */
    movsd %xmm0, (%r8,%r14,8)

    /* Advance A pointer to next row: A += m * 8 */
    movq %r12, %rax
    shlq $3, %rax               /* rax = m * 8 */
    addq %rax, %rdx

    incq %r14
    jmp L_row_loop

L_done:
    /* Restore callee-saved registers and return */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
