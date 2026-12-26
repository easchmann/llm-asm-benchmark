/* atax implementation in x86-64 AT&T syntax with AVX2 */
    .text
    .globl atax
    .type atax, @function

atax:
    /* Preserve callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12      /* m */
    movq    %rsi, %r13      /* n */
    movq    %rdx, %r14      /* A */
    movq    %rcx, %r15      /* x */
    movq    %r8,  %rbx      /* y */
    movq    %r9,  %rbp      /* tmp (original pointer) */

    /* Initialize y[0..n-1] to 0.0 */
    movq    %r13, %rcx      /* count = n */
    movq    %rbx, %rdi      /* dest = y */
    xorl    %eax, %eax      /* value = 0 */
    rep stosq               /* write n quad-words of zero */

    /* ------------------------------------------------------- */
    /* First loop: tmp[i] = sum_j A[i][j] * x[j]              */
    /* ------------------------------------------------------- */
    xorl    %r8d, %r8d              /* i = 0 */
    movq    %r14, %r9               /* row = A */
    movq    %rbp, %r10              /* tmp_ptr = tmp */

.Ltmp_outer:
    cmpq    %r12, %r8
    jge     .Ltmp_done

    /* vector dot product accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc = 0 */

    /* vector loop over j, step 4 */
    movq    $0, %rdx                /* j = 0 */
    movq    %r13, %r11
    subq    $4, %r11                /* n - 4 */
    cmpq    %r11, %rdx
    jg      .Ltmp_vec_done

.Ltmp_vec_loop:
    vmovupd (%r9,%rdx,8), %ymm1     /* A[i][j..j+3] */
    vmovupd (%r15,%rdx,8), %ymm2    /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdx
    cmpq    %r11, %rdx
    jle     .Ltmp_vec_loop

.Ltmp_vec_done:

    /* scalar tail */
    cmpq    %r13, %rdx
    jge     .Ltmp_reduce

.Ltmp_scalar_loop:
    vmovsd  (%r9,%rdx,8), %xmm1
    vmovsd  (%r15,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Ltmp_scalar_loop

.Ltmp_reduce:
    /* horizontal reduction of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)           /* tmp[i] = sum */

    addq    $8, %r10                /* tmp_ptr++ */
    leaq    (%r9,%r13,8), %r9       /* row += n (in bytes) */
    incq    %r8
    jmp     .Ltmp_outer

.Ltmp_done:

    /* ------------------------------------------------------- */
    /* Second loop: y[j] += A[i][j] * tmp[i]                  */
    /* ------------------------------------------------------- */
    movq    %r14, %r9               /* row = A */
    movq    %rbp, %r10              /* tmp_ptr = tmp */
    xorl    %r8d, %r8d              /* i = 0 */

.Ly_outer:
    cmpq    %r12, %r8
    jge     .Ly_done

    vbroadcastsd (%r10), %ymm2      /* broadcast tmp[i] */

    /* vector loop over j, step 4 */
    movq    $0, %rdx                /* j = 0 */
    movq    %r13, %r11
    subq    $4, %r11                /* n - 4 */
    cmpq    %r11, %rdx
    jg      .Ly_vec_done

.Ly_vec_loop:
    vmovupd (%rbx,%rdx,8), %ymm0    /* y[j..j+3] */
    vmovupd (%r9,%rdx,8), %ymm1     /* A[i][j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1     /* A * tmp[i] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rdx,8)    /* store back */
    addq    $4, %rdx
    cmpq    %r11, %rdx
    jle     .Ly_vec_loop

.Ly_vec_done:

    /* scalar tail */
    cmpq    %r13, %rdx
    jge     .Ly_next_i

.Ly_scalar_loop:
    vmovsd  (%rbx,%rdx,8), %xmm0    /* y[j] */
    vmovsd  (%r9,%rdx,8), %xmm1     /* A[i][j] */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Ly_scalar_loop

.Ly_next_i:
    addq    $8, %r10                /* tmp_ptr++ */
    leaq    (%r9,%r13,8), %r9       /* row += n (in bytes) */
    incq    %r8
    jmp     .Ly_outer

.Ly_done:

    vzeroupper

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   atax, .-atax
