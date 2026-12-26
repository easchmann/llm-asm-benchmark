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

#define STRIDE 7
#define O_RHO  0
#define O_U    8
#define O_V    16
#define O_W    24
#define O_P    32
#define O_G    40
#define O_EPS  48

/* Args frame (at rbp - 128 .. rbp), rbp fixed for whole function:
 *   -8   n
 *  -16   q
 *  -24   shock
 *  -32   hybrid
 *  -40   tiny
 *  -48   smalldens
 *  -56   smallpres
 *  -64   cvisc
 *  -72   flux
 *  -80   qplus base
 *  -88   qminus base
 *  -96   fflat base
 * -104   scratch base
 * -112   scratch total bytes
 */

spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $128, %rsp
    movq    %rsp, %rbp
    addq    $128, %rbp        /* rbp now points just above our 128-byte args frame */

    movq    %rdi, -8(%rbp)     /* n */
    movq    %rsi, -16(%rbp)    /* q */
    movq    %rdx, -24(%rbp)    /* shock */
    movq    %rcx, -32(%rbp)    /* hybrid */
    movsd   %xmm0, -40(%rbp)   /* tiny */
    movsd   %xmm1, -48(%rbp)   /* smalldens */
    movsd   %xmm2, -56(%rbp)   /* smallpres */
    movsd   %xmm3, -64(%rbp)   /* cvisc */
    movq    %r8, -72(%rbp)     /* flux */

    /* Allocate scratch arrays: qplus[(n+2)*7], qminus[(n+2)*7], fflat[(n+2)] doubles */
    movq    -8(%rbp), %rax
    addq    $2, %rax            /* n+2 */
    movq    %rax, %r9
    imulq   $15, %rax, %rax
    imulq   $8, %rax, %rax
    addq    $63, %rax
    andq    $-64, %rax
    movq    %rax, %r10          /* total bytes */
    subq    %rax, %rsp
    movq    %rsp, %r11          /* scratch base */

    movq    %r11, -104(%rbp)
    movq    %r10, -112(%rbp)

    movq    %r9, %rax
    imulq   $7, %rax, %rax
    imulq   $8, %rax, %rax      /* bytes per plane */
    movq    %r11, %rbx
    leaq    (%rbx,%rax), %r12   /* qminus base */
    leaq    (%r12,%rax), %r13   /* fflat base */

    movq    %rbx, -80(%rbp)     /* qplus base */
    movq    %r12, -88(%rbp)     /* qminus base */
    movq    %r13, -96(%rbp)     /* fflat base */

    /* ================= Phase 1: flattening ================= */
    movq    -16(%rbp), %r13     /* q base */
    movq    -8(%rbp), %r14      /* n */

    movq    $-1, %r15           /* C */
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

    movq    -96(%rbp), %r12
    movq    %r15, %rax
    incq    %rax
    imulq   $8, %rax, %rax
    movsd   %xmm4, (%r12,%rax)

    incq    %r15
    jmp     .Lflat_loop
.Lflat_done:

    /* ================= Phase 2: reconstruction ================= */
    /* For each cell C = -1..n, for each of 7 variables, compute
     * WENO plus/minus reconstructions, then blend with flatten factor.
     * Scratch stack layout (allocated once per C iteration, 400 bytes,
     * reused per variable within):
     *   [0]   q-2
     *   [8]   q-1
     *   [16]  q0
     *   [24]  q1
     *   [32]  q2
     *   [40]  P1
     *   [48]  P2
     *   [56]  P3
     *   [64]  M1
     *   [72]  M2
     *   [80]  M3
     *   [88]  beta1
     *   [96]  beta2
     *   [104] beta3
     *   [112] tau5
     *   [120] ratio1
     *   [128] ratio2
     *   [136] ratio3
     *   [144] ap1
     *   [152] ap2
     *   [160] ap3
     *   [168] sum_ap
     *   [176] om_p1
     *   [184] om_p2
     *   [192] om_p3
     *   [200] sumP
     *   [208] am1
     *   [216] am2
     *   [224] am3
     *   [232] sum_am
     *   [240] om_m1
     *   [248] om_m2
     *   [256] om_m3
     *   [264] sumM
     * f_C and 1-f_C are kept outside this block, at [272],[280].
     * total block = 288 bytes; round to 320 for safety.
     */
    movq    -8(%rbp), %r14      /* n */
    movq    -16(%rbp), %r13     /* q */
    movq    -80(%rbp), %rbx     /* qplus base */
    movq    -88(%rbp), %r12     /* qminus base */
    movq    -96(%rbp), %r9      /* fflat base */

    movq    $-1, %r15           /* C */
.Lrecon_loop:
    cmpq    %r14, %r15
    jg      .Lrecon_done

    sub     $320, %rsp

    movq    %r15, %rax
    incq    %rax
    imulq   $8, %rax, %rax
    movsd   (%r9,%rax), %xmm15      /* f_C */
    movsd   .Lone(%rip), %xmm14
    subsd   %xmm15, %xmm14           /* 1 - f_C */
    movsd   %xmm15, 272(%rsp)
    movsd   %xmm14, 280(%rsp)

    xorq    %rdi, %rdi
.Lvar_loop:
    cmpq    $7, %rdi
    jge     .Lvar_done

    movq    %r15, %rax
    addq    $4, %rax            /* cell index for C */

    /* Load q_{-2}..q_2 for this variable */
    movq    %rax, %rcx
    subq    $2, %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    leaq    (%rsi,%rdi,8), %rsi
    movsd   (%rsi), %xmm0           /* q_{-2} */

    movq    %rax, %rcx
    decq    %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    leaq    (%rsi,%rdi,8), %rsi
    movsd   (%rsi), %xmm1           /* q_{-1} */

    movq    %rax, %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    leaq    (%rsi,%rdi,8), %rsi
    movsd   (%rsi), %xmm2           /* q_0 */

    movq    %rax, %rcx
    incq    %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    leaq    (%rsi,%rdi,8), %rsi
    movsd   (%rsi), %xmm3           /* q_1 */

    movq    %rax, %rcx
    addq    $2, %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    leaq    (%rsi,%rdi,8), %rsi
    movsd   (%rsi), %xmm4           /* q_2 */

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)

    /* P1 = 1/3*q-2 - 7/6*q-1 + 11/6*q0 */
    movsd   0(%rsp), %xmm5
    mulsd   .Lthird(%rip), %xmm5
    movsd   8(%rsp), %xmm6
    mulsd   .Lseventhsixth(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   16(%rsp), %xmm6
    mulsd   .Lelevensixth(%rip), %xmm6
    addsd   %xmm6, %xmm5             /* P1 */
    movsd   %xmm5, 40(%rsp)

    /* P2 = -1/6*q-1 + 5/6*q0 + 1/3*q1 */
    movsd   8(%rsp), %xmm6
    mulsd   .Lsixthneg(%rip), %xmm6
    movsd   16(%rsp), %xmm7
    mulsd   .Lfivesixth(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   24(%rsp), %xmm7
    mulsd   .Lthird(%rip), %xmm7
    addsd   %xmm7, %xmm6              /* P2 */
    movsd   %xmm6, 48(%rsp)

    /* P3 = 1/3*q0 + 5/6*q1 - 1/6*q2 */
    movsd   16(%rsp), %xmm7
    mulsd   .Lthird(%rip), %xmm7
    movsd   24(%rsp), %xmm0
    mulsd   .Lfivesixth(%rip), %xmm0
    addsd   %xmm0, %xmm7
    movsd   32(%rsp), %xmm0
    mulsd   .Lsixthneg(%rip), %xmm0
    addsd   %xmm0, %xmm7               /* P3 */
    movsd   %xmm7, 56(%rsp)

    /* M1 = -1/6*q-2 + 5/6*q-1 + 1/3*q0 */
    movsd   0(%rsp), %xmm0
    mulsd   .Lsixthneg(%rip), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   .Lfivesixth(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   .Lthird(%rip), %xmm1
    addsd   %xmm1, %xmm0                /* M1 */
    movsd   %xmm0, 64(%rsp)

    /* M2 = 1/3*q-1 + 5/6*q0 - 1/6*q1 */
    movsd   8(%rsp), %xmm1
    mulsd   .Lthird(%rip), %xmm1
    movsd   16(%rsp), %xmm2
    mulsd   .Lfivesixth(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rsp), %xmm2
    mulsd   .Lsixthneg(%rip), %xmm2
    addsd   %xmm2, %xmm1                /* M2 */
    movsd   %xmm1, 72(%rsp)

    /* M3 = 11/6*q0 - 7/6*q1 + 1/3*q2 */
    movsd   16(%rsp), %xmm2
    mulsd   .Lelevensixth(%rip), %xmm2
    movsd   24(%rsp), %xmm3
    mulsd   .Lseventhsixth(%rip), %xmm3
    subsd   %xmm3, %xmm2
    movsd   32(%rsp), %xmm3
    mulsd   .Lthird(%rip), %xmm3
    addsd   %xmm3, %xmm2                /* M3 */
    movsd   %xmm2, 80(%rsp)

    /* beta1 = 13/12*(q-2-2q-1+q0)^2 + 1/4*(q-2-4q-1+3q0)^2 */
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    addsd   %xmm1, %xmm1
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
    addsd   %xmm2, %xmm0               /* beta1 */
    movsd   %xmm0, 88(%rsp)

    /* beta2 = 13/12*(q-1-2q0+q1)^2 + 1/4*(q-1-q1)^2 */
    movsd   8(%rsp), %xmm1
    movsd   16(%rsp), %xmm2
    addsd   %xmm2, %xmm2
    subsd   %xmm2, %xmm1
    addsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .L1312(%rip), %xmm1

    movsd   8(%rsp), %xmm2
    subsd   24(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .Lquarter(%rip), %xmm2
    addsd   %xmm2, %xmm1               /* beta2 */
    movsd   %xmm1, 96(%rsp)

    /* beta3 = 13/12*(q0-2q1+q2)^2 + 1/4*(3q0-4q1+q2)^2 */
    movsd   16(%rsp), %xmm2
    movsd   24(%rsp), %xmm3
    addsd   %xmm3, %xmm3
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
    addsd   %xmm3, %xmm2               /* beta3 */
    movsd   %xmm2, 104(%rsp)

    /* tau5 = |beta1-beta3| */
    movsd   88(%rsp), %xmm0
    subsd   104(%rsp), %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, 112(%rsp)           /* tau5 */

    /* ratio_k = 1 + tau5/(beta_k+eps) for k=1,2,3 */
    movsd   88(%rsp), %xmm0
    addsd   .Ltau5eps(%rip), %xmm0
    movsd   112(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, 120(%rsp)           /* ratio1 */

    movsd   96(%rsp), %xmm0
    addsd   .Ltau5eps(%rip), %xmm0
    movsd   112(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, 128(%rsp)           /* ratio2 */

    movsd   104(%rsp), %xmm0
    addsd   .Ltau5eps(%rip), %xmm0
    movsd   112(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, 136(%rsp)           /* ratio3 */

    /* alpha plus_k = gp_k * ratio_k */
    movsd   120(%rsp), %xmm0
    mulsd   .Lgp0(%rip), %xmm0
    movsd   %xmm0, 144(%rsp)          /* ap1 */
    movsd   128(%rsp), %xmm0
    mulsd   .Lgp1(%rip), %xmm0
    movsd   %xmm0, 152(%rsp)          /* ap2 */
    movsd   136(%rsp), %xmm0
    mulsd   .Lgp2(%rip), %xmm0
    movsd   %xmm0, 160(%rsp)          /* ap3 */

    movsd   144(%rsp), %xmm0
    addsd   152(%rsp), %xmm0
    addsd   160(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)          /* sum ap */

    /* omega plus_k = ap_k / sum */
    movsd   144(%rsp), %xmm0
    divsd   168(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)
    movsd   152(%rsp), %xmm0
    divsd   168(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)
    movsd   160(%rsp), %xmm0
    divsd   168(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)

    /* sumP = om1*P1+om2*P2+om3*P3 */
    movsd   176(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   48(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   192(%rsp), %xmm1
    mulsd   56(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)          /* sumP */

    /* alpha minus_k = gm_k * ratio_k */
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
    movsd   %xmm0, 232(%rsp)          /* sum am */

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
    movsd   %xmm0, 264(%rsp)          /* sumM */

    /* q+_C = f*sumP + (1-f)*q0 ; q-_C = f*sumM + (1-f)*q0 */
    movsd   16(%rsp), %xmm2               /* q0 reload */
    movsd   200(%rsp), %xmm3              /* sumP */
    movsd   264(%rsp), %xmm4              /* sumM */
    movsd   272(%rsp), %xmm5               /* f_C */
    movsd   280(%rsp), %xmm6               /* 1-f_C */

    movsd   %xmm3, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   %xmm2, %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm7                  /* qplus_C */

    movsd   %xmm4, %xmm9
    mulsd   %xmm5, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9                 /* qminus_C */

    /* monotonicity: (qp-q0)*(q0-qm) <= 0 => both = q0 */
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

    /* store qplus_C, qminus_C at (C+1)*7+var */
    movq    -80(%rbp), %rax
    movq    -88(%rbp), %rcx
    movq    %r15, %rdx
    incq    %rdx
    imulq   $7, %rdx, %rdx
    addq    %rdi, %rdx
    imulq   $8, %rdx, %rdx
    movsd   %xmm7, (%rax,%rdx)
    movsd   %xmm9, (%rcx,%rdx)

    incq    %rdi
    jmp     .Lvar_loop
.Lvar_done:
    add     $320, %rsp

    incq    %r15
    jmp     .Lrecon_loop
.Lrecon_done:

    /* ================= Phase 3: faces ================= */
    movq    -8(%rbp), %r14       /* n */
    movq    -80(%rbp), %rbx      /* qplus base */
    movq    -88(%rbp), %r12      /* qminus base */

    xorq    %r15, %r15           /* f */
.Lface_loop:
    cmpq    %r14, %r15
    jg      .Lface_done

    /* scratch frame for this face */
    sub     $640, %rsp

    /* qplus_A at slot f (index (f-1)+1=f), qminus_B at slot f+1 */
    movq    %r15, %rcx
    imulq   $7, %rcx, %rcx
    imulq   $8, %rcx, %rcx
    leaq    (%rbx,%rcx), %rsi     /* VL ptr */

    movq    %r15, %rcx
    incq    %rcx
    imulq   $7, %rcx, %rcx
    imulq   $8, %rcx, %rcx
    leaq    (%r12,%rcx), %rdx     /* VR ptr */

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

    movsd   -48(%rbp), %xmm14    /* smalldens */
    maxsd   %xmm14, %xmm0
    maxsd   %xmm14, %xmm7
    movsd   -56(%rbp), %xmm14    /* smallpres */
    maxsd   %xmm14, %xmm4
    maxsd   %xmm14, %xmm11

    /* store primitives to scratch: 0=rhoL,8=uL,16=vL,24=wL,32=pL,40=gL,48=epsL,
       56=rhoR,64=uR,72=vR,80=wR,88=pR,96=gR,104=epsR */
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

    /* zero-check */
    movsd   .Lzero(%rip), %xmm0
    movsd   -40(%rbp), %xmm1     /* tiny */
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
    /* cL, cR */
    movsd   40(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    divsd   0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 112(%rsp)      /* cL */

    movsd   96(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    divsd   56(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)      /* cR */

    movsd   8(%rsp), %xmm0
    subsd   112(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    subsd   120(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)      /* SL */

    movsd   8(%rsp), %xmm0
    addsd   112(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    addsd   120(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)      /* SR */

    /* EL, ER */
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
    movsd   %xmm0, 144(%rsp)       /* EL */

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
    movsd   %xmm0, 152(%rsp)        /* ER */

    /* qstar */
    movsd   136(%rsp), %xmm0
    subsd   64(%rsp), %xmm0          /* SR-uR */
    movsd   %xmm0, 160(%rsp)         /* NR */
    movsd   56(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 168(%rsp)         /* rhoR*uR*NR */

    movsd   128(%rsp), %xmm0
    subsd   8(%rsp), %xmm0            /* SL-uL */
    movsd   %xmm0, 176(%rsp)          /* NL */
    movsd   0(%rsp), %xmm1
    movsd   8(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 184(%rsp)          /* rhoL*uL*NL */

    movsd   168(%rsp), %xmm0
    subsd   184(%rsp), %xmm0
    addsd   32(%rsp), %xmm0
    subsd   88(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)          /* numerator */

    movsd   56(%rsp), %xmm0
    mulsd   160(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    mulsd   176(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)           /* denom */

    movsd   192(%rsp), %xmm0
    divsd   200(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)            /* qstar */

    movsd   128(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)             /* DL */

    movsd   136(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)              /* DR */

    /* pstar */
    movsd   208(%rsp), %xmm0
    subsd   8(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    mulsd   176(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 248(%rsp)               /* pstar */

    /* FL -> 256..296 */
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 256(%rsp)      /* FL0 */

    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   32(%rsp), %xmm3
    movsd   %xmm3, 264(%rsp)      /* FL1 */

    movsd   %xmm2, %xmm3
    mulsd   16(%rsp), %xmm3
    movsd   %xmm3, 272(%rsp)      /* FL2 */

    movsd   %xmm2, %xmm3
    mulsd   24(%rsp), %xmm3
    movsd   %xmm3, 280(%rsp)      /* FL3 */

    movsd   144(%rsp), %xmm3
    addsd   32(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 288(%rsp)       /* FL4 */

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
    movsd   %xmm0, 416(%rsp)          /* rhostarL */

    movsd   %xmm0, %xmm1
    mulsd   208(%rsp), %xmm1
    movsd   %xmm1, 424(%rsp)           /* momstarL */

    movsd   0(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)            /* ystarL */

    movsd   0(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)             /* zstarL */

    movsd   144(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    movsd   248(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)              /* EstarL */

    /* U*R -> 456..496 */
    movsd   56(%rsp), %xmm0
    mulsd   160(%rsp), %xmm0
    divsd   240(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)               /* rhostarR */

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

    /* select flux -> store into 496..536 */
    movq    -32(%rbp), %rax        /* hybrid */

    movq    -24(%rbp), %r8         /* shock pointer */
    movq    %r15, %rcx
    movq    (%r8,%rcx,8), %rdx     /* shock[f] = shock_A */
    movq    %rcx, %rsi
    incq    %rsi
    movq    (%r8,%rsi,8), %rdi
    orq     %rdi, %rdx             /* H flag */
    movq    %rdx, %r9              /* save H */

    movsd   128(%rsp), %xmm0       /* SL */
    movsd   136(%rsp), %xmm1       /* SR */

    testq   %rax, %rax
    jz      .Lstd_riemann
    testq   %r9, %r9
    jz      .Lstd_riemann

    /* hybrid branch */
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
    movsd   256(%rsp,%rcx,8), %xmm4
    movsd   296(%rsp,%rcx,8), %xmm5
    movsd   336(%rsp,%rcx,8), %xmm6
    movsd   376(%rsp,%rcx,8), %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    movsd   %xmm0, %xmm9
    mulsd   %xmm5, %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm7, %xmm9
    subsd   %xmm6, %xmm9
    movsd   %xmm1, %xmm10
    mulsd   %xmm0, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm1, %xmm10
    subsd   %xmm0, %xmm10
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
    movsd   208(%rsp), %xmm3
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
    /* Artificial viscosity from unreconstructed cells A=f-1,B=f */
    movq    -16(%rbp), %r8          /* q base */
    movq    %r15, %rax
    leaq    3(%rax), %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%r8,%rcx), %rsi         /* cell A ptr */
    leaq    4(%rax), %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%r8,%rcx), %rdx          /* cell B ptr */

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
    movsd   -64(%rbp), %xmm12        /* cvisc */
    mulsd   %xmm12, %xmm10            /* nu */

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
    addsd   %xmm4, %xmm13              /* EvA */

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
    addsd   %xmm9, %xmm14                /* EvB */

    movsd   %xmm0, %xmm15
    subsd   %xmm5, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 536(%rsp)             /* d_mass */

    movsd   %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm0
    subsd   %xmm0, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 544(%rsp)              /* d_xmom */

    movsd   %xmm13, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 552(%rsp)               /* d_energy */

    /* write final flux */
    movq    -72(%rbp), %r9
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
    movq    -112(%rbp), %rax
    addq    %rax, %rsp

    addq    $128, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

/* =========================================================
 * .Lftil_compute: input rdi = j (cell index relative, signed),
 * uses r13 = q base, returns ftil in xmm0.
 * Preserves rbx, r12, r13, r14, r15 (callee-saved); clobbers rax,rcx,rdx,rsi.
 * ========================================================= */
.Lftil_compute:
    push    %rbx
    movq    %rdi, %rbx            /* j */

    leaq    1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm1   /* p_{j+1} */

    leaq    -1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm2   /* p_{j-1} */

    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    andpd   .Labsmask(%rip), %xmm3   /* Delta p_j */
    movsd   %xmm3, %xmm8

    leaq    2(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm4   /* p_{j+2} */

    leaq    -2(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm5   /* p_{j-2} */

    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    andpd   .Labsmask(%rip), %xmm6   /* |p_{j+2}-p_{j-2}| */

    movsd   .Leta(%rip), %xmm9
    maxsd   %xmm9, %xmm6             /* denom */

    movsd   %xmm8, %xmm0
    divsd   %xmm6, %xmm0             /* b_j */

    leaq    0(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_G(%r13,%rcx), %xmm11   /* gamma_j */
    movsd   O_P(%r13,%rcx), %xmm12   /* p_j */
    mulsd   %xmm12, %xmm11           /* gamma_j*p_j */
    movsd   %xmm8, %xmm13
    divsd   %xmm11, %xmm13           /* Z_j */

    movsd   .Lc85(%rip), %xmm14
    subsd   %xmm0, %xmm14
    movsd   .Linv010(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm14
    movsd   .Lone(%rip), %xmm0
    minsd   %xmm0, %xmm14             /* a_j */

    movsd   .Lc75(%rip), %xmm1
    subsd   %xmm13, %xmm1
    movsd   .Linv05(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    movsd   .Lone(%rip), %xmm2
    minsd   %xmm2, %xmm1

    movsd   %xmm14, %xmm2
    maxsd   %xmm1, %xmm2              /* candidate */

    leaq    1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_U(%r13,%rcx), %xmm3   /* u_{j+1} */

    leaq    -1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_U(%r13,%rcx), %xmm4   /* u_{j-1} */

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
