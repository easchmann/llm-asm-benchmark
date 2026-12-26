/* mm2: double-precision matrix chain multiply update
 * D = beta*D + alpha * A * B * C
 * Implemented with triple-nested loops.
 */
    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp               /* locals: ni,nj,nk,nl,alpha,beta */

    /* Save scalar arguments */
    movq    %rdi, -48(%rbp)         /* ni */
    movq    %rsi, -56(%rbp)         /* nj */
    movq    %rdx, -64(%rbp)         /* nk */
    movq    %rcx, -72(%rbp)         /* nl */
    movsd   %xmm0, -80(%rbp)        /* alpha */
    movsd   %xmm1, -88(%rbp)        /* beta */

    /* Load matrix base pointers into callee-saved registers */
    movq    16(%rbp), %r12          /* tmp */
    movq    24(%rbp), %r13          /* A   */
    movq    32(%rbp), %r14          /* B   */
    movq    40(%rbp), %r15          /* C   */
    movq    48(%rbp), %rbx          /* D   */

    /* ============ Phase 1: tmp = alpha * A * B ============ */
    movq    -48(%rbp), %rax         /* ni */
    testq   %rax, %rax
    je      .L_phase2

    xorl    %edi, %edi              /* i = 0 */
.L_i_loop1:
    /* tmp_i = tmp + i*nj */
    movq    -56(%rbp), %rax         /* nj */
    movq    %rdi, %rcx
    imulq   %rax, %rcx
    leaq    (%r12,%rcx,8), %r8      /* tmp_i */

    /* A_i = A + i*nk */
    movq    -64(%rbp), %rax         /* nk */
    movq    %rdi, %rcx
    imulq   %rax, %rcx
    leaq    (%r13,%rcx,8), %r9      /* A_i */

    /* j = 0 */
    xorl    %esi, %esi
.L_j_loop1:
    /* sum = 0.0 */
    xorpd   %xmm0, %xmm0

    /* load alpha once for this (i,j) pair */
    movsd   -80(%rbp), %xmm3

    /* k = 0 */
    xorl    %edx, %edx
    movq    -64(%rbp), %rax         /* nk */
    testq   %rax, %rax
    je      .L_j_done1

.L_k_loop1:
    /* A_i[k] */
    movsd   (%r9,%rdx,8), %xmm1
    /* B[k*nj + j] */
    movq    %rdx, %rcx              /* k */
    movq    -56(%rbp), %rax         /* nj */
    imulq   %rax, %rcx              /* k*nj */
    addq    %rsi, %rcx              /* +j */
    movsd   (%r14,%rcx,8), %xmm2
    /* sum += alpha * A_i[k] * B[k*nj+j] */
    mulsd   %xmm1, %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rdx
    movq    -64(%rbp), %rax
    cmpq    %rax, %rdx
    jl      .L_k_loop1

.L_j_done1:
    /* tmp_i[j] = sum */
    movsd   %xmm0, (%r8,%rsi,8)
    incq    %rsi
    movq    -56(%rbp), %rax
    cmpq    %rax, %rsi
    jl      .L_j_loop1

    incq    %rdi
    movq    -48(%rbp), %rax
    cmpq    %rax, %rdi
    jl      .L_i_loop1

    /* ============ Phase 2: D = beta*D + tmp * C ============ */
.L_phase2:
    movq    -48(%rbp), %rax         /* ni */
    testq   %rax, %rax
    je      .L_done

    xorl    %edi, %edi              /* i = 0 */
.L_i_loop2:
    /* D_i = D + i*nl */
    movq    -72(%rbp), %rax         /* nl */
    movq    %rdi, %rcx
    imulq   %rax, %rcx
    leaq    (%rbx,%rcx,8), %r8      /* D_i */

    /* tmp_i = tmp + i*nj */
    movq    -56(%rbp), %rax         /* nj */
    movq    %rdi, %rcx
    imulq   %rax, %rcx
    leaq    (%r12,%rcx,8), %r9      /* tmp_i */

    /* j = 0 */
    xorl    %esi, %esi
.L_j_loop2:
    /* sum = D_i[j] * beta */
    movsd   (%r8,%rsi,8), %xmm0
    movsd   -88(%rbp), %xmm1        /* beta */
    mulsd   %xmm1, %xmm0

    /* k = 0 */
    xorl    %edx, %edx
    movq    -56(%rbp), %rax         /* nj */
    testq   %rax, %rax
    je      .L_j_done2

.L_k_loop2:
    /* tmp_i[k] */
    movsd   (%r9,%rdx,8), %xmm1
    /* C[k*nl + j] */
    movq    %rdx, %rcx              /* k */
    movq    -72(%rbp), %rax         /* nl */
    imulq   %rax, %rcx              /* k*nl */
    addq    %rsi, %rcx              /* +j */
    movsd   (%r15,%rcx,8), %xmm2
    /* sum += tmp_i[k] * C[k*nl+j] */
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rdx
    movq    -56(%rbp), %rax
    cmpq    %rax, %rdx
    jl      .L_k_loop2

.L_j_done2:
    /* D_i[j] = sum */
    movsd   %xmm0, (%r8,%rsi,8)
    incq    %rsi
    movq    -72(%rbp), %rax
    cmpq    %rax, %rsi
    jl      .L_j_loop2

    incq    %rdi
    movq    -48(%rbp), %rax
    cmpq    %rax, %rdi
    jl      .L_i_loop2

.L_done:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
