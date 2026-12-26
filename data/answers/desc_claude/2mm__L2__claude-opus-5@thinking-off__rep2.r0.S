/* mm2: D = alpha*A*B*C + beta*D
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * SysV classification:
 *   INTEGER class: ni->rdi, nj->rsi, nk->rdx, nl->rcx,
 *                  tmp->r8, A->r9, then B, C, D on stack.
 *   SSE class:     alpha->xmm0, beta->xmm1
 *
 * After "push %rbp; mov %rsp,%rbp":
 *   16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
 */

    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $120, %rsp

    /* ---- save parameters into local slots ------------------------- */
    movq    %rdi, -56(%rbp)        /* ni  */
    movq    %rsi, -64(%rbp)        /* nj  */
    movq    %rdx, -72(%rbp)        /* nk  */
    movq    %rcx, -80(%rbp)        /* nl  */
    movq    %r8,  -88(%rbp)        /* tmp */
    movq    %r9,  -96(%rbp)        /* A   */

    movq    16(%rbp), %rax         /* B */
    movq    %rax, -104(%rbp)
    movq    24(%rbp), %rax         /* C */
    movq    %rax, -112(%rbp)
    movq    32(%rbp), %rax         /* D */
    movq    %rax, -120(%rbp)

    vmovsd  %xmm0, -128(%rbp)      /* alpha */
    vmovsd  %xmm1, -136(%rbp)      /* beta  */

    /* ============================================================== */
    /* Phase 1:  tmp = alpha * A * B                                   */
    /*   tmp: ni x nj,  A: ni x nk,  B: nk x nj                         */
    /*   Loop order i, k, j: streams B rows, unit stride everywhere.    */
    /* ============================================================== */

    movq    -56(%rbp), %rax        /* ni */
    testq   %rax, %rax
    jle     .Ldone

    xorq    %r12, %r12             /* i = 0 */

.Lp1_i:
    movq    -88(%rbp), %r13
    movq    %r12, %rax
    imulq   -64(%rbp), %rax        /* i*nj */
    leaq    (%r13,%rax,8), %r13    /* r13 = &tmp[i][0] */

    movq    -96(%rbp), %r14
    movq    %r12, %rax
    imulq   -72(%rbp), %rax        /* i*nk */
    leaq    (%r14,%rax,8), %r14    /* r14 = &A[i][0] */

    /* --- zero tmp row --- */
    movq    -64(%rbp), %rcx        /* nj */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %rcx, %rdx
    andq    $-4, %rdx
.Lp1_z4:
    cmpq    %rdx, %rax
    jge     .Lp1_z1
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_z4
.Lp1_z1:
    cmpq    %rcx, %rax
    jge     .Lp1_zdone
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_z1
.Lp1_zdone:

    /* --- k loop --- */
    movq    -72(%rbp), %r15        /* nk */
    testq   %r15, %r15
    jle     .Lp1_scale

    movq    -104(%rbp), %rbx       /* B row ptr */
    xorq    %r9, %r9               /* k = 0 */

.Lp1_k:
    vbroadcastsd (%r14,%r9,8), %ymm1   /* A[i][k] */

    movq    -64(%rbp), %rcx        /* nj */
    xorq    %rax, %rax
    movq    %rcx, %rdx
    andq    $-16, %rdx
    testq   %rdx, %rdx
    jle     .Lp1_j4head

.Lp1_j16:
    cmpq    %rdx, %rax
    jge     .Lp1_j4head
    vmovupd (%rbx,%rax,8), %ymm2
    vmovupd 32(%rbx,%rax,8), %ymm3
    vmovupd 64(%rbx,%rax,8), %ymm4
    vmovupd 96(%rbx,%rax,8), %ymm5
    vmovupd (%r13,%rax,8), %ymm6
    vmovupd 32(%r13,%rax,8), %ymm7
    vmovupd 64(%r13,%rax,8), %ymm8
    vmovupd 96(%r13,%rax,8), %ymm9
    vfmadd231pd %ymm1, %ymm2, %ymm6
    vfmadd231pd %ymm1, %ymm3, %ymm7
    vfmadd231pd %ymm1, %ymm4, %ymm8
    vfmadd231pd %ymm1, %ymm5, %ymm9
    vmovupd %ymm6, (%r13,%rax,8)
    vmovupd %ymm7, 32(%r13,%rax,8)
    vmovupd %ymm8, 64(%r13,%rax,8)
    vmovupd %ymm9, 96(%r13,%rax,8)
    addq    $16, %rax
    jmp     .Lp1_j16

.Lp1_j4head:
    movq    %rcx, %rdx
    andq    $-4, %rdx
.Lp1_j4:
    cmpq    %rdx, %rax
    jge     .Lp1_j1
    vmovupd (%rbx,%rax,8), %ymm2
    vmovupd (%r13,%rax,8), %ymm6
    vfmadd231pd %ymm1, %ymm2, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_j4

.Lp1_j1:
    cmpq    %rcx, %rax
    jge     .Lp1_jdone
    vmovsd  (%rbx,%rax,8), %xmm2
    vmovsd  (%r13,%rax,8), %xmm6
    vfmadd231sd %xmm1, %xmm2, %xmm6
    vmovsd  %xmm6, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_j1

.Lp1_jdone:
    movq    -64(%rbp), %rax
    leaq    (%rbx,%rax,8), %rbx    /* next B row */
    incq    %r9
    cmpq    %r15, %r9
    jl      .Lp1_k

.Lp1_scale:
    /* tmp row *= alpha */
    vbroadcastsd -128(%rbp), %ymm1
    movq    -64(%rbp), %rcx
    xorq    %rax, %rax
    movq    %rcx, %rdx
    andq    $-4, %rdx
.Lp1_s4:
    cmpq    %rdx, %rax
    jge     .Lp1_s1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_s4
.Lp1_s1:
    cmpq    %rcx, %rax
    jge     .Lp1_sdone
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_s1
.Lp1_sdone:

    incq    %r12
    cmpq    -56(%rbp), %r12
    jl      .Lp1_i

    /* ============================================================== */
    /* Phase 2:  D = tmp * C + beta * D                                */
    /*   D: ni x nl,  tmp: ni x nj,  C: nj x nl                         */
    /* ============================================================== */

    xorq    %r12, %r12             /* i = 0 */

.Lp2_i:
    movq    -120(%rbp), %r13
    movq    %r12, %rax
    imulq   -80(%rbp), %rax        /* i*nl */
    leaq    (%r13,%rax,8), %r13    /* r13 = &D[i][0] */

    movq    -88(%rbp), %r14
    movq    %r12, %rax
    imulq   -64(%rbp), %rax        /* i*nj */
    leaq    (%r14,%rax,8), %r14    /* r14 = &tmp[i][0] */

    /* --- D row *= beta --- */
    vbroadcastsd -136(%rbp), %ymm1
    movq    -80(%rbp), %rcx        /* nl */
    xorq    %rax, %rax
    movq    %rcx, %rdx
    andq    $-4, %rdx
.Lp2_b4:
    cmpq    %rdx, %rax
    jge     .Lp2_b1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_b4
.Lp2_b1:
    cmpq    %rcx, %rax
    jge     .Lp2_bdone
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp2_b1
.Lp2_bdone:

    /* --- j loop --- */
    movq    -64(%rbp), %r15        /* nj */
    testq   %r15, %r15
    jle     .Lp2_next

    movq    -112(%rbp), %rbx       /* C row ptr */
    xorq    %r9, %r9               /* j = 0 */

.Lp2_j:
    vbroadcastsd (%r14,%r9,8), %ymm1   /* tmp[i][j] */

    movq    -80(%rbp), %rcx        /* nl */
    xorq    %rax, %rax
    movq    %rcx, %rdx
    andq    $-16, %rdx
    testq   %rdx, %rdx
    jle     .Lp2_l4head

.Lp2_l16:
    cmpq    %rdx, %rax
    jge     .Lp2_l4head
    vmovupd (%rbx,%rax,8), %ymm2
    vmovupd 32(%rbx,%rax,8), %ymm3
    vmovupd 64(%rbx,%rax,8), %ymm4
    vmovupd 96(%rbx,%rax,8), %ymm5
    vmovupd (%r13,%rax,8), %ymm6
    vmovupd 32(%r13,%rax,8), %ymm7
    vmovupd 64(%r13,%rax,8), %ymm8
    vmovupd 96(%r13,%rax,8), %ymm9
    vfmadd231pd %ymm1, %ymm2, %ymm6
    vfmadd231pd %ymm1, %ymm3, %ymm7
    vfmadd231pd %ymm1, %ymm4, %ymm8
    vfmadd231pd %ymm1, %ymm5, %ymm9
    vmovupd %ymm6, (%r13,%rax,8)
    vmovupd %ymm7, 32(%r13,%rax,8)
    vmovupd %ymm8, 64(%r13,%rax,8)
    vmovupd %ymm9, 96(%r13,%rax,8)
    addq    $16, %rax
    jmp     .Lp2_l16

.Lp2_l4head:
    movq    %rcx, %rdx
    andq    $-4, %rdx
.Lp2_l4:
    cmpq    %rdx, %rax
    jge     .Lp2_l1
    vmovupd (%rbx,%rax,8), %ymm2
    vmovupd (%r13,%rax,8), %ymm6
    vfmadd231pd %ymm1, %ymm2, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_l4

.Lp2_l1:
    cmpq    %rcx, %rax
    jge     .Lp2_ldone
    vmovsd  (%rbx,%rax,8), %xmm2
    vmovsd  (%r13,%rax,8), %xmm6
    vfmadd231sd %xmm1, %xmm2, %xmm6
    vmovsd  %xmm6, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp2_l1

.Lp2_ldone:
    movq    -80(%rbp), %rax
    leaq    (%rbx,%rax,8), %rbx    /* next C row */
    incq    %r9
    cmpq    %r15, %r9
    jl      .Lp2_j

.Lp2_next:
    incq    %r12
    cmpq    -56(%rbp), %r12
    jl      .Lp2_i

.Ldone:
    vzeroupper
    addq    $120, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
