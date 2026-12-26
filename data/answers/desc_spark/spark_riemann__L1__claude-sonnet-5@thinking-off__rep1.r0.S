.text
.globl spark_riemann
.type spark_riemann,@function

/*
   void spark_riemann(long n, const double *qm, const double *qp,
                       const long *shock, long hybrid, double tiny, double *flux)

   rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux
*/

spark_riemann:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $256, %rsp         /* 6*8=48 pushed + 256 = 304, 16-byte aligned */

    movq    %rdi, %r10         /* n */
    movq    %rsi, %r11         /* qm */
    movq    %rdx, %r12         /* qp */
    movq    %rcx, %r13         /* shock */
    movq    %r8,  %r14         /* hybrid */
    movq    %r9,  %r15         /* flux */
    movsd   %xmm0, 0(%rsp)     /* tiny */

    movsd   .LC_half(%rip), %xmm0
    movsd   %xmm0, 240(%rsp)   /* 0.5 constant spilled for reuse */

    xorq    %rbp, %rbp

/* scratch layout (offsets from rsp):
   0    tiny
   8    rho_L   16 u_L   24 v_L   32 w_L   40 p_L   48 gamma_L  56 re_L
   64   rho_R   72 u_R   80 v_R   88 w_R   96 p_R   104 gamma_R 112 re_R
   120  c_L     128 c_R
   136  SL      144 SR
   152  E_L     160 E_R
   168  U_L[0..4] (5*8=40 bytes) -> 168..207
   208  U_R[0..4] -> 208..247
   240  const 0.5
*/

.face_loop:
    cmpq    %r10, %rbp
    jg      .done

    movq    %rbp, %rax
    imulq   $56, %rax, %rax
    leaq    (%r12,%rax), %rbx        /* L base = qp + f*56 */

    movq    %rbp, %rax
    incq    %rax
    imulq   $56, %rax, %rax
    leaq    (%r11,%rax), %rcx        /* R base = qm + (f+1)*56 */

    movsd   0(%rbx), %xmm0
    movsd   %xmm0, 8(%rsp)
    movsd   8(%rbx), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   16(%rbx), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   24(%rbx), %xmm0
    movsd   %xmm0, 32(%rsp)
    movsd   32(%rbx), %xmm0
    movsd   %xmm0, 40(%rsp)
    movsd   40(%rbx), %xmm0
    movsd   %xmm0, 48(%rsp)
    movsd   48(%rbx), %xmm0
    movsd   %xmm0, 56(%rsp)

    movsd   0(%rcx), %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   8(%rcx), %xmm0
    movsd   %xmm0, 72(%rsp)
    movsd   16(%rcx), %xmm0
    movsd   %xmm0, 80(%rsp)
    movsd   24(%rcx), %xmm0
    movsd   %xmm0, 88(%rsp)
    movsd   32(%rcx), %xmm0
    movsd   %xmm0, 96(%rsp)
    movsd   40(%rcx), %xmm0
    movsd   %xmm0, 104(%rsp)
    movsd   48(%rcx), %xmm0
    movsd   %xmm0, 112(%rsp)

    /* tiny check */
    pxor    %xmm1, %xmm1
    movsd   0(%rsp), %xmm15

    xorq    %rax, %rax
    movsd   8(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     1f
    ucomisd %xmm0, %xmm15
    jbe     1f
    movq    $1, %rax
1:
    movsd   64(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     2f
    ucomisd %xmm0, %xmm15
    jbe     2f
    movq    $1, %rax
2:
    movsd   40(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     3f
    ucomisd %xmm0, %xmm15
    jbe     3f
    movq    $1, %rax
3:
    movsd   96(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     4f
    ucomisd %xmm0, %xmm15
    jbe     4f
    movq    $1, %rax
4:
    testq   %rax, %rax
    jnz     .zero_flux

    /* c_L, c_R */
    movsd   48(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    divsd   8(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)

    movsd   104(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    divsd   64(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 128(%rsp)

    /* SL, SR */
    movsd   16(%rsp), %xmm0
    subsd   120(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    subsd   128(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)

    movsd   16(%rsp), %xmm0
    addsd   120(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    addsd   128(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)

    /* E_L = 0.5*rho_L*(u^2+v^2+w^2) + re_L */
    movsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    addsd   56(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)         /* E_L */

    /* E_R */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    addsd   112(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)         /* E_R */

    /* U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)
    movsd   8(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)
    movsd   8(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)

    /* U_R */
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)
    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)
    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)
    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)          /* note: last E_R stored at 248 (not 240, which holds 0.5 const) */

    /* decide hybrid/shock */
    xorq    %rax, %rax
    testq   %r14, %r14
    jz      .use_hllc

    movq    %rbp, %rdx
    movq    (%r13,%rdx,8), %rax       /* shock[f-1+1] = shock[f] */
    movq    %rbp, %rdx
    incq    %rdx
    movq    (%r13,%rdx,8), %rcx       /* shock[f+1] */
    orq     %rcx, %rax
    testq   %rax, %rax
    jnz     .use_hlle
    jmp     .use_hllc

.use_hlle:
    movsd   136(%rsp), %xmm0         /* SL */
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .hlle_FL

    movsd   144(%rsp), %xmm0         /* SR */
    ucomisd %xmm0, %xmm1
    ja      .hlle_FR                  /* SR < 0 i.e. 0 > SR */

    /* mixed: F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR - SL) */
    /* compute F_L and F_R components, combine per component v=0..4 */
    movq    %r15, %r9
    movq    %rbp, %rdx
    imulq   $40, %rdx, %rdx
    addq    %rdx, %r9                /* flux output pointer for this face */

    movsd   136(%rsp), %xmm14        /* SL */
    movsd   144(%rsp), %xmm13        /* SR */
    movsd   %xmm13, %xmm12
    subsd   %xmm14, %xmm12           /* SR - SL */

    /* component 0: mass flux. F_L0 = rho_L*u_L, F_R0 = rho_R*u_R */
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0          /* F_L0 */
    movsd   64(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1          /* F_R0 */
    movsd   %xmm13, %xmm2
    mulsd   %xmm0, %xmm2             /* SR*F_L0 */
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3             /* SL*F_R0 */
    subsd   %xmm3, %xmm2
    movsd   %xmm13, %xmm3
    mulsd   %xmm14, %xmm3            /* SR*SL */
    movsd   208(%rsp), %xmm4
    subsd   168(%rsp), %xmm4         /* U_R0 - U_L0 */
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm12, %xmm2
    movsd   %xmm2, 0(%r9)

    /* component 1: x-mom. F_L1 = rho_L*u_L*u_L + p_L, F_R1 = rho_R*u_R*u_R + p_R */
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    addsd   96(%rsp), %xmm1
    movsd   %xmm13, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm13, %xmm3
    mulsd   %xmm14, %xmm3
    movsd   216(%rsp), %xmm4
    subsd   176(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm12, %xmm2
    movsd   %xmm2, 8(%r9)

    /* component 2: y-mom. F_L2 = rho_L*u_L*v_L, F_R2 = rho_R*u_R*v_R */
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    mulsd   80(%rsp), %xmm1
    movsd   %xmm13, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm13, %xmm3
    mulsd   %xmm14, %xmm3
    movsd   224(%rsp), %xmm4
    subsd   184(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm12, %xmm2
    movsd   %xmm2, 16(%r9)

    /* component 3: z-mom. F_L3 = rho_L*u_L*w_L, F_R3 = rho_R*u_R*w_R */
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    mulsd   88(%rsp), %xmm1
    movsd   %xmm13, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm13, %xmm3
    mulsd   %xmm14, %xmm3
    movsd   232(%rsp), %xmm4
    subsd   192(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm12, %xmm2
    movsd   %xmm2, 24(%r9)

    /* component 4: energy. F_L4 = (E_L+p_L)*u_L, F_R4 = (E_R+p_R)*u_R */
    movsd   152(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   160(%rsp), %xmm1
    addsd   96(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    movsd   %xmm13, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm13, %xmm3
    mulsd   %xmm14, %xmm3
    movsd   248(%rsp), %xmm4
    subsd   200(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm12, %xmm2
    movsd   %xmm2, 32(%r9)

    jmp     .next_face

.hlle_FL:
    movq    %r15, %r9
    movq    %rbp, %rdx
    imulq   $40, %rdx, %rdx
    addq    %rdx, %r9

    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)

    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)

    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)

    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)

    movsd   152(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .next_face

.hlle_FR:
    movq    %r15, %r9
    movq    %rbp, %rdx
    imulq   $40, %rdx, %rdx
    addq    %rdx, %r9

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)

    movsd   160(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .next_face

.use_hllc:
    movq    %r15, %r9
    movq    %rbp, %rdx
    imulq   $40, %rdx, %rdx
    addq    %rdx, %r9

    movsd   136(%rsp), %xmm0         /* SL */
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .hllc_FL                  /* SL >= 0 */

    /* qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) /
            (rho_R*(SR-u_R) - rho_L*(SL-u_L)) */
    movsd   144(%rsp), %xmm0         /* SR */
    subsd   72(%rsp), %xmm0          /* SR - u_R */
    movsd   %xmm0, 120(%rsp)         /* reuse c_L slot: SR-u_R */

    movsd   136(%rsp), %xmm0         /* SL */
    subsd   16(%rsp), %xmm0          /* SL - u_L */
    movsd   %xmm0, 128(%rsp)         /* reuse c_R slot: SL-u_L */

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   120(%rsp), %xmm0         /* rho_R*u_R*(SR-u_R) */

    movsd   8(%rsp), %xmm1
    mulsd   16(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1         /* rho_L*u_L*(SL-u_L) */
    subsd   %xmm1, %xmm0
    addsd   40(%rsp), %xmm0
    subsd   96(%rsp), %xmm0          /* numerator */

    movsd   64(%rsp), %xmm1
    mulsd   120(%rsp), %xmm1         /* rho_R*(SR-u_R) */
    movsd   8(%rsp), %xmm2
    mulsd   128(%rsp), %xmm2         /* rho_L*(SL-u_L) */
    subsd   %xmm2, %xmm1             /* denominator */

    divsd   %xmm1, %xmm0             /* qs */
    movsd   %xmm0, 152(%rsp)         /* reuse E_L slot for qs (E_L no longer needed raw; recompute if needed) */

    /* ps = rho_L*(SL-u_L)*(qs-u_L) + p_L */
    movsd   8(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1         /* rho_L*(SL-u_L) */
    movsd   152(%rsp), %xmm2         /* qs */
    subsd   16(%rsp), %xmm2          /* qs - u_L */
    mulsd   %xmm2, %xmm1
    addsd   40(%rsp), %xmm1
    movsd   %xmm1, 160(%rsp)         /* reuse E_R slot for ps */

    /* choose side */
    pxor    %xmm1, %xmm1
    movsd   152(%rsp), %xmm0         /* qs */
    ucomisd %xmm1, %xmm0
    jae     .hllc_left                /* qs >= 0 -> K=L, S=SL */

    movsd   144(%rsp), %xmm0         /* SR */
    ucomisd %xmm1, %xmm0
    jae     .hllc_right               /* SR >= 0 -> K=R, S=SR */

    jmp     .hllc_FR                  /* else F = F_R */

.hllc_left:
    /* K = L, S = SL */
    movsd   136(%rsp), %xmm0          /* S = SL */
    movsd   %xmm0, 120(%rsp)          /* store S */
    /* d = S - qs */
    movsd   120(%rsp), %xmm0
    subsd   152(%rsp), %xmm0
    movsd   %xmm0, 128(%rsp)          /* d */

    /* S - u_K */
    movsd   120(%rsp), %xmm0
    subsd   16(%rsp), %xmm0           /* S - u_L */
    movsd   %xmm0, 240(%rsp)          /* reuse const-0.5 slot (no longer needed) for (S-u_K) */

    /* rho_K*(S-u_K)/d */
    movsd   8(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    divsd   128(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)          /* Us0 */

    /* Us1 = Us0*qs */
    movsd   168(%rsp), %xmm0
    mulsd   152(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)

    /* Us2 = rho_L*v_L*(S-u_L)/d */
    movsd   8(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    divsd   128(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)

    /* Us3 = rho_L*w_L*(S-u_L)/d */
    movsd   8(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    divsd   128(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)

    /* E_L recompute */
    movsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   56(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)          /* E_L */

    /* Us4 = E_L*(S-u_L)/d + (ps*qs - p_L*u_L)/d */
    movsd   200(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    divsd   128(%rsp), %xmm0
    movsd   160(%rsp), %xmm1          /* ps */
    mulsd   152(%rsp), %xmm1          /* ps*qs */
    movsd   40(%rsp), %xmm2
    mulsd   16(%rsp), %xmm2           /* p_L*u_L */
    subsd   %xmm2, %xmm1
    divsd   128(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 208(%rsp)          /* Us4 */

    /* F = F_L + S*(Us - U_L) ; F_L and U_L use rho_L,u_L,v_L,w_L,p_L,E_L */
    /* component0: F_L0=rho_L*u_L ; U_L0=rho_L */
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0            /* F_L0 */
    movsd   168(%rsp), %xmm1
    subsd   8(%rsp), %xmm1             /* Us0-U_L0 */
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r9)

    /* component1: F_L1=rho_L*u_L^2+p_L ; U_L1=rho_L*u_L */
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    movsd   176(%rsp), %xmm1
    movsd   8(%rsp), %xmm2
    mulsd   16(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r9)

    /* component2: F_L2=rho_L*u_L*v_L ; U_L2=rho_L*v_L */
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   184(%rsp), %xmm1
    movsd   8(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r9)

    /* component3: F_L3=rho_L*u_L*w_L ; U_L3=rho_L*w_L */
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   192(%rsp), %xmm1
    movsd   8(%rsp), %xmm2
    mulsd   32(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r9)

    /* component4: F_L4=(E_L+p_L)*u_L ; U_L4=E_L */
    movsd   200(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   208(%rsp), %xmm1
    subsd   200(%rsp), %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r9)

    jmp     .next_face

.hllc_right:
    /* K = R, S = SR */
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 120(%rsp)          /* S */
    movsd   120(%rsp), %xmm0
    subsd   152(%rsp), %xmm0
    movsd   %xmm0, 128(%rsp)          /* d */

    movsd   120(%rsp), %xmm0
    subsd   72(%rsp), %xmm0            /* S - u_R */
    movsd   %xmm0, 240(%rsp)

    movsd   64(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    divsd   128(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)           /* Us0 */

    movsd   168(%rsp), %xmm0
    mulsd   152(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)           /* Us1 */

    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    divsd   128(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)           /* Us2 */

    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    divsd   128(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)           /* Us3 */

    /* E_R recompute */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   112(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)            /* E_R */

    movsd   200(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    divsd   128(%rsp), %xmm0
    movsd   160(%rsp), %xmm1            /* ps */
    mulsd   152(%rsp), %xmm1
    movsd   96(%rsp), %xmm2
    mulsd   72(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   128(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 208(%rsp)             /* Us4 */

    /* F = F_R + S*(Us-U_R) */
    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   168(%rsp), %xmm1
    subsd   64(%rsp), %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r9)

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    movsd   176(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    mulsd   72(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r9)

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   184(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    mulsd   80(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r9)

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   192(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    mulsd   88(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r9)

    movsd   200(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   208(%rsp), %xmm1
    subsd   200(%rsp), %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r9)

    jmp     .next_face

.hllc_FL:
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)

    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)

    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)

    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)

    movsd   152(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .next_face

.hllc_FR:
    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)

    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)

    movsd   160(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .next_face

.zero_flux:
    movq    %r15, %r9
    movq    %rbp, %rdx
    imulq   $40, %rdx, %rdx
    addq    %rdx, %r9
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.next_face:
    incq    %rbp
    jmp     .face_loop

.done:
    add     $256, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
.align 8
.LC_half:
    .quad 0x3fe0000000000000
