/* spark_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver + viscosity
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 * SysV x86-64, SSE2 only.
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

/* ---- stack frame offsets (relative to %rbp which == %rsp of frame) ---- */
        .equ    o_CL,   0       /* current cell left-face state  (7 dbl) */
        .equ    o_CR,   56      /* current cell right-face state (7 dbl) */
        .equ    o_PR,   112     /* previous cell right-face state(7 dbl) */
        .equ    o_VA,   168     /* flatten value for j = c-1 */
        .equ    o_VB,   176     /* flatten value for j = c   */
        .equ    o_VC,   184     /* flatten value for j = c+1 */
        .equ    o_TINY, 192
        .equ    o_SDEN, 200
        .equ    o_SPRE, 208
        .equ    o_CVIS, 216
        .equ    o_COEF, 224
        .equ    o_HYB,  232
        .equ    o_UL,   240     /* UL[5] */
        .equ    o_FL,   280     /* FL[5]  (== o_UL+40) */
        .equ    o_UR,   320     /* UR[5] */
        .equ    o_FR,   360     /* FR[5]  (== o_UR+40) */
        .equ    o_SL,   400
        .equ    o_SR,   408
        .equ    o_QS,   416
        .equ    o_PS,   424
        .equ    o_OUT,  432     /* step-3 flux (5 dbl) */
        .equ    o_UOL,  472     /* uL */
        .equ    o_AOL,  480     /* aL */
        .equ    o_UOR,  488     /* uR */
        .equ    o_AOR,  496     /* aR */
        .equ    FRAME,  552

spark_faceflux:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME, %rsp
        mov     %rsp, %rbp              /* frame base */

        mov     %rdi, %r12              /* n */
        mov     %rsi, %r13              /* q */
        mov     %rdx, %r14              /* shock */
        mov     %r8,  %r15              /* flux */
        mov     %rcx, o_HYB(%rbp)       /* hybrid */
        movsd   %xmm0, o_TINY(%rbp)
        movsd   %xmm1, o_SDEN(%rbp)
        movsd   %xmm2, o_SPRE(%rbp)
        movsd   %xmm3, o_CVIS(%rbp)

        /* prime the rolling flattening values for c = -1 */
        mov     $-2, %rax
        call    .Lflatval
        movsd   %xmm0, o_VA(%rbp)
        mov     $-1, %rax
        call    .Lflatval
        movsd   %xmm0, o_VB(%rbp)

        mov     $-1, %rbx               /* c = -1 */
.Lcell:
        lea     1(%rbx), %rax           /* j = c+1 */
        call    .Lflatval
        movsd   %xmm0, o_VC(%rbp)
        movsd   o_VA(%rbp), %xmm1
        minsd   o_VB(%rbp), %xmm1
        minsd   %xmm0, %xmm1
        movsd   %xmm1, o_COEF(%rbp)

        call    .Lrecon                 /* fills o_CL / o_CR for cell c */

        test    %rbx, %rbx
        js      .Lnoface
        call    .Lface                  /* face f = c */
.Lnoface:
        movsd   o_VB(%rbp), %xmm0
        movsd   %xmm0, o_VA(%rbp)
        movsd   o_VC(%rbp), %xmm0
        movsd   %xmm0, o_VB(%rbp)
        xor     %rax, %rax
.Lcpy:
        movsd   o_CR(%rbp,%rax), %xmm0
        movsd   %xmm0, o_PR(%rbp,%rax)
        add     $8, %rax
        cmp     $56, %rax
        jne     .Lcpy

        inc     %rbx
        cmp     %r12, %rbx
        jle     .Lcell

        add     $FRAME, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

/* =====================================================================
 * .Lflatval : in  %rax = cell index j
 *             out %xmm0 = flattening value for j
 * clobbers rax,r10,r11, xmm0-xmm7
 * cell i var v is at  q + 56*i + 224 + 8*v
 * ===================================================================== */
.Lflatval:
        imul    $56, %rax, %r10
        lea     (%r13,%r10), %r11
        movsd   312(%r11), %xmm1        /* p[j+1] */
        subsd   200(%r11), %xmm1        /* - p[j-1] */
        andpd   kABS(%rip), %xmm1       /* d */
        movsd   368(%r11), %xmm2        /* p[j+2] */
        subsd   144(%r11), %xmm2        /* - p[j-2] */
        andpd   kABS(%rip), %xmm2
        maxsd   kTINY99(%rip), %xmm2
        movapd  %xmm1, %xmm3
        divsd   %xmm2, %xmm3            /* beta */
        movsd   264(%r11), %xmm4        /* gamma[j] */
        mulsd   256(%r11), %xmm4        /* * p[j] */
        divsd   %xmm4, %xmm1            /* z */
        movsd   kONE(%rip), %xmm0
        movsd   288(%r11), %xmm5        /* u[j+1] */
        movsd   176(%r11), %xmm6        /* u[j-1] */
        comisd  %xmm5, %xmm6
        jbe     .Lfv_end                /* not (u[j+1] < u[j-1]) -> 1 */
        movsd   k085(%rip), %xmm0
        subsd   %xmm3, %xmm0
        divsd   kDEN(%rip), %xmm0       /* /(0.85-0.75) */
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm0
        minsd   kONE(%rip), %xmm0
        movsd   k075(%rip), %xmm7
        subsd   %xmm1, %xmm7
        divsd   kHALF(%rip), %xmm7      /* /(0.75-0.25) */
        minsd   kONE(%rip), %xmm7
        maxsd   %xmm7, %xmm0
.Lfv_end:
        ret

/* =====================================================================
 * .Lrecon : reconstruct cell %rbx into o_CL (left face) / o_CR (right face)
 * uses o_COEF.  clobbers rax,r10,r11, xmm0-xmm15
 * ===================================================================== */
.Lrecon:
        lea     2(%rbx), %rax
        imul    $56, %rax, %rax
        lea     (%r13,%rax), %r11       /* base of s0 (cell c-2) */
        xor     %r10, %r10
.Lrec_v:
        movsd   (%r11,%r10), %xmm0      /* s0 */
        movsd   56(%r11,%r10), %xmm1    /* s1 */
        movsd   112(%r11,%r10), %xmm2   /* s2 */
        movsd   168(%r11,%r10), %xmm3   /* s3 */
        movsd   224(%r11,%r10), %xmm4   /* s4 */

        /* b1 -> xmm5 */
        movapd  %xmm1, %xmm6
        addsd   %xmm6, %xmm6
        movapd  %xmm0, %xmm5
        subsd   %xmm6, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   k13_12(%rip), %xmm5
        movapd  %xmm1, %xmm6
        mulsd   kFOUR(%rip), %xmm6
        movapd  %xmm0, %xmm7
        subsd   %xmm6, %xmm7
        movapd  %xmm2, %xmm6
        mulsd   kTHREE(%rip), %xmm6
        addsd   %xmm6, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   kQUART(%rip), %xmm7
        addsd   %xmm7, %xmm5

        /* b2 -> xmm6 */
        movapd  %xmm2, %xmm7
        addsd   %xmm7, %xmm7
        movapd  %xmm1, %xmm6
        subsd   %xmm7, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   k13_12(%rip), %xmm6
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   kQUART(%rip), %xmm7
        addsd   %xmm7, %xmm6

        /* b3 -> xmm7 */
        movapd  %xmm3, %xmm8
        addsd   %xmm8, %xmm8
        movapd  %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   k13_12(%rip), %xmm7
        movapd  %xmm2, %xmm8
        mulsd   kTHREE(%rip), %xmm8
        movapd  %xmm3, %xmm9
        mulsd   kFOUR(%rip), %xmm9
        subsd   %xmm9, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   kQUART(%rip), %xmm8
        addsd   %xmm8, %xmm7

        /* tau -> xmm8 */
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   kABS(%rip), %xmm8

        /* c1 -> xmm9, c2 -> xmm10, c3 -> xmm11 */
        addsd   kEPS36(%rip), %xmm5
        addsd   kEPS36(%rip), %xmm6
        addsd   kEPS36(%rip), %xmm7
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        addsd   kONE(%rip), %xmm9
        movapd  %xmm8, %xmm10
        divsd   %xmm6, %xmm10
        addsd   kONE(%rip), %xmm10
        divsd   %xmm7, %xmm8
        addsd   kONE(%rip), %xmm8
        movapd  %xmm8, %xmm11

        /* right-face weights: a1,a2,a3 in xmm5,xmm6,xmm7 ; sum in xmm8 */
        movapd  %xmm9, %xmm5
        mulsd   kP1(%rip), %xmm5
        movapd  %xmm10, %xmm6
        mulsd   kP6(%rip), %xmm6
        movapd  %xmm11, %xmm7
        mulsd   kP3(%rip), %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8

        /* right value -> xmm12 */
        movapd  %xmm0, %xmm12
        addsd   %xmm12, %xmm12
        movapd  %xmm1, %xmm13
        mulsd   kSEVEN(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   kELEV(%rip), %xmm13
        addsd   %xmm13, %xmm12
        mulsd   kSIXTH(%rip), %xmm12
        mulsd   %xmm5, %xmm12

        movapd  %xmm2, %xmm13
        mulsd   kFIVE(%rip), %xmm13
        subsd   %xmm1, %xmm13
        movapd  %xmm3, %xmm14
        addsd   %xmm14, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   kSIXTH(%rip), %xmm13
        mulsd   %xmm6, %xmm13
        addsd   %xmm13, %xmm12

        movapd  %xmm2, %xmm13
        addsd   %xmm13, %xmm13
        movapd  %xmm3, %xmm14
        mulsd   kFIVE(%rip), %xmm14
        addsd   %xmm14, %xmm13
        subsd   %xmm4, %xmm13
        mulsd   kSIXTH(%rip), %xmm13
        mulsd   %xmm7, %xmm13
        addsd   %xmm13, %xmm12
        divsd   %xmm8, %xmm12

        /* left-face weights: d1,d2,d3 in xmm5,xmm6,xmm7 ; sum in xmm8 */
        movapd  %xmm9, %xmm5
        mulsd   kP3(%rip), %xmm5
        movapd  %xmm11, %xmm7
        mulsd   kP1(%rip), %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8

        /* left value -> xmm15 */
        movapd  %xmm1, %xmm13
        mulsd   kFIVE(%rip), %xmm13
        subsd   %xmm0, %xmm13
        movapd  %xmm2, %xmm14
        addsd   %xmm14, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   kSIXTH(%rip), %xmm13
        mulsd   %xmm5, %xmm13
        movapd  %xmm13, %xmm15

        movapd  %xmm1, %xmm13
        addsd   %xmm13, %xmm13
        movapd  %xmm2, %xmm14
        mulsd   kFIVE(%rip), %xmm14
        addsd   %xmm14, %xmm13
        subsd   %xmm3, %xmm13
        mulsd   kSIXTH(%rip), %xmm13
        mulsd   %xmm6, %xmm13
        addsd   %xmm13, %xmm15

        movapd  %xmm2, %xmm13
        mulsd   kELEV(%rip), %xmm13
        movapd  %xmm3, %xmm14
        mulsd   kSEVEN(%rip), %xmm14
        subsd   %xmm14, %xmm13
        movapd  %xmm4, %xmm14
        addsd   %xmm14, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   kSIXTH(%rip), %xmm13
        mulsd   %xmm7, %xmm13
        addsd   %xmm13, %xmm15
        divsd   %xmm8, %xmm15

        /* blend with flattening coefficient */
        movsd   o_COEF(%rbp), %xmm5
        movsd   kONE(%rip), %xmm6
        subsd   %xmm5, %xmm6
        mulsd   %xmm5, %xmm12
        movapd  %xmm2, %xmm7
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm12
        mulsd   %xmm5, %xmm15
        movapd  %xmm2, %xmm7
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm15

        /* monotonicity check */
        movapd  %xmm12, %xmm8
        subsd   %xmm2, %xmm8
        movapd  %xmm2, %xmm9
        subsd   %xmm15, %xmm9
        mulsd   %xmm9, %xmm8
        xorpd   %xmm10, %xmm10
        comisd  %xmm10, %xmm8
        ja      .Lkeep
        movapd  %xmm2, %xmm12
        movapd  %xmm2, %xmm15
.Lkeep:
        movsd   %xmm15, o_CL(%rbp,%r10)
        movsd   %xmm12, o_CR(%rbp,%r10)

        add     $8, %r10
        cmp     $56, %r10
        jne     .Lrec_v

        /* floors on density and pressure */
        movsd   o_SDEN(%rbp), %xmm0
        maxsd   o_CL(%rbp), %xmm0
        movsd   %xmm0, o_CL(%rbp)
        movsd   o_SDEN(%rbp), %xmm0
        maxsd   o_CR(%rbp), %xmm0
        movsd   %xmm0, o_CR(%rbp)
        movsd   o_SPRE(%rbp), %xmm0
        maxsd   o_CL+32(%rbp), %xmm0
        movsd   %xmm0, o_CL+32(%rbp)
        movsd   o_SPRE(%rbp), %xmm0
        maxsd   o_CR+32(%rbp), %xmm0
        movsd   %xmm0, o_CR+32(%rbp)
        ret

/* =====================================================================
 * .Lside : in %rsi = state(7), %rdi = out (U[5] then F[5])
 *          out %xmm1 = u, %xmm7 = sound speed
 * ===================================================================== */
.Lside:
        movsd   0(%rsi), %xmm0          /* rho */
        movsd   8(%rsi), %xmm1          /* u */
        movsd   16(%rsi), %xmm2         /* v */
        movsd   24(%rsi), %xmm3         /* w */
        movsd   32(%rsi), %xmm4         /* p */
        movsd   40(%rsi), %xmm5         /* gamma */
        movsd   48(%rsi), %xmm6         /* eint */
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7            /* a */
        movapd  %xmm1, %xmm8
        mulsd   %xmm8, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   kHALF(%rip), %xmm8
        mulsd   %xmm0, %xmm8
        addsd   %xmm6, %xmm8            /* E */
        movsd   %xmm0, 0(%rdi)
        movapd  %xmm0, %xmm9
        mulsd   %xmm1, %xmm9            /* rho*u */
        movsd   %xmm9, 8(%rdi)
        movapd  %xmm0, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, 16(%rdi)
        movapd  %xmm0, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, 24(%rdi)
        movsd   %xmm8, 32(%rdi)
        movsd   %xmm9, 40(%rdi)
        movapd  %xmm9, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, 48(%rdi)
        movapd  %xmm9, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, 56(%rdi)
        movapd  %xmm9, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, 64(%rdi)
        movapd  %xmm8, %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 72(%rdi)
        ret

/* =====================================================================
 * .Lstar : in %xmm0 = S, %rsi = state(7), %rdi = U/F block
 *          uses o_QS, o_PS ; writes o_OUT
 * ===================================================================== */
.Lstar:
        movsd   o_QS(%rbp), %xmm1       /* qs */
        movapd  %xmm0, %xmm2
        subsd   %xmm1, %xmm2            /* S - qs */
        movsd   8(%rsi), %xmm3          /* u */
        movapd  %xmm0, %xmm4
        subsd   %xmm3, %xmm4
        divsd   %xmm2, %xmm4            /* r */
        movsd   0(%rsi), %xmm5          /* rho */
        movapd  %xmm5, %xmm6
        mulsd   %xmm4, %xmm6            /* rho*r */

        movapd  %xmm6, %xmm7
        subsd   0(%rdi), %xmm7
        mulsd   %xmm0, %xmm7
        addsd   40(%rdi), %xmm7
        movsd   %xmm7, o_OUT(%rbp)

        movapd  %xmm6, %xmm7
        mulsd   %xmm1, %xmm7
        subsd   8(%rdi), %xmm7
        mulsd   %xmm0, %xmm7
        addsd   48(%rdi), %xmm7
        movsd   %xmm7, o_OUT+8(%rbp)

        movsd   16(%rsi), %xmm7
        mulsd   %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        subsd   16(%rdi), %xmm7
        mulsd   %xmm0, %xmm7
        addsd   56(%rdi), %xmm7
        movsd   %xmm7, o_OUT+16(%rbp)

        movsd   24(%rsi), %xmm7
        mulsd   %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        subsd   24(%rdi), %xmm7
        mulsd   %xmm0, %xmm7
        addsd   64(%rdi), %xmm7
        movsd   %xmm7, o_OUT+24(%rbp)

        movsd   32(%rdi), %xmm7         /* E */
        mulsd   %xmm4, %xmm7
        movsd   o_PS(%rbp), %xmm8
        mulsd   %xmm1, %xmm8            /* ps*qs */
        movsd   32(%rsi), %xmm9         /* p */
        mulsd   %xmm3, %xmm9            /* p*u */
        subsd   %xmm9, %xmm8
        divsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        subsd   32(%rdi), %xmm7
        mulsd   %xmm0, %xmm7
        addsd   72(%rdi), %xmm7
        movsd   %xmm7, o_OUT+32(%rbp)
        ret

/* =====================================================================
 * .Lface : face f = %rbx ; left state o_PR, right state o_CL
 * ===================================================================== */
.Lface:
        movsd   o_TINY(%rbp), %xmm15
        xorpd   %xmm14, %xmm14
        movsd   o_PR(%rbp), %xmm0
        comisd  %xmm14, %xmm0
        jbe     .Lfc2
        comisd  %xmm15, %xmm0
        jb      .Lzero
.Lfc2:
        movsd   o_PR+32(%rbp), %xmm0
        comisd  %xmm14, %xmm0
        jbe     .Lfc3
        comisd  %xmm15, %xmm0
        jb      .Lzero
.Lfc3:
        movsd   o_CL(%rbp), %xmm0
        comisd  %xmm14, %xmm0
        jbe     .Lfc4
        comisd  %xmm15, %xmm0
        jb      .Lzero
.Lfc4:
        movsd   o_CL+32(%rbp), %xmm0
        comisd  %xmm14, %xmm0
        jbe     .Lfc5
        comisd  %xmm15, %xmm0
        jb      .Lzero
.Lfc5:
        lea     o_PR(%rbp), %rsi
        lea     o_UL(%rbp), %rdi
        call    .Lside
        movsd   %xmm1, o_UOL(%rbp)
        movsd   %xmm7, o_AOL(%rbp)
        lea     o_CL(%rbp), %rsi
        lea     o_UR(%rbp), %rdi
        call    .Lside
        movsd   %xmm1, o_UOR(%rbp)
        movsd   %xmm7, o_AOR(%rbp)

        movsd   o_UOL(%rbp), %xmm0
        subsd   o_AOL(%rbp), %xmm0
        movsd   o_UOR(%rbp), %xmm1
        subsd   o_AOR(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, o_SL(%rbp)
        movsd   o_UOL(%rbp), %xmm0
        addsd   o_AOL(%rbp), %xmm0
        movsd   o_UOR(%rbp), %xmm1
        addsd   o_AOR(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, o_SR(%rbp)

        cmpq    $0, o_HYB(%rbp)
        je      .Lhllc
        movq    (%r14,%rbx,8), %rax     /* shock flag of cell f-1 */
        orq     8(%r14,%rbx,8), %rax    /* shock flag of cell f   */
        jz      .Lhllc

        /* ---- HLL ---- */
        movsd   o_SL(%rbp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        ja      .LuseFL
        movsd   o_SR(%rbp), %xmm2
        comisd  %xmm1, %xmm2
        jb      .LuseFR
        movapd  %xmm2, %xmm3
        subsd   %xmm0, %xmm3            /* SR-SL */
        movapd  %xmm2, %xmm4
        mulsd   %xmm0, %xmm4            /* SR*SL */
        xor     %rax, %rax
.Lhllv:
        movsd   o_FL(%rbp,%rax), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   o_FR(%rbp,%rax), %xmm6
        mulsd   %xmm0, %xmm6
        subsd   %xmm6, %xmm5
        movsd   o_UR(%rbp,%rax), %xmm7
        subsd   o_UL(%rbp,%rax), %xmm7
        mulsd   %xmm4, %xmm7
        addsd   %xmm7, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, o_OUT(%rbp,%rax)
        add     $8, %rax
        cmp     $40, %rax
        jne     .Lhllv
        jmp     .Lvisc

        /* ---- HLLC ---- */
.Lhllc:
        movsd   o_SL(%rbp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jae     .LuseFL
        movsd   o_UR(%rbp), %xmm2       /* rhoR */
        movsd   o_UOR(%rbp), %xmm3      /* uR */
        movsd   o_SR(%rbp), %xmm4       /* SR */
        movapd  %xmm4, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   %xmm2, %xmm5            /* rhoR(SR-uR) */
        movsd   o_UL(%rbp), %xmm6       /* rhoL */
        movsd   o_UOL(%rbp), %xmm7      /* uL */
        movapd  %xmm0, %xmm8
        subsd   %xmm7, %xmm8
        mulsd   %xmm6, %xmm8            /* rhoL(SL-uL) */
        movapd  %xmm5, %xmm9
        mulsd   %xmm3, %xmm9
        movapd  %xmm8, %xmm10
        mulsd   %xmm7, %xmm10
        subsd   %xmm10, %xmm9
        addsd   o_PR+32(%rbp), %xmm9    /* + pL */
        subsd   o_CL+32(%rbp), %xmm9    /* - pR */
        movapd  %xmm5, %xmm11
        subsd   %xmm8, %xmm11
        divsd   %xmm11, %xmm9           /* qs */
        movsd   %xmm9, o_QS(%rbp)
        movapd  %xmm9, %xmm12
        subsd   %xmm7, %xmm12
        mulsd   %xmm8, %xmm12
        addsd   o_PR+32(%rbp), %xmm12   /* ps */
        movsd   %xmm12, o_PS(%rbp)
        comisd  %xmm1, %xmm9
        jae     .Lstarl
        comisd  %xmm1, %xmm4
        jb      .LuseFR
.Lstarr:
        movsd   o_SR(%rbp), %xmm0
        lea     o_CL(%rbp), %rsi
        lea     o_UR(%rbp), %rdi
        call    .Lstar
        jmp     .Lvisc
.Lstarl:
        movsd   o_SL(%rbp), %xmm0
        lea     o_PR(%rbp), %rsi
        lea     o_UL(%rbp), %rdi
        call    .Lstar
        jmp     .Lvisc

.LuseFL:
        xor     %rax, %rax
.LuFLv: movsd   o_FL(%rbp,%rax), %xmm0
        movsd   %xmm0, o_OUT(%rbp,%rax)
        add     $8, %rax
        cmp     $40, %rax
        jne     .LuFLv
        jmp     .Lvisc
.LuseFR:
        xor     %rax, %rax
.LuFRv: movsd   o_FR(%rbp,%rax), %xmm0
        movsd   %xmm0, o_OUT(%rbp,%rax)
        add     $8, %rax
        cmp     $40, %rax
        jne     .LuFRv
        jmp     .Lvisc
.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, o_OUT(%rbp)
        movsd   %xmm0, o_OUT+8(%rbp)
        movsd   %xmm0, o_OUT+16(%rbp)
        movsd   %xmm0, o_OUT+24(%rbp)
        movsd   %xmm0, o_OUT+32(%rbp)

/* ---- step 4: artificial viscosity, then store ---- */
.Lvisc:
        lea     3(%rbx), %rax
        imul    $56, %rax, %rax
        lea     (%r13,%rax), %r11       /* cell f-1 (A); cell f (B) at +56 */
        imul    $40, %rbx, %r9
        lea     (%r15,%r9), %r9         /* &flux[5*f] */

        movsd   8(%r11), %xmm0
        subsd   64(%r11), %xmm0         /* uA - uB */
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   o_CVIS(%rbp), %xmm0     /* nu */

        movsd   0(%r11), %xmm2          /* rhoA */
        movsd   56(%r11), %xmm3         /* rhoB */

        movapd  %xmm2, %xmm4
        subsd   %xmm3, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   o_OUT(%rbp), %xmm4
        movsd   %xmm4, 0(%r9)

        movsd   8(%r11), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   64(%r11), %xmm5
        mulsd   %xmm3, %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   o_OUT+8(%rbp), %xmm4
        movsd   %xmm4, 8(%r9)

        movsd   16(%r11), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   72(%r11), %xmm5
        mulsd   %xmm3, %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   o_OUT+16(%rbp), %xmm4
        movsd   %xmm4, 16(%r9)

        movsd   24(%r11), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   80(%r11), %xmm5
        mulsd   %xmm3, %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   o_OUT+24(%rbp), %xmm4
        movsd   %xmm4, 24(%r9)

        /* EA = 0.5*rhoA*(uA^2+vA^2+wA^2) + eintA */
        movsd   8(%r11), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%r11), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%r11), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        mulsd   %xmm2, %xmm4
        mulsd   kHALF(%rip), %xmm4
        addsd   48(%r11), %xmm4         /* + eintA (var 6 of cell A) */
        /* EB = 0.5*rhoB*(uB^2+vB^2+wB^2) + eintB */
        movsd   64(%r11), %xmm5
        mulsd   %xmm5, %xmm5
        movsd   72(%r11), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movsd   80(%r11), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm3, %xmm5
        mulsd   kHALF(%rip), %xmm5
        addsd   104(%r11), %xmm5        /* + eintB (var 6 of cell B) */
        subsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   o_OUT+32(%rbp), %xmm4
        movsd   %xmm4, 32(%r9)
        ret

        .size   spark_faceflux, .-spark_faceflux

/* ===================== constants ===================== */
        .section .rodata
        .align  16
kABS:   .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
kONE:   .double 1.0
kHALF:  .double 0.5
kQUART: .double 0.25
kTHREE: .double 3.0
kFOUR:  .double 4.0
kFIVE:  .double 5.0
kSEVEN: .double 7.0
kELEV:  .double 11.0
kSIXTH: .quad   0x3fc5555555555555      /* 1/6 */
k13_12: .quad   0x3ff1555555555555      /* 13/12 */
kEPS36: .double 1e-36
kTINY99:.double 1e-99
k085:   .double 0.85
k075:   .double 0.75
kDEN:   .quad   0x3fb9999999999999      /* exactly fl(0.85) - fl(0.75) */
kP1:    .double 0.1
kP3:    .double 0.3
kP6:    .double 0.6
        .section .note.GNU-stack,"",@progbits
