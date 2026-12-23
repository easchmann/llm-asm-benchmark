    .text
    .globl atax
    .type atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 * Arguments:
 *   rdi = m
 *   rsi = n
 *   rdx = A
 *   rcx = x
 *   r8  = y
 *   r9  = tmp
 */
atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Store arguments in callee-saved registers */
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* x */
    movq    %r8,  %rbx        /* y */
    movq    %r9,  %r10        /* tmp */

    /* Initialize y[0..n-1] = 0.0 */
    xorl    %eax, %eax
.Ly_init_loop:
    cmpq    %r13, %rax
    jge     .Ly_init_done
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%rax,8)
    incq    %rax
    jmp     .Ly_init_loop
.Ly_init_done:

    /* Outer loop over i = 0..m-1 */
    xorl    %r11d, %r11d      /* i = 0 */
.Li_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    /* Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j] */
    imulq   %r13, %r11, %rdx  /* i*n */
    leaq    (%r14,%rdx,8), %rax  /* row pointer to A */

    xorl    %ecx, %ecx        /* j = 0 */
    vxorpd  %xmm1, %xmm1, %xmm1  /* scalar accumulator */

.Ltmp_loop:
    cmpq    %r13, %rcx
    jge     .Ltmp_done
    movsd   (%rax,%rcx,8), %xmm0
    mulsd   (%r15,%rcx,8), %xmm0
    addsd   %xmm0, %xmm1
    incq    %rcx
    jmp     .Ltmp_loop
.Ltmp_done:
    movsd   %xmm1, (%r10,%r11,8)  /* tmp[i] = sum */

    /* Now update y[j] += A[i*n+j] * tmp[i] for j = 0..n-1 */
    movsd   (%r10,%r11,8), %xmm0  /* tmp[i] */
    imulq   %r13, %r11, %rdx
    leaq    (%r14,%rdx,8), %rax

    xorl    %ecx, %ecx        /* j = 0 */
.Ly_loop:
    cmpq    %r13, %rcx
    jge     .Ly_done
    movsd   (%rax,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rbx,%rcx,8), %xmm1
    movsd   %xmm1, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .Ly_loop
.Ly_done:

    incq    %r11              /* i++ */
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
