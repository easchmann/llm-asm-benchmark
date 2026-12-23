.section .text
.align 16
.globl mm2
.type mm2, @function

mm2:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move size arguments to callee-saved registers */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    movq    %rcx, %r15          /* nl */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd %xmm0, %ymm0   /* ymm0 = alpha */
    vbroadcastsd %xmm1, %ymm1   /* ymm1 = beta */

    /* Load pointer arguments */
    /* r8 = tmp, r9 = A */
    movq    56(%rsp), %r10      /* B */
    movq    64(%rsp), %r11      /* C */
    movq    72(%rsp), %rbp      /* D */

    /* ================================================================
     * Zero the temporary matrix tmp (size ni * nj)
     * ================================================================ */
    movq    %r12, %rax
    imulq   %r13, %rax          /* rax = ni * nj */
    testq   %rax, %rax
    jz      .skip_zero_tmp

    movq    %rax, %rdx
    subq    $4, %rdx            /* rdx = ni*nj - 4 */
    jl      .zero_tmp_scalar

    xorq    %rcx, %rcx          /* index = 0 */
    vxorpd  %ymm2, %ymm2, %ymm2 /* zero vector */
.zero_tmp_vec:
    cmpq    %rcx, %rdx
    jg      .zero_tmp_scalar
    vmovupd %ymm2, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     .zero_tmp_vec

.zero_tmp_scalar:
    cmpq    %rcx, %rax
    jge     .skip_zero_tmp
    movq    $0, (%r8,%rcx,8)
    incq    %rcx
    jmp     .zero_tmp_scalar

.skip_zero_tmp:

    /* ================================================================
     * Compute tmp = alpha * A * B
     * Loop order: i (0..ni-1), k (0..nk-1), j (0..nj-1)
     * ================================================================ */
    xorq    %rax, %rax          /* i = 0 */
.i_loop:
    cmpq    %rax, %r12
    jge     .i_loop_end

    /* Address of A[i] */
    movq    %rax, %rdx
    imulq   %r14, %rdx          /* rdx = i * nk */
    leaq    (%r9,%rdx,8), %rsi  /* rsi = &A[i][0] */

    /* Address of tmp[i] */
    movq    %rax, %rdx
    imulq   %r13, %rdx          /* rdx = i * nj */
    leaq    (%r8,%rdx,8), %rdi  /* rdi = &tmp[i][0] */

    xorq    %rbx, %rbx          /* k = 0 */
.k_loop:
    cmpq    %rbx, %r14
    jge     .k_loop_end

    /* a = alpha * A[i][k] */
    vmovsd  (%rsi,%rbx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2   /* ymm2 = broadcast(a) */

    /* Address of B[k] */
    movq    %rbx, %rdx
    imulq   %r13, %rdx          /* rdx = k * nj */
    leaq    (%r10,%rdx,8), %rdx /* rdx = &B[k][0] */

    /* Vectorized loop over j */
    movq    %r13, %rcx
    subq    $4, %rcx            /* rcx = nj - 4 */
    jl      .j_scalar_loop_1

    xorq    %rcx, %rcx          /* j = 0 */
.j_vec_loop_1:
    cmpq    %rcx, %r13
    jg      .j_scalar_loop_1
    /* Check if we can do a full vector (rcx + 4 <= nj) */
    leaq    4(%rcx), %rsi
    cmpq    %rsi, %r13
    jl      .j_scalar_loop_1

    vmovupd (%rdx,%rcx,8), %ymm3        /* load B[k][j:j+3] */
    vmovupd (%rdi,%rcx,8), %ymm4        /* load tmp[i][j:j+3] */
    vfmadd231pd %ymm3, %ymm2, %ymm4     /* tmp += a * B */
    vmovupd %ymm4, (%rdi,%rcx,8)        /* store */
    addq    $4, %rcx
    jmp     .j_vec_loop_1

.j_scalar_loop_1:
    cmpq    %rcx, %r13
    jge     .j_loop_end_1
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rdi,%rcx,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .j_scalar_loop_1

.j_loop_end_1:
    incq    %rbx
    jmp     .k_loop

.k_loop_end:
    incq    %rax
    jmp     .i_loop

.i_loop_end:

    /* ================================================================
     * Compute D = beta * D + tmp * C
     * Loop order: i (0..ni-1), k (0..nj-1), j (0..nl-1)
     * ================================================================ */
    xorq    %rax, %rax          /* i = 0 */
.i_loop2:
    cmpq    %rax, %r12
    jge     .i_loop2_end

    /* Address of D[i] */
    movq    %rax, %rdx
    imulq   %r15, %rdx          /* rdx = i * nl */
    leaq    (%rbp,%rdx,8), %rsi /* rsi = &D[i][0] */

    /* Address of tmp[i] */
    movq    %rax, %rdx
    imulq   %r13, %rdx          /* rdx = i * nj */
    leaq    (%r8,%rdx,8), %rdi  /* rdi = &tmp[i][0] */

    /* Scale D[i] by beta */
    movq    %r15, %rcx
    subq    $4, %rcx            /* rcx = nl - 4 */
    jl      .scale_scalar

    xorq    %rcx, %rcx          /* j = 0 */
.scale_vec:
    cmpq    %rcx, %r15
    jg      .scale_scalar
    leaq    4(%rcx), %rdx
    cmpq    %rdx, %r15
    jl      .scale_scalar

    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .scale_vec

.scale_scalar:
    cmpq    %rcx, %r15
    jge     .scale_done
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .scale_scalar

.scale_done:

    /* Accumulate tmp[i] * C into D[i] */
    xorq    %rbx, %rbx          /* k = 0 */
.k_loop2:
    cmpq    %rbx, %r13
    jge     .k_loop2_end

    /* t = tmp[i][k] */
    vmovsd  (%rdi,%rbx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   /* ymm2 = broadcast(t) */

    /* Address of C[k] */
    movq    %rbx, %rdx
    imulq   %r15, %rdx          /* rdx = k * nl */
    leaq    (%r11,%rdx,8), %rdx /* rdx = &C[k][0] */

    /* Vectorized loop over j */
    movq    %r15, %rcx
    subq    $4, %rcx            /* rcx = nl - 4 */
    jl      .j_scalar_loop_2

    xorq    %rcx, %rcx          /* j = 0 */
.j_vec_loop_2:
    cmpq    %rcx, %r15
    jg      .j_scalar_loop_2
    leaq    4(%rcx), %rsi
    cmpq    %rsi, %r15
    jl      .j_scalar_loop_2

    vmovupd (%rdx,%rcx,8), %ymm3        /* load C[k][j:j+3] */
    vmovupd (%rsi,%rcx,8), %ymm4        /* load D[i][j:j+3] */
    vfmadd231pd %ymm3, %ymm2, %ymm4     /* D += t * C */
    vmovupd %ymm4, (%rsi,%rcx,8)        /* store */
    addq    $4, %rcx
    jmp     .j_vec_loop_2

.j_scalar_loop_2:
    cmpq    %rcx, %r15
    jge     .j_loop_end_2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rsi,%rcx,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .j_scalar_loop_2

.j_loop_end_2:
    incq    %rbx
    jmp     .k_loop2

.k_loop2_end:
    incq    %rax
    jmp     .i_loop2

.i_loop2_end:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
