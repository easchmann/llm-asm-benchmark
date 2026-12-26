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
    
    /* Stack layout after pushes: rbp+16=w, rbp+24=x, rbp+32=y, rbp+40=z */
    movq 16(%rbp), %r10    /* w */
    movq 24(%rbp), %r11    /* x */
    movq 32(%rbp), %rbx    /* y */
    movq 40(%rbp), %r12    /* z */
    
    /* Save alpha in xmm14, beta in xmm15 (callee-saved) */
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15
    
    /* r13 = A pointer, r14 = i, r15 = n & -4 */
    movq %rsi, %r13
    xorl %r14d, %r14d
    movq %rdi, %rax
    andq $-4, %rax
    movq %rax, %r15
    
    /* ============ Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ============ */
L1_row:
    cmpq %rdi, %r14
    jge L1_done
    
    /* Broadcast u1[i] and u2[i] */
    vmovsd (%rdx,%r14,8), %xmm0
    vmovsd (%r8,%r14,8), %xmm1
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3
    
    xorl %eax, %eax    /* j = 0 */
    
L1_col_vec:
    cmpq %r15, %rax
    jge L1_col_scalar
    
    /* Load A[i][j..j+3], v1[j..j+3], v2[j..j+3] */
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmovupd (%r9,%rax,8), %ymm6
    
    /* Compute A += u1[i]*v1[j] + u2[i]*v2[j] */
    vmulpd %ymm2, %ymm5, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vmulpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm7, %ymm6, %ymm7
    
    vmovupd %ymm7, (%r13,%rax,8)
    
    addq $4, %rax
    jmp L1_col_vec
    
L1_col_scalar:
    cmpq %rdi, %rax
    jge L1_next_row
    
    /* Scalar tail */
    vmovsd (%r13,%rax,8), %xmm4
    vmovsd (%rcx,%rax,8), %xmm5
    vmovsd (%r9,%rax,8), %xmm6
    
    vfmadd231sd %xmm2, %xmm5, %xmm4
    vfmadd231sd %xmm3, %xmm6, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    
    incq %rax
    cmpq %rdi, %rax
    jl L1_col_scalar
    
L1_next_row:
    addq $8, %rdx       /* u1++ */
    addq $8, %r8        /* u2++ */
    addq %rdi, %r13     /* A += n */
    incq %r14
    jmp L1_row
    
L1_done:
    /* Reset A pointer to start */
    movq %rsi, %r13
    
    /* ============ Step 2: x += beta * A^T * y ============ */
    /* For each row r: t = beta*y[r], then x[c] += t*A[r][c] */
    xorl %r14d, %r14d   /* r = 0 */
    
L2_row:
    cmpq %rdi, %r14
    jge L2_done
    
    /* Compute beta * y[r] and broadcast */
    vmovsd (%rbx,%r14,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2
    
    xorl %eax, %eax     /* c = 0 */
    
L2_col_vec:
    cmpq %r15, %rax
    jge L2_col_scalar
    
    /* A[r][c..c+3] * beta*y[r] + x[c..c+3] */
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    
    addq $4, %rax
    jmp L2_col_vec
    
L2_col_scalar:
    cmpq %rdi, %rax
    jge L2_next_row
    
    vmovsd (%r13,%rax,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3   /* note: xmm0 is scalar beta*y[r] */
    vmovsd (%r11,%rax,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    
    incq %rax
    cmpq %rdi, %rax
    jl L2_col_scalar
    
L2_next_row:
    addq %rdi, %r13     /* A += n */
    incq %r14
    jmp L2_row
    
L2_done:
    /* ============ Step 3: x[i] += z[i] ============ */
    xorl %eax, %eax
    
L3_vec:
    cmpq %r15, %rax
    jge L3_scalar
    
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    
    addq $4, %rax
    jmp L3_vec
    
L3_scalar:
    cmpq %rdi, %rax
    jge L3_done
    
    vmovsd (%r11,%rax,8), %xmm0
    vmovsd (%r12,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    
    incq %rax
    cmpq %rdi, %rax
    jl L3_scalar
    
L3_done:
    /* ============ Step 4: w[i] = w[i] + alpha * dot(A[i][*], x) ============ */
    movq %rsi, %r13     /* reset A */
    xorl %r14d, %r14d   /* i = 0 */
    
L4_row:
    cmpq %rdi, %r14
    jge L4_done
    
    /* Compute dot product A[i][*] · x[*] */
    vxorpd %ymm0, %ymm0, %ymm0   /* sum = 0 */
    xorl %eax, %eax
    
L4_col_vec:
    cmpq %r15, %rax
    jge L4_reduce
    
    vmovupd (%r13,%rax,8), %ymm1   /* A[i][c..c+3] */
    vmovupd (%r11,%rax,8), %ymm2   /* x[c..c+3] */
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    
    addq $4, %rax
    jmp L4_col_vec
    
L4_reduce:
    /* Reduce ymm0 to scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    /* Scalar tail */
    cmpq %rdi, %rax
    jge L4_add
    
L4_col_scalar:
    vmovsd (%r13,%rax,8), %xmm1
    vmovsd (%r11,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rax
    cmpq %rdi, %rax
    jl L4_col_scalar
    
L4_add:
    /* w[i] += alpha * dot */
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd (%r10,%r14,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%r14,8)
    
    addq %rdi, %r13     /* A += n */
    incq %r14
    jmp L4_row
    
L4_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size gemver, .-gemver
