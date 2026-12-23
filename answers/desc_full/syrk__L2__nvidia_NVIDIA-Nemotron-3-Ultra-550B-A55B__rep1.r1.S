.text
.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A */
    movq    %rdi, %r8          /* n */
    movq    %rsi, %r9          /* m */
    /* alpha in xmm0, beta in xmm1 */
    /* C in rdx, A in rcx */

    xorq    %r10, %r10         /* i = 0 */
.loop_i:
    cmpq    %r8, %r10
    jge     .end_i

    /* Compute base pointers for row i of A and C */
    imulq   %r9, %r10, %r11    /* %r11 = i * m */
    imulq   %r8, %r10, %r12    /* %r12 = i * n */
    shlq    $3, %r11           /* *8 */
    shlq    $3, %r12
    addq    %rcx, %r11         /* %r11 = A + i*m*8 */
    addq    %rdx, %r12         /* %r12 = C + i*n*8 */

    xorq    %r13, %r13         /* j = 0 */
.loop_j:
    cmpq    %r10, %r13
    jg      .end_j             /* if j > i, done with this i */

    /* Compute base pointer for row j of A */
    movq    %r13, %rax
    imulq   %r9, %rax          /* %rax = j * m */
    shlq    $3, %rax
    addq    %rcx, %rax         /* %rax = A + j*m*8 */

    /* Dot product of row i and row j */
    xorpd   %xmm2, %xmm2       /* accumulator = 0 */
    xorq    %r14, %r14         /* k = 0 */

    /* Vectorized loop (2 doubles per iteration) */
    movq    %r9, %r15
    shrq    $1, %r15           /* %r15 = m / 2 */
    testq   %r15, %r15
    jz      .after_vector

.vector_loop:
    movupd  (%r11,%r14,8), %xmm3
    movupd  (%rax,%r14,8), %xmm4
    mulpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm2
    addq    $2, %r14
    decq    %r15
    jnz     .vector_loop

.after_vector:
    /* Horizontal sum of xmm2 -> xmm2 (low 64 bits) */
    movhlps %xmm2, %xmm3       /* xmm3 = high 64 bits of xmm2 */
    addsd   %xmm3, %xmm2       /* xmm2 = sum */

    /* Scalar remainder loop */
    movq    %r9, %r15
    andq    $1, %r15           /* %r15 = m % 2 */
    testq   %r15, %r15
    jz      .after_scalar

.scalar_loop:
    movsd   (%r11,%r14,8), %xmm3
    movsd   (%rax,%r14,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %r14
    decq    %r15
    jnz     .scalar_loop

.after_scalar:
    /* xmm2 now holds the dot product */
    /* Load C[i][j] */
    movsd   (%r12,%r13,8), %xmm3
    /* beta * C[i][j] */
    mulsd   %xmm1, %xmm3
    /* alpha * dot */
    mulsd   %xmm0, %xmm2
    /* result = alpha*dot + beta*C */
    addsd   %xmm3, %xmm2
    /* Store back */
    movsd   %xmm2, (%r12,%r13,8)

    incq    %r13
    jmp     .loop_j

.end_j:
    incq    %r10
    jmp     .loop_i

.end_i:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
