/*
 * void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
 *
 * Computes: y = alpha * A * x + beta * B * x
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = alpha
 *   rdx = beta
 *   rcx = A
 *   r8  = B
 *   r9  = tmp
 *   [rsp+8]  = x
 *   [rsp+16] = y
 *
 * Return value: none
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    /*
     * Prologue: push saved registers, set up frame pointer
     * We'll use rdi (n), and load alpha, beta into registers.
     *
     * Registers:
     *   rdi = n
     *   rsi = alpha
     *   rdx = beta
     *   rcx = A
     *   r8  = B
     *   r9  = tmp
     *   x is at [rsp+8+40] = [rsp+48] after we push our saved regs
     *   y is at [rsp+16+40] = [rsp+56] after we push our saved regs
     */

    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp          /* extra space, aligned */

    /* Save alpha and beta in memory (they're in rsi and rdx, which we need for pointers) */
    movsd  %rsi, -8(%rbp)     /* alpha */
    movsd  %rdx, -16(%rbp)    /* beta */

    /*
     * Load x and y pointers from stack.
     * After our pushes (rbp, rbx, r12-r15 = 5 pushes + rbp push = 6 pushes = 48 bytes)
     * and sub $16, rsp is at original rsp - 48 - 16 = original rsp - 64
     * Original stack: [rsp]=return addr, [rsp+8]=x, [rsp+16]=y
     * So x is at [rbp+8+48-16]... let me just compute carefully.
     *
     * Actually, let's be more careful:
     * On entry:
     *   [rsp+0]  = return address
     *   [rsp+8]  = x pointer
     *   [rsp+16] = y pointer
     *
     * We push rbp: rsp -= 8, [rsp] = old rbp
     * We set rbp = rsp
     * We push rbx, r12, r13, r14, r15: 5 more pushes, rsp -= 40
     * We sub $16, %rsp: rsp -= 16
     *
     * So rbp points to the saved rbp.
     * x is at [rbp + 8 + 40 + 16] = [rbp + 64]? No...
     *
     * Let's think again:
     * Original rsp = S
     * [S+0] = ret
     * [S+8] = x
     * [S+16] = y
     *
     * After push rbp: rsp = S-8, [S-8] = old_rbp, rbp = S-8
     * After 5 more pushes (rbx, r12, r13, r14, r15): rsp = S-8-40 = S-48
     * After sub $16: rsp = S-48-16 = S-64
     *
     * rbp = S-8
     * x is at S+8 = rbp + 16
     * y is at S+16 = rbp + 24
     */
    mov    (%rbp+16), %r12    /* x */
    mov    (%rbp+24), %r13    /* y */

    /*
     * Now we have:
     *   rdi = n
     *   rsi = alpha (saved at -8(%rbp))
     *   rdx = beta (saved at -16(%rbp))
     *   rcx = A
     *   r8  = B
     *   r9  = tmp
     *   r12 = x
     *   r13 = y
     *
     * Algorithm:
     * 1. Compute tmp = A * x
     * 2. Compute y = alpha * tmp + beta * B * x
     *
     * Step 1: For each row i of A:
     *   tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
     *
     * Step 2: For each row i of B:
     *   y[i] = alpha * tmp[i] + sum_{j=0}^{n-1} B[i*n+j] * x[j] * beta
     *
     * We can do this in a single loop over rows, computing the dot product for row i of A
     * to store in tmp[i], then computing the dot product for row i of B and combining.
     */

    /* Load n into a general-purpose register for comparison */
    mov    %rdi, %r14          /* r14 = n */
    cmp    $0, %r14
    je     .Lend

    /* We'll use a loop counter i from 0 to n-1 */
    xor    %rax, %rax          /* i = 0 */

.Louter_loop:
    /*
     * For row i:
     *   Compute dot product of A's row i with x -> accum in xmm0
     *   Compute dot product of B's row i with x -> accum in xmm1
     *
     * A row i starts at A + i*n
     * B row i starts at B + i*n
     *
     * Inner loop over j from 0 to n-1:
     *   acc_a += A[i*n + j] * x[j]
     *   acc_b += B[i*n + j] * x[j]
     */

    /* Set up pointers for row i of A and B */
    mov    %rcx, %rbx          /* rbx = A + i*n (we'll update i*n each outer iter) */
    mov    %r8, %r15           /* r15 = B + i*n */

    /* Compute i*n: rax * r14 */
    mov    %rax, %r11
    imul   %r14, %r11
    add    %r11, %rbx          /* rbx = A + i*n */
    add    %r11, %r15          /* r15 = B + i*n */

    /* Initialize accumulators */
    pxor   %xmm0, %xmm0        /* acc_a = 0.0 */
    pxor   %xmm1, %xmm1        /* acc_b = 0.0 */

    /* Inner loop: j from 0 to n-1 */
    xor    %rcx, %rcx          /* j = 0 */

.Linner_loop:
    /*
     * Load x[j] once, use for both A and B.
     * A[i*n+j] is at [rbx + rcx*8]
     * B[i*n+j] is at [r15 + rcx*8]
     * x[j] is at [r12 + rcx*8]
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
     * Now xmm0 = A*x row i, xmm1 = B*x row i
     *
     * tmp[i] = xmm0
     * y[i] = alpha * xmm0 + beta * xmm1
     */
    movsd  %xmm0, (%r9,%rax,8)     /* tmp[i] = acc_a */

    /* Load alpha and beta */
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
    /* Epilogue */
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size gesummv, .-gesummv
