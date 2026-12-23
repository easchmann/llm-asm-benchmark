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

    /* Store arguments that will be used across loops */
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* x */
    movq    %r8,  %rbx        /* y */
    movq    %r9,  %r10        /* tmp */

    /* Initialize y[0..n-1] = 0.0 */
    xorl    %eax, %eax
    movq    %r13, %rcx        /* n */
    testq   %rcx, %rcx
    jle     .Ly_init_done
    vxorpd  %xmm0, %xmm0, %xmm0
.Ly_init_loop:
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      .Ly_init_loop
.Ly_init_done:

    /* Outer loop over i = 0..m-1 */
    xorl    %r11d, %r11d      /* i = 0 */
.Li_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    /* Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j] */
    movq    %r14, %rax
    imulq   %r13, %r11, %rdx  /* i*n */
    leaq    (%r14,%rdx,8), %rax  /* row pointer */

    xorl    %ecx, %ecx        /* j = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1  /* vector accumulator */
    vxorpd  %xmm2, %xmm2, %xmm2  /* scalar accumulator */

    /* Vectorized loop for j multiple of 4 */
    movq    %r13, %rdx
    andq    $-4, %rdx         /* n_align = n & ~3 */
    testq   %rdx, %rdx
    je      .Ltmp_scalar_loop

.Ltmp_vec_loop:
    cmpq    %rdx, %rcx
    jge     .Ltmp_vec_done
    vmovupd (%rax,%rcx,8), %ymm0
    vmovupd (%r15,%rcx,8), %ymm3
    vfmadd231pd %ymm0, %ymm3, %ymm1
    addq    $4, %rcx
    jmp     .Ltmp_vec_loop

.Ltmp_vec_done:
    /* Reduce vector to scalar: horizontal add of 4 elements */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm2      /* store reduced value */
    vzeroupper

.Ltmp_scalar_loop:
    /* Handle remaining elements */
    cmpq    %r13, %rcx
    jge     .Ltmp_done
    movsd   (%rax,%rcx,8), %xmm0
    mulsd   (%r15,%rcx,8), %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, %xmm2
    incq    %rcx
    jmp     .Ltmp_scalar_loop

.Ltmp_done:
    /* Store tmp[i] */
    movsd   %xmm2, (%r10,%r11,8)

    /* Now update y[j] += A[i*n+j] * tmp[i] for j = 0..n-1 */
    movsd   (%r10,%r11,8), %xmm0  /* tmp[i] */
    movq    %r14, %rax
    imulq   %r13, %r11, %rdx
    leaq    (%r14,%rdx,8), %rax

    xorl    %ecx, %ecx        /* j = 0 */
    /* Vectorized loop for j multiple of 4 */
    movq    %r13, %rdx
    andq    $-4, %rdx
    testq   %rdx, %rdx
    je      .Ly_scalar_loop

    vbroadcastsd %xmm0, %ymm3  /* constant tmp[i] */

.Ly_vec_loop:
    cmpq    %rdx, %rcx
    jge     .Ly_vec_done
    vmovupd (%rax,%rcx,8), %ymm1
    vmovupd (%rbx,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm3, %ymm2
    vmovupd %ymm2, (%rbx,%rcx,8)
    addq    $4, %rcx
    jmp     .Ly_vec_loop

.Ly_vec_done:
    vzeroupper

.Ly_scalar_loop:
    cmpq    %r13, %rcx
    jge     .Ly_done
    movsd   (%rax,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rbx,%rcx,8), %xmm1
    movsd   %xmm1, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .Ly_scalar_loop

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
