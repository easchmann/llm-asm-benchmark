/* spark_faceflux.S
 * x86-64 SysV, AT&T syntax, SSE2 scalar doubles.
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

#define O_RHO  0
#define O_U    8
#define O_V    16
#define O_W    24
#define O_P    32
#define O_G    40
#define O_EPS  48
#define CSZ    56

/*
 * Frame (rbp-relative), rbp fixed for whole function body (after prologue).
 *  0   n
 *  8   q
 * 16   shock
 * 24   hybrid
 * 32   tiny
 * 40   smalldens
 * 48   smallpres
 * 56   cvisc
 * 64   flux
 * 72   qplus base   (array of (n+2) entries * 7 doubles, index 0 corresponds to cell -1)
 * 80   qminus base  (same layout)
 * 88   fflat base   (array of (n+2) doubles, index 0 corresponds to cell -1)
 * 96   total scratch bytes allocated
 */
spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $112, %rsp
    movq    %rsp, %rbp

    movq    %rdi, 0(%rbp)
    movq    %rsi, 8(%rbp)
    movq    %rdx, 16(%rbp)
    movq    %rcx, 24(%rbp)
    movsd   %xmm0, 32(%rbp)
    movsd   %xmm1, 40(%rbp)
    movsd   %xmm2, 48(%rbp)
    movsd   %xmm3, 56(%rbp)
    movq    %r8, 64(%rbp)

    /* Allocate scratch: qplus[(n+2)*7] + qminus[(n+2)*7] + fflat[(n+2)] doubles */
    movq    0(%rbp), %rax
    addq    $2, %rax
    movq    %rax, %r9              /* n+2 */
    imulq   $15, %rax, %rax        /* (n+2)*15 doubles total */
    imulq   $8, %rax, %rax
    addq    $63, %rax
    andq    $-64, %rax
    movq    %rax, %r10
    subq    %rax, %rsp
    movq    %rsp, %r11

    movq    %r11, 72(%rbp)         /* qplus base */

    movq    %r9, %rax
    imulq   $7, %rax, %rax
    imulq   $8, %rax, %rax         /* bytes per plane (qplus or qminus) */
    leaq    (%r11,%rax), %r12
    movq    %r12, 80(%rbp)         /* qminus base */
    leaq    (%r12,%rax), %r13
    movq    %r13, 88(%rbp)         /* fflat base */

    movq    %r10, 96(%rbp)

    /* ================= Phase 1: flattening =================
     * fflat[idx] for cell C = idx - 1, idx = 0..n+1 (C = -1..n)
     */
    movq    8(%rbp), %r13          /* q base, kept in r13 for ftil helper */
    movq    0(%rbp), %r14          /* n */

    movq    $-1, %r15              /* C */
.Lflat_loop:
    cmpq    %r14, %r15
    jg      .Lflat_done

    movq    %r15, %rdi
    decq    %rdi
    call    .Lftil_compute
    movsd   %xmm0, %xmm4

    movq    %r15, %rdi
    call    .Lftil_compute
    movsd   %xmm0, %xmm5

    movq    %r15, %rdi
    incq    %rdi
    call    .Lftil_compute
    movsd   %xmm0, %xmm6

    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4

    movq    88(%rbp), %r12
    leaq    1(%r15), %rax
    movsd   %xmm4, (%r12,%rax,8)

    incq    %r15
    jmp     .Lflat_loop
.Lflat_done:

    /* ================= Phase 2: reconstruction =================
     * qplus/qminus[idx*7 + v] for cell C = idx - 1, idx = 0..n+1
     */
    movq    0(%rbp), %r14          /* n */
    movq    8(%rbp), %r13          /* q */
    movq    72(%rbp), %rbx         /* qplus base */
    movq    80(%rbp), %r12         /* qminus base */
    movq    88(%rbp), %r9          /* fflat base */

    movq    $-1, %r15              /* C */
.Lrecon_loop:
    cmpq    %r14, %r15
    jg      .Lrecon_done

    sub     $320, %rsp

    leaq    1(%r15), %rax
    movsd   (%r9,%rax,8), %xmm15     /* f_C */
    movsd   .Lone(%rip), %xmm14
    subsd   %xmm15, %xmm14           /* 1 - f_C */
    movsd   %xmm15, 272(%rsp)
    movsd   %xmm14, 280(%rsp)

    xorq    %rdi, %rdi
.Lvar_loop:
    cmpq    $7, %rdi
    jge     .Lvar_done

    /* array index of cell C in q: C+4 */
    movq    %r15, %r8
    addq    $4, %r8

    leaq    -2(%r8), %rcx
    imulq   $CSZ, %rcx, %rdx
    movsd   (%r13,%rdx), %xmm0
    movsd   %xmm0, %xmm1           /* placeholder, overwritten below */

    /* load q_{-2}..q_2 individually using (index*CSZ)+rdi*8 */
    leaq    -2(%r8), %rcx
    imulq   $CSZ, %rcx, %rdx
    addq    %rdx, %rdx
    /* (recompute properly below without reusing rdx incorrectly) */

    /* --- load qk values cleanly --- */
    leaq    -2(%r8), %rax
    imulq   $CSZ, %rax, %rax
    leaq    (%r13,%rax), %rsi
    movsd   (%rsi,%rdi,8), %xmm0    /* q_{-2} */

    leaq    -1(%r8), %rax
    imulq   $CSZ, %rax, %rax
    leaq    (%r13,%rax), %rsi
    movsd   (%rsi,%rdi,8), %xmm1    /* q_{-1} */

    movq    %r8, %rax
    imulq   $CSZ, %rax, %rax
    leaq    (%r13,%rax), %rsi
    movsd   (%rsi,%rdi,8), %xmm2    /* q_0 */

    leaq    1(%r8), %rax
    imulq   $CSZ, %rax, %rax
    leaq    (%r13,%rax), %rsi
    movsd   (%rsi,%rdi,8), %xmm3    /* q_1 */

    leaq    2(%r8), %rax
    imulq   $CSZ, %rax, %rax
    leaq    (%r13,%rax), %rsi
    movsd   (%rsi,%rdi,8), %xmm4    /* q_2 */

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)

    /* P1 = 1/3*qm2 - 7/6*qm1 + 11/6*q0 */
    movsd   0(%rsp), %xmm5
    mulsd   .Lthird(%rip), %xmm5
    movsd   8(%rsp), %xmm6
    mulsd   .Lseventhsixth(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   16(%rsp), %xmm6
    mulsd   .Lelevensixth(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 40(%rsp)

    /* P2 = -1/6*qm1 + 5/6*q0 + 1/3*q1 */
    movsd   8(%rsp), %xmm6
    mulsd   .Lsixthneg(%rip), %xmm6
    movsd   16(%rsp), %xmm7
    mulsd   .Lfivesixth(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   24(%rsp), %xmm7
    mulsd   .Lthird(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 48(%rsp)

    /* P3 = 1/3*q0 + 5/6*q1 - 1/6*q2 */
    movsd   16(%rsp), %xmm7
    mulsd   .Lthird(%rip), %xmm7
    movsd   24(%rsp), %xmm0
    mulsd   .Lfivesixth(%rip), %xmm0
    addsd   %xmm0, %xmm7
    movsd   32(%rsp), %xmm0
    mulsd   .Lsixthneg(%rip), %xmm0
    addsd   %xmm0, %xmm7
    movsd   %xmm7, 56(%rsp)

    /* M1 = -1/6*qm2 + 5/6*qm1 + 1/3*q0 */
    movsd   0(%rsp), %xmm0
    mulsd   .Lsixthneg(%rip), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   .Lfivesixth(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   .Lthird(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 64(%rsp)

    /* M2 = 1/3*qm1 + 5/6*q0 - 1/6*q1 */
    movsd   8(%rsp), %xmm1
    mulsd   .Lthird(%rip), %xmm1
    movsd   16(%rsp), %xmm2
    mulsd   .Lfivesixth(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rsp), %xmm2
    mulsd   .Lsixthneg(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 72(%rsp)

    /* M3 = 11/6*q0 - 7/6*q1 + 1/3*q2 */
    movsd   16(%rsp), %xmm2
    mulsd   .Lelevensixth(%rip), %xmm2
    movsd   24(%rsp), %xmm3
    mulsd   .Lseventhsixth(%rip), %xmm3
    subsd   %xmm3, %xmm2
    movsd   32(%rsp), %xmm3
    mulsd   .Lthird(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 80(%rsp)

    /* beta1 = 13/12*(qm2-2qm1+q0)^2 + 1/4*(qm2-4qm1+3q0)^2 */
    movsd   8(%rsp), %xmm1
    mulsd   .Ltwomul(%rip), %xmm1
    movsd   0(%rsp), %xmm0
    subsd   %xmm1, %xmm0
    addsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .L1312(%rip), %xmm0

    movsd   8(%rsp), %xmm1
    mulsd   .Lfourmul(%rip), %xmm1
    movsd   0(%rsp), %xmm2
    subsd   %xmm1, %xmm2
    movsd   16(%rsp), %xmm1
    mulsd   .Lthreemul(%rip), %xmm1
    addsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .Lquarter(%rip), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 88(%rsp)

    /* beta2 = 13/12*(qm1-2q0+q1)^2 + 1/4*(qm1-q1)^2 */
    movsd   16(%rsp), %xmm2
    mulsd   .Ltwomul(%rip), %xmm2
    movsd   8(%rsp), %xmm1
    subsd   %xmm2, %xmm1
    addsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .L1312(%rip), %xmm1

    movsd   8(%rsp), %xmm2
    subsd   24(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .Lquarter(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 96(%rsp)

    /* beta3 = 13/12*(q0-2q1+q2)^2 + 1/4*(3q0-4q1+q2)^2 */
    movsd   24(%rsp), %xmm3
    mulsd   .Ltwomul(%rip), %xmm3
    movsd   16(%rsp), %xmm2
    subsd   %xmm3, %xmm2
    addsd   32(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .L1312(%rip), %xmm2

    movsd   16(%rsp), %xmm3
    mulsd   .Lthreemul(%rip), %xmm3
    movsd   24(%rsp), %xmm4
    mulsd   .Lfourmul(%rip), %xmm4
    subsd   %xmm4, %xmm3
    addsd   32(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   .Lquarter(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 104(%rsp)

    /* tau5 = |beta1-beta3| */
    movsd   88(%rsp), %xmm0
    subsd   104(%rsp), %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, 112(%rsp)

    /* ratio_k = 1 + tau5/(beta_k+eps) */
    movsd   88(%rsp), %xmm0
    addsd   .Ltau5eps(%rip), %xmm0
    movsd   112(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, 120(%rsp)

    movsd   96(%rsp), %xmm0
    addsd   .Ltau5eps(%rip), %xmm0
    movsd   112(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, 128(%rsp)

    movsd   104(%rsp), %xmm0
    addsd   .Ltau5eps(%rip), %xmm0
    movsd   112(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, 136(%rsp)

    /* alpha_plus_k = gp_k * ratio_k */
    movsd   120(%rsp), %xmm0
    mulsd   .Lgp0(%rip), %xmm0
    movsd   %xmm0, 144(%rsp)
    movsd   128(%rsp), %xmm0
    mulsd   .Lgp1(%rip), %xmm0
    movsd   %xmm0, 152(%rsp)
    movsd   136(%rsp), %xmm0
    mulsd   .Lgp2(%rip), %xmm0
    movsd   %xmm0, 160(%rsp)

    movsd   144(%rsp), %xmm0
    addsd   152(%rsp), %xmm0
    addsd   160(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)

    movsd   144(%rsp), %xmm0
    divsd   168(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)
    movsd   152(%rsp), %xmm0
    divsd   168(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)
    movsd   160(%rsp), %xmm0
    divsd   168(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)

    movsd   176(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   48(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   192(%rsp), %xmm1
    mulsd   56(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)          /* sumP */

    /* alpha_minus_k = gm_k * ratio_k */
    movsd   120(%rsp), %xmm0
    mulsd   .Lgm0(%rip), %xmm0
    movsd   %xmm0, 208(%rsp)
    movsd   128(%rsp), %xmm0
    mulsd   .Lgm1(%rip), %xmm0
    movsd   %xmm0, 216(%rsp)
    movsd   136(%rsp), %xmm0
    mulsd   .Lgm2(%rip), %xmm0
    movsd   %xmm0, 224(%rsp)

    movsd   208(%rsp), %xmm0
    addsd   216(%rsp), %xmm0
    addsd   224(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)

    movsd   208(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)
    movsd   216(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)
    movsd   224(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)

    movsd   240(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   248(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   256(%rsp), %xmm1
    mulsd   80(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 264(%rsp)           /* sumM */

    /* q+_C = f*sumP + (1-f)*q0 ; q-_C = f*sumM + (1-f)*q0 */
    movsd   16(%rsp), %xmm2            /* q0 */
    movsd   200(%rsp), %xmm3           /* sumP */
    movsd   264(%rsp), %xmm4           /* sumM */
    movsd   272(%rsp), %xmm5           /* f */
    movsd   280(%rsp), %xmm6           /* 1-f */

    movsd   %xmm3, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   %xmm2, %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm7                /* qplus */

    movsd   %xmm4, %xmm9
    mulsd   %xmm5, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9                /* qminus */

    /* monotonicity check: (qp-q0)*(q0-qm) <= 0 -> both = q0 */
    movsd   %xmm7, %xmm11
    subsd   %xmm2, %xmm11
    movsd   %xmm2, %xmm12
    subsd   %xmm9, %xmm12
    mulsd   %xmm12, %xmm11
    xorpd   %xmm13, %xmm13
    comisd  %xmm13, %xmm11
    ja      .Lmono_ok
    movsd   %xmm2, %xmm7
    movsd   %xmm2, %xmm9
.Lmono_ok:

    movq    72(%rbp), %rax
    movq    80(%rbp), %rcx
    leaq    1(%r15), %rdx
    imulq   $7, %rdx, %rdx
    addq    %rdi, %rdx
    movsd   %xmm7, (%rax,%rdx,8)
    movsd   %xmm9, (%rcx,%rdx,8)

    incq    %rdi
    jmp     .Lvar_loop
.Lvar_done:
    add     $320, %rsp

    incq    %r15
    jmp     .Lrecon_loop
.Lrecon_done:

    /* ================= Phase 3: faces ================= */
    movq    0(%rbp), %r14
    movq    72(%rbp), %rbx          /* qplus base */
    movq    80(%rbp), %r12          /* qminus base */

    xorq    %r15, %r15              /* f, 0..n */
.Lface_loop:
    cmpq    %r14, %r15
    jg      .Lface_done

    sub     $640, %rsp

    /* VL = qplus at cell f-1  -> qplus index = (f-1)+1 = f */
    movq    %r15, %rax
    imulq   $7, %rax, %rax
    leaq    (%rbx,%rax,8), %rsi

    /* VR = qminus at cell f -> qminus index = f+1 */
    leaq    1(%r15), %rax
    imulq   $7, %rax, %rax
    leaq    (%r12,%rax,8), %rdx

    movsd   O_RHO(%rsi), %xmm0
    movsd   O_U(%rsi), %xmm1
    movsd   O_V(%rsi), %xmm2
    movsd   O_W(%rsi), %xmm3
    movsd   O_P(%rsi), %xmm4
    movsd   O_G(%rsi), %xmm5
    movsd   O_EPS(%rsi), %xmm6

    movsd   O_RHO(%rdx), %xmm7
    movsd   O_U(%rdx), %xmm8
    movsd   O_V(%rdx), %xmm9
    movsd   O_W(%rdx), %xmm10
    movsd   O_P(%rdx), %xmm11
    movsd   O_G(%rdx), %xmm12
    movsd   O_EPS(%rdx), %xmm13

    movsd   40(%rbp), %xmm14        /* smalldens */
    maxsd   %xmm14, %xmm0
    maxsd   %xmm14, %xmm7
    movsd   48(%rbp), %xmm14        /* smallpres */
    maxsd   %xmm14, %xmm4
    maxsd   %xmm14, %xmm11

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)
    movsd   %xmm5, 40(%rsp)
    movsd   %xmm6, 48(%rsp)
    movsd   %xmm7, 56(%rsp)
    movsd   %xmm8, 64(%rsp)
    movsd   %xmm9, 72(%rsp)
    movsd   %xmm10, 80(%rsp)
    movsd   %xmm11, 88(%rsp)
    movsd   %xmm12, 96(%rsp)
    movsd   %xmm13, 104(%rsp)

    /* zero-check: (0<rho<tau) or (0<p<tau) for either side */
    movsd   .Lzero(%rip), %xmm0
    movsd   32(%rbp), %xmm1          /* tiny */
    xorq    %rax, %rax

    movsd   0(%rsp), %xmm2
    comisd  %xmm0, %xmm2
    jbe     .Lchk2
    comisd  %xmm1, %xmm2
    jae     .Lchk2
    movq    $1, %rax
.Lchk2:
    movsd   56(%rsp), %xmm2
    comisd  %xmm0, %xmm2
    jbe     .Lchk3
    comisd  %xmm1, %xmm2
    jae     .Lchk3
    movq    $1, %rax
.Lchk3:
    movsd   32(%rsp), %xmm2
    comisd  %xmm0, %xmm2
    jbe     .Lchk4
    comisd  %xmm1, %xmm2
    jae     .Lchk4
    movq    $1, %rax
.Lchk4:
    movsd   88(%rsp), %xmm2
    comisd  %xmm0, %xmm2
    jbe     .Lchk5
    comisd  %xmm1, %xmm2
    jae     .Lchk5
    movq    $1, %rax
.Lchk5:
    testq   %rax, %rax
    jnz     .Lzeroflux

    /* ---- Full Riemann solve ---- */
    movsd   40(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    divsd   0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 112(%rsp)          /* cL */

    movsd   96(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    divsd   56(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)          /* cR */

    movsd   8(%rsp), %xmm0
    subsd   112(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    subsd   120(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)          /* SL */

    movsd   8(%rsp), %xmm0
    addsd   112(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    addsd   120(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)          /* SR */

    movsd   8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   0(%rsp), %xmm0
    addsd   48(%rsp), %xmm0
    movsd   %xmm0, 144(%rsp)           /* EL */

    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   56(%rsp), %xmm0
    addsd   104(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)            /* ER */

    /* qstar */
    movsd   136(%rsp), %xmm0
    subsd   64(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)             /* NR = SR - uR */
    movsd   56(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 168(%rsp)             /* rhoR*uR*NR */

    movsd   128(%rsp), %xmm0
    subsd   8(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)              /* NL = SL - uL */
    movsd   0(%rsp), %xmm1
    movsd   8(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 184(%rsp)              /* rhoL*uL*NL */

    movsd   168(%rsp), %xmm0
    subsd   184(%rsp), %xmm0
    addsd   32(%rsp), %xmm0
    subsd   88(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)               /* numerator */

    movsd   56(%rsp), %xmm0
    mulsd   160(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    mulsd   176(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)                /* denom */

    movsd   192(%rsp), %xmm0
    divsd   200(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)                 /* qstar */

    movsd   128(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)                  /* DL = SL - qstar */

    movsd   136(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)                   /* DR = SR - qstar */

    /* pstar = rhoL*NL*(qstar-uL) + pL */
    movsd   208(%rsp), %xmm0
    subsd   8(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    mulsd   176(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 248(%rsp)                    /* pstar */

    /* FL -> 256..296 */
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 256(%rsp)

    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   32(%rsp), %xmm3
    movsd   %xmm3, 264(%rsp)

    movsd   %xmm2, %xmm3
    mulsd   16(%rsp), %xmm3
    movsd   %xmm3, 272(%rsp)

    movsd   %xmm2, %xmm3
    mulsd   24(%rsp), %xmm3
    movsd   %xmm3, 280(%rsp)

    movsd   144(%rsp), %xmm3
    addsd   32(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 288(%rsp)

    /* FR -> 296..336 */
    movsd   56(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 296(%rsp)

    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   88(%rsp), %xmm3
    movsd   %xmm3, 304(%rsp)

    movsd   %xmm2, %xmm3
    mulsd   72(%rsp), %xmm3
    movsd   %xmm3, 312(%rsp)

    movsd   %xmm2, %xmm3
    mulsd   80(%rsp), %xmm3
    movsd   %xmm3, 320(%rsp)

    movsd   152(%rsp), %xmm3
    addsd   88(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 328(%rsp)

    /* UL -> 336..376, UR -> 376..416 */
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 352(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 368(%rsp)

    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 400(%rsp)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)

    /* U*L -> 416..456 */
    movsd   0(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 416(%rsp)             /* rho*L = rhoL*NL/DL */

    movsd   %xmm0, %xmm1
    mulsd   208(%rsp), %xmm1
    movsd   %xmm1, 424(%rsp)

    movsd   0(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)

    movsd   0(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)

    movsd   144(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    movsd   248(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)

    /* U*R -> 456..496 */
    movsd   56(%rsp), %xmm0
    mulsd   160(%rsp), %xmm0
    divsd   240(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   208(%rsp), %xmm1
    movsd   %xmm1, 464(%rsp)

    movsd   56(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   160(%rsp), %xmm0
    divsd   240(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)

    movsd   56(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    mulsd   160(%rsp), %xmm0
    divsd   240(%rsp), %xmm0
    movsd   %xmm0, 480(%rsp)

    movsd   152(%rsp), %xmm0
    mulsd   160(%rsp), %xmm0
    movsd   248(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   240(%rsp), %xmm0
    movsd   %xmm0, 488(%rsp)

    /* H flag: shock index for cell C is C+1 (shock[-1..n] -> idx 0..n+1) */
    movq    16(%rbp), %r8
    movq    %r15, %rcx                 /* cell A = f-1 -> shock idx = f */
    movq    (%r8,%rcx,8), %rdx
    leaq    1(%r15), %rsi              /* cell B = f -> shock idx = f+1 */
    movq    (%r8,%rsi,8), %rdi
    orq     %rdi, %rdx
    movq    %rdx, %r9                 /* H */

    movq    24(%rbp), %rax            /* hybrid */

    movsd   128(%rsp), %xmm0          /* SL */
    movsd   136(%rsp), %xmm1          /* SR */

    testq   %rax, %rax
    jz      .Lstd_riemann
    testq   %r9, %r9
    jz      .Lstd_riemann

    /* hybrid branch: SL>0 -> FL ; SL<=0 && SR<0 -> FR ; else HLL blend */
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    ja      .Lh_FL
    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm1
    jb      .Lh_FR

    movq    $0, %rcx
.Lh_avg_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   256(%rsp,%rcx,8), %xmm4    /* FL */
    movsd   296(%rsp,%rcx,8), %xmm5    /* FR */
    movsd   336(%rsp,%rcx,8), %xmm6    /* UL */
    movsd   376(%rsp,%rcx,8), %xmm7    /* UR */
    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8                /* SR*FL */
    movsd   %xmm0, %xmm9
    mulsd   %xmm5, %xmm9                /* SL*FR */
    subsd   %xmm9, %xmm8                 /* SR*FL - SL*FR */
    movsd   %xmm7, %xmm9
    subsd   %xmm6, %xmm9                 /* UR-UL */
    movsd   %xmm1, %xmm10
    mulsd   %xmm0, %xmm10                /* SR*SL */
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm1, %xmm10
    subsd   %xmm0, %xmm10                 /* SR-SL */
    divsd   %xmm10, %xmm8
    movsd   %xmm8, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Lh_avg_loop

.Lh_FL:
    movq    $0, %rcx
.Lh_FL_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   256(%rsp,%rcx,8), %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Lh_FL_loop

.Lh_FR:
    movq    $0, %rcx
.Lh_FR_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   296(%rsp,%rcx,8), %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Lh_FR_loop

.Lstd_riemann:
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jae     .Ls_FL
    movsd   208(%rsp), %xmm3           /* qstar */
    comisd  %xmm2, %xmm3
    jae     .Ls_starL
    comisd  %xmm2, %xmm1
    jae     .Ls_starR
    movq    $0, %rcx
.Ls_FR2_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   296(%rsp,%rcx,8), %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Ls_FR2_loop

.Ls_FL:
    movq    $0, %rcx
.Ls_FL_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   256(%rsp,%rcx,8), %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Ls_FL_loop

.Ls_starL:
    movq    $0, %rcx
.Ls_starL_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   256(%rsp,%rcx,8), %xmm4
    movsd   416(%rsp,%rcx,8), %xmm5
    movsd   336(%rsp,%rcx,8), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Ls_starL_loop

.Ls_starR:
    movq    $0, %rcx
.Ls_starR_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   296(%rsp,%rcx,8), %xmm4
    movsd   456(%rsp,%rcx,8), %xmm5
    movsd   376(%rsp,%rcx,8), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Ls_starR_loop

.Lflux_selected:
    jmp     .Lface_visc

.Lzeroflux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 496(%rsp)
    movsd   %xmm0, 504(%rsp)
    movsd   %xmm0, 512(%rsp)
    movsd   %xmm0, 520(%rsp)
    movsd   %xmm0, 528(%rsp)
    jmp     .Lface_visc

.Lface_visc:
    /* Artificial viscosity from unreconstructed cells A=f-1,B=f
     * array index of cell i is i+4, so A array idx = f-1+4 = f+3, B = f+4
     */
    movq    8(%rbp), %r8
    leaq    3(%r15), %rcx
    imulq   $CSZ, %rcx, %rcx
    leaq    (%r8,%rcx), %rsi
    leaq    4(%r15), %rcx
    imulq   $CSZ, %rcx, %rcx
    leaq    (%r8,%rcx), %rdx

    movsd   O_RHO(%rsi), %xmm0
    movsd   O_U(%rsi), %xmm1
    movsd   O_V(%rsi), %xmm2
    movsd   O_W(%rsi), %xmm3
    movsd   O_EPS(%rsi), %xmm4

    movsd   O_RHO(%rdx), %xmm5
    movsd   O_U(%rdx), %xmm6
    movsd   O_V(%rdx), %xmm7
    movsd   O_W(%rdx), %xmm8
    movsd   O_EPS(%rdx), %xmm9

    movsd   %xmm1, %xmm10
    subsd   %xmm6, %xmm10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10
    movsd   56(%rbp), %xmm12            /* cvisc */
    mulsd   %xmm12, %xmm10               /* nu */

    movsd   %xmm1, %xmm13
    mulsd   %xmm13, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .Lhalf(%rip), %xmm13
    mulsd   %xmm0, %xmm13
    addsd   %xmm4, %xmm13                 /* EvA */

    movsd   %xmm6, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   %xmm7, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm8, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .Lhalf(%rip), %xmm14
    mulsd   %xmm5, %xmm14
    addsd   %xmm9, %xmm14                   /* EvB */

    movsd   %xmm0, %xmm15
    subsd   %xmm5, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 536(%rsp)                /* d_mass = nu*(rhoA-rhoB) */

    movsd   %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm0
    subsd   %xmm0, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 544(%rsp)                 /* d_xmom */

    movsd   %xmm13, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 552(%rsp)                  /* d_energy */

    movq    64(%rbp), %r9
    movq    %r15, %rax
    imulq   $5, %rax, %rax
    imulq   $8, %rax, %rax

    movsd   496(%rsp), %xmm0
    addsd   536(%rsp), %xmm0
    movsd   %xmm0, (%r9,%rax)

    movsd   504(%rsp), %xmm1
    addsd   544(%rsp), %xmm1
    movsd   %xmm1, 8(%r9,%rax)

    movsd   512(%rsp), %xmm2
    movsd   %xmm2, 16(%r9,%rax)

    movsd   520(%rsp), %xmm3
    movsd   %xmm3, 24(%r9,%rax)

    movsd   528(%rsp), %xmm4
    addsd   552(%rsp), %xmm4
    movsd   %xmm4, 32(%r9,%rax)

    add     $640, %rsp
    incq    %r15
    jmp     .Lface_loop

.Lface_done:
    movq    96(%rbp), %rax
    addq    %rax, %rsp

    addq    $112, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

/* =========================================================
 * .Lftil_compute: input rdi = j (signed cell index). Uses r13 = q base.
 * Returns ftil in xmm0.
 * ========================================================= */
.Lftil_compute:
    push    %rbx
    movq    %rdi, %rbx

    leaq    1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $CSZ, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm1

    leaq    -1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $CSZ, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm2

    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    andpd   .Labsmask(%rip), %xmm3
    movsd   %xmm3, %xmm8                /* dp_j */

    leaq    2(%rbx), %rcx
    addq    $4, %rcx
    imulq   $CSZ, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm4

    leaq    -2(%rbx), %rcx
    addq    $4, %rcx
    imulq   $CSZ, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm5

    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    andpd   .Labsmask(%rip), %xmm6

    movsd   .Leta(%rip), %xmm9
    maxsd   %xmm9, %xmm6

    movsd   %xmm8, %xmm0
    divsd   %xmm6, %xmm0               /* b_j */

    movq    %rbx, %rcx
    addq    $4, %rcx
    imulq   $CSZ, %rcx, %rcx
    movsd   O_G(%r13,%rcx), %xmm11
    movsd   O_P(%r13,%rcx), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   %xmm8, %xmm13
    divsd   %xmm11, %xmm13              /* Z_j */

    movsd   .Lc85(%rip), %xmm14
    subsd   %xmm0, %xmm14
    movsd   .Linv010(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm14
    movsd   .Lone(%rip), %xmm0
    minsd   %xmm0, %xmm14                /* a_j */

    movsd   .Lc75(%rip), %xmm1
    subsd   %xmm13, %xmm1
    movsd   .Linv05(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    movsd   .Lone(%rip), %xmm2
    minsd   %xmm2, %xmm1

    movsd   %xmm14, %xmm2
    maxsd   %xmm1, %xmm2                  /* max(a_j, clamp((0.75-Z)/0.5)) */

    leaq    1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $CSZ, %rcx, %rcx
    movsd   O_U(%r13,%rcx), %xmm3

    leaq    -1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $CSZ, %rcx, %rcx
    movsd   O_U(%r13,%rcx), %xmm4

    comisd  %xmm4, %xmm3
    jb      .Lftil_use_candidate
    movsd   .Lone(%rip), %xmm0
    jmp     .Lftil_ret
.Lftil_use_candidate:
    movsd   %xmm2, %xmm0
.Lftil_ret:
    pop     %rbx
    ret

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Leta:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lone:
    .double 1.0
.Linv010:
    .double 10.0
.Linv05:
    .double 2.0
.Lthird:
    .double 0.3333333333333333
.Lseventhsixth:
    .double 1.1666666666666667
.Lelevensixth:
    .double 1.8333333333333333
.Lsixthneg:
    .double -0.16666666666666666
.Lfivesixth:
    .double 0.8333333333333334
.L1312:
    .double 1.0833333333333333
.Lquarter:
    .double 0.25
.Ltau5eps:
    .double 1e-36
.Lgp0:
    .double 0.1
.Lgp1:
    .double 0.6
.Lgp2:
    .double 0.3
.Lgm0:
    .double 0.3
.Lgm1:
    .double 0.6
.Lgm2:
    .double 0.1
.Lhalf:
    .double 0.5
.Lzero:
    .double 0.0
.Lfourmul:
    .double 4.0
.Lthreemul:
    .double 3.0
.Ltwomul:
    .double 2.0
