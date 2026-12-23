.text
.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) from stack before pushing callee-saved regs */
    movq    8(%rsp), %r10           /* r */

    /* Save callee-saved registers we will use */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register assignment:
       %rdi = m, %rsi = n, %rdx = A (save to %r12), %rcx = s,
       %r8  = q, %r9  = p, %r10 = r
       %r11 = m4 (largest multiple of 4 <= m)
       %r12 = A_base
       %r13 = m8 (m * 8)
       %r14 = i (outer loop index)
       %r15 = row_ptr (current row of A)
       %rax = j (inner loop index) */

    movq    %rdx, %r12              /* A_base */
    movq    %rdi, %r11
    andq    $-4, %r11               /* m4 = m & -4 */
    movq    %rdi, %r13
    shlq    $3, %r13                /* m8 = m * 8 */

    /* ================================================================
       Part 1: s = A^T * r
       Zero s (size m)
    ================================================================ */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              /* j = 0 */
zero_s_vec:
    cmpq    %rax, %r11
    jge     zero_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     zero_s_vec
zero_s_scalar:
    cmpq    %rax, %rdi
    jge     zero_s_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     zero_s_scalar
zero_s_done:

    /* Main loop over rows i */
    movq    %r12, %r15              /* row_ptr = A */
    xorq    %r14, %r14              /* i = 0 */
outer1:
    cmpq    %r14, %rsi
    jge     outer1_done

    /* Broadcast r[i] */
    vmovsd  (%r10,%r14,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Inner loop over columns j (vectorized) */
    xorq    %rax, %rax              /* j = 0 */
inner1_vec:
    cmpq    %rax, %r11
    jge     inner1_scalar
    vmovupd (%r15,%rax,8), %ymm0    /* load 4 elements of A[i, j:j+3] */
    vmulpd  %ymm1, %ymm0, %ymm0     /* multiply by r[i] */
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0  /* add to s[j:j+3] */
    vmovupd %ymm0, (%rcx,%rax,8)    /* store back */
    addq    $4, %rax
    jmp     inner1_vec

inner1_scalar:
    cmpq    %rax, %rdi
    jge     inner1_done
    vmovsd  (%r15,%rax,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     inner1_scalar
inner1_done:

    /* Next row */
    addq    %r13, %r15              /* row_ptr += m*8 */
    incq    %r14
    jmp     outer1
outer1_done:

    /* ================================================================
       Part 2: q = A * p
       Zero q (size n)
    ================================================================ */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rdx
    andq    $-4, %rdx               /* n4 = n & -4 */
    xorq    %rax, %rax              /* i = 0 */
zero_q_vec:
    cmpq    %rax, %rdx
    jge     zero_q_scalar
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     zero_q_vec
zero_q_scalar:
    cmpq    %rax, %rsi
    jge     zero_q_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     zero_q_scalar
zero_q_done:

    /* Main loop over rows i */
    movq    %r12, %r15              /* row_ptr = A */
    xorq    %r14, %r14              /* i = 0 */
outer2:
    cmpq    %r14, %rsi
    jge     outer2_done

    /* Vector accumulator for 4 lanes, scalar accumulator for remainder */
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %xmm6, %xmm6, %xmm6     /* scalar sum in low 64 bits */

    /* Inner loop over columns j (vectorized) */
    xorq    %rax, %rax              /* j = 0 */
inner2_vec:
    cmpq    %rax, %r11
    jge     inner2_scalar
    vmovupd (%r9,%rax,8), %ymm0     /* load 4 elements of p */
    vmovupd (%r15,%rax,8), %ymm1    /* load 4 elements of A[i, j:j+3] */
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5
    addq    $4, %rax
    jmp     inner2_vec

inner2_scalar:
    cmpq    %rax, %rdi
    jge     inner2_done
    vmovsd  (%r9,%rax,8), %xmm0
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    incq    %rax
    jmp     inner2_scalar
inner2_done:

    /* Horizontal sum of 4 lanes in ymm5 */
    vextractf128 $1, %ymm5, %xmm0   /* high 128 bits -> xmm0 */
    vaddpd  %xmm0, %xmm5, %xmm5     /* xmm5 = [lane0+lane2, lane1+lane3] */
    vhaddpd %xmm5, %xmm5, %xmm5     /* xmm5[63:0] = sum of 4 lanes */

    /* Add scalar remainder */
    vaddsd  %xmm6, %xmm5, %xmm5

    /* Store q[i] */
    vmovsd  %xmm5, (%r8,%r14,8)

    /* Next row */
    addq    %r13, %r15              /* row_ptr += m*8 */
    incq    %r14
    jmp     outer2
outer2_done:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    vzeroupper
    ret

.size bicg, .-bicg
