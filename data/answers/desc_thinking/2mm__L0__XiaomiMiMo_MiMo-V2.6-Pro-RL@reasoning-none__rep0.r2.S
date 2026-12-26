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

    /* Parameters (System V):
       rdi=ni, rsi=nj, rdx=nk, rcx=nl,
       xmm0=alpha, xmm1=beta,
       r8=tmp, r9=A,
       16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D
    */

    /* Spill all parameters to fixed stack slots below rsp (red zone is 
       only 128 bytes and calls aren't made, so it's safe), but to keep 
       things simple we use the already-allocated stack via subq. */
    subq    $64, %rsp                /* keep 16-byte alignment (before: rsp%16==8) */
    /* now rsp % 16 == 8? Let's check: at entry rsp%16==8 (ret addr). 
       push rbp -> rsp%16==0. push 5 regs -> rsp%16 == 8 (5*8=40, 0-40 -> 8 mod 16... 
       let's just align with andq). */

    andq    $-16, %rsp
    /* rsp is now 16-byte aligned; we keep 64 bytes of scratch. */

    movq    %rdi,  0(%rsp)            /* ni  */
    movq    %rsi,  8(%rsp)            /* nj  */
    movq    %rdx, 16(%rsp)            /* nk  */
    movq    %rcx, 24(%rsp)            /* nl  */
    movq    %r8,  32(%rsp)            /* tmp */
    movq    %r9,  40(%rsp)            /* A   */
    /* B, C, D already on stack at 16(%rbp), 24(%rbp), 32(%rbp) */

    /* Keep alpha/beta broadcast in ymm registers */
    vbroadcastsd %xmm0, %ymm8         /* ymm8 = alpha broadcast */
    vbroadcastsd %xmm1, %ymm9         /* ymm9 = beta  broadcast */

    /* ================= PHASE 1: tmp = alpha * A * B ================= */
    xorq    %r11, %r11                /* i = 0 */

    /* For performance we'll compute offsets with imul each row. */

.L_i1:
    movq    0(%rsp), %rax             /* ni */
    cmpq    %rax, %r11
    jge     .L_i1_done

    /* base addresses for this i */
    movq    8(%rsp), %r8              /* nj */
    movq    16(%rsp), %r9             /* nk */

    /* rdi = &tmp[i,0] = tmp + i*nj*8 */
    movq    %r11, %rdi
    imulq   %r8, %rdi
    movq    32(%rsp), %rax            /* tmp */
    leaq    (%rax, %rdi, 8), %rdi

    /* rsi = &A[i,0] = A + i*nk*8 */
    movq    %r11, %rsi
    imulq   %r9, %rsi
    movq    40(%rsp), %rax            /* A */
    leaq    (%rax, %rsi, 8), %rsi

    /* rdx = &B[0,0] */
    movq    16(%rbp), %rdx            /* B */

    /* zero tmp[i,:] */
    movq    %rdi, %rax
    movq    %r8,  %rcx                /* nj */
.L_z1:
    cmpq    $4, %rcx
    jl      .L_z1t
    vxorpd  %ymm4, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .L_z1
.L_z1t:
    testq   %rcx, %rcx
    jz      .L_z1d
    vxorpd  %xmm4, %xmm4, %xmm4
.L_z1tl:
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .L_z1tl
.L_z1d:

    /* k loop */
    movq    %r14, %rax                /* placeholder, will use r14 */
    movq    16(%rsp), %r14            /* nk */
    movq    8(%rsp),  %r15            /* nj */

.L_k1:
    testq   %r14, %r14
    jz      .L_k1_done

    /* s = alpha * A[i,k]  (flat) */
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2

    /* broadcast */
    vbroadcastsd %xmm2, %ymm3

    /* inner j over nj */
    movq    %rdi, %rax                /* dst cursor */
    movq    %rdx, %rcx                /* B row cursor */
    movq    %r15, %r10                /* j count */

.L_j1:
    cmpq    $4, %r10
    jl      .L_j1t
    vmovupd (%rcx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rax), %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rcx
    addq    $32, %rax
    subq    $4, %r10
    jmp     .L_j1

.L_j1t:
    testq   %r10, %r10
    jz      .L_j1d
.L_j1tl:
    vmovsd  (%rcx), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%rax), %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rcx
    addq    $8, %rax
    decq    %r10
    jnz     .L_j1tl
.L_j1d:

    /* advance k */
    addq    $8, %rsi                  /* A[i,k+1] */
    movq    %r15, %rax
    shlq    $3, %rax                  /* nj*8 */
    addq    %rax, %rdx                /* B[k+1,0] */
    decq    %r14
    jmp     .L_k1

.L_k1_done:
    incq    %r11
    jmp     .L_i1

.L_i1_done:

    /* ================= PHASE 2: D = beta*D + tmp*C ================= */
    xorq    %r11, %r11                /* i = 0 */

.L_i2:
    movq    0(%rsp), %rax             /* ni */
    cmpq    %rax, %r11
    jge     .L_i2_done

    movq    8(%rsp), %r8              /* nj */
    movq    24(%rsp), %r9             /* nl */

    /* rdi = &D[i,0] */
    movq    %r11, %rdi
    imulq   %r9, %rdi
    movq    32(%rbp), %rax            /* D */
    leaq    (%rax, %rdi, 8), %rdi

    /* rsi = &tmp[i,0] */
    movq    %r11, %rsi
    imulq   %r8, %rsi
    movq    32(%rsp), %rax            /* tmp */
    leaq    (%rax, %rsi, 8), %rsi

    /* rdx = &C[0,0] */
    movq    24(%rbp), %rdx            /* C */

    /* D[i,:] *= beta */
    movq    %rdi, %rax
    movq    %r9,  %rcx                /* nl */
.L_s2:
    cmpq    $4, %rcx
    jl      .L_s2t
    vmovupd (%rax), %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .L_s2
.L_s2t:
    testq   %rcx, %rcx
    jz      .L_s2d
.L_s2tl:
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .L_s2tl
.L_s2d:

    /* k loop over nj */
    movq    8(%rsp), %r14             /* nj  */
    movq    24(%rsp), %r15            /* nl  */

.L_k2:
    testq   %r14, %r14
    jz      .L_k2_done

    /* s = tmp[i,k] */
    vmovsd  (%rsi), %xmm2
    vbroadcastsd %xmm2, %ymm3

    /* inner j over nl */
    movq    %rdi, %rax                /* dst cursor */
    movq    %rdx, %rcx                /* C row cursor */
    movq    %r15, %r10                /* j count */

.L_j2:
    cmpq    $4, %r10
    jl      .L_j2t
    vmovupd (%rcx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rax), %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rcx
    addq    $32, %rax
    subq    $4, %r10
    jmp     .L_j2

.L_j2t:
    testq   %r10, %r10
    jz      .L_j2d
.L_j2tl:
    vmovsd  (%rcx), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%rax), %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rcx
    addq    $8, %rax
    decq    %r10
    jnz     .L_j2tl
.L_j2d:

    addq    $8, %rsi                  /* tmp[i,k+1] */
    movq    %r15, %rax
    shlq    $3, %rax                  /* nl*8 */
    addq    %rax, %rdx                /* C[k+1,0] */
    decq    %r14
    jmp     .L_k2

.L_k2_done:
    incq    %r11
    jmp     .L_i2

.L_i2_done:
    vzeroupper

    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
