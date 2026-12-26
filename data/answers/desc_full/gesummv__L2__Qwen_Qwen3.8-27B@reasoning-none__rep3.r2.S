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

    /* System V calling convention:
       rdi = n
       rsi = alpha (passed in xmm0 actually? No, wait)
       
       Wait, let's re-check the System V ABI for x86-64.
       Scalar integer arguments: RDI, RSI, RDX, RCX, R8, R9
       SSE scalar arguments: XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7
       
       Function signature:
       void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
       
       Argument order:
       1. long n        -> RDI (integer)
       2. double alpha  -> XMM0 (SSE scalar)
       3. double beta   -> XMM1 (SSE scalar)
       4. const double *A -> RDX (pointer, 6th arg? No)
       
       Let's map correctly:
       1. RDI: n
       2. XMM0: alpha
       3. XMM1: beta
       4. RDX: A (pointer)
       5. RCX: B (pointer)
       6. R8: tmp (pointer)
       7. R9: x (pointer)
       8. Stack: y (pointer)
       
       So:
       n = %rdi
       alpha = %xmm0
       beta = %xmm1
       A = %rdx
       B = %rcx
       tmp = %r8
       x = %r9
       y = [orig_rsp + 8] (after return address)
    */

    /* Save alpha and beta in XMM registers or memory */
    movsd  %xmm0, -8(%rbp)      /* alpha */
    movsd  %xmm1, -16(%rbp)     /* beta */

    /* Get y from stack. 
       At function entry:
       [rsp+0] = return address
       [rsp+8] = y
       After push rbp: rbp = rsp - 8 (of original rsp)
       Wait, we did:
       push rbp
       mov rsp, rbp
       So rbp points to the saved rbp.
       The stack layout now:
       [rbp+0] = saved rbp
       [rbp+8] = return address
       [rbp+16] = y
       
       Let's verify:
       Original RSP = R0
       [R0] = ret addr
       [R0+8] = y
       
       push rbp: RSP = R0 - 8
       mov rsp, rbp: RBP = R0 - 8
       [RBP] = saved RBP
       [RBP+8] = [R0] = ret addr
       [RBP+16] = [R0+8] = y
       
       So y is at 16(%rbp)
    */
    mov    16(%rbp), %r12      /* r12 = y */

    /* Save other pointers */
    mov    %rdx, %r13          /* r13 = A */
    mov    %rcx, %r14          /* r14 = B */
    mov    %r8, %r15           /* r15 = tmp */
    mov    %r9, %rbx           /* rbx = x */
    mov    %rdi, %rax          /* rax = n */

    cmp    $0, %rax
    je     .Lend

    xor    %rdi, %rdi          /* i = 0 (row index), reusing rdi */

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
    imul   %r11, %rdi, 1       /* Wait, rdi is i. We need i*n. */
    /* Let's restart register usage to avoid confusion */
    
    /* Let's re-do register allocation */
    /* rax = n */
    /* rdi = i (row index) */
    /* r11 = i * n (element index) */
    
    mov    %rdi, %r11
    imul   %rax, %r11          /* r11 = i * n */
    
    lea    (%r13,%r11,8), %rcx   /* rcx = A + i*n */
    lea    (%r14,%r11,8), %r8    /* r8  = B + i*n */

    /* Initialize accumulators */
    pxor   %xmm0, %xmm0        /* acc_a = 0.0 */
    pxor   %xmm1, %xmm1        /* acc_b = 0.0 */

    /* Inner loop over j = 0 to n-1 */
    xor    %rdx, %rdx          /* j = 0 */

.Linner_loop:
    /*
     * x[j] is at [rbx + rdx*8]
     * A[i*n+j] is at [rcx + rdx*8]
     * B[i*n+j] is at [r8 + rdx*8]
     */
    movsd  (%rbx,%rdx,8), %xmm2    /* x[j] */
    movsd  (%rcx,%rdx,8), %xmm3    /* A[i*n+j] */
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0             /* acc_a += A[i*n+j]*x[j] */

    movsd  (%r8,%rdx,8), %xmm3     /* B[i*n+j] */
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1             /* acc_b += B[i*n+j]*x[j] */

    inc    %rdx
    cmp    %rax, %rdx
    jl     .Linner_loop

    /*
     * xmm0 = A*x row i
     * xmm1 = B*x row i
     *
     * tmp[i] = xmm0
     * y[i] = alpha * xmm0 + beta * xmm1
     */
    movsd  %xmm0, (%r15,%rdi,8)     /* tmp[i] = acc_a */

    movsd  -8(%rbp), %xmm2          /* alpha */
    mulsd  %xmm0, %xmm2             /* alpha * acc_a */
    movsd  -16(%rbp), %xmm3         /* beta */
    mulsd  %xmm1, %xmm3             /* beta * acc_b */
    addsd  %xmm3, %xmm2             /* alpha*acc_a + beta*acc_b */
    movsd  %xmm2, (%r12,%rdi,8)    /* y[i] = result */

    /* Next row */
    inc    %rdi
    cmp    %rax, %rdi
    jl     .Louter_loop

.Lend:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %rbx
    pop    %rbp
    ret

    .size gesummv, .-gesummv
