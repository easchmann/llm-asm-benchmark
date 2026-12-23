    .text
    .globl mm3
    .type mm3, @function
    .p2align 4
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $112, %rsp

    /*
     * Local slots:
     *   -48: E       -56: A       -64: B       -72: F
     *   -80: C       -88: D       -96: G
     *  -104: ni     -112: nj     -120: nk
     *  -128: nl     -136: nm
     *
     * Stack arguments are addressed relative to the original frame.
     */
    movq    %r9,  -48(%rbp)
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)

    movq    %rdi, -104(%rbp)
    movq    %rsi, -112(%rbp)
    movq    %rdx, -120(%rbp)
    movq    %rcx, -128(%rbp)
    movq    %r8,  -136(%rbp)

    /*
     * E = A * B
     *
     * For each row of E, clear the row and then perform
     *     E[i,:] += A[i,k] * B[k,:]
     * for k = 0 .. nk-1.  Four columns are processed per AVX vector.
     *
     * r12 = remaining output rows
     * r13 = current E row
     * r14 = current A element
     * r10 = nj * 8
     */
    movq    -104(%rbp), %r12
    movq    -48(%rbp), %r13
    movq    -56(%rbp), %r14
    movq    -112(%rbp), %r10
    shlq    $3, %r10

.L_e_row:
    movq    %r13, %rdi
    movq    -112(%rbp), %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %rax, %rax
    jz      .L_e_zero_tail

.L_e_zero_vector:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .L_e_zero_vector

.L_e_zero_tail:
    andq    $3, %rcx
    jz      .L_e_zero_done

.L_e_zero_scalar:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_e_zero_scalar

.L_e_zero_done:
    movq    -64(%rbp), %rbx
    movq    -120(%rbp), %r15

.L_e_k:
    vbroadcastsd (%r14), %ymm1
    addq    $8, %r14

    movq    %r13, %rdi
    movq    %rbx, %rsi
    movq    -112(%rbp), %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .L_e_tail

.L_e_vector:
    vmovupd (%rdi), %ymm2
    vmulpd  (%rsi), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .L_e_vector

.L_e_tail:
    andq    $3, %rcx
    jz      .L_e_k_done

.L_e_scalar:
    vmovsd  (%rdi), %xmm2
    vmulsd  (%rsi), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_e_scalar

.L_e_k_done:
    addq    %r10, %rbx
    decq    %r15
    jnz     .L_e_k

    addq    %r10, %r13
    decq    %r12
    jnz     .L_e_row

    /*
     * F = C * D
     *
     * F has nj rows and nl columns; each inner product has nm terms.
     * r12 = remaining F rows
     * r13 = current F row
     * r14 = current C element
     * r10 = nl * 8
     */
    movq    -112(%rbp), %r12
    movq    -72(%rbp), %r13
    movq    -80(%rbp), %r14
    movq    -128(%rbp), %r10
    shlq    $3, %r10

.L_f_row:
    movq    %r13, %rdi
    movq    -128(%rbp), %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %rax, %rax
    jz      .L_f_zero_tail

.L_f_zero_vector:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .L_f_zero_vector

.L_f_zero_tail:
    andq    $3, %rcx
    jz      .L_f_zero_done

.L_f_zero_scalar:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_f_zero_scalar

.L_f_zero_done:
    movq    -88(%rbp), %rbx
    movq    -136(%rbp), %r15

.L_f_k:
    vbroadcastsd (%r14), %ymm1
    addq    $8, %r14

    movq    %r13, %rdi
    movq    %rbx, %rsi
    movq    -128(%rbp), %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .L_f_tail

.L_f_vector:
    vmovupd (%rdi), %ymm2
    vmulpd  (%rsi), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .L_f_vector

.L_f_tail:
    andq    $3, %rcx
    jz      .L_f_k_done

.L_f_scalar:
    vmovsd  (%rdi), %xmm2
    vmulsd  (%rsi), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_f_scalar

.L_f_k_done:
    addq    %r10, %rbx
    decq    %r15
    jnz     .L_f_k

    addq    %r10, %r13
    decq    %r12
    jnz     .L_f_row

    /*
     * G = E * F
     *
     * G has ni rows and nl columns; each inner product has nj terms.
     * r12 = remaining G rows
     * r13 = current G row
     * r14 = current E element
     * r10 = nl * 8
     */
    movq    -104(%rbp), %r12
    movq    -96(%rbp), %r13
    movq    -48(%rbp), %r14
    movq    -128(%rbp), %r10
    shlq    $3, %r10

.L_g_row:
    movq    %r13, %rdi
    movq    -128(%rbp), %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %rax, %rax
    jz      .L_g_zero_tail

.L_g_zero_vector:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .L_g_zero_vector

.L_g_zero_tail:
    andq    $3, %rcx
    jz      .L_g_zero_done

.L_g_zero_scalar:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_g_zero_scalar

.L_g_zero_done:
    movq    -72(%rbp), %rbx
    movq    -112(%rbp), %r15

.L_g_k:
    vbroadcastsd (%r14), %ymm1
    addq    $8, %r14

    movq    %r13, %rdi
    movq    %rbx, %rsi
    movq    -128(%rbp), %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .L_g_tail

.L_g_vector:
    vmovupd (%rdi), %ymm2
    vmulpd  (%rsi), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .L_g_vector

.L_g_tail:
    andq    $3, %rcx
    jz      .L_g_k_done

.L_g_scalar:
    vmovsd  (%rdi), %xmm2
    vmulsd  (%rsi), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_g_scalar

.L_g_k_done:
    addq    %r10, %rbx
    decq    %r15
    jnz     .L_g_k

    addq    %r10, %r13
    decq    %r12
    jnz     .L_g_row

    vzeroupper
    addq    $112, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
