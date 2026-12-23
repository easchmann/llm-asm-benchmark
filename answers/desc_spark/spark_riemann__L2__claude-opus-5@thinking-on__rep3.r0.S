/* spark_riemann: HLLC Riemann solver with HLLE switch
 *
 *  void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 *  rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *  xmm0 = tiny, r9 = flux
 *
 *  Face f (0 <= f <= n):
 *      L state = qp + 56*f        (cell f-1)
 *      R state = qm + 56*(f+1)    (cell f)
 *      shock flags = shock[f], shock[f+1]
 *      output      = flux + 40*f
 */

        .set    O_UL,  0            /* U_L[5]  */
        .set    O_UR,  40           /* U_R[5]  */
        .set    O_FL,  80           /* F_L[5]  */
        .set    O_FR,  120          /* F_R[5]  */
        .set    O_SL,  160
        .set    O_SR,  168
        .set    O_QS,  176          /* q*      */
        .set    O_PS,  184          /* p*      */
        .set    O_NL,  192          /* S_L-u_L */
        .set    O_NR,  200          /* S_R-u_R */
        .set    O_DL,  208          /* S_L-q*  */
        .set    O_DR,  216          /* S_R-q*  */
        .set    FRAME, 240

        .section .rodata
        .align  8
.LChalf:
        .double 0.5

        .text

/* ---- check one state variable: if (0 < x && x < tiny) -> zero flux ----
 * x is in %xmm0, %xmm14 == 0.0, %xmm15 == tiny
 */
        .macro  CHK
        comisd  %xmm14, %xmm0           /* x vs 0        */
        jbe     8f                      /* not positive  */
        comisd  %xmm0, %xmm15           /* tiny vs x     */
        ja      .Lzero                  /* x < tiny      */
8:
        .endm

/* ---- build U, F and the wave-speed candidates for one side ----
 * \P      : pointer register to the 7-double state
 * \OU/\OF : stack offsets of the U and F arrays
 * \SECOND : 0 -> store speed candidates, 1 -> min/max with stored ones
 * clobbers xmm1..xmm13
 */
        .macro  SIDE P, OU, OF, SECOND
        movsd   (\P), %xmm1                     /* rho   */
        movsd   8(\P), %xmm2                    /* u     */
        movsd   16(\P), %xmm3                   /* v     */
        movsd   24(\P), %xmm4                   /* w     */
        movsd   32(\P), %xmm5                   /* p     */
        movsd   40(\P), %xmm6                   /* gamma */
        movsd   48(\P), %xmm7                   /* eps   */

        /* c = sqrt(gamma*p/rho) */
        movapd  %xmm6, %xmm8
        mulsd   %xmm5, %xmm8
        divsd   %xmm1, %xmm8
        sqrtsd  %xmm8, %xmm8

        /* E = 0.5*rho*(u^2+v^2+w^2) + eps */
        movapd  %xmm2, %xmm9
        mulsd   %xmm9, %xmm9
        movapd  %xmm3, %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        movapd  %xmm4, %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm1, %xmm9
        mulsd   .LChalf(%rip), %xmm9
        addsd   %xmm7, %xmm9                    /* E */

        /* U = (rho, rho*u, rho*v, rho*w, E) */
        movsd   %xmm1, \OU+0(%rsp)
        movapd  %xmm1, %xmm10
        mulsd   %xmm2, %xmm10                   /* rho*u */
        movsd   %xmm10, \OU+8(%rsp)
        movapd  %xmm1, %xmm11
        mulsd   %xmm3, %xmm11
        movsd   %xmm11, \OU+16(%rsp)
        movapd  %xmm1, %xmm11
        mulsd   %xmm4, %xmm11
        movsd   %xmm11, \OU+24(%rsp)
        movsd   %xmm9, \OU+32(%rsp)

        /* F = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u) */
        movsd   %xmm10, \OF+0(%rsp)
        movapd  %xmm10, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm5, %xmm11
        movsd   %xmm11, \OF+8(%rsp)
        movapd  %xmm10, %xmm11
        mulsd   %xmm3, %xmm11
        movsd   %xmm11, \OF+16(%rsp)
        movapd  %xmm10, %xmm11
        mulsd   %xmm4, %xmm11
        movsd   %xmm11, \OF+24(%rsp)
        movapd  %xmm9, %xmm11
        addsd   %xmm5, %xmm11
        mulsd   %xmm2, %xmm11
        movsd   %xmm11, \OF+32(%rsp)

        /* u-c and u+c */
        movapd  %xmm2, %xmm12
        subsd   %xmm8, %xmm12
        movapd  %xmm2, %xmm13
        addsd   %xmm8, %xmm13
.if \SECOND
        minsd   O_SL(%rsp), %xmm12
        maxsd   O_SR(%rsp), %xmm13
.endif
        movsd   %xmm12, O_SL(%rsp)
        movsd   %xmm13, O_SR(%rsp)
        .endm

        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        push    %rbx
        sub     $FRAME, %rsp

        mov     %r9, %rbx                       /* flux pointer      */
        mov     %rdx, %rax                      /* L ptr = qp + 0    */
        lea     56(%rsi), %r11                  /* R ptr = qm + 56   */
        lea     1(%rdi), %r10                   /* n+1 faces         */
        pxor    %xmm14, %xmm14                  /* 0.0               */
        movapd  %xmm0, %xmm15                   /* tiny              */

.Lloop:
        /* ---------------- positivity / tiny screening ---------------- */
        movsd   (%rax), %xmm0
        CHK
        movsd   32(%rax), %xmm0
        CHK
        movsd   (%r11), %xmm0
        CHK
        movsd   32(%r11), %xmm0
        CHK

        /* ---------------- states, fluxes, wave speeds ---------------- */
        SIDE    %rax, O_UL, O_FL, 0
        SIDE    %r11, O_UR, O_FR, 1

        /* N_L = S_L - u_L, N_R = S_R - u_R */
        movsd   O_SL(%rsp), %xmm0               /* S_L */
        movsd   O_SR(%rsp), %xmm1               /* S_R */
        movapd  %xmm0, %xmm2
        subsd   8(%rax), %xmm2                  /* N_L */
        movsd   %xmm2, O_NL(%rsp)
        movapd  %xmm1, %xmm3
        subsd   8(%r11), %xmm3                  /* N_R */
        movsd   %xmm3, O_NR(%rsp)

        /* q* = (rhoR*uR*NR - rhoL*uL*NL + pL - pR)/(rhoR*NR - rhoL*NL) */
        movsd   O_UR+8(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        movsd   O_UL+8(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        subsd   %xmm5, %xmm4
        addsd   32(%rax), %xmm4
        subsd   32(%r11), %xmm4
        movsd   O_UR+0(%rsp), %xmm6
        mulsd   %xmm3, %xmm6                    /* rhoR*NR */
        movsd   O_UL+0(%rsp), %xmm7
        mulsd   %xmm2, %xmm7                    /* rhoL*NL */
        subsd   %xmm7, %xmm6
        divsd   %xmm6, %xmm4                    /* q* */
        movsd   %xmm4, O_QS(%rsp)

        /* p* = rhoL*NL*(q* - uL) + pL */
        movapd  %xmm4, %xmm8
        subsd   8(%rax), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   32(%rax), %xmm8
        movsd   %xmm8, O_PS(%rsp)

        /* D_L = S_L - q*, D_R = S_R - q* */
        subsd   %xmm4, %xmm0
        movsd   %xmm0, O_DL(%rsp)
        subsd   %xmm4, %xmm1
        movsd   %xmm1, O_DR(%rsp)

        /* ---------------- solver selection ---------------- */
        test    %r8, %r8
        je      .Lhllc
        mov     (%rcx), %rdx                    /* shock[f]   */
        or      8(%rcx), %rdx                   /* shock[f+1] */
        jne     .Lhlle

        /* ---------------- HLLC ---------------- */
.Lhllc:
        movsd   O_SL(%rsp), %xmm0
        comisd  %xmm14, %xmm0
        jae     .Lcopy_FL                       /* S_L >= 0 */
        movsd   O_QS(%rsp), %xmm1
        comisd  %xmm14, %xmm1
        jae     .LstarL                         /* q* >= 0  */
        movsd   O_SR(%rsp), %xmm1
        comisd  %xmm14, %xmm1
        jae     .LstarR                         /* S_R >= 0 */
        jmp     .Lcopy_FR

.LstarL:
        lea     O_UL(%rsp), %rsi
        lea     O_FL(%rsp), %rdi
        mov     %rax, %rdx
        movsd   O_NL(%rsp), %xmm3
        movsd   O_DL(%rsp), %xmm4
        movsd   O_SL(%rsp), %xmm5
        jmp     .Lstar
.LstarR:
        lea     O_UR(%rsp), %rsi
        lea     O_FR(%rsp), %rdi
        mov     %r11, %rdx
        movsd   O_NR(%rsp), %xmm3
        movsd   O_DR(%rsp), %xmm4
        movsd   O_SR(%rsp), %xmm5

/* flux = F + S*(U* - U), with N=xmm3, D=xmm4, S=xmm5,
 * rsi -> U[], rdi -> F[], rdx -> state (for p, u)
 */
.Lstar:
        movsd   O_QS(%rsp), %xmm6               /* q* */
        movsd   O_PS(%rsp), %xmm7               /* p* */

        /* component 0: U*0 = rho*N/D */
        movsd   (%rsi), %xmm9
        mulsd   %xmm3, %xmm9
        divsd   %xmm4, %xmm9                    /* U*0 */
        movapd  %xmm9, %xmm10
        subsd   (%rsi), %xmm10
        mulsd   %xmm5, %xmm10
        addsd   (%rdi), %xmm10
        movsd   %xmm10, (%rbx)

        /* component 1: U*1 = U*0 * q* */
        movapd  %xmm9, %xmm11
        mulsd   %xmm6, %xmm11
        subsd   8(%rsi), %xmm11
        mulsd   %xmm5, %xmm11
        addsd   8(%rdi), %xmm11
        movsd   %xmm11, 8(%rbx)

        /* component 2: U*2 = rho*v*N/D */
        movsd   16(%rsi), %xmm11
        mulsd   %xmm3, %xmm11
        divsd   %xmm4, %xmm11
        subsd   16(%rsi), %xmm11
        mulsd   %xmm5, %xmm11
        addsd   16(%rdi), %xmm11
        movsd   %xmm11, 16(%rbx)

        /* component 3: U*3 = rho*w*N/D */
        movsd   24(%rsi), %xmm11
        mulsd   %xmm3, %xmm11
        divsd   %xmm4, %xmm11
        subsd   24(%rsi), %xmm11
        mulsd   %xmm5, %xmm11
        addsd   24(%rdi), %xmm11
        movsd   %xmm11, 24(%rbx)

        /* component 4: U*4 = (E*N + p**q* - p*u)/D */
        movsd   32(%rsi), %xmm11
        mulsd   %xmm3, %xmm11                   /* E*N */
        movapd  %xmm7, %xmm12
        mulsd   %xmm6, %xmm12                   /* p**q* */
        addsd   %xmm12, %xmm11
        movsd   32(%rdx), %xmm12
        mulsd   8(%rdx), %xmm12                 /* p*u */
        subsd   %xmm12, %xmm11
        divsd   %xmm4, %xmm11
        subsd   32(%rsi), %xmm11
        mulsd   %xmm5, %xmm11
        addsd   32(%rdi), %xmm11
        movsd   %xmm11, 32(%rbx)
        jmp     .Lnext

        /* ---------------- HLLE ---------------- */
.Lhlle:
        movsd   O_SL(%rsp), %xmm0
        comisd  %xmm14, %xmm0
        ja      .Lcopy_FL                       /* S_L > 0 */
        movsd   O_SR(%rsp), %xmm1
        comisd  %xmm14, %xmm1
        jb      .Lcopy_FR                       /* S_R < 0 */

        movapd  %xmm1, %xmm2
        subsd   %xmm0, %xmm2                    /* S_R - S_L */
        movapd  %xmm1, %xmm3
        mulsd   %xmm0, %xmm3                    /* S_R * S_L */
        xor     %edx, %edx
.Lhlle_loop:
        movsd   O_FL(%rsp,%rdx,8), %xmm4
        mulsd   %xmm1, %xmm4                    /* S_R*F_L */
        movsd   O_FR(%rsp,%rdx,8), %xmm5
        mulsd   %xmm0, %xmm5                    /* S_L*F_R */
        subsd   %xmm5, %xmm4
        movsd   O_UR(%rsp,%rdx,8), %xmm6
        subsd   O_UL(%rsp,%rdx,8), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, (%rbx,%rdx,8)
        inc     %rdx
        cmp     $5, %rdx
        jne     .Lhlle_loop
        jmp     .Lnext

        /* ---------------- plain upwind copies ---------------- */
.Lcopy_FL:
        lea     O_FL(%rsp), %rsi
        jmp     .Lcopy
.Lcopy_FR:
        lea     O_FR(%rsp), %rsi
.Lcopy:
        movupd  (%rsi), %xmm0
        movupd  16(%rsi), %xmm1
        movsd   32(%rsi), %xmm2
        movupd  %xmm0, (%rbx)
        movupd  %xmm1, 16(%rbx)
        movsd   %xmm2, 32(%rbx)
        jmp     .Lnext

.Lzero:
        pxor    %xmm0, %xmm0
        movupd  %xmm0, (%rbx)
        movupd  %xmm0, 16(%rbx)
        movsd   %xmm0, 32(%rbx)

.Lnext:
        add     $56, %rax
        add     $56, %r11
        add     $40, %rbx
        add     $8, %rcx
        dec     %r10
        jne     .Lloop

        add     $FRAME, %rsp
        pop     %rbx
        ret

        .size   spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
