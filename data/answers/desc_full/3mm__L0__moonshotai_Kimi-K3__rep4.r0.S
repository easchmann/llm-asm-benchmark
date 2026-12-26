/*
 * mm3: E = A*B ; F = C*D ; G = E*F
 *
 * SysV AMD64 arguments:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   stack: A=8, B=16, F=24, C=32, D=40, G=48  (offsets at entry)
 *
 * Strategy (for each product): for each output row, zero it, then for
 * each k broadcast the scalar A[i][k] and FMA-less rank-1 update
 * row_j += a * B[k][j] with 4-wide AVX plus a scalar tail.  No FMA
 * instructions are used (only AVX/AVX2/SSE2 as allowed).
 */
    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* rbx = ni */
    movq    %rsi, %rbp          /* rbp = nj */
    movq    %rdx, %r12          /* r12 = nk */
    movq    %rcx, %r13          /* r13 = nl */
    movq    %r8,  %r14          /* r14 = nm */
    movq    %r9,  %r15          /* r15 = E  */
    /* stack args after 6 pushes: A=56, B=64, F=72, C=80, D=88, G=96 */

    vxorpd  %ymm0, %ymm0, %ymm0 /* constant zero vector */

/* ---------------- E = A * B  (ni x nk)(nk x nj) ---------------- */
    movq    56(%rsp), %r8       /* r8 = A */
    movq    64(%rsp), %r9       /* r9 = B */
    xorl    %edi, %edi          /* i = 0 */
.Le_i:
    cmpq    %rbx, %rdi
    jge     .Le_done
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    (%r15,%rax,8), %r10 /* r10 = &E[i][0] */
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r8,%rax,8), %r11  /* r11 = &A[i][0] */
    /* zero E row */
    xorl    %ecx, %ecx
    movq    %rbp, %rax
    andq    $-4, %rax
.Le_z4:
    cmpq    %rax, %rcx
    jge     .Le_zt
    vmovupd %ymm0, (%r10,%rcx,8)
    addq    $4, %rcx
    jmp     .Le_z4
.Le_zt:
    cmpq    %rbp, %rcx
    jge     .Le_k0
    vmovsd  %xmm0, (%r10,%rcx,8)
    incq    %rcx
    jmp     .Le_zt
.Le_k0:
    xorl    %esi, %esi          /* k = 0 */
.Le_k:
    cmpq    %r12, %rsi
    jge     .Le_ni
    movq    %rsi, %rax
    imulq   %rbp, %rax
    leaq    (%r9,%rax,8), %rdx  /* rdx = &B[k][0] */
    vbroadcastsd (%r11,%rsi,8), %ymm1   /* a = A[i][k] */
    xorl    %ecx, %ecx          /* j = 0 */
    movq    %rbp, %rax
    andq    $-4, %rax
.Le_j4:
    cmpq    %rax, %rcx
    jge     .Le_jt
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r10,%rcx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rcx,8)
    addq    $4, %rcx
    jmp     .Le_j4
.Le_jt:
    cmpq    %rbp, %rcx
    jge     .Le_nk
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rcx,8)
    incq    %rcx
    jmp     .Le_jt
.Le_nk:
    incq    %rsi
    jmp     .Le_k
.Le_ni:
    incq    %rdi
    jmp     .Le_i
.Le_done:

/* ---------------- F = C * D  (nj x nm)(nm x nl) ---------------- */
    movq    72(%rsp), %r12      /* r12 = F  (nk no longer needed) */
    movq    80(%rsp), %r8       /* r8 = C */
    movq    88(%rsp), %r9       /* r9 = D */
    xorl    %edi, %edi          /* i = 0 */
.Lf_i:
    cmpq    %rbp, %rdi
    jge     .Lf_done
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r12,%rax,8), %r10 /* r10 = &F[i][0] */
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%r8,%rax,8), %r11  /* r11 = &C[i][0] */
    /* zero F row */
    xorl    %ecx, %ecx
    movq    %r13, %rax
    andq    $-4, %rax
.Lf_z4:
    cmpq    %rax, %rcx
    jge     .Lf_zt
    vmovupd %ymm0, (%r10,%rcx,8)
    addq    $4, %rcx
    jmp     .Lf_z4
.Lf_zt:
    cmpq    %r13, %rcx
    jge     .Lf_k0
    vmovsd  %xmm0, (%r10,%rcx,8)
    incq    %rcx
    jmp     .Lf_zt
.Lf_k0:
    xorl    %esi, %esi          /* k = 0 */
.Lf_k:
    cmpq    %r14, %rsi
    jge     .Lf_ni
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r9,%rax,8), %rdx  /* rdx = &D[k][0] */
    vbroadcastsd (%r11,%rsi,8), %ymm1   /* c = C[i][k] */
    xorl    %ecx, %ecx          /* j = 0 */
    movq    %r13, %rax
    andq    $-4, %rax
.Lf_j4:
    cmpq    %rax, %rcx
    jge     .Lf_jt
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r10,%rcx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rcx,8)
    addq    $4, %rcx
    jmp     .Lf_j4
.Lf_jt:
    cmpq    %r13, %rcx
    jge     .Lf_nk
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rcx,8)
    incq    %rcx
    jmp     .Lf_jt
.Lf_nk:
    incq    %rsi
    jmp     .Lf_k
.Lf_ni:
    incq    %rdi
    jmp     .Lf_i
.Lf_done:

/* ---------------- G = E * F  (ni x nj)(nj x nl) ---------------- */
    movq    96(%rsp), %r9       /* r9 = G */
    xorl    %edi, %edi          /* i = 0 */
.Lg_i:
    cmpq    %rbx, %rdi
    jge     .Lg_done
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r9,%rax,8), %r10  /* r10 = &G[i][0] */
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    (%r15,%rax,8), %r11 /* r11 = &E[i][0] */
    /* zero G row */
    xorl    %ecx, %ecx
    movq    %r13, %rax
    andq    $-4, %rax
.Lg_z4:
    cmpq    %rax, %rcx
    jge     .Lg_zt
    vmovupd %ymm0, (%r10,%rcx,8)
    addq    $4, %rcx
    jmp     .Lg_z4
.Lg_zt:
    cmpq    %r13, %rcx
    jge     .Lg_k0
    vmovsd  %xmm0, (%r10,%rcx,8)
    incq    %rcx
    jmp     .Lg_zt
.Lg_k0:
    xorl    %esi, %esi          /* k = 0 */
.Lg_k:
    cmpq    %rbp, %rsi
    jge     .Lg_ni
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r12,%rax,8), %rdx /* rdx = &F[k][0] */
    vbroadcastsd (%r11,%rsi,8), %ymm1   /* e = E[i][k] */
    xorl    %ecx, %ecx          /* j = 0 */
    movq    %r13, %rax
    andq    $-4, %rax
.Lg_j4:
    cmpq    %rax, %rcx
    jge     .Lg_jt
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r10,%rcx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rcx,8)
    addq    $4, %rcx
    jmp     .Lg_j4
.Lg_jt:
    cmpq    %r13, %rcx
    jge     .Lg_nk
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rcx,8)
    incq    %rcx
    jmp     .Lg_jt
.Lg_nk:
    incq    %rsi
    jmp     .Lg_k
.Lg_ni:
    incq    %rdi
    jmp     .Lg_i
.Lg_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
