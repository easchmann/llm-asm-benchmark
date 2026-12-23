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

    /* r9 = n, rbx = m & -4, r12 = 8*n, r13 = 8*m */
    movq    %rdi, %r9
    movq    %rsi, %rbx
    andq    $-4, %rbx

    movq    %rdx, %r14          /* r14 = C base */
    movq    %rcx, %r15          /* r15 = A base */

    imulq   $8, %rdi, %r12      /* r12 = 8*n */
    shlq    $3, %rsi
    movq    %rsi, %r13          /* r13 = 8*m */

    /* Outer loop over i */
    xorq    %rdx, %rdx          /* rdx = i (row index) */
L_outer:
    cmpq    %rdx, %r9
    jge     L_done_outer

    /* Point to row A[i] */
    movq    %r15, %rax
    imulq   %r13, %rdx, %rcx    /* rcx = i*8*m */
    addq    %rcx, %rax          /* rax = A + i*8*m */

    /* Point to C[i] */
    movq    %r14, %r8
    imulq   %r12, %rdx, %rcx    /* rcx = i*8*n */
    addq    %rcx, %r8           /* r8 = C + i*8*n */

    /* Inner loop over j <= i */
    xorq    %r11, %r11          /* r11 = j */
L_inner:
    cmpq    %r11, %rdx
    jg      L_done_inner

    /* Compute dot product sum_{k=0}^{m-1} A[i][k] * A[j][k] */
    /* A[j] = A + j*8*m */
    movq    %r15, %rsi
    imulq   %r13, %r11, %rcx    /* rcx = j*8*m */
    addq    %rcx, %rsi          /* rsi = A + j*8*m */

    /* ymm2 = accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Vector part: k = 0 to rbx step 4 */
    xorq    %rcx, %rcx          /* k = 0 */
    cmpq    %rcx, %rbx
    jle     L_scalar_part

L_vector_loop:
    vmovupd (%rax,%rcx,8), %ymm3
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    $4, %rcx
    cmpq    %rcx, %rbx
    jg      L_vector_loop

L_scalar_part:
    /* Reduce vector to scalar */
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovddup %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    /* Scalar tail: k from rbx to m */
    movq    %rbx, %rcx          /* rcx = k = rbx */
    movq    %r13, %rdi          /* rdi = 8*m for end comparison */
    shrq    $3, %rdi            /* rdi = m */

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
    /* C[i][j] = beta * C[i][j] + alpha * d */
    movsd   (%r8,%r11,8), %xmm3
    mulsd   %xmm1, %xmm3        /* beta * C[i][j] */
    mulsd   %xmm0, %xmm2        /* alpha * d */
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8,%r11,8)

    incq    %r11
    jmp     L_inner

L_done_inner:
    incq    %rdx
    jmp     L_outer

L_done_outer:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
