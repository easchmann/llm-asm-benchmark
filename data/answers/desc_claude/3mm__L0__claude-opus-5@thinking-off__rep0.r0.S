/* mm3: E = A*B ; F = C*D ; G = E*F   (row-major, double precision)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * Integer/pointer args:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   rcx = nl
 *   r8  = nm
 *   r9  = E
 * Stack (relative to entry rsp, ret addr at 0):
 *   8   = A
 *   16  = B
 *   24  = F
 *   32  = C
 *   40  = D
 *   48  = G
 */

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $120, %rsp

    /* 6 pushes = 48 bytes, plus 120 = 168 bytes below entry rsp.
       So entry-stack offset X maps to (X + 168)(%rsp).
         A -> 176, B -> 184, F -> 192, C -> 200, D -> 208, G -> 216 */

    /* --- Local frame layout ---
         0(%rsp)  : ni
         8(%rsp)  : nj
        16(%rsp)  : nk
        24(%rsp)  : nl
        32(%rsp)  : nm
        40(%rsp)  : E
        48(%rsp)  : A
        56(%rsp)  : B
        64(%rsp)  : F
        72(%rsp)  : C
        80(%rsp)  : D
        88(%rsp)  : G
        96(%rsp)  : kernel M (loop bound reload)
       104(%rsp)  : kernel ldL
       112(%rsp)  : kernel ldR / ldOut
    */
    movq    %rdi,  0(%rsp)
    movq    %rsi,  8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)
    movq    %r9,  40(%rsp)         /* E */
    movq    176(%rsp), %rax
    movq    %rax, 48(%rsp)         /* A */
    movq    184(%rsp), %rax
    movq    %rax, 56(%rsp)         /* B */
    movq    192(%rsp), %rax
    movq    %rax, 64(%rsp)         /* F */
    movq    200(%rsp), %rax
    movq    %rax, 72(%rsp)         /* C */
    movq    208(%rsp), %rax
    movq    %rax, 80(%rsp)         /* D */
    movq    216(%rsp), %rax
    movq    %rax, 88(%rsp)         /* G */

/* ---------------- Pass 1: E = A * B  (M=ni, K=nk, N=nj) --------- */
    movq     0(%rsp), %r10         /* M = ni */
    movq    16(%rsp), %r11         /* K = nk */
    movq     8(%rsp), %r12         /* N = nj */
    movq    48(%rsp), %r13         /* L = A */
    movq    56(%rsp), %r14         /* R = B */
    movq    40(%rsp), %r15         /* Out = E */
    leaq    .Lret1(%rip), %rbp
    jmp     .Lkernel
.Lret1:

/* ---------------- Pass 2: F = C * D  (M=nj, K=nm, N=nl) --------- */
    movq     8(%rsp), %r10         /* M = nj */
    movq    32(%rsp), %r11         /* K = nm */
    movq    24(%rsp), %r12         /* N = nl */
    movq    72(%rsp), %r13         /* L = C */
    movq    80(%rsp), %r14         /* R = D */
    movq    64(%rsp), %r15         /* Out = F */
    leaq    .Lret2(%rip), %rbp
    jmp     .Lkernel
.Lret2:

/* ---------------- Pass 3: G = E * F  (M=ni, K=nj, N=nl) --------- */
    movq     0(%rsp), %r10         /* M = ni */
    movq     8(%rsp), %r11         /* K = nj */
    movq    24(%rsp), %r12         /* N = nl */
    movq    40(%rsp), %r13         /* L = E */
    movq    64(%rsp), %r14         /* R = F */
    movq    88(%rsp), %r15         /* Out = G */
    leaq    .Lret3(%rip), %rbp
    jmp     .Lkernel
.Lret3:

    vzeroupper
    addq    $120, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ================================================================
 *  Generic row-major GEMM kernel (inline, reached by jmp).
 *
 *  Entry:  r10 = M      (rows of Out / rows of L)
 *          r11 = K      (cols of L / rows of R)
 *          r12 = N      (cols of R / cols of Out)
 *          r13 = L base pointer
 *          r14 = R base pointer
 *          r15 = Out base pointer
 *          rbp = return address (jumped to via jmp *%rbp)
 *
 *  Computes Out[M x N] = L[M x K] * R[K x N], overwriting Out.
 *
 *  Loop order i -> k -> j: Out row i is zeroed, then for each k
 *  we do  Out[i][*] += L[i][k] * R[k][*], which is unit stride in
 *  both R and Out and therefore vectorises cleanly.
 *
 *  Clobbers: rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r10..r15,
 *            ymm0..ymm6.  Preserves rbp and the stack frame.
 * ================================================================ */
.Lkernel:
    movq    %r10, 96(%rsp)         /* save M for loop bound reload */
    testq   %r10, %r10
    jle     .Lk_done
    testq   %r12, %r12
    jle     .Lk_done

    movq    %r11, %rax
    shlq    $3, %rax
    movq    %rax, 104(%rsp)        /* ldL  = K * 8 bytes */
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, 112(%rsp)        /* ldR = ldOut = N * 8 bytes */

    xorq    %rcx, %rcx             /* i = 0 */

.Lk_i:
    /* ---- zero Out row i ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r12, %rdx
    movq    %r15, %rax
.Lk_z4:
    cmpq    $4, %rdx
    jl      .Lk_z1
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rdx
    jmp     .Lk_z4
.Lk_z1:
    testq   %rdx, %rdx
    jle     .Lk_zdone
.Lk_z1l:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rdx
    jnz     .Lk_z1l
.Lk_zdone:

    testq   %r11, %r11
    jle     .Lk_inext

    movq    %r13, %r8              /* p = &L[i][0] */
    movq    %r14, %r9              /* q = &R[0][0] */
    movq    %r11, %rbx             /* kk = K */

.Lk_k:
    vbroadcastsd (%r8), %ymm1      /* alpha = L[i][kk] */

    movq    %r15, %rax             /* out cursor */
    movq    %r9,  %rdx             /* R row cursor */
    movq    %r12, %rsi             /* j counter */

.Lk_j16:
    cmpq    $16, %rsi
    jl      .Lk_j8
    vmovupd    (%rdx), %ymm3
    vmovupd  32(%rdx), %ymm4
    vmovupd  64(%rdx), %ymm5
    vmovupd  96(%rdx), %ymm6
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm6, %ymm6
    vaddpd     (%rax), %ymm3, %ymm3
    vaddpd   32(%rax), %ymm4, %ymm4
    vaddpd   64(%rax), %ymm5, %ymm5
    vaddpd   96(%rax), %ymm6, %ymm6
    vmovupd %ymm3,    (%rax)
    vmovupd %ymm4,  32(%rax)
    vmovupd %ymm5,  64(%rax)
    vmovupd %ymm6,  96(%rax)
    addq    $128, %rdx
    addq    $128, %rax
    subq    $16, %rsi
    jmp     .Lk_j16

.Lk_j8:
    cmpq    $8, %rsi
    jl      .Lk_j4
    vmovupd    (%rdx), %ymm3
    vmovupd  32(%rdx), %ymm4
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd     (%rax), %ymm3, %ymm3
    vaddpd   32(%rax), %ymm4, %ymm4
    vmovupd %ymm3,    (%rax)
    vmovupd %ymm4,  32(%rax)
    addq    $64, %rdx
    addq    $64, %rax
    subq    $8, %rsi

.Lk_j4:
    cmpq    $4, %rsi
    jl      .Lk_j1
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rax), %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rdx
    addq    $32, %rax
    subq    $4, %rsi

.Lk_j1:
    testq   %rsi, %rsi
    jle     .Lk_jdone
.Lk_j1l:
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %rsi
    jnz     .Lk_j1l
.Lk_jdone:

    addq    $8, %r8                /* next element of L row */
    addq    112(%rsp), %r9         /* next row of R */
    decq    %rbx
    jnz     .Lk_k

.Lk_inext:
    addq    104(%rsp), %r13        /* L   += ldL    */
    addq    112(%rsp), %r15        /* Out += ldOut  */
    incq    %rcx
    cmpq    96(%rsp), %rcx
    jl      .Lk_i

.Lk_done:
    jmp     *%rbp

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
