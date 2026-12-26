/* spark_shockdetect(long n, const double *q, double tiny, long *shock) */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
.Lnegtenth:
    .double -0.1

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */

    testq   %rdi, %rdi
    jle     .Ldone

    /* Constants */
    movsd   .Lhalf(%rip),     %xmm8       /* 0.5                          */
    movsd   .Lnegtenth(%rip), %xmm9       /* -0.1                         */
    movapd  %xmm0,            %xmm11      /* tiny                         */
    pcmpeqd %xmm10,           %xmm10      /* all ones                     */
    psrlq   $1,               %xmm10      /* 0x7fffffffffffffff (abs mask) */

    /* ---- sound speed of cell -1 --> xmm6 ---- */
    movsd   40(%rsi), %xmm0               /* gamma(-1)                    */
    movsd   32(%rsi), %xmm1               /* p(-1)                        */
    movsd    0(%rsi), %xmm2               /* rho(-1)                      */
    maxsd   %xmm11,   %xmm2               /* max(rho, tiny)               */
    mulsd   %xmm1,    %xmm0               /* gamma*p                      */
    divsd   %xmm2,    %xmm0               /* /rho_eff                     */
    sqrtsd  %xmm0,    %xmm6               /* c(-1)                        */

    /* ---- sound speed of cell  0 --> xmm7 ---- */
    movsd   96(%rsi), %xmm0               /* gamma(0)                     */
    movsd   88(%rsi), %xmm1               /* p(0)                         */
    movsd   56(%rsi), %xmm2               /* rho(0)                       */
    maxsd   %xmm11,   %xmm2               /* max(rho, tiny)               */
    mulsd   %xmm1,    %xmm0
    divsd   %xmm2,    %xmm0
    sqrtsd  %xmm0,    %xmm7               /* c(0)                         */

    .p2align 4
.Lloop:
    /* rsi = base of cell i-1,  xmm6 = c(i-1), xmm7 = c(i) */

    /* ---- sound speed of cell i+1 --> xmm5 (only new sqrt per step) ---- */
    movsd   152(%rsi), %xmm0              /* gamma(i+1)                   */
    movsd   144(%rsi), %xmm1              /* p(i+1)                       */
    movsd   112(%rsi), %xmm2              /* rho(i+1)                     */
    maxsd   %xmm11,    %xmm2              /* max(rho, tiny)               */
    mulsd   %xmm1,     %xmm0              /* gamma*p                      */
    divsd   %xmm2,     %xmm0              /* /rho_eff                     */
    sqrtsd  %xmm0,     %xmm5              /* c(i+1)                       */

    /* ---- gather the other needed state ---- */
    movsd     8(%rsi), %xmm4              /* u(i-1)                       */
    movsd   120(%rsi), %xmm0              /* u(i+1)                       */
    movsd    32(%rsi), %xmm1              /* p(i-1)                       */
    movsd    88(%rsi), %xmm2              /* p(i)                         */
    movsd   144(%rsi), %xmm3              /* p(i+1)                       */

    /* ---- condition 1:  0.5*|p(i+1)-p(i-1)| >= 0.5*min(p) ---- */
    minsd   %xmm3, %xmm2                  /* min(p(i), p(i+1))            */
    minsd   %xmm1, %xmm2                  /* minp                         */
    subsd   %xmm1, %xmm3                  /* p(i+1)-p(i-1)                */
    andpd   %xmm10, %xmm3                 /* |dp|                         */
    mulsd   %xmm8, %xmm3                  /* 0.5*|dp|                     */
    mulsd   %xmm8, %xmm2                  /* 0.5*minp                     */
    comisd  %xmm2, %xmm3                  /* 0.5|dp| ? 0.5 minp           */
    setae   %al                           /* available if 0.5|dp| >= ...  */

    /* ---- condition 2:  0.5*(u(i+1)-u(i-1)) <= -0.1*cmin ---- */
    minsd   %xmm7, %xmm6                  /* min(c(i-1), c(i)) (c(i-1) dead) */
    minsd   %xmm5, %xmm6                  /* cmin                         */
    subsd   %xmm4, %xmm0                  /* u(i+1)-u(i-1)                */
    mulsd   %xmm8, %xmm0                  /* 0.5*du                       */
    mulsd   %xmm9, %xmm6                  /* -0.1*cmin                    */
    comisd  %xmm6, %xmm0                  /* 0.5du ? -0.1*cmin            */
    setbe   %cl                           /* true if 0.5du <= -0.1*cmin   */

    /* ---- combine and store ---- */
    andb    %cl, %al
    movzbq  %al, %rax
    movq    %rax, (%rdx)

    /* rotate carried sound speeds: xmm6 = c(i), xmm7 = c(i+1) */
    movapd  %xmm7, %xmm6
    movapd  %xmm5, %xmm7

    addq    $56, %rsi                     /* next cell i-1                */
    addq    $8,  %rdx                     /* next shock slot              */
    decq    %rdi
    jne     .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits
