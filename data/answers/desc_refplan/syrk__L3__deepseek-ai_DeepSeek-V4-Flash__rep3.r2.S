    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    /* Save arguments */
    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = m */
    movq    %rdx, %r14          /* r14 = C pointer */
    movq    %rcx, %r15          /* r15 = A pointer */
    
    /* Compute constants */
    movq    %r13, %rbx          /* rbx = m */
    andq    $-4, %rbx           /* rbx = m & -4 (vector count) */
    
    /* rdi = 8*n (row stride for C) */
    movq    %r12, %rdi
    shlq    $3, %rdi
    
    /* rsi = 8*m (row stride for A) */
    movq    %r13, %rsi
    shlq    $3, %rsi

    /* Outer loop over i = 0 to n-1 */
    xorq    %rcx, %rcx          /* rcx = i */
L_outer:
    cmpq    %r12, %rcx          /* if i >= n, done */
    jge     L_done

    /* Compute A[i] pointer = A + i*8*m */
    movq    %r15, %rax          /* rax = A */
    imulq   %rsi, %rcx, %rdx    /* rdx = i*8*m */
    addq    %rdx, %rax          /* rax = A + i*8*m (row i) */
    
    /* Compute C[i] pointer = C + i*8*n */
    movq    %r14, %rdx          /* rdx = C */
    imulq   %rdi, %rcx, %r8     /* r8 = i*8*n */
    addq    %r8, %rdx           /* rdx = C + i*8*n (row i) */

    /* Inner loop over j = 0 to i */
    xorq    %r11, %r11          /* r11 = j */
L_inner:
    cmpq    %rcx, %r11          /* if j > i, exit inner */
    jg      L_next_i

    /* Compute A[j] pointer = A + j*8*m */
    movq    %r15, %r9           /* r9 = A */
    imulq   %rsi, %r11, %r10    /* r10 = j*8*m */
    addq    %r10, %r9           /* r9 = A + j*8*m (row j) */

    /* Compute dot product: sum A[i][k] * A[j][k] for k=0..m-1 */
    vxorpd  %ymm2, %ymm2, %ymm2 /* ymm2 = accumulator */
    
    /* Vector part: k = 0 to rbx-1 step 4 */
    xorq    %r8, %r8            /* r8 = k */
    cmpq    %rbx, %r8
    jge     L_scalar_part

L_vector_loop:
    vmovupd (%rax,%r8,8), %ymm3   /* A[i][k..k+3] */
    vmovupd (%r9,%r8,8), %ymm4    /* A[j][k..k+3] */
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %r8
    cmpq    %rbx, %r8
    jl      L_vector_loop

    /* Reduce ymm2 to scalar in xmm2 */
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovddup %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2   /* xmm2 = dot product (scalar part) */

L_scalar_part:
    /* Scalar tail: k = rbx to m-1 */
    movq    %rbx, %r8
    cmpq    %r13, %r8
    jge     L_dot_complete

L_scalar_loop:
    movsd   (%rax,%r8,8), %xmm3   /* A[i][k] */
    movsd   (%r9,%r8,8), %xmm4    /* A[j][k] */
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %r8
    cmpq    %r13, %r8
    jl      L_scalar_loop

L_dot_complete:
    /* C[i][j] = beta * C[i][j] + alpha * dot */
    movsd   (%rdx,%r11,8), %xmm3  /* C[i][j] */
    mulsd   %xmm1, %xmm3          /* beta * C[i][j] */
    mulsd   %xmm0, %xmm2          /* alpha * dot */
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx,%r11,8)  /* store result */

    incq    %r11
    jmp     L_inner

L_next_i:
    incq    %rcx                 /* i++ */
    jmp     L_outer

L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
