/* atax.S - Compute y = A^T * (A * x) using tmp as scratch */

    .text
    .globl atax
    .type atax, @function

atax:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Store arguments in callee-saved registers */
    movq    %rdi, %rbx          /* m */
    movq    %rsi, %rbp          /* n */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r13          /* x */
    movq    %r8,  %r14          /* y */
    movq    %r9,  %r15          /* tmp */

    /* ============ Phase 1: Compute tmp[i] = sum_j A[i*n+j] * x[j] ============ */

    /* Compute byte stride for one row: n*8 */
    movq    %rbp, %rax
    shlq    $3, %rax            /* rax = n*8 */

    /* Outer loop over i (rows) */
    xorl    %r8d, %r8d          /* i = 0 */
.L1_outer:
    cmpq    %rbx, %r8           /* i < m? */
    jge     .L1_done

    /* Initialize accumulator to 0.0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Compute row base pointer: A + i*n*8 */
    movq    %r8, %rcx
    imulq   %rax, %rcx          /* rcx = i*n*8 */
    addq    %r12, %rcx          /* rcx = A + i*n*8 */

    /* Inner vector loop over j in steps of 4 (AVX) */
    xorl    %esi, %esi          /* j = 0 */
    movq    %rbp, %rdi
    andq    $-4, %rdi           /* rdi = n & ~3 */
    testq   %rdi, %rdi
    jz      .L1_tail

.L1_vec:
    vmovupd (%rcx,%rsi,8), %ymm1        /* A[i*n + j] */
    vmovupd (%r13,%rsi,8), %ymm2        /* x[j] */
    vfmadd231pd %ymm1, %ymm2, %ymm0     /* acc += A * x */
    addq    $4, %rsi
    cmpq    %rdi, %rsi
    jl      .L1_vec

.L1_tail:
    /* Handle remaining n - (n & ~3) elements */
    movq    %rbp, %rax
    andq    $3, %rax            /* remainder r = n % 4 */
    testq   %rax, %rax
    jz      .L1_store

    /* Do 2-element SSE step if remainder >= 2 */
    cmpq    $2, %rax
    jl      .L1_scalar1

    vmovupd (%rcx,%rsi,8), %xmm1        /* A[i*n + j..j+1] */
    vmovupd (%r13,%rsi,8), %xmm2        /* x[j..j+1] */
    vfmadd231pd %xmm1, %xmm2, %xmm0     /* acc_low += */
    addq    $2, %rsi
    subq    $2, %rax

.L1_scalar1:
    testq   %rax, %rax
    jz      .L1_store

    /* One scalar element left */
    vmovsd  (%rcx,%rsi,8), %xmm1
    vmovsd  (%r13,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.L1_store:
    /* Reduce vector accumulator to scalar and store to tmp[i] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r8,8)         /* tmp[i] = acc */

    incq    %r8
    jmp     .L1_outer

.L1_done:

    /* ============ Phase 2: Compute y[j] = sum_i A[i*n+j] * tmp[i] ============ */

    /* Zero out y vector of length n */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax          /* j = 0 */
.L2_zero:
    cmpq    %rbp, %rax
    jge     .L2_zero_done
    vmovsd  %xmm0, (%r14,%rax,8)        /* store 0.0 */
    incq    %rax
    jmp     .L2_zero
.L2_zero_done:

    /* Precompute row stride in bytes: n*8 */
    movq    %rbp, %rax
    shlq    $3, %rax            /* rax = n*8 */

    /* Outer loop over i (rows of A) */
    xorl    %r8d, %r8d          /* i = 0 */
.L2_outer:
    cmpq    %rbx, %r8           /* i < m? */
    jge     .L2_done

    /* Load tmp[i] and broadcast */
    vmovsd  (%r15,%r8,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Row base pointer: A + i*n*8 */
    movq    %r8, %rcx
    imulq   %rax, %rcx
    addq    %r12, %rcx          /* rcx = A + i*n*8 */

    /* Inner vector loop over j in steps of 4 */
    xorl    %esi, %esi          /* j = 0 */
    movq    %rbp, %rdi
    andq    $-4, %rdi
    testq   %rdi, %rdi
    jz      .L2_tail

.L2_vec:
    vmovupd (%rcx,%rsi,8), %ymm1        /* A[i*n + j] */
    vmovupd (%r14,%rsi,8), %ymm0        /* y[j] */
    vfmadd231pd %ymm1, %ymm2, %ymm0     /* y[j] += A * t */
    vmovupd %ymm0, (%r14,%rsi,8)        /* store back */
    addq    $4, %rsi
    cmpq    %rdi, %rsi
    jl      .L2_vec

.L2_tail:
    /* Handle remainder with SSE/scalar */
    movq    %rbp, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L2_next

    cmpq    $2, %rax
    jl      .L2_scalar1

    /* SSE 2-element */
    vmovupd (%rcx,%rsi,8), %xmm1        /* A */
    vmovupd (%r14,%rsi,8), %xmm0        /* y */
    vfmadd231pd %xmm1, %xmm2, %xmm0     /* y += A*t */
    vmovupd %xmm0, (%r14,%rsi,8)
    addq    $2, %rsi
    subq    $2, %rax

.L2_scalar1:
    testq   %rax, %rax
    jz      .L2_next

    /* Scalar element */
    vmovsd  (%rcx,%rsi,8), %xmm1
    vmovsd  (%r14,%rsi,8), %xmm0
    vfmadd231sd %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, (%r14,%rsi,8)

.L2_next:
    incq    %r8
    jmp     .L2_outer

.L2_done:

    /* ============ Epilogue ============ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size atax, .-atax
