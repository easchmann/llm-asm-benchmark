    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    vzeroupper

    /* Preserve callee-saved registers if needed */
    movq    %rdi, %r9           /* r9 = n */
    movq    %rsi, %rbx          /* rbx = m & -4 (for vector count) */
    andq    $-4, %rbx

    movq    %rdx, %r10          /* r10 = C pointer (matrix base) */
    movq    %rcx, %r11          /* r11 = A pointer (matrix base) */

    /* Prepare row offset increments */
    /* C row stride = 8*n */
    imulq   $8, %rdi, %r12      /* r12 = 8*n */
    /* A row stride = 8*m */
    shlq    $3, %rsi            /* rsi = 8*m */
    movq    %rsi, %r13          /* r13 = 8*m */

    /* Outer loop over i */
    xorq    %rdx, %rdx          /* rdx = i (row index) */
L_outer:
    cmpq    %rdx, %r9           /* i >= n? */
    jge     L_done_outer

    /* Point to row A[i] */
    movq    %r11, %rax          /* rax = A base */
    imulq   %rsi, %rdx, %r8     /* r8 = i * 8*m */
    addq    %r8, %rax           /* rax = A + i*8*m */

    /* Point to C[i] */
    movq    %r10, %r8           /* r8 = C base */
    imulq   %r12, %rdx, %rcx    /* rcx = i * 8*n */
    addq    %rcx, %r8           /* r8 = C + i*8*n */

    /* Inner loop over j <= i */
    xorq    %r15, %r15          /* r15 = j */
L_inner:
    cmpq    %r15, %rdx          /* j > i? */
    jg      L_done_inner

    /* Compute dot product sum_{k=0}^{m-1} A[i][k] * A[j][k] */
    /* j starts from 0, we use A row j pointer = A + j*8*m */
    movq    %r11, %rsi
    imulq   %r13, %r15, %r14    /* r14 = j*8*m */
    addq    %r14, %rsi          /* rsi = A + j*8*m */

    /* ymm2 = accumulation vector */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Vector part: k = 0 to rbx step 4 */
    xorq    %rcx, %rcx          /* k = 0 */
    cmpq    %rcx, %rbx
    jle     L_scalar_part

L_vector_loop:
    /* Load A[i][k:k+3] into ymm3 */
    vmovupd (%rax,%rcx,8), %ymm3
    /* Load A[j][k:k+3] into ymm4 */
    vmovupd (%rsi,%rcx,8), %ymm4
    /* Multiply and accumulate */
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    $4, %rcx
    cmpq    %rcx, %rbx
    jg      L_vector_loop

L_scalar_part:
    /* Reduce vector to scalar, sum four lanes */
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovddup %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2  /* scalar in xmm2[0] */

    /* Scalar tail: k from rbx to m */
    cmpq    %rbx, %r13
    je      L_dot_complete       /* if m == rbx (already multiple of 4) */

    movq    %rbx, %rcx          /* k = rbx */
    movq    %r13, %rdi          /* rdi = 8*m (for end) */

L_scalar_loop:
    cmpq    %rcx, %rdi
    jle     L_dot_complete
    movsd   (%rax,%rcx,8), %xmm3
    movsd   (%rsi,%rcx,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %rcx
    jmp     L_scalar_loop

L_dot_complete:
    /* Compute C[i][j] = beta * C[i][j] + alpha * d */
    /* Load C[i][j] */
    movsd   (%r8,%r15,8), %xmm3
    /* beta * C[i][j] */
    mulsd   %xmm1, %xmm3
    /* alpha * d */
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm3
    /* Store result */
    movsd   %xmm3, (%r8,%r15,8)

    /* Advance j */
    incq    %r15
    jmp     L_inner

L_done_inner:
    /* Next i */
    incq    %rdx
    jmp     L_outer

L_done_outer:
    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
