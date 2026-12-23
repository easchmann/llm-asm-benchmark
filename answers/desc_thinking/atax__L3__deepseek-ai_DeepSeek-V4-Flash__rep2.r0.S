    .text
    .globl atax
    .type atax, @function

/* void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) */
/*   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    /* compute m*n for row stride */
    movq    %rdi, %r13          /* m */
    movq    %rsi, %r12          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* x */
    movq    %r8, %rbx           /* y */
    /* r9 already points to tmp */

    /* Step 1: tmp[i] = sum_j A[i][j] * x[j]   for i in [0, m) */
    xorl    %r10d, %r10d        /* i = 0 */
.Ltmp_loop:
    cmpq    %r13, %r10
    jge     .Ltmp_done

    /* tmp[i] = dot(row_i, x) */
    vxorpd  %ymm0, %ymm0, %ymm0 /* acc = 0.0 */

    /* row pointer = A + i*n */
    movq    %r12, %rax
    imulq   %r10, %rax          /* rax = i*n */
    leaq    (%r14,%rax,8), %r11 /* row ptr */

    xorl    %ecx, %ecx          /* j = 0 */
    movq    %r12, %rsi          /* n for loop limit */

.Lcol_loop:
    cmpq    %r12, %rcx
    jge     .Lcol_done

    /* Load 4 doubles at a time (AVX2) */
    vmovupd (%r11,%rcx,8), %ymm1     /* A[i][j..j+3] */
    vmovupd (%r15,%rcx,8), %ymm2     /* x[j..j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0  /* acc += A*x */

    addq    $4, %rcx
    jmp     .Lcol_loop

.Lcol_done:
    /* horizontal sum of ymm0 (4 doubles) */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovsd  %xmm0, (%r9,%r10,8)   /* tmp[i] = sum */

    incq    %r10
    jmp     .Ltmp_loop

.Ltmp_done:
    /* Step 2: y[j] = sum_i A[i][j] * tmp[i]  for j in [0, n) */
    xorl    %ecx, %ecx          /* j = 0 */
.Ly_loop:
    cmpq    %r12, %rcx
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0 /* acc = 0.0 */

    xorl    %r10d, %r10d        /* i = 0 */
.Ly_inner:
    cmpq    %r13, %r10
    jge     .Ly_inner_done

    /* load A[i][j] as scalar */
    movq    %r12, %rax
    imulq   %r10, %rax
    addq    %rcx, %rax          /* i*n + j */
    vmovsd  (%r14,%rax,8), %xmm1

    /* load tmp[i] */
    vmovsd  (%r9,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1 /* A* tmp */
    vaddsd  %xmm1, %xmm0, %xmm0 /* acc += */

    incq    %r10
    jmp     .Ly_inner

.Ly_inner_done:
    vmovsd  %xmm0, (%rbx,%rcx,8) /* y[j] = acc */
    incq    %rcx
    jmp     .Ly_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size atax, .-atax
