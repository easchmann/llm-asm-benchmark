    .text
    .globl mm2
    .type mm2, @function
mm2:
    /* 
     * void mm2(long ni, long nj, long nk, long nl,
     *          double alpha, double beta,
     *          double *tmp, const double *A, const double *B,
     *          const double *C, double *D)
     */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10           /* r10 = ni */
    movq    %rsi, %r11           /* r11 = nj */
    movq    %rdx, %r12           /* r12 = nk */
    movq    %rcx, %r13           /* r13 = nl */

    movq    56(%rsp), %r14       /* r14 = B */
    movq    64(%rsp), %r15       /* r15 = C */
    movq    72(%rsp), %rbx       /* rbx = D */

    vbroadcastsd %xmm0, %ymm13   /* alpha x 4 */
    vbroadcastsd %xmm1, %ymm14   /* beta  x 4 */

    /* ===== Stage 1: tmp = alpha * A * B ===== */
    xorq    %rax, %rax
.L1_i:
    cmpq    %r10, %rax
    jge     .L2_start

    movq    %rax, %rdx
    imulq   %r12, %rdx
    leaq    (%r9,%rdx,8), %rdi   /* rdi = &A[i,0] */

    movq    %rax, %rdx
    imulq   %r11, %rdx
    leaq    (%r8,%rdx,8), %rsi   /* rsi = &tmp[i,0] */

    movq    %r11, %rcx
    cmpq    $0, %rcx
    je      .L1_i_next

    xorq    %rdx, %rdx           /* rdx = j */
    movq    %r11, %r10           /* r10 = nj (free in stage 1) */
.L1_j:
    movq    %r10, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L1_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbp, %rbp
.L1_k:
    cmpq    %r12, %rbp
    jge     .L1_k_done

    movq    %rbp, %rcx
    imulq   %r11, %rcx
    leaq    (%r14,%rcx,8), %rbx   /* rbx = &B[k,0] */

    vbroadcastsd (%rdi,%rbp,8), %ymm2
    vmovupd (%rbx,%rdx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rbp
    jmp     .L1_k
.L1_k_done:
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)

    addq    $4, %rdx
    jmp     .L1_j

.L1_tail:
    cmpq    $0, %rcx
    jle     .L1_i_next
.L1_tail_loop:
    movq    %r10, %rcx
    subq    %rdx, %rcx
    cmpq    $0, %rcx
    jle     .L1_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rbp, %rbp
.L1_tail_k:
    cmpq    %r12, %rbp
    jge     .L1_tail_k_done

    movq    %rbp, %rcx
    imulq   %r11, %rcx
    leaq    (%r14,%rcx,8), %rbx

    vmovsd  (%rdi,%rbp,8), %xmm2
    vmulsd  (%rbx,%rdx,8), %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm0

    incq    %rbp
    jmp     .L1_tail_k
.L1_tail_k_done:
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rdx,8)

    incq    %rdx
    jmp     .L1_tail_loop

.L1_i_next:
    movq    %r10, %r11           /* restore nj if it was overwritten */

    incq    %rax
    jmp     .L1_i

.L2_start:
    /* ===== Stage 2: D = tmp * C + beta * D ===== */
    xorq    %rax, %rax
.L2_i:
    cmpq    %r10, %rax
    jge     .L_done

    movq    %rax, %rdx
    imulq   %r11, %rdx
    leaq    (%r8,%rdx,8), %rsi   /* rsi = &tmp[i,0] */

    movq    %rax, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rdi  /* rdi = &D[i,0] */

    movq    %r13, %rcx
    cmpq    $0, %rcx
    je      .L2_i_next

    xorq    %rdx, %rdx
    movq    %r13, %r10           /* r10 = nl (free in stage 2) */
.L2_l:
    movq    %r10, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L2_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbp, %rbp
.L2_j:
    cmpq    %r11, %rbp
    jge     .L2_j_done

    movq    %rbp, %rcx
    imulq   %r13, %rcx
    leaq    (%r15,%rcx,8), %rcx  /* rcx = &C[j,0] */

    vbroadcastsd (%rsi,%rbp,8), %ymm2
    vmovupd (%rcx,%rdx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rbp
    jmp     .L2_j
.L2_j_done:
    vmovupd (%rdi,%rdx,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdi,%rdx,8)

    addq    $4, %rdx
    jmp     .L2_l

.L2_tail:
    cmpq    $0, %rcx
    jle     .L2_i_next
.L2_tail_loop:
    movq    %r10, %rcx
    subq    %rdx, %rcx
    cmpq    $0, %rcx
    jle     .L2_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rbp, %rbp
.L2_tail_j:
    cmpq    %r11, %rbp
    jge     .L2_tail_j_done

    movq    %rbp, %rcx
    imulq   %r13, %rcx
    leaq    (%r15,%rcx,8), %rcx

    vmovsd  (%rsi,%rbp,8), %xmm2
    vmulsd  (%rcx,%rdx,8), %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm0

    incq    %rbp
    jmp     .L2_tail_j
.L2_tail_j_done:
    vmovsd  (%rdi,%rdx,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)

    incq    %rdx
    jmp     .L2_tail_loop

.L2_i_next:
    movq    %r10, %r13           /* restore nl if it was overwritten */

    incq    %rax
    jmp     .L2_i

.L_done:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
