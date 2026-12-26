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
    subq    $88, %rsp

    /* Preserve arguments and dimensions. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8, %rbx               /* tmp */
    movq    %r9, -48(%rbp)          /* A */

    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)         /* B */
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)         /* C */
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)         /* D */

    /* Broadcast alpha and beta. */
    vmovsd  %xmm0, -80(%rbp)
    vbroadcastsd -80(%rbp), %ymm14
    vmovsd  %xmm1, -88(%rbp)
    vbroadcastsd -88(%rbp), %ymm15

    /* Row strides in bytes. */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, -96(%rbp)         /* SA = 8*nk */

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, -104(%rbp)        /* SJ = 8*nj */

    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, -112(%rbp)        /* SL = 8*nl */

    /* Numbers of columns covered by four-wide vector blocks. */
    movq    %r13, %rax
    andq    $-4, %rax
    movq    %rax, -120(%rbp)        /* Jv */

    movq    %r15, %rax
    andq    $-4, %rax
    movq    %rax, -128(%rbp)        /* Lv */

    /*
     * Phase 1: tmp(i,j) = alpha * sum_k A(i,k)*B(k,j).
     *
     * rdi = current A row, rsi = tmp output cursor,
     * r8 = B base, r9 = rows remaining.
     */
    movq    -56(%rbp), %r8
    movq    -48(%rbp), %rdi
    movq    %rbx, %rsi
    movq    %r12, %r9

.Lmm2_p1_row:
    xorl    %r10d, %r10d            /* j = 0 */
    movq    %r8, %r11               /* B + 8*j */

.Lmm2_p1_vector_test:
    cmpq    -120(%rbp), %r10
    jge     .Lmm2_p1_scalar_test

    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %rdi, %rax              /* A(i,0) */
    movq    %r11, %rdx              /* B(0,j) */
    movq    %r14, %rcx              /* k = nk */

.Lmm2_p1_vector_k:
    vbroadcastsd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    addq    $8, %rax
    addq    -104(%rbp), %rdx
    decq    %rcx
    jnz     .Lmm2_p1_vector_k

    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)

    addq    $32, %rsi
    addq    $32, %r11
    addq    $4, %r10
    jmp     .Lmm2_p1_vector_test

.Lmm2_p1_scalar_test:
    cmpq    %r13, %r10
    jge     .Lmm2_p1_row_done

    vxorpd  %xmm3, %xmm3, %xmm3
    movq    %rdi, %rax
    movq    %r11, %rdx
    movq    %r14, %rcx

.Lmm2_p1_scalar_k:
    vmovsd  (%rax), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3

    addq    $8, %rax
    addq    -104(%rbp), %rdx
    decq    %rcx
    jnz     .Lmm2_p1_scalar_k

    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)

    addq    $8, %rsi
    addq    $8, %r11
    incq    %r10
    jmp     .Lmm2_p1_scalar_test

.Lmm2_p1_row_done:
    addq    -96(%rbp), %rdi
    decq    %r9
    jnz     .Lmm2_p1_row

    /*
     * Phase 2: D(i,l) = beta*D_initial(i,l)
     *                    + sum_j tmp(i,j)*C(j,l).
     *
     * rsi = current tmp row base, rdi = D output cursor,
     * r8 = C base, r9 = rows remaining.
     */
    movq    -64(%rbp), %r8
    movq    %rbx, %rsi
    movq    -72(%rbp), %rdi
    movq    %r12, %r9

.Lmm2_p2_row:
    xorl    %r10d, %r10d            /* l = 0 */
    movq    %r8, %r11               /* C + 8*l */

.Lmm2_p2_vector_test:
    cmpq    -128(%rbp), %r10
    jge     .Lmm2_p2_scalar_test

    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %rsi, %rax              /* tmp(i,0) */
    movq    %r11, %rdx              /* C(0,l) */
    movq    %r13, %rcx              /* j = nj */

.Lmm2_p2_vector_j:
    vbroadcastsd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    addq    $8, %rax
    addq    -112(%rbp), %rdx
    decq    %rcx
    jnz     .Lmm2_p2_vector_j

    vmovupd (%rdi), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)

    addq    $32, %rdi
    addq    $32, %r11
    addq    $4, %r10
    jmp     .Lmm2_p2_vector_test

.Lmm2_p2_scalar_test:
    cmpq    %r15, %r10
    jge     .Lmm2_p2_row_done

    vxorpd  %xmm3, %xmm3, %xmm3
    movq    %rsi, %rax
    movq    %r11, %rdx
    movq    %r13, %rcx

.Lmm2_p2_scalar_j:
    vmovsd  (%rax), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3

    addq    $8, %rax
    addq    -112(%rbp), %rdx
    decq    %rcx
    jnz     .Lmm2_p2_scalar_j

    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)

    addq    $8, %rdi
    addq    $8, %r11
    incq    %r10
    jmp     .Lmm2_p2_scalar_test

.Lmm2_p2_row_done:
    addq    -104(%rbp), %rsi
    decq    %r9
    jnz     .Lmm2_p2_row

    vzeroupper
    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
