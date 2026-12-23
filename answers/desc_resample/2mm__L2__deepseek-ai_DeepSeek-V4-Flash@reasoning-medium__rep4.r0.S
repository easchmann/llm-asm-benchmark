/* mm2: D = alpha * A * B * C + beta * D
   A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj
   Uses AVX2, handles arbitrary sizes. */

    .text
    .globl mm2
    .type mm2, @function

mm2:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments */
    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* nl */
    movq    %r8,  %rbx      /* tmp */
    movq    %r9,  %rbp      /* A */
    movq    56(%rsp), %r8   /* B (after push, offset) */
    movq    64(%rsp), %r9   /* C */
    movq    72(%rsp), %r10  /* D */

    /* Move alpha and beta to non‑volatile XMM registers */
    vmovsd  %xmm0, %xmm2    /* alpha */
    vmovsd  %xmm1, %xmm3    /* beta */

    /* ------------------------------------------------------------
       Phase 1: tmp = alpha * A * B
       For each row i, vectorize over j (4 columns at a time).
       ------------------------------------------------------------ */
    movq    $0, %r11        /* i = 0 */
.L_i_loop:
    cmpq    %r12, %r11
    jge     .L_i_done

    /* row_A = A + i*nk*8 */
    movq    %rbp, %rax
    movq    %r11, %rcx
    imulq   %r14, %rcx
    leaq    (%rax,%rcx,8), %rsi

    /* row_tmp = tmp + i*nj*8 */
    movq    %rbx, %rax
    movq    %r11, %rcx
    imulq   %r13, %rcx
    leaq    (%rax,%rcx,8), %rdi

    /* j = 0 */
    movq    $0, %rdx
.L_j_loop:
    cmpq    %r13, %rdx
    jge     .L_j_done

    /* Remaining columns */
    movq    %r13, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L_j_tail

    /* ---- Vector block: 4 columns ---- */
    vxorpd  %ymm0, %ymm0, %ymm0    /* acc = 0 */

    /* k loop */
    movq    $0, %rcx
.L_k_loop_vec:
    cmpq    %r14, %rcx
    jge     .L_k_done_vec

    /* a = A[i][k] */
    movq    %rsi, %rax
    vmovsd  (%rax,%rcx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* b = B[k][j..j+3] */
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    addq    %r8, %rax
    vmovupd (%rax), %ymm5

    /* acc += a * b */
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    incq    %rcx
    jmp     .L_k_loop_vec
.L_k_done_vec:

    /* acc *= alpha */
    vbroadcastsd %xmm2, %ymm4
    vmulpd  %ymm4, %ymm0, %ymm0

    /* store to tmp[i][j..j+3] */
    movq    %rdx, %rax
    shlq    $3, %rax
    addq    %rdi, %rax
    vmovupd %ymm0, (%rax)

    addq    $4, %rdx
    jmp     .L_j_loop

    /* ---- Scalar tail for j ---- */
.L_j_tail:
    /* j in %rdx, scan until nj */
    movq    %rdx, %rcx          /* current j */
.L_j_tail_loop:
    cmpq    %r13, %rcx
    jge     .L_j_tail_done

    /* sum = 0 */
    vxorpd  %xmm1, %xmm1, %xmm1

    /* k loop */
    movq    $0, %rdx            /* k = 0 (use rdx as k) */
.L_k_loop_tail:
    cmpq    %r14, %rdx
    jge     .L_k_done_tail

    /* a = A[i][k] */
    movq    %rsi, %rax
    vmovsd  (%rax,%rdx,8), %xmm4

    /* b = B[k][j] */
    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    addq    %r8, %rax
    vmovsd  (%rax), %xmm5

    vmulpd  %xmm4, %xmm5, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1

    incq    %rdx
    jmp     .L_k_loop_tail
.L_k_done_tail:

    /* sum *= alpha */
    vmovsd  %xmm2, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm1

    /* tmp[i][j] = sum */
    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %rdi, %rax
    vmovsd  %xmm1, (%rax)

    incq    %rcx
    jmp     .L_j_tail_loop
.L_j_tail_done:

    incq    %r11
    jmp     .L_i_loop
.L_i_done:

    /* ------------------------------------------------------------
       Phase 2: D = tmp * C + beta * D
       For each row i, vectorize over l (4 columns at a time).
       ------------------------------------------------------------ */
    movq    $0, %r11
.L_i2_loop:
    cmpq    %r12, %r11
    jge     .L_i2_done

    /* row_tmp = tmp + i*nj*8 */
    movq    %rbx, %rax
    movq    %r11, %rcx
    imulq   %r13, %rcx
    leaq    (%rax,%rcx,8), %rsi

    /* row_D = D + i*nl*8 */
    movq    %r10, %rax
    movq    %r11, %rcx
    imulq   %r15, %rcx
    leaq    (%rax,%rcx,8), %rdi

    /* l = 0 */
    movq    $0, %rdx
.L_l_loop:
    cmpq    %r15, %rdx
    jge     .L_l_done

    /* Remaining columns */
    movq    %r15, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L_l_tail

    /* ---- Vector block: 4 columns ---- */
    vxorpd  %ymm0, %ymm0, %ymm0    /* acc = 0 */

    /* j loop */
    movq    $0, %rcx
.L_j2_loop_vec:
    cmpq    %r13, %rcx
    jge     .L_j2_done_vec

    /* t = tmp[i][j] */
    movq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%rsi,%rax), %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* c = C[j][l..l+3] */
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    addq    %r9, %rax
    vmovupd (%rax), %ymm5

    /* acc += t * c */
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    incq    %rcx
    jmp     .L_j2_loop_vec
.L_j2_done_vec:

    /* load D_old[l..l+3] */
    movq    %rdx, %rax
    shlq    $3, %rax
    addq    %rdi, %rax
    vmovupd (%rax), %ymm5

    /* D = beta * D_old + acc */
    vbroadcastsd %xmm3, %ymm4
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    /* store D[i][l..l+3] */
    vmovupd %ymm0, (%rax)

    addq    $4, %rdx
    jmp     .L_l_loop

    /* ---- Scalar tail for l ---- */
.L_l_tail:
    /* l in %rdx, scan until nl */
    movq    %rdx, %rcx
.L_l_tail_loop:
    cmpq    %r15, %rcx
    jge     .L_l_tail_done

    /* sum = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* j loop */
    movq    $0, %rdx
.L_j2_loop_tail:
    cmpq    %r13, %rdx
    jge     .L_j2_done_tail

    /* t = tmp[i][j] */
    movq    %rdx, %rax
    shlq    $3, %rax
    vmovsd  (%rsi,%rax), %xmm4

    /* c = C[j][l] */
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    addq    %r9, %rax
    vmovsd  (%rax), %xmm5

    vmulpd  %xmm4, %xmm5, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0

    incq    %rdx
    jmp     .L_j2_loop_tail
.L_j2_done_tail:

    /* load D_old[l] */
    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %rdi, %rax
    vmovsd  (%rax), %xmm4

    /* D = beta * D_old + sum */
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)

    incq    %rcx
    jmp     .L_l_tail_loop
.L_l_tail_done:

    incq    %r11
    jmp     .L_i2_loop
.L_i2_done:

    /* Restore registers and return */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   mm2, .-mm2
