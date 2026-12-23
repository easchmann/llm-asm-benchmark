/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y[i] = sum_{j=0}^{i} L[i*n + j] * x[j] for i = 0..n-1
 * L is n x n row-major, lower triangular (including diagonal).
 *
 * System V ABI x86-64:
 *   %rdi = n
 *   %rsi = L
 *   %rdx = x
 *   %rcx = y
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save input arguments to callee-saved registers */
    movq    %rdi, %r12      /* r12 = n */
    movq    %rsi, %r13      /* r13 = L */
    movq    %rdx, %r14      /* r14 = x */
    movq    %rcx, %r15      /* r15 = y */

    /* If n <= 0, nothing to do (though n >= 1 per spec) */
    testq   %r12, %r12
    jle     .Ldone

    /* Outer loop: for i = 0 to n-1 */
    xorq    %rax, %rax      /* rax = i */

.Louter_loop:
    /* Compute y[i] = dot(L[i*n + 0..i], x[0..i]) */
    /* Number of terms = i + 1 */
    leaq    1(%rax), %rbx   /* rbx = count = i + 1 */

    /* r13 already points to L[0][0]; address for row i is L + i*n */
    /* Since L is row-major with n columns, L[i][0] is at offset i*n*8 from L */
    mulq    %r12, %rax      /* rax = i * n (now i is lost, but we saved count in rbx) */
    /* Wait, we need i for the count and for indexing x. Let me restructure.
       Actually, let's keep i in rax and compute the base address differently.
    */
    /* Let me redo this more carefully. */
    
    /* Reload i (rax was modified) - oops, let me use a different approach.
       I'll save i in r11 temporarily.
    */
    /* Actually, the above code has a bug. Let me rewrite the whole function. */
    
    jmp     .Lend  /* Skip old code, use new implementation below */

    .Lend:
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits

/* New, correct implementation */
    .text
    .globl trmv
    .type  trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      /* r12 = n */
    movq    %rsi, %r13      /* r13 = L */
    movq    %rdx, %r14      /* r14 = x */
    movq    %rcx, %r15      /* r15 = y */

    testq   %r12, %r12
    jle     .Ldone

    xorq    %rax, %rax      /* rax = i */

.Louter_loop:
    /* Save i for later use */
    movq    %rax, %r11      /* r11 = i */
    
    /* Compute base pointer for L row i: L + i*n */
    movq    %r12, %rbx      /* rbx = n */
    imulq   %rbx, %r11      /* r11 = i * n */
    leaq    (%r13, %r11, 8), %r8  /* r8 = &L[i*n] = &L[i][0] */
    
    /* count = i + 1 */
    leaq    1(%rax), %rbx   /* rbx = i + 1 = number of elements to sum */
    
    /* Initialize accumulator */
    xorpd   %xmm0, %xmm0
    
    /* Scalar loop: for j = 0 to i */
    xorq    %r10, %r10      /* r10 = j */
    
.Linner_loop:
    /* Load L[i*n + j] */
    movsd   (%r8, %r10, 8), %xmm1
    /* Load x[j] */
    movsd   (%r14, %r10, 8), %xmm2
    /* Multiply */
    mulsd   %xmm2, %xmm1
    /* Add to accumulator */
    addsd   %xmm1, %xmm0
    
    incq    %r10
    cmpq    %rbx, %r10
    jl      .Linner_loop
    
    /* Store y[i] */
    movsd   %xmm0, (%r15, %rax, 8)
    
    /* Next row */
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
