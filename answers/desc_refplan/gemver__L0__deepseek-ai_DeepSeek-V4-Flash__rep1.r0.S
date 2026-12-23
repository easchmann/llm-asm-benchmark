    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          /* align stack */

    /* Load pointers from stack offsets */
    movq 16(%rbp), %r10    /* w */
    movq 24(%rbp), %r11    /* x */
    movq 32(%rbp), %rbx    /* y */
    movq 40(%rbp), %r12    /* z */

    /* Keep alpha in xmm6 (callee-saved) and beta in xmm7 */
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    /* r13 = row pointer for A, r14 = i index, r15 = n & -4 */
    movq %rsi, %r13
    xorl %r14d, %r14d      /* i = 0 */
    movq %rdi, %rax
    andq $-4, %rax
    movq %rax, %r15

    /* Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
L1_row_loop:
    cmpq %rdi, %r14
    jge L1_done

    /* Load u1[i], u2[i] and broadcast */
    vmovsd (%rdx,%r14,8), %xmm0
    vmovsd (%r8,%r14,8), %xmm1
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    xorl %eax, %eax        /* j = 0 */

L1_col_loop:
    cmpq %r15, %rax
    jge L1_scalar_tail

    /* vector: 4 columns */
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5    /* v1[j..j+3] */
    vmovupd (%r9,%rax,8), %ymm6     /* v2[j..j+3] */

    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmulpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm4, %ymm6, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)

    addq $4, %rax
    jmp L1_col_loop

L1_scalar_tail:
    cmpq %rdi, %rax
    jge L1_next_row

L1_scalar:
    vmovsd (%r13,%rax,8), %xmm4
    vmovsd (%rcx,%rax,8), %xmm5
    vmovsd (%r9,%rax,8), %xmm6
    vfmadd231sd %xmm2, %xmm5, %xmm4
    vfmadd231sd %xmm3, %xmm6, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jl L1_scalar

L1_next_row:
    addq $8, %rdx          /* u1++ */
    addq $8, %r8           /* u2++ */
    addq %rdi, %r13        /* A += n */
    incq %r14
    jmp L1_row_loop

L1_done:
    /* Reset u1/u2 to start (need original pointers for later? Actually not needed) */
    /* Restore r13 to A start */
    movq %rsi, %r13

    /* Step 2: x[i] += beta * sum_j A[j][i]*y[j]  (i.e., x += beta * A^T y) */
    xorl %r14d, %r14d      /* i for x index */

L2_i_loop:
    cmpq %rdi, %r14
    jge L2_done

    /* compute dot product for x[i] */
    vxorpd %ymm0, %ymm0, %ymm0   /* sum = 0 */
    xorl %eax, %eax              /* j = 0 */

L2_j_loop:
    cmpq %r15, %rax
    jge L2_scalar_tail

    /* vector: 4 rows */
    vmovupd (%r13,%rax,8), %ymm1    /* A[j][i]? careful: we need column i */
    /* But we're iterating over rows j, so we need A[j*n + i] */
    /* r13 currently points to row 0 of A; we keep it, and use row index r14 */
    /* So address = r13 + j*n + i */
    /* We have to compute that. We'll do row pointer separately. */

    /* Better: set r15 pointer to A + j*n + i */
    /* But let's do it simpler: we'll iterate rows j and update x[i] += beta*y[j]*A[j][i] */
    /* We'll set r13b to A + j*n + i */
    /* Let's compute in a register: use rdx for row pointer */
    movq %r13, %rdx
    movq %rax, %rcx
    imulq %rdi, %rcx
    addq %rcx, %rdx
    addq %r14, %rdx          /* rdx = A + j*n + i */

    vmovupd (%rdx), %ymm2    /* A[j][i..i+3] but we need column i only for scalar */
    /* That's wrong - we need A[j][i] for each j, not a vector over columns */
    /* The plan says: x[c] += t * A[r][c] with t = beta*y[r] — that is: for each row r, broadcast t, then vector over columns. So we do row-outer loop. */

    /* I realize the plan was correct: outer loop over rows, inner loop over columns. Let's abandon this part carefully. */

    /* Redo step 2 properly */
    /* Reset and do row-outer loop */

    /* But we've already written partially. Let's go back and rewrite the whole step 2. */

    /* We'll jump from here. */

    /* Rewriting clean step 2 below */
    jmp L2_rewrite

L2_scalar_tail:
    /* not used */
    jmp L2_done

L2_rewrite:
    /* Step 2: for each row r (0..n-1) */
    /* t = beta * y[r]; x[c] += t * A[r][c] for all c */
    xorl %r14d, %r14d
L2_row:
    cmpq %rdi, %r14
    jge L2_done

    vmovsd (%rbx,%r14,8), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0    /* beta * y[r] */
    vbroadcastsd %xmm0, %ymm2

    xorl %eax, %eax
L2_col:
    cmpq %r15, %rax
    jge L2_tail

    vmovupd (%r13,%rax,8), %ymm3   /* A[r][c..c+3] */
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq $4, %rax
    jmp L2_col

L2_tail:
    cmpq %rdi, %rax
    jge L2_next_row

L2_scalar_col:
    vmovsd (%r13,%rax,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd (%r11,%rax,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jl L2_scalar_col

L2_next_row:
    addq %rdi, %r13        /* A row += n */
    incq %r14
    jmp L2_row

L2_done:
    /* Step 3: x[i] += z[i] */
    xorl %eax, %eax
L3_loop:
    cmpq %r15, %rax
    jge L3_tail

    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)

    addq $4, %rax
    jmp L3_loop

L3_tail:
    cmpq %rdi, %rax
    jge L3_done

L3_scalar:
    vmovsd (%r11,%rax,8), %xmm0
    vmovsd (%r12,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jl L3_scalar

L3_done:
    /* Step 4: w[i] = w[i] + alpha * dot(A[i][*], x) */
    movq %rsi, %r13        /* reset A */
    xorl %r14d, %r14d
L4_row:
    cmpq %rdi, %r14
    jge L4_done

    /* dot product over columns */
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
L4_col:
    cmpq %r15, %rax
    jge L4_reduce

    vmovupd (%r13,%rax,8), %ymm1   /* A[r][c..c+3] */
    vmovupd (%r11,%rax,8), %ymm2   /* x[c..c+3] */
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %rax
    jmp L4_col

L4_reduce:
    /* Reduce ymm0 to a scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* scalar tail */
    cmpq %rdi, %rax
    jge L4_add

L4_scalar:
    vmovsd (%r13,%rax,8), %xmm1
    vmovsd (%r11,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rax
    cmpq %rdi, %rax
    jl L4_scalar

L4_add:
    /* w[i] += alpha * dot */
    vmulsd %xmm6, %xmm0, %xmm0
    vmovsd (%r10,%r14,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%r14,8)

    addq %rdi, %r13
    incq %r14
    jmp L4_row

L4_done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size gemver, .-gemver
