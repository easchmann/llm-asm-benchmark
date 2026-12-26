/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * Computes y = A^T * (A * x)
 *
 * tmp is used to hold the intermediate result A * x (length m).
 * Then y = A^T * tmp (length n).
 *
 * System V calling convention for x86-64 Linux:
 *   arg1 (m)   : rdi
 *   arg2 (n)   : rsi
 *   arg3 (A)   : rdx
 *   arg4 (x)   : rcx
 *   arg5 (y)   : r8
 *   arg6 (tmp) : r9
 *
 * Callee-saved registers: rbp, rbx, r12-r15
 *
 * We'll use:
 *   r12 = m
 *   r13 = n
 *   r14 = A pointer
 *   r15 = x pointer
 *   rbx = y pointer
 *   r12 = m (overloaded)
 *
 * Let's be more careful with register allocation.
 */

    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r12      /* r12 = m */
    movq    %rsi, %r13      /* r13 = n */
    movq    %rdx, %r14      /* r14 = A */
    movq    %rcx, %r15      /* r15 = x */
    movq    %r8,  %rbx      /* rbx  = y */
    movq    %r9,  %r10      /* r10  = tmp */

    /* 
     * Step 1: tmp[i] = sum_j A[i*n + j] * x[j], for i = 0..m-1
     * 
     * We iterate over rows i of A. For each row i:
     *   tmp[i] = dot product of A[i*n .. i*n+n-1] with x
     */

    /* Set up indices */
    movq    $0, %r11        /* r11 = i (row index for A, also index into tmp) */
    cmpq    $1, %r12        /* if m < 1, skip (but m >= 1 guaranteed) */
    jl      .Ldone          /* just in case */

.Lrow_loop:
    /* i is in r11, compute base address of row i: A + i*n */
    movq    %r13, %rax
    imulq   %r11, %rax      /* rax = i * n */
    leaq    (%r14, %rax), %rax   /* rax = A + i*n (pointer to row i) */

    /* Compute dot product of row i with x */
    /* We'll accumulate in xmm0 */
    xorpd   %xmm0, %xmm0    /* xmm0 = 0.0 */

    /* Inner loop over j = 0..n-1 */
    movq    $0, %r8         /* r8 = j */

.Ldot_loop:
    cmpq    %r13, %r8
    je      .Lend_dot

    /* Load A[i*n + j] from rax + j*8 */
    movsd   (%rax, %r8, 8), %xmm1
    /* Load x[j] from r15 + j*8 */
    movsd   (%r15, %r8, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     .Ldot_loop

.Lend_dot:
    /* Store tmp[i] = xmm0 */
    movsd   %xmm0, (%r10, %r11, 8)

    /* Next row */
    incq    %r11
    cmpq    %r12, %r11
    jl      .Lrow_loop

    /*
     * Step 2: y[j] = sum_i A[i*n + j] * tmp[i], for j = 0..n-1
     *
     * This is the dot product of column j of A with tmp.
     * Since A is row-major, element (i,j) is at A[i*n + j].
     * We iterate over j (columns), and for each j, sum over i.
     */

    movq    $0, %r11        /* r11 = j (column index) */
    cmpq    $1, %r13
    jl      .Ldone          /* n >= 1 guaranteed */

.Lcol_loop:
    /* j is in r11 */
    xorpd   %xmm0, %xmm0    /* accumulator for y[j] */

    /* Inner loop over i = 0..m-1 */
    movq    $0, %r8         /* r8 = i */

.Lcol_inner:
    cmpq    %r12, %r8
    je      .Lend_col_inner

    /* Load A[i*n + j]: address = A + i*n + j */
    movq    %r13, %rax
    imulq   %r8, %rax       /* rax = i * n */
    leaq    (%r14, %rax, 1), %rax  /* rax = A + i*n */
    /* Now add j */
    addq    %r11, %rax      /* rax = A + i*n + j */
    movsd   (%rax), %xmm1

    /* Load tmp[i] */
    movsd   (%r10, %r8, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     .Lcol_inner

.Lend_col_inner:
    /* Store y[j] = xmm0 */
    movsd   %xmm0, (%rbx, %r11, 8)

    incq    %r11
    cmpq    %r13, %r11
    jl      .Lcol_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
