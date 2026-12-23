/* call-id: 701117 */
/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * G = (A*B) * (C*D)
 *     E = A*B   (ni x nj)   A: ni x nk, B: nk x nj
 *     F = C*D   (nj x nl)   C: nj x nm, D: nm x nl
 *     G = E*F   (ni x nl)
 *
 * All matrices row-major.
 *
 * Register args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * Stack  args:   16(%rbp)=A 24(%rbp)=B 32(%rbp)=F
 *                40(%rbp)=C 48(%rbp)=D 56(%rbp)=G
 */

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $144, %rsp

    /* ---------------- save all parameters in our frame -------------- */
    movq    %rdi,  -56(%rbp)          /* ni */
    movq    %rsi,  -64(%rbp)          /* nj */
    movq    %rdx,  -72(%rbp)          /* nk */
    movq    %rcx,  -80(%rbp)          /* nl */
    movq    %r8,   -88(%rbp)          /* nm */
    movq    %r9,   -96(%rbp)          /* E  */
    movq    16(%rbp), %rax
    movq    %rax, -104(%rbp)          /* A  */
    movq    24(%rbp), %rax
    movq    %rax, -112(%rbp)          /* B  */
    movq    32(%rbp), %rax
    movq    %rax, -120(%rbp)          /* F  */
    movq    40(%rbp), %rax
    movq    %rax, -128(%rbp)          /* C  */
    movq    48(%rbp), %rax
    movq    %rax, -136(%rbp)          /* D  */
    movq    56(%rbp), %rax
    movq    %rax, -144(%rbp)          /* G  */

    /* ============ step 1:  E = A * B    (ni x nk)*(nk x nj) ========= */
    movq    -104(%rbp), %r11          /* X = A     */
    movq    -112(%rbp), %rsi          /* Z = B     */
    movq    -96(%rbp),  %r10          /* Y = E     */
    movq    -56(%rbp),  %rax
    movq    %rax,       -8(%rbp)      /* m = ni    */
    movq    -72(%rbp),  %r8           /* p = nk    */
    movq    -64(%rbp),  %r9           /* n = nj    */
    leaq    .Lret1(%rip), %rbx
    jmp     .Lgemm
.Lret1:

    /* ============ step 2:  F = C * D    (nj x nm)*(nm x nl) ========= */
    movq    -128(%rbp), %r11          /* X = C     */
    movq    -136(%rbp), %rsi          /* Z = D     */
    movq    -120(%rbp), %r10          /* Y = F     */
    movq    -64(%rbp),  %rax
    movq    %rax,       -8(%rbp)      /* m = nj    */
    movq    -88(%rbp),  %r8           /* p = nm    */
    movq    -80(%rbp),  %r9           /* n = nl    */
    leaq    .Lret2(%rip), %rbx
    jmp     .Lgemm
.Lret2:

    /* ============ step 3:  G = E * F    (ni x nj)*(nj x nl) ========= */
    movq    -96(%rbp),  %r11          /* X = E     */
    movq    -120(%rbp), %rsi          /* Z = F     */
    movq    -144(%rbp), %r10          /* Y = G     */
    movq    -56(%rbp),  %rax
    movq    %rax,       -8(%rbp)      /* m = ni    */
    movq    -64(%rbp),  %r8           /* p = nj    */
    movq    -80(%rbp),  %r9           /* n = nl    */
    leaq    .Lret3(%rip), %rbx
    jmp     .Lgemm
.Lret3:

    vzeroupper
    addq    $144, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ------------------------------------------------------------------
 *  .Lgemm :  Y[m x n] = X[m x p] * Z[p x n]    (row-major, no alias)
 *
 *  inputs :  %r11 = X (first row)       %rsi = Z (first row)
 *            %r10 = Y (first row)       %r8  = p      %r9 = n
 *            -8(%rbp) = m               %rbx = continuation address
 *
 *  loop order i - k - j :
 *      for i:  Y[i][0..n) = 0
 *              for k:  s = X[i][k]
 *                      for j:  Y[i][j] += s * Z[k][j]
 *  The j loop walks two contiguous rows -> fully vectorizable, and the
 *  reused broadcast scalar keeps the inner loop load/store bound only.
 *
 *  working regs: rax rcx rdx rdi r10 r11 r12 r13 r14 r15, ymm0-ymm7
 *  preserved   : rbx rbp rsp rsi r8 r9
 * ------------------------------------------------------------------ */
.Lgemm:
    cmpq    $0, -8(%rbp)
    jle     .Lgemm_done
    testq   %r9, %r9
    jle     .Lgemm_done

    movq    %r9,  %r13
    shlq    $3,   %r13                /* rowbytes of Y and Z = n*8 */
    movq    %r8,  %r14
    shlq    $3,   %r14                /* rowbytes of X       = p*8 */

    movq    %r13, %r12
    andq    $-128, %r12               /* bytes handled 16-at-a-time */
    movq    %r13, %rdi
    andq    $-32, %rdi                /* bytes handled  4-at-a-time */
    movq    %r12, -16(%rbp)
    movq    %rdi, -24(%rbp)

    xorq    %r15, %r15                /* i = 0 */

.Lgemm_i:
    /* -------- clear the output row -------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    -24(%rbp), %rdx
.Lgemm_z4:
    cmpq    %rdx, %rax
    jae     .Lgemm_z1
    vmovupd %ymm0, (%r10,%rax)
    addq    $32, %rax
    jmp     .Lgemm_z4
.Lgemm_z1:
    cmpq    %r13, %rax
    jae     .Lgemm_kinit
    vmovsd  %xmm0, (%r10,%rax)
    addq    $8, %rax
    jmp     .Lgemm_z1

.Lgemm_kinit:
    testq   %r8, %r8
    jle     .Lgemm_inext
    movq    %rsi, %rdi                /* Zrow = Z */
    xorq    %rcx, %rcx                /* k = 0 */

.Lgemm_k:
    vbroadcastsd (%r11,%rcx,8), %ymm1 /* s = X[i][k], splat */
    vxorpd  %ymm7, %ymm7, %ymm7
    vcmpneqpd %ymm7, %ymm1, %ymm6
    vmovmskpd %ymm6, %eax
    testl   %eax, %eax
    jz      .Lgemm_knext              /* s == 0 : nothing to add */

    xorq    %rax, %rax
    movq    -16(%rbp), %rdx           /* 16-wide limit */
    testq   %rdx, %rdx
    jz      .Lgemm_j4head

.Lgemm_j16:
    cmpq    %rdx, %rax
    jae     .Lgemm_j4head
    vmovupd    (%rdi,%rax), %ymm2
    vmovupd  32(%rdi,%rax), %ymm3
    vmovupd  64(%rdi,%rax), %ymm4
    vmovupd  96(%rdi,%rax), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd     (%r10,%rax), %ymm2, %ymm2
    vaddpd   32(%r10,%rax), %ymm3, %ymm3
    vaddpd   64(%r10,%rax), %ymm4, %ymm4
    vaddpd   96(%r10,%rax), %ymm5, %ymm5
    vmovupd %ymm2,   (%r10,%rax)
    vmovupd %ymm3, 32(%r10,%rax)
    vmovupd %ymm4, 64(%r10,%rax)
    vmovupd %ymm5, 96(%r10,%rax)
    addq    $128, %rax
    jmp     .Lgemm_j16

.Lgemm_j4head:
    movq    -24(%rbp), %rdx           /* 4-wide limit */
.Lgemm_j4:
    cmpq    %rdx, %rax
    jae     .Lgemm_j1
    vmovupd (%rdi,%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r10,%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rax)
    addq    $32, %rax
    jmp     .Lgemm_j4

.Lgemm_j1:
    cmpq    %r13, %rax
    jae     .Lgemm_knext
    vmovsd  (%rdi,%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rax)
    addq    $8, %rax
    jmp     .Lgemm_j1

.Lgemm_knext:
    addq    %r13, %rdi                /* Zrow += n*8 */
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lgemm_k

.Lgemm_inext:
    addq    %r13, %r10                /* Yrow += n*8 */
    addq    %r14, %r11                /* Xrow += p*8 */
    incq    %r15
    cmpq    -8(%rbp), %r15
    jl      .Lgemm_i

.Lgemm_done:
    jmp     *%rbx

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
