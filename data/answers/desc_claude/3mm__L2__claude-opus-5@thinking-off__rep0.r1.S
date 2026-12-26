/* call-id: 301472 */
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
 *
 * Frame layout (relative to %rbp):
 *   -8 .. -40   : pushed rbx, r12, r13, r14, r15
 *   -48 ...     : our locals  (NOTE: must not overlap the pushes!)
 */

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                      /*  -8(%rbp) */
    pushq   %r12                      /* -16(%rbp) */
    pushq   %r13                      /* -24(%rbp) */
    pushq   %r14                      /* -32(%rbp) */
    pushq   %r15                      /* -40(%rbp) */
    subq    $160, %rsp                /* locals from -48(%rbp) down to -200 */

/* local slot names (all below the saved registers) */
#define L_M     -48(%rbp)
#define L_LIM16 -56(%rbp)
#define L_LIM4  -64(%rbp)
#define L_NI    -72(%rbp)
#define L_NJ    -80(%rbp)
#define L_NK    -88(%rbp)
#define L_NL    -96(%rbp)
#define L_NM    -104(%rbp)
#define L_E     -112(%rbp)
#define L_A     -120(%rbp)
#define L_B     -128(%rbp)
#define L_F     -136(%rbp)
#define L_C     -144(%rbp)
#define L_D     -152(%rbp)
#define L_G     -160(%rbp)

    /* ---------------- save all parameters in our frame -------------- */
    movq    %rdi, L_NI                /* ni */
    movq    %rsi, L_NJ                /* nj */
    movq    %rdx, L_NK                /* nk */
    movq    %rcx, L_NL                /* nl */
    movq    %r8,  L_NM                /* nm */
    movq    %r9,  L_E                 /* E  */
    movq    16(%rbp), %rax
    movq    %rax, L_A                 /* A  */
    movq    24(%rbp), %rax
    movq    %rax, L_B                 /* B  */
    movq    32(%rbp), %rax
    movq    %rax, L_F                 /* F  */
    movq    40(%rbp), %rax
    movq    %rax, L_C                 /* C  */
    movq    48(%rbp), %rax
    movq    %rax, L_D                 /* D  */
    movq    56(%rbp), %rax
    movq    %rax, L_G                 /* G  */

    /* ============ step 1:  E = A * B    (ni x nk)*(nk x nj) ========= */
    movq    L_A,  %r11                /* X = A     */
    movq    L_B,  %rsi                /* Z = B     */
    movq    L_E,  %r10                /* Y = E     */
    movq    L_NI, %rax
    movq    %rax, L_M                 /* m = ni    */
    movq    L_NK, %r8                 /* p = nk    */
    movq    L_NJ, %r9                 /* n = nj    */
    leaq    .Lret1(%rip), %rbx
    jmp     .Lgemm
.Lret1:

    /* ============ step 2:  F = C * D    (nj x nm)*(nm x nl) ========= */
    movq    L_C,  %r11                /* X = C     */
    movq    L_D,  %rsi                /* Z = D     */
    movq    L_F,  %r10                /* Y = F     */
    movq    L_NJ, %rax
    movq    %rax, L_M                 /* m = nj    */
    movq    L_NM, %r8                 /* p = nm    */
    movq    L_NL, %r9                 /* n = nl    */
    leaq    .Lret2(%rip), %rbx
    jmp     .Lgemm
.Lret2:

    /* ============ step 3:  G = E * F    (ni x nj)*(nj x nl) ========= */
    movq    L_E,  %r11                /* X = E     */
    movq    L_F,  %rsi                /* Z = F     */
    movq    L_G,  %r10                /* Y = G     */
    movq    L_NI, %rax
    movq    %rax, L_M                 /* m = ni    */
    movq    L_NJ, %r8                 /* p = nj    */
    movq    L_NL, %r9                 /* n = nl    */
    leaq    .Lret3(%rip), %rbx
    jmp     .Lgemm
.Lret3:

    vzeroupper
    addq    $160, %rsp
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
 *            L_M = m                    %rbx = continuation address
 *
 *  loop order i - k - j :
 *      for i:  Y[i][0..n) = 0
 *              for k:  s = X[i][k]
 *                      for j:  Y[i][j] += s * Z[k][j]
 *
 *  working regs: rax rcx rdx rdi r10 r11 r12 r13 r14 r15, ymm0-ymm7
 *  preserved   : rbx rbp rsp rsi r8 r9
 * ------------------------------------------------------------------ */
.Lgemm:
    cmpq    $0, L_M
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
    movq    %r12, L_LIM16
    movq    %rdi, L_LIM4

    xorq    %r15, %r15                /* i = 0 */

.Lgemm_i:
    /* -------- clear the output row -------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    L_LIM4, %rdx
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
    movq    L_LIM16, %rdx             /* 16-wide limit */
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
    movq    L_LIM4, %rdx              /* 4-wide limit */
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
    cmpq    L_M, %r15
    jl      .Lgemm_i

.Lgemm_done:
    jmp     *%rbx

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
