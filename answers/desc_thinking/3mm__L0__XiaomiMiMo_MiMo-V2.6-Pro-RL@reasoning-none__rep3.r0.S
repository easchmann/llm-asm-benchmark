    .text
    .globl mm3
    .type mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * System V AMD64:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   rcx = nl
 *   r8  = nm
 *   r9  = E
 *   8(%rsp entry) = A
 *   16             = B
 *   24             = F
 *   32             = C
 *   40             = D
 *   48             = G
 *
 * After push rbp; mov rsp,rbp; 5 pushes; sub $128,rsp the incoming
 * stack arguments are at 16(%rbp) .. 56(%rbp).
 *
 * Algorithm: for each output row i and each 4-wide column block j..j+3,
 * compute a dot product over k vectorised over j (columns of the right
 * operand are contiguous).  Scalar tail handles the last < 4 columns.
 */

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    /* ---- save all arguments in the local frame ---- */
    movq    %rdi,      -48(%rbp)        /* ni */
    movq    %rsi,      -56(%rbp)        /* nj */
    movq    %rdx,      -64(%rbp)        /* nk */
    movq    %rcx,      -72(%rbp)        /* nl */
    movq    %r8,       -80(%rbp)        /* nm */
    movq    %r9,       -88(%rbp)        /* E  */
    movq    16(%rbp),  -96(%rbp)        /* A  */
    movq    24(%rbp),  -104(%rbp)       /* B  */
    movq    32(%rbp),  -112(%rbp)       /* F  */
    movq    40(%rbp),  -120(%rbp)       /* C  */
    movq    48(%rbp),  -128(%rbp)       /* D  */
    movq    56(%rbp),  -136(%rbp)       /* G  */

/* =====================================================================
 * PHASE 1: E(ni x nj) = A(ni x nk) * B(nk x nj)
 * ===================================================================== */
    movq    -48(%rbp), %rbx            /* rbx = ni (outer count)   */
    movq    -56(%rbp), %r9             /* r9  = nj (column count)  */
    movq    -64(%rbp), %r8             /* r8  = nk (k count)       */
    testq   %rbx, %rbx
    jle     .Lphase2
    testq   %r9, %r9
    jle     .Lphase2

    leaq    (,%r9,8), %r13             /* r13 = nj*8  (B / E row stride) */
    leaq    (,%r8,8), %r10             /* r10 = nk*8  (A row stride)     */

    xorq    %r14, %r14                 /* i = 0 */

.Lphase1_i:
    cmpq    %rbx, %r14
    jge     .Lphase2

    movq    %r14, %rax
    imulq   %r10, %rax
    addq    -96(%rbp), %rax            /* rax = &A[i][0] */

    movq    %r14, %rdi
    imulq   %r13, %rdi
    addq    -88(%rbp), %rdi            /* rdi = &E[i][0] */

    xorq    %r11, %r11                 /* j = 0 */

.Lphase1_j:
    movq    %r9, %r15
    subq    %r11, %r15                 /* remaining columns */
    cmpq    $4, %r15
    jl      .Lphase1_j_scalar

    /* ---- 4-column vector path ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r8, %r8
    jle     .Lphase1_vstore

    movq    %rax, %rsi                 /* rsi = &A[i][k] */
    leaq    (,%r11,8), %r12
    addq    -104(%rbp), %r12           /* r12 = &B[0][j] */
    movq    %r8, %rcx

.Lphase1_k_vec:
    vbroadcastsd (%rsi), %ymm1         /* A[i][k] -> 4 lanes            */
    vmovupd (%r12), %ymm2              /* B[k][j..j+3]                  */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rsi
    addq    %r13, %r12                 /* next row of B                 */
    decq    %rcx
    jnz     .Lphase1_k_vec

.Lphase1_vstore:
    vmovupd %ymm0, (%rdi,%r11,8)       /* E[i][j..j+3] = acc            */
    addq    $4, %r11
    jmp     .Lphase1_j

.Lphase1_j_scalar:
    testq   %r15, %r15
    jle     .Lphase1_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    testq   %r8, %r8
    jle     .Lphase1_sstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    -104(%rbp), %r12
    movq    %r8, %rcx

.Lphase1_k_scal:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lphase1_k_scal

.Lphase1_sstore:
    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lphase1_j

.Lphase1_i_next:
    incq    %r14
    jmp     .Lphase1_i

/* =====================================================================
 * PHASE 2: F(nj x nl) = C(nj x nm) * D(nm x nl)
 * ===================================================================== */
.Lphase2:
    movq    -56(%rbp), %rbx            /* rbx = nj (outer count, rows of F) */
    movq    -72(%rbp), %r9             /* r9  = nl (column count of F)      */
    movq    -80(%rbp), %r8             /* r8  = nm (k count)                */
    testq   %rbx, %rbx
    jle     .Lphase3
    testq   %r9, %r9
    jle     .Lphase3

    leaq    (,%r9,8), %r13             /* r13 = nl*8  (D / F row stride) */
    leaq    (,%r8,8), %r10             /* r10 = nm*8  (C row stride)     */

    xorq    %r14, %r14                 /* i = 0 */

.Lphase2_i:
    cmpq    %rbx, %r14
    jge     .Lphase3

    movq    %r14, %rax
    imulq   %r10, %rax
    addq    -120(%rbp), %rax           /* rax = &C[i][0] */

    movq    %r14, %rdi
    imulq   %r13, %rdi
    addq    -112(%rbp), %rdi           /* rdi = &F[i][0] */

    xorq    %r11, %r11                 /* j = 0 */

.Lphase2_j:
    movq    %r9, %r15
    subq    %r11, %r15
    cmpq    $4, %r15
    jl      .Lphase2_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r8, %r8
    jle     .Lphase2_vstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    -128(%rbp), %r12           /* r12 = &D[0][j] */
    movq    %r8, %rcx

.Lphase2_k_vec:
    vbroadcastsd (%rsi), %ymm1
    vmovupd (%r12), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lphase2_k_vec

.Lphase2_vstore:
    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .Lphase2_j

.Lphase2_j_scalar:
    testq   %r15, %r15
    jle     .Lphase2_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    testq   %r8, %r8
    jle     .Lphase2_sstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    -128(%rbp), %r12
    movq    %r8, %rcx

.Lphase2_k_scal:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lphase2_k_scal

.Lphase2_sstore:
    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lphase2_j

.Lphase2_i_next:
    incq    %r14
    jmp     .Lphase2_i

/* =====================================================================
 * PHASE 3: G(ni x nl) = E(ni x nj) * F(nj x nl)
 * ===================================================================== */
.Lphase3:
    movq    -48(%rbp), %rbx            /* rbx = ni (outer count)   */
    movq    -72(%rbp), %r9             /* r9  = nl (column count)  */
    movq    -56(%rbp), %r8             /* r8  = nj (k count)       */
    testq   %rbx, %rbx
    jle     .Ldone
    testq   %r9, %r9
    jle     .Ldone

    leaq    (,%r9,8), %r13             /* r13 = nl*8  (F / G row stride) */
    leaq    (,%r8,8), %r10             /* r10 = nj*8  (E row stride)     */

    xorq    %r14, %r14                 /* i = 0 */

.Lphase3_i:
    cmpq    %rbx, %r14
    jge     .Ldone

    movq    %r14, %rax
    imulq   %r10, %rax
    addq    -88(%rbp), %rax            /* rax = &E[i][0] */

    movq    %r14, %rdi
    imulq   %r13, %rdi
    addq    -136(%rbp), %rdi           /* rdi = &G[i][0] */

    xorq    %r11, %r11                 /* j = 0 */

.Lphase3_j:
    movq    %r9, %r15
    subq    %r11, %r15
    cmpq    $4, %r15
    jl      .Lphase3_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r8, %r8
    jle     .Lphase3_vstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    -112(%rbp), %r12           /* r12 = &F[0][j] */
    movq    %r8, %rcx

.Lphase3_k_vec:
    vbroadcastsd (%rsi), %ymm1
    vmovupd (%r12), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lphase3_k_vec

.Lphase3_vstore:
    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .Lphase3_j

.Lphase3_j_scalar:
    testq   %r15, %r15
    jle     .Lphase3_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    testq   %r8, %r8
    jle     .Lphase3_sstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    -112(%rbp), %r12
    movq    %r8, %rcx

.Lphase3_k_scal:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lphase3_k_scal

.Lphase3_sstore:
    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lphase3_j

.Lphase3_i_next:
    incq    %r14
    jmp     .Lphase3_i

/* ---------------------------------------------------------------- */
.Ldone:
    vzeroupper
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
