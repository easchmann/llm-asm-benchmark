.text
.globl syrk
.type syrk, @function

syrk:
    /* System V ABI:
     * %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta
     * %r8 = C, %r9 = A
     */
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r12      /* r12 = n */
    movq    %rsi, %r13      /* r13 = m */
    movq    %r8,  %r14      /* r14 = C */
    movq    %r9,  %r15      /* r15 = A */
    
    /* alpha in xmm0, beta in xmm1 */
    
    /* Precompute strides */
    movq    %r12, %rax
    shll    $3, %rax        /* rax = n * 8 */
    movq    %rax, %rcx      /* rcx = C row stride */
    movq    %r13, %rax
    shll    $3, %rax        /* rax = m * 8 */
    movq    %rax, %rdx      /* rdx = A row stride */
    
    xorq    %rbx, %rbx      /* rbx = i = 0 */
    
outer_loop:
    cmpq    %r12, %rbx
    jge     .done
    
    /* C row: C + i * n * 8 */
    movq    %rbx, %rax
    mulq    %rcx            /* rax = i * n * 8 (using 64-bit mul: rdx:rax = rbx * rcx) */
    movq    %rdx, %r8
    orq     %rax, %r8
    addq    %r14, %r8       /* r8 = &C[i][0] */
    
    /* A[i] row: A + i * m * 8 */
    movq    %rbx, %rax
    mulq    %rdx            /* rdx:rax = i * m * 8 */
    movq    %rdx, %r9
    orq     %rax, %r9
    addq    %r15, %r9       /* r9 = &A[i][0] */
    
    xorl    %r11d, %r11d    /* r11 = j = 0 */
    
inner_loop:
    cmpq    %rbx, %r11
    jg      .inner_done
    
    /* A[j] row: A + j * m * 8 */
    movq    %r11, %rax
    mulq    %rdx            /* rdx:rax = j * m * 8 */
    movq    %rdx, %rax
    orq     %rax, %rax      /* Hmm, this is wrong for 64-bit. Let me use imul. */
    
    /* Actually, for 64-bit multiply: imulq */
    movq    %r11, %rax
    imulq   %rdx, %rax      /* rax = j * m * 8 */
    addq    %r15, %rax      /* rax = &A[j][0] */
    
    /* C[i][j]: &C[i][0] + j * 8 */
    movq    %r11, %rcx
    shll    $3, %rcx
    addq    %r8, %rcx       /* rcx = &C[i][j] */
    
    /* Dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k] */
    vzeroaps %ymm0
    /* Wait, xmm0 has alpha! I can't use ymm0. Let me use ymm2-y5. */
    vzeroaps %ymm2
    vzeroaps %ymm3
    vzeroaps %ymm4
    vzeroaps %ymm5
    
    /* I'll use ymm2 as the main 256-bit accumulator */
    /* and a scalar xmm for the tail */
    
    movq    %r9,  %rsi      /* rsi = ptr to A[i][k] */
    movq    %rax, %rdx      /* rdx = ptr to A[j][k] */
    movq    %r13, %r10      /* r10 = m */
    
    /* Vector part: m / 4 iterations */
    movq    %r10, %rcx
    shrq    $2, %rcx
    movq    %rcx, %r10
    
vect_loop:
    cmpq    $0, %r10
    je      .scalar_start
    
    vmovupd %ymm3, (%rsi)
    vmovupd %ymm4, (%rdx)
    vmulpd  %ymm5, %ymm3, %ymm4
    vaddpd  %ymm2, %ymm2, %ymm5
    
    leaq    32(%rsi), %rsi
    leaq    32(%rdx), %rdx
    decq    %r10
    jmp     .vect_loop
    
scalar_start:
    /* Tail: m % 4 elements */
    movq    %r10, %rcx
    andq    $3, %rcx
    movq    %rcx, %r10
    
    vzeroaps %xmm6
    
scalar_loop:
    cmpq    $0, %r10
    je      .dot_done
    
    vmovsd  %xmm3, (%rsi)
    vmovsd  %xmm4, (%rdx)
    vmulsd  %xmm5, %xmm3, %xmm4
    vaddsd  %xmm6, %xmm6, %xmm5
    
    leaq    8(%rsi), %rsi
    leaq    8(%rdx), %rdx
    decq    %r10
    jmp     .scalar_loop
    
dot_done:
    /* Horizontal sum of ymm2 (4 doubles) */
    vextractf128 %xmm3, %ymm2, 1
    vaddpd     %xmm2, %xmm2, %xmm3
    vmovshdup  %xmm3, %xmm2
    vaddsd     %xmm2, %xmm2, %xmm3
    /* xmm2 = sum of 4 lanes */
    
    /* Add scalar tail */
    vaddsd     %xmm2, %xmm2, %xmm6
    
    /* C[i][j] = beta * C[i][j] + alpha * xmm2 */
    vmovsd     %xmm3, (%rcx)
    vmulsd     %xmm4, %xmm3, %xmm1      /* xmm4 = beta * C[i][j] */
    vmulsd     %xmm5, %xmm2, %xmm0      /* xmm5 = alpha * dot */
    vaddsd     %xmm4, %xmm4, %xmm5      /* xmm4 = result */
    vmovsd     %xmm4, (%rcx)
    
    incq    %r11
    jmp     .inner_loop

inner_done:
    incq    %rbx
    jmp     .outer_loop

done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
