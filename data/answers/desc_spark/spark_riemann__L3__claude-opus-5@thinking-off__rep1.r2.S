/* HLLC / HLLE Riemann solver  --  x86-64 System V, AVX                */
/*                                                                      */
/* void spark_riemann(long n, const double *qm, const double *qp,       */
/*                    const long *shock, long hybrid, double tiny,      */
/*                    double *flux)                                     */
/*                                                                      */
/* rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,               */
/* xmm0 = tiny, r9 = flux   (tiny is passed in SSE class, so it does    */
/* not consume an integer register: flux is the 6th INTEGER argument)   */

        .text

/* ------------------------------------------------------------------ */
/* Scratch frame (offsets from %rsp, 32-byte aligned)                 */
/*   LB +  0 : rho,u,v,w,p,gam,ei   (left state, 7 doubles)           */
/*   LB + 56 : E                                                      */
/*   LB + 64 : physical flux (5 doubles)                              */
/*   LB +104 : conserved vector (5 doubles)                           */
/*   RB = 144: same for the right state                               */
/*   288: SL   296: SR   304: tiny  312: qs  320: ps                  */
/*   328: flux pointer   336: saved rsp                               */
/* ------------------------------------------------------------------ */

        .set O_RHO,   0
        .set O_U,     8
        .set O_V,    16
        .set O_W,    24
        .set O_P,    32
        .set O_GAM,  40
        .set O_EI,   48
        .set O_E,    56
        .set O_FL,   64
        .set O_CO,  104
        .set LB,      0
        .set RB,    144
        .set S_SL,  288
        .set S_SR,  296
        .set S_TINY,304
        .set S_QS,  312
        .set S_PS,  320
        .set S_FLX, 328
        .set S_RSP, 336
        .set S_HALF,344

        .globl spark_riemann
        .type  spark_riemann, @function
spark_riemann:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        mov     %rsp, %rax
        sub     $512, %rsp
        and     $-32, %rsp
        mov     %rax, S_RSP(%rsp)

        /* flux is the 6th integer argument -> %r9  (tiny goes in xmm0) */
        mov     %r9, S_FLX(%rsp)
        vmovsd  %xmm0, S_TINY(%rsp)      /* tiny                      */

        mov     $0x3fe0000000000000, %rax        /* 0.5 */
        mov     %rax, S_HALF(%rsp)

        mov     %rdi, %r11               /* n                         */
        mov     %rsi, %r12               /* qm                        */
        mov     %rdx, %r13               /* qp                        */
        mov     %rcx, %rbx               /* shock                     */
        mov     %r8,  %r14               /* hybrid                    */

        xor     %r10d, %r10d             /* f = 0                     */

/* ================================================================== */
.Lface:
        /* left  state = qp[7*f + .]      (cell f-1)                  */
        /* right state = qm[7*(f+1) + .]  (cell f)                    */
        imul    $56, %r10, %rax
        lea     (%r13,%rax), %rcx
        lea     56(%r12,%rax), %rdx

        vmovupd   (%rcx), %xmm0
        vmovupd %xmm0, LB+0(%rsp)
        vmovupd 16(%rcx), %xmm0
        vmovupd %xmm0, LB+16(%rsp)
        vmovupd 32(%rcx), %xmm0
        vmovupd %xmm0, LB+32(%rsp)
        vmovsd  48(%rcx), %xmm0
        vmovsd  %xmm0, LB+48(%rsp)

        vmovupd   (%rdx), %xmm0
        vmovupd %xmm0, RB+0(%rsp)
        vmovupd 16(%rdx), %xmm0
        vmovupd %xmm0, RB+16(%rsp)
        vmovupd 32(%rdx), %xmm0
        vmovupd %xmm0, RB+32(%rsp)
        vmovsd  48(%rdx), %xmm0
        vmovsd  %xmm0, RB+48(%rsp)

        /* destination pointer &flux[5*f] */
        lea     (%r10,%r10,4), %rax
        mov     S_FLX(%rsp), %r15
        lea     (%r15,%rax,8), %r15

/* ---- if any density or pressure lies in (0, tiny): zero flux ----- */
        vmovsd  S_TINY(%rsp), %xmm15
        vxorpd  %xmm13, %xmm13, %xmm13

        vmovsd  LB+O_RHO(%rsp), %xmm0
        vcmpltsd %xmm15, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm13, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lzero

        vmovsd  LB+O_P(%rsp), %xmm0
        vcmpltsd %xmm15, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm13, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lzero

        vmovsd  RB+O_RHO(%rsp), %xmm0
        vcmpltsd %xmm15, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm13, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lzero

        vmovsd  RB+O_P(%rsp), %xmm0
        vcmpltsd %xmm15, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm13, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lzero

/* ---------------- left side: E, U, F, wave speeds ---------------- */
        lea     LB(%rsp), %rax
        vmovsd  O_RHO(%rax), %xmm1
        vmovsd  O_U(%rax),   %xmm2
        vmovsd  O_V(%rax),   %xmm3
        vmovsd  O_W(%rax),   %xmm4
        vmovsd  O_P(%rax),   %xmm5

        vmulsd  %xmm2, %xmm2, %xmm6
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm4, %xmm4, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vmulsd  S_HALF(%rsp), %xmm6, %xmm6
        vaddsd  O_EI(%rax), %xmm6, %xmm6         /* E */
        vmovsd  %xmm6, O_E(%rax)

        vmovsd  %xmm1, O_CO+0(%rax)
        vmulsd  %xmm2, %xmm1, %xmm8              /* rho*u */
        vmovsd  %xmm8, O_CO+8(%rax)
        vmulsd  %xmm3, %xmm1, %xmm9
        vmovsd  %xmm9, O_CO+16(%rax)
        vmulsd  %xmm4, %xmm1, %xmm10
        vmovsd  %xmm10, O_CO+24(%rax)
        vmovsd  %xmm6, O_CO+32(%rax)

        vmovsd  %xmm8, O_FL+0(%rax)
        vmulsd  %xmm2, %xmm8, %xmm11
        vaddsd  %xmm5, %xmm11, %xmm11
        vmovsd  %xmm11, O_FL+8(%rax)
        vmulsd  %xmm3, %xmm8, %xmm11
        vmovsd  %xmm11, O_FL+16(%rax)
        vmulsd  %xmm4, %xmm8, %xmm11
        vmovsd  %xmm11, O_FL+24(%rax)
        vaddsd  %xmm5, %xmm6, %xmm11
        vmulsd  %xmm2, %xmm11, %xmm11
        vmovsd  %xmm11, O_FL+32(%rax)

        vmovsd  O_GAM(%rax), %xmm12
        vmulsd  %xmm5, %xmm12, %xmm12
        vdivsd  %xmm1, %xmm12, %xmm12
        vsqrtsd %xmm12, %xmm12, %xmm12           /* a */
        vsubsd  %xmm12, %xmm2, %xmm0
        vaddsd  %xmm12, %xmm2, %xmm1
        vmovsd  %xmm0, S_SL(%rsp)
        vmovsd  %xmm1, S_SR(%rsp)

/* ---------------- right side ------------------------------------- */
        lea     RB(%rsp), %rax
        vmovsd  O_RHO(%rax), %xmm1
        vmovsd  O_U(%rax),   %xmm2
        vmovsd  O_V(%rax),   %xmm3
        vmovsd  O_W(%rax),   %xmm4
        vmovsd  O_P(%rax),   %xmm5

        vmulsd  %xmm2, %xmm2, %xmm6
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm4, %xmm4, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vmulsd  S_HALF(%rsp), %xmm6, %xmm6
        vaddsd  O_EI(%rax), %xmm6, %xmm6
        vmovsd  %xmm6, O_E(%rax)

        vmovsd  %xmm1, O_CO+0(%rax)
        vmulsd  %xmm2, %xmm1, %xmm8
        vmovsd  %xmm8, O_CO+8(%rax)
        vmulsd  %xmm3, %xmm1, %xmm9
        vmovsd  %xmm9, O_CO+16(%rax)
        vmulsd  %xmm4, %xmm1, %xmm10
        vmovsd  %xmm10, O_CO+24(%rax)
        vmovsd  %xmm6, O_CO+32(%rax)

        vmovsd  %xmm8, O_FL+0(%rax)
        vmulsd  %xmm2, %xmm8, %xmm11
        vaddsd  %xmm5, %xmm11, %xmm11
        vmovsd  %xmm11, O_FL+8(%rax)
        vmulsd  %xmm3, %xmm8, %xmm11
        vmovsd  %xmm11, O_FL+16(%rax)
        vmulsd  %xmm4, %xmm8, %xmm11
        vmovsd  %xmm11, O_FL+24(%rax)
        vaddsd  %xmm5, %xmm6, %xmm11
        vmulsd  %xmm2, %xmm11, %xmm11
        vmovsd  %xmm11, O_FL+32(%rax)

        vmovsd  O_GAM(%rax), %xmm12
        vmulsd  %xmm5, %xmm12, %xmm12
        vdivsd  %xmm1, %xmm12, %xmm12
        vsqrtsd %xmm12, %xmm12, %xmm12
        vsubsd  %xmm12, %xmm2, %xmm0
        vaddsd  %xmm12, %xmm2, %xmm1

        vminsd  S_SL(%rsp), %xmm0, %xmm0         /* SL = min */
        vmaxsd  S_SR(%rsp), %xmm1, %xmm1         /* SR = max */
        vmovsd  %xmm0, S_SL(%rsp)
        vmovsd  %xmm1, S_SR(%rsp)

/* ---------------- HLLE or HLLC ? --------------------------------- */
        test    %r14, %r14
        jz      .Lhllc
        mov       (%rbx,%r10,8), %rax            /* shock[f]   (cell f-1) */
        or      8(%rbx,%r10,8), %rax             /* shock[f+1] (cell f)   */
        jnz     .Lhlle

/* ============================ HLLC =============================== */
.Lhllc:
        vxorpd  %xmm13, %xmm13, %xmm13
        vmovsd  S_SL(%rsp), %xmm0
        vcmpnltsd %xmm13, %xmm0, %xmm1           /* SL >= 0 */
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lleftflux

        vmovsd  S_SR(%rsp), %xmm0
        vcmpltsd %xmm13, %xmm0, %xmm1            /* SR < 0 */
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lrightflux

        /* dR = rhoR*(SR-uR) ;  dL = rhoL*(SL-uL) */
        vmovsd  S_SR(%rsp), %xmm0
        vsubsd  RB+O_U(%rsp), %xmm0, %xmm0
        vmulsd  RB+O_RHO(%rsp), %xmm0, %xmm1     /* dR */

        vmovsd  S_SL(%rsp), %xmm2
        vsubsd  LB+O_U(%rsp), %xmm2, %xmm2
        vmulsd  LB+O_RHO(%rsp), %xmm2, %xmm3     /* dL */

        vmulsd  RB+O_U(%rsp), %xmm1, %xmm4       /* uR*dR */
        vmulsd  LB+O_U(%rsp), %xmm3, %xmm5       /* uL*dL */
        vsubsd  %xmm5, %xmm4, %xmm4
        vaddsd  LB+O_P(%rsp), %xmm4, %xmm4
        vsubsd  RB+O_P(%rsp), %xmm4, %xmm4
        vsubsd  %xmm3, %xmm1, %xmm6              /* dR - dL */
        vdivsd  %xmm6, %xmm4, %xmm4              /* qs */
        vmovsd  %xmm4, S_QS(%rsp)

        /* ps = dL*(qs-uL) + pL */
        vsubsd  LB+O_U(%rsp), %xmm4, %xmm7
        vmulsd  %xmm3, %xmm7, %xmm7
        vaddsd  LB+O_P(%rsp), %xmm7, %xmm7
        vmovsd  %xmm7, S_PS(%rsp)

        vxorpd  %xmm13, %xmm13, %xmm13
        vcmpnltsd %xmm13, %xmm4, %xmm1           /* qs >= 0 ? */
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lstar_left

        lea     RB(%rsp), %rcx
        vmovsd  S_SR(%rsp), %xmm14
        jmp     .Lstar
.Lstar_left:
        lea     LB(%rsp), %rcx
        vmovsd  S_SL(%rsp), %xmm14

.Lstar:
        /* r = (S-u)/(S-qs) */
        vmovsd  S_QS(%rsp), %xmm4
        vmovsd  O_U(%rcx), %xmm2
        vsubsd  %xmm2, %xmm14, %xmm5
        vsubsd  %xmm4, %xmm14, %xmm6             /* S-qs */
        vdivsd  %xmm6, %xmm5, %xmm5              /* r */

        vmovsd  O_RHO(%rcx), %xmm1
        vmulsd  %xmm5, %xmm1, %xmm7              /* rho*r      */
        vmulsd  %xmm4, %xmm7, %xmm8              /* rho*r*qs   */
        vmovsd  O_V(%rcx), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm9
        vmulsd  %xmm5, %xmm9, %xmm9              /* rho*v*r    */
        vmovsd  O_W(%rcx), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm10
        vmulsd  %xmm5, %xmm10, %xmm10            /* rho*w*r    */

        vmovsd  O_E(%rcx), %xmm11
        vmulsd  %xmm5, %xmm11, %xmm11            /* E*r */
        vmovsd  S_PS(%rsp), %xmm12
        vmulsd  %xmm4, %xmm12, %xmm12            /* ps*qs */
        vmovsd  O_P(%rcx), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0              /* p*u */
        vsubsd  %xmm0, %xmm12, %xmm12
        vdivsd  %xmm6, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11

        /* flux = F + S*(star - U) */
        vsubsd  O_CO+0(%rcx), %xmm7, %xmm7
        vmulsd  %xmm14, %xmm7, %xmm7
        vaddsd  O_FL+0(%rcx), %xmm7, %xmm7
        vmovsd  %xmm7, 0(%r15)

        vsubsd  O_CO+8(%rcx), %xmm8, %xmm8
        vmulsd  %xmm14, %xmm8, %xmm8
        vaddsd  O_FL+8(%rcx), %xmm8, %xmm8
        vmovsd  %xmm8, 8(%r15)

        vsubsd  O_CO+16(%rcx), %xmm9, %xmm9
        vmulsd  %xmm14, %xmm9, %xmm9
        vaddsd  O_FL+16(%rcx), %xmm9, %xmm9
        vmovsd  %xmm9, 16(%r15)

        vsubsd  O_CO+24(%rcx), %xmm10, %xmm10
        vmulsd  %xmm14, %xmm10, %xmm10
        vaddsd  O_FL+24(%rcx), %xmm10, %xmm10
        vmovsd  %xmm10, 24(%r15)

        vsubsd  O_CO+32(%rcx), %xmm11, %xmm11
        vmulsd  %xmm14, %xmm11, %xmm11
        vaddsd  O_FL+32(%rcx), %xmm11, %xmm11
        vmovsd  %xmm11, 32(%r15)
        jmp     .Lnext

/* ============================ HLLE =============================== */
.Lhlle:
        vxorpd  %xmm13, %xmm13, %xmm13
        vmovsd  S_SL(%rsp), %xmm0
        vcmpltsd %xmm0, %xmm13, %xmm1            /* SL > 0 */
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lleftflux

        vmovsd  S_SR(%rsp), %xmm0
        vcmpltsd %xmm13, %xmm0, %xmm1            /* SR < 0 */
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lrightflux

        vmovsd  S_SL(%rsp), %xmm14               /* SL */
        vmovsd  S_SR(%rsp), %xmm15               /* SR */
        vmulsd  %xmm14, %xmm15, %xmm12           /* SR*SL */
        vsubsd  %xmm14, %xmm15, %xmm13           /* SR-SL */

        xor     %eax, %eax
.Lhlle_loop:
        vmovsd  LB+O_FL(%rsp,%rax,8), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0             /* SR*FL */
        vmovsd  RB+O_FL(%rsp,%rax,8), %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1             /* SL*FR */
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  RB+O_CO(%rsp,%rax,8), %xmm2
        vsubsd  LB+O_CO(%rsp,%rax,8), %xmm2, %xmm2
        vmulsd  %xmm12, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm13, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15,%rax,8)
        inc     %rax
        cmp     $5, %rax
        jl      .Lhlle_loop
        jmp     .Lnext

/* ================= plain one-sided fluxes ======================== */
.Lleftflux:
        vmovupd LB+O_FL+0(%rsp), %xmm0
        vmovupd %xmm0, 0(%r15)
        vmovupd LB+O_FL+16(%rsp), %xmm0
        vmovupd %xmm0, 16(%r15)
        vmovsd  LB+O_FL+32(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r15)
        jmp     .Lnext

.Lrightflux:
        vmovupd RB+O_FL+0(%rsp), %xmm0
        vmovupd %xmm0, 0(%r15)
        vmovupd RB+O_FL+16(%rsp), %xmm0
        vmovupd %xmm0, 16(%r15)
        vmovsd  RB+O_FL+32(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r15)
        jmp     .Lnext

/* ========================= zero flux ============================= */
.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovupd %xmm0, 0(%r15)
        vmovupd %xmm0, 16(%r15)
        vmovsd  %xmm0, 32(%r15)

.Lnext:
        inc     %r10
        cmp     %r11, %r10
        jle     .Lface

        mov     S_RSP(%rsp), %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
