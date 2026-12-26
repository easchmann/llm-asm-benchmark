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

    /* rdi=ni, rsi=nj, rdx=nk, rcx=nl,
       xmm0=alpha, xmm1=beta,
       r8=tmp, r9=A, 16(B), 24(C), 32(D) */

    movq    %rdi, %r12              /* r12 = ni  */
    movq    %rsi, %r13              /* r13 = nj  */
    movq    %rdx, %r14              /* r14 = nk  */
    movq    %rcx, %r15              /* r15 = nl  */

    movq    %r8,  %rax              /* rax = tmp */
    movq    %r9,  %rbx              /* rbx = A   */
    movq    16(%rbp), %r8           /* r8  = B   */
    movq    24(%rbp), %r9           /* r9  = C   */
    movq    32(%rbp), %r10          /* r10 = D   */

    vbroadcastsd %xmm0, %ymm8       /* ymm8 = alpha (x4) */
    vbroadcastsd %xmm1, %ymm9       /* ymm9 = beta  (x4) */

    /* ============ LOOP 1 ============ */
    xorq    %r11, %r11              /* r11 = i = 0 */

.L_i1:
    cmpq    %r12, %r11
    jge     .L_i1_done

    /* rcx = &tmp[i,0]  */
    movq    %r11, %rcx
    imulq   %r13, %rcx
    leaq    (%rax, %rcx, 8), %rcx

    /* zero tmp[i,:] */
    vxorpd  %ymm15, %ymm15, %ymm15
    movq    %rcx, %rdx
    movq    %r13, %rsi

.L_z1:
    cmpq    $4, %rsi
    jl      .L_z1t
    vmovupd %ymm15, (%rdx)
    addq    $32, %rdx
    subq    $4, %rsi
    jmp     .L_z1
.L_z1t:
    testq   %rsi, %rsi
    jz      .L_z1d
.L_z1tl:
    movq    $0, (%rdx)
    addq    $8, %rdx
    decq    %rsi
    jnz     .L_z1tl
.L_z1d:

    /* rdx = &A[i,0] */
    movq    %r11, %rdx
    imulq   %r14, %rdx
    leaq    (%rbx, %rdx, 8), %rdx

    /* rsi = &B[0,0] */
    movq    %r8,  %rsi

    /* rdi = k count = nk */
    movq    %r14, %rdi

.L_k1:
    testq   %rdi, %rdi
    jz      .L_k1_done

    /* scalar s = alpha * A[i,k] */
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2     /* low lane of ymm8 is alpha */

    /* ymm3 = s (broadcast) */
    vbroadcastsd %xmm2, %ymm3

    /* inner j loop over nj */
    movq    %rcx, %r11              /* &tmp[i,0] cursor */
    movq    %rsi, %r10              /* &B[k,0]  cursor */
    movq    %r13, %r9               /* j count = nj    */

.L_j1:
    cmpq    $4, %r9
    jl      .L_j1t
    vmovupd (%r10), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%r11), %ymm4, %ymm4
    vmovupd %ymm4, (%r11)
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r9
    jmp     .L_j1

.L_j1t:
    testq   %r9, %r9
    jz      .L_j1d
.L_j1tl:
    vmovsd  (%r10), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4     /* scalar(flat xmm2) * B */
    vaddsd  (%r11), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %r9
    jnz     .L_j1tl
.L_j1d:

    /* advance k */
    addq    $8, %rdx                /* A[i, k+1] */
    movq    %r13, %r9
    shlq    $3, %r9                 /* nj * 8 */
    addq    %r9, %rsi               /* B[k+1, 0] */
    decq    %rdi
    jmp     .L_k1

.L_k1_done:
    incq    %r11
    jmp     .L_i1

.L_i1_done:

    /* ============ LOOP 2 ============ */
    xorq    %r11, %r11              /* r11 = i = 0 */

.L_i2:
    cmpq    %r12, %r11
    jge     .L_i2_done

    /* rcx = &D[i,0] */
    movq    %r11, %rcx
    imulq   %r15, %rcx
    leaq    (%r10, %rcx, 8), %rcx

    /* D[i,:] *= beta */
    movq    %rcx, %rdx
    movq    %r15, %rsi

.L_s2:
    cmpq    $4, %rsi
    jl      .L_s2t
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx)
    addq    $32, %rdx
    subq    $4, %rsi
    jmp     .L_s2
.L_s2t:
    testq   %rsi, %rsi
    jz      .L_s2d
.L_s2tl:
    vmovsd  (%rdx), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4     /* low lane of ymm9 is beta */
    vmovsd  %xmm4, (%rdx)
    addq    $8, %rdx
    decq    %rsi
    jnz     .L_s2tl
.L_s2d:

    /* rdx = &tmp[i,0] */
    movq    %r11, %rdx
    imulq   %r13, %rdx
    leaq    (%rax, %rdx, 8), %rdx

    /* rsi = &C[0,0] */
    movq    %r9,  %rsi

    /* rdi = k count = nj */
    movq    %r13, %rdi

.L_k2:
    testq   %rdi, %rdi
    jz      .L_k2_done

    /* scalar s = tmp[i,k] */
    vmovsd  (%rdx), %xmm2

    /* broadcast */
    vbroadcastsd %xmm2, %ymm3

    /* inner j loop over nl */
    movq    %rcx, %r11              /* &D[i,0] cursor */
    movq    %rsi, %r10              /* &C[k,0] cursor */
    movq    %r15, %r9               /* j count = nl  */

.L_j2:
    cmpq    $4, %r9
    jl      .L_j2t
    vmovupd (%r10), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%r11), %ymm4, %ymm4
    vmovupd %ymm4, (%r11)
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r9
    jmp     .L_j2

.L_j2t:
    testq   %r9, %r9
    jz      .L_j2d
.L_j2tl:
    vmovsd  (%r10), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4     /* scalar * C */
    vaddsd  (%r11), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %r9
    jnz     .L_j2tl
.L_j2d:

    addq    $8, %rdx                /* tmp[i, k+1] */
    movq    %r15, %r9
    shlq    $3, %r9                 /* nl * 8 */
    addq    %r9, %rsi               /* C[k+1, 0] */
    decq    %rdi
    jmp     .L_k2

.L_k2_done:
    incq    %r11
    jmp     .L_i2

.L_i2_done:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
