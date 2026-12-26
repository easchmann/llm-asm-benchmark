    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp

    /* Save alpha and beta on the stack */
    movsd  %rsi, -8(%rbp)      /* alpha */
    movsd  %rdx, -16(%rbp)     /* beta */

    /* Load x and y pointers from the original stack frame */
    /* At function entry:
       [orig_rsp+0]  = return address
       [orig_rsp+8]  = x
       [orig_rsp+16] = y
       After push rbp: rbp = orig_rsp - 8
       So x is at rbp + 16
       y is at rbp + 24
    */
    mov    16(%rbp), %r12      /* r12 = x */
    mov    24(%rbp), %r13      /* r13 = y */

    /*
     * Now:
     *   rdi = n
     *   rcx = A
     *   r8  = B
     *   r9  = tmp
     *   r12 = x
     *   r13 = y
     *   -8(%rbp) = alpha
     *   -16(%rbp) = beta
     */

    mov    %rdi, %r14          /* r14 = n */
    cmp    $0, %r14
    je     .Lend

    xor    %rax, %rax          /* i = 0 (row index) */

.Louter_loop:
    /*
     * For row i:
     *   Compute dot(A_row_i, x) -> acc_a (xmm0)
     *   Compute dot(B_row_i, x) -> acc_b (xmm1)
     *   tmp[i] = acc_a
     *   y[i] = alpha * acc_a + beta * acc_b
     */

    /* Compute offset = i * n * 8 bytes for A and B rows */
    mov    %rax, %r11
    imul   %r14, %r11          /* r11 = i * n */
    lea    (%rcx,%r11,8), %rbx   /* rbx = A + i*n elements */
    lea    (%r8,%r11,8), %r15    /* r15 = B + i*n elements */

    /* Initialize accumulators */
    pxor   %xmm0, %xmm0        /* acc_a = 0.0 */
    pxor   %xmm1, %xmm1        /* acc_b = 0.0 */

    /* Inner loop over j = 0 to n-1 */
    xor    %rcx, %rcx          /* j = 0 */

.Linner_loop:
    /*
     * x[j] is at [r12 + rcx*8]
     * A[i*n+j] is at [rbx + rcx*8]
     * B[i*n+j] is at [r15 + rcx*8]
     */
    movsd  (%r12,%rcx,8), %xmm2    /* x[j] */
    movsd  (%rbx,%rcx,8), %xmm3    /* A[i*n+j] */
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0             /* acc_a += A[i*n+j]*x[j] */

    movsd  (%r15,%rcx,8), %xmm3    /* B[i*n+j] */
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1             /* acc_b += B[i*n+j]*x[j] */

    inc    %rcx
    cmp    %r14, %rcx
    jl     .Linner_loop

    /*
     * xmm0 = A*x row i
     * xmm1 = B*x row i
     *
     * tmp[i] = xmm0
     * y[i] = alpha * xmm0 + beta * xmm1
     */
    movsd  %xmm0, (%r9,%rax,8)     /* tmp[i] = acc_a */

    movsd  -8(%rbp), %xmm2          /* alpha */
    mulsd  %xmm0, %xmm2             /* alpha * acc_a */
    movsd  -16(%rbp), %xmm3         /* beta */
    mulsd  %xmm1, %xmm3             /* beta * acc_b */
    addsd  %xmm3, %xmm2             /* alpha*acc_a + beta*acc_b */
    movsd  %xmm2, (%r13,%rax,8)    /* y[i] = result */

    /* Next row */
    inc    %rax
    cmp    %r14, %rax
    jl     .Louter_loop

.Lend:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size gesummv, .-gesummv
