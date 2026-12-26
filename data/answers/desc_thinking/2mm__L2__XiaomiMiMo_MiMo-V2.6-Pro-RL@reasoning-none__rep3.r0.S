    .text
    .globl mm2
    .type mm2, @function
mm2:
    /* 
     * void mm2(long ni, long nj, long nk, long nl,
     *          double alpha, double beta,
     *          double *tmp, const double *A, const double *B,
     *          const double *C, double *D)
     *
     * SysV AMD64 ABI:
     *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
     *   xmm0 = alpha, xmm1 = beta
     *   r8 = tmp, r9 = A
     *   [rsp+8]  = B, [rsp+16] = C, [rsp+24] = D  at entry
     *
     * Register allocation:
     *   r10 = ni, r11 = nj, r12 = nk, r13 = nl
     *   r14 = B, r15 = C, rbx = D
     *   r8  = tmp (kept), r9 = A (kept)
     *   ymm13 = [alpha x 4], ymm14 = [beta x 4]
     */

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # 6 pushes = 48 bytes. Original stack: ret(8) + 3 args (24). 
    # After pushes: rsp lowered by 48. Stack args now at
    #   48+8  = 56(%rsp)  -> B
    #   48+16 = 64(%rsp)  -> C
    #   48+24 = 72(%rsp)  -> D

    movq    %rdi, %r10           # r10 = ni
    movq    %rsi, %r11           # r11 = nj
    movq    %rdx, %r12           # r12 = nk
    movq    %rcx, %r13           # r13 = nl

    movq    56(%rsp), %r14       # r14 = B
    movq    64(%rsp), %r15       # r15 = C
    movq    72(%rsp), %rbx       # rbx = D

    vbroadcastsd %xmm0, %ymm13   # alpha x 4
    vbroadcastsd %xmm1, %ymm14   # beta  x 4

    /* ============================
     * Stage 1: tmp = alpha * A * B
     * ============================ */

    xorq    %rax, %rax           # rax = i = 0

.L1_i:
    cmpq    %r10, %rax
    jge     .L2_start

    # A_row = A + i*nk
    movq    %rax, %rdx
    imulq   %r12, %rdx           # rdx = i*nk
    leaq    (%r9,%rdx,8), %rdi   # rdi = &A[i,0]

    # tmp_row = tmp + i*nj
    movq    %rax, %rdx
    imulq   %r11, %rdx           # rdx = i*nj
    leaq    (%r8,%rdx,8), %rsi   # rsi = &tmp[i,0]

    xorq    %rdx, %rdx           # rdx = j = 0

.L1_j:
    movq    %r11, %rcx
    subq    %rdx, %rcx           # rcx = nj - j
    cmpq    $4, %rcx
    jl      .L1_tail

    # Vectorized: acc = 0; for k=0..nk-1: acc += A[i,k] * B[k,j..j+3]
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbp, %rbp           # rbp = k = 0

.L1_k:
    cmpq    %r12, %rbp
    jge     .L1_k_done

    # B_row = B + k*nj
    movq    %rbp, %rcx
    imulq   %r11, %rcx
    leaq    (%r14,%rcx,8), %rbx   # rbx = &B[k,0]  (rbx is free during stage 1)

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
    movq    %r11, %rcx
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
    incq    %rax
    jmp     .L1_i

.L2_start:
    /* ============================
     * Stage 2: D = tmp*C + beta*D
     * ============================ */

    movq    72(%rsp), %rbx       # rbx = D (may have been clobbered)

    xorq    %rax, %rax           # rax = i = 0

.L2_i:
    cmpq    %r10, %rax
    jge     .L_done

    # tmp_row = tmp + i*nj
    movq    %rax, %rdx
    imulq   %r11, %rdx
    leaq    (%r8,%rdx,8), %rsi   # rsi = &tmp[i,0]

    # D_row = D + i*nl
    movq    %rax, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rdi  # rdi = &D[i,0]

    xorq    %rdx, %rdx           # rdx = l = 0

.L2_l:
    movq    %r13, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L2_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbp, %rbp           # rbp = j = 0

.L2_j:
    cmpq    %r11, %rbp
    jge     .L2_j_done

    # C_row = C + j*nl
    movq    %rbp, %rcx
    imulq   %r13, %rcx
    leaq    (%r15,%rcx,8), %rcx   # rcx = &C[j,0]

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
    movq    %r13, %rcx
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
    vmulsd  %xmm14, (%rdi,%rdx,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)

    incq    %rdx
    jmp     .L2_tail_loop

.L2_i_next:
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
