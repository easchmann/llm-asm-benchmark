/*
 *    void spark_riemann(long n, const double *qm, const double *qp,
 *                       const long *shock, long hybrid, double tiny,
 *                       double *flux);
 *
 *   System V AMD64:  rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid
 *                    xmm0=tiny  r9=flux
 *
 *   Local scratch layout (base = %rsp):
 *      0  S_L        8  S_R       16  q*        24  p*
 *     32  N_L       40  D_L       48  N_R       56  D_R
 *     64  F_L[5]   104  F_R[5]   144  U_L[5]   184  U_R[5]
 *    224  E_L      232  E_R      240  tiny
 *    256  U*_L[5]  296  U*_R[5]
 */

        .text
        .p2align 4
        .globl  spark_riemann
        .type   spark_riemann,@function
spark_riemann:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $336,%rsp

        movq    %rdi,%rbp                /* n                          */
        movq    %rdx,%r13                /* L = qp + 7*f               */
        leaq    56(%rsi),%r12            /* R = qm + 7*(f+1)           */
        movq    %rcx,%r14                /* shock + f                  */
        movq    %r9,%r15                 /* flux + 5*f                 */
        movq    %r8,%r11                 /* hybrid                     */
        movsd   %xmm0,240(%rsp)          /* tiny                       */
        xorps   %xmm15,%xmm15            /* 0.0                        */
        xorq    %rbx,%rbx                /* f = 0                      */

/* ============================ per-face loop ============================= */
.Lface:

        /* ---- guard: 0 < rho < tiny  or  0 < p < tiny  =>  zero flux ---- */
        movsd   240(%rsp),%xmm8          /* tiny */
        movsd   0(%r13),%xmm0            /* rhoL */
        ucomisd %xmm15,%xmm0
        jbe     .Lg1
        ucomisd %xmm8,%xmm0
        jb      .Lzero_flux
.Lg1:
        movsd   32(%r13),%xmm0           /* pL */
        ucomisd %xmm15,%xmm0
        jbe     .Lg2
        ucomisd %xmm8,%xmm0
        jb      .Lzero_flux
.Lg2:
        movsd   0(%r12),%xmm0            /* rhoR */
        ucomisd %xmm15,%xmm0
        jbe     .Lg3
        ucomisd %xmm8,%xmm0
        jb      .Lzero_flux
.Lg3:
        movsd   32(%r12),%xmm0           /* pR */
        ucomisd %xmm15,%xmm0
        jbe     .Lg4
        ucomisd %xmm8,%xmm0
        jb      .Lzero_flux
.Lg4:

        /* ---- sound speeds ---- */
        movsd   40(%r13),%xmm1
        mulsd   32(%r13),%xmm1
        divsd   0(%r13),%xmm1
        sqrtsd  %xmm1,%xmm1              /* cL */
        movsd   40(%r12),%xmm2
        mulsd   32(%r12),%xmm2
        divsd   0(%r12),%xmm2
        sqrtsd  %xmm2,%xmm2              /* cR */

        /* ---- S_L, S_R ---- */
        movsd   8(%r13),%xmm3
        movapd  %xmm3,%xmm4
        subsd   %xmm1,%xmm3              /* uL - cL */
        addsd   %xmm1,%xmm4              /* uL + cL */
        movsd   8(%r12),%xmm5
        movapd  %xmm5,%xmm6
        subsd   %xmm2,%xmm5              /* uR - cR */
        addsd   %xmm2,%xmm6              /* uR + cR */
        minsd   %xmm5,%xmm3
        maxsd   %xmm6,%xmm4
        movsd   %xmm3,0(%rsp)            /* S_L */
        movsd   %xmm4,8(%rsp)            /* S_R */

        /* ---- N_L, N_R ---- */
        movapd  %xmm3,%xmm1
        subsd   8(%r13),%xmm1
        movsd   %xmm1,32(%rsp)           /* N_L = S_L - uL */
        movapd  %xmm4,%xmm1
        subsd   8(%r12),%xmm1
        movsd   %xmm1,48(%rsp)           /* N_R = S_R - uR */

        /* ---- q* ---- */
        movsd   0(%r13),%xmm0
        mulsd   8(%r13),%xmm0
        mulsd   32(%rsp),%xmm0           /* rhoL*uL*N_L */
        movsd   0(%r12),%xmm1
        mulsd   8(%r12),%xmm1
        mulsd   48(%rsp),%xmm1           /* rhoR*uR*N_R */
        subsd   %xmm0,%xmm1
        addsd   32(%r13),%xmm1           /* + pL */
        subsd   32(%r12),%xmm1           /* - pR */
        movsd   0(%r12),%xmm2
        mulsd   48(%rsp),%xmm2           /* rhoR*N_R */
        movsd   0(%r13),%xmm3
        mulsd   32(%rsp),%xmm3           /* rhoL*N_L */
        subsd   %xmm3,%xmm2
        divsd   %xmm2,%xmm1
        movsd   %xmm1,16(%rsp)           /* q* */

        /* ---- p* ---- */
        movsd   0(%r13),%xmm0
        mulsd   32(%rsp),%xmm0           /* rhoL*N_L */
        movsd   16(%rsp),%xmm1
        subsd   8(%r13),%xmm1            /* q* - uL */
        mulsd   %xmm1,%xmm0
        addsd   32(%r13),%xmm0
        movsd   %xmm0,24(%rsp)           /* p* */

        /* ---- D_L, D_R ---- */
        movsd   0(%rsp),%xmm0
        subsd   16(%rsp),%xmm0
        movsd   %xmm0,40(%rsp)           /* D_L */
        movsd   8(%rsp),%xmm0
        subsd   16(%rsp),%xmm0
        movsd   %xmm0,56(%rsp)           /* D_R */

        /* ---- left state: E_L, F_L, U_L ---- */
        movsd   8(%r13),%xmm0
        mulsd   %xmm0,%xmm0
        movsd   16(%r13),%xmm1
        mulsd   %xmm1,%xmm1
        addsd   %xmm1,%xmm0
        movsd   24(%r13),%xmm1
        mulsd   %xmm1,%xmm1
        addsd   %xmm1,%xmm0              /* |u_L|^2 */
        movsd   0(%r13),%xmm1
        mulsd   %xmm1,%xmm0              /* rho * |u|^2 */
        mulsd   .LC_half(%rip),%xmm0
        addsd   48(%r13),%xmm0           /* + epsL */
        movsd   %xmm0,224(%rsp)          /* E_L */

        movsd   0(%r13),%xmm7            /* rhoL */
        movsd   %xmm7,144(%rsp)          /* U_L[0] */
        movapd  %xmm7,%xmm8
        mulsd   8(%r13),%xmm8            /* rhoL*uL */
        movsd   %xmm8,64(%rsp)           /* F_L[0] */
        movsd   %xmm8,152(%rsp)          /* U_L[1] */
        movapd  %xmm8,%xmm9
        mulsd   8(%r13),%xmm9
        addsd   32(%r13),%xmm9
        movsd   %xmm9,72(%rsp)           /* F_L[1] */
        movapd  %xmm8,%xmm9
        mulsd   16(%r13),%xmm9
        movsd   %xmm9,80(%rsp)           /* F_L[2] */
        movapd  %xmm7,%xmm9
        mulsd   16(%r13),%xmm9
        movsd   %xmm9,160(%rsp)          /* U_L[2] */
        movapd  %xmm8,%xmm9
        mulsd   24(%r13),%xmm9
        movsd   %xmm9,88(%rsp)           /* F_L[3] */
        movapd  %xmm7,%xmm9
        mulsd   24(%r13),%xmm9
        movsd   %xmm9,168(%rsp)          /* U_L[3] */
        movsd   224(%rsp),%xmm9
        addsd   32(%r13),%xmm9
        mulsd   8(%r13),%xmm9
        movsd   %xmm9,96(%rsp)           /* F_L[4] */
        movsd   224(%rsp),%xmm9
        movsd   %xmm9,176(%rsp)          /* U_L[4] */

        /* ---- right state: E_R, F_R, U_R ---- */
        movsd   8(%r12),%xmm0
        mulsd   %xmm0,%xmm0
        movsd   16(%r12),%xmm1
        mulsd   %xmm1,%xmm1
        addsd   %xmm1,%xmm0
        movsd   24(%r12),%xmm1
        mulsd   %xmm1,%xmm1
        addsd   %xmm1,%xmm0              /* |u_R|^2 */
        movsd   0(%r12),%xmm1
        mulsd   %xmm1,%xmm0
        mulsd   .LC_half(%rip),%xmm0
        addsd   48(%r12),%xmm0
        movsd   %xmm0,232(%rsp)          /* E_R */

        movsd   0(%r12),%xmm7            /* rhoR */
        movsd   %xmm7,184(%rsp)          /* U_R[0] */
        movapd  %xmm7,%xmm8
        mulsd   8(%r12),%xmm8            /* rhoR*uR */
        movsd   %xmm8,104(%rsp)          /* F_R[0] */
        movsd   %xmm8,192(%rsp)          /* U_R[1] */
        movapd  %xmm8,%xmm9
        mulsd   8(%r12),%xmm9
        addsd   32(%r12),%xmm9
        movsd   %xmm9,112(%rsp)          /* F_R[1] */
        movapd  %xmm8,%xmm9
        mulsd   16(%r12),%xmm9
        movsd   %xmm9,120(%rsp)          /* F_R[2] */
        movapd  %xmm7,%xmm9
        mulsd   16(%r12),%xmm9
        movsd   %xmm9,200(%rsp)          /* U_R[2] */
        movapd  %xmm8,%xmm9
        mulsd   24(%r12),%xmm9
        movsd   %xmm9,128(%rsp)          /* F_R[3] */
        movapd  %xmm7,%xmm9
        mulsd   24(%r12),%xmm9
        movsd   %xmm9,208(%rsp)          /* U_R[3] */
        movsd   232(%rsp),%xmm9
        addsd   32(%r12),%xmm9
        mulsd   8(%r12),%xmm9
        movsd   %xmm9,136(%rsp)          /* F_R[4] */
        movsd   232(%rsp),%xmm9
        movsd   %xmm9,216(%rsp)          /* U_R[4] */

        /* ---- select HLLE / HLLC ---- */
        testq   %r11,%r11
        jz      .Lhllc
        movq    (%r14),%rax              /* shock flag of cell f-1 */
        orq     8(%r14),%rax             /* shock flag of cell f   */
        jz      .Lhllc

/* ================================ HLLE ================================= */
.Lhlle:
        movsd   0(%rsp),%xmm8            /* S_L */
        ucomisd %xmm15,%xmm8
        ja      .Lhlle_FL                /* S_L > 0  -> F_L */
        movsd   8(%rsp),%xmm9            /* S_R */
        ucomisd %xmm15,%xmm9
        jb      .Lhlle_FR                /* S_R < 0  -> F_R */

        movapd  %xmm9,%xmm10
        subsd   %xmm8,%xmm10             /* S_R - S_L */
        movapd  %xmm9,%xmm11
        mulsd   %xmm8,%xmm11             /* S_R*S_L */

        leaq    64(%rsp),%rax            /* F_L */
        leaq    104(%rsp),%rcx           /* F_R */
        leaq    144(%rsp),%rdx           /* U_L */
        leaq    184(%rsp),%rsi           /* U_R */
        xorq    %rdi,%rdi
.Lhlle_loop:
        movsd   (%rax,%rdi,8),%xmm0
        mulsd   %xmm9,%xmm0              /* S_R*F_L */
        movsd   (%rcx,%rdi,8),%xmm1
        mulsd   %xmm8,%xmm1              /* S_L*F_R */
        subsd   %xmm1,%xmm0
        movsd   (%rsi,%rdi,8),%xmm1
        subsd   (%rdx,%rdi,8),%xmm1      /* U_R - U_L */
        mulsd   %xmm11,%xmm1             /* S_R*S_L*(U_R-U_L) */
        addsd   %xmm1,%xmm0
        divsd   %xmm10,%xmm0
        movsd   %xmm0,(%r15,%rdi,8)
        incq    %rdi
        cmpq    $5,%rdi
        jl      .Lhlle_loop
        jmp     .Lface_done

.Lhlle_FL:
        leaq    64(%rsp),%rax
        jmp     .Lcopy5
.Lhlle_FR:
        leaq    104(%rsp),%rax
        jmp     .Lcopy5

/* ================================ HLLC ================================= */
.Lhllc:
        movsd   0(%rsp),%xmm8            /* S_L */
        movsd   8(%rsp),%xmm9            /* S_R */
        ucomisd %xmm15,%xmm8
        jae     .Lhllc_FL                /* S_L >= 0 -> F_L */
        movsd   16(%rsp),%xmm0           /* q* */
        ucomisd %xmm15,%xmm0
        jae     .Lhllc_starL             /* q* >= 0  -> starL */
        ucomisd %xmm15,%xmm9
        jae     .Lhllc_starR             /* S_R >= 0 -> starR */
        leaq    104(%rsp),%rax           /* else F_R */
        jmp     .Lcopy5

.Lhllc_FL:
        leaq    64(%rsp),%rax
        jmp     .Lcopy5

/* ---- F_L + S_L (U*_L - U_L) ---- */
.Lhllc_starL:
        movsd   0(%r13),%xmm1
        mulsd   32(%rsp),%xmm1
        divsd   40(%rsp),%xmm1           /* rhoL*N_L/D_L */
        movsd   %xmm1,256(%rsp)          /* U*[0] */
        movapd  %xmm1,%xmm2
        mulsd   16(%rsp),%xmm2
        movsd   %xmm2,264(%rsp)          /* U*[1] = U*[0]*q* */
        movsd   0(%r13),%xmm2
        mulsd   16(%r13),%xmm2
        mulsd   32(%rsp),%xmm2
        divsd   40(%rsp),%xmm2
        movsd   %xmm2,272(%rsp)          /* U*[2] */
        movsd   0(%r13),%xmm2
        mulsd   24(%r13),%xmm2
        mulsd   32(%rsp),%xmm2
        divsd   40(%rsp),%xmm2
        movsd   %xmm2,280(%rsp)          /* U*[3] */
        movsd   224(%rsp),%xmm2          /* E_L */
        mulsd   32(%rsp),%xmm2           /* E_L*N_L */
        movsd   24(%rsp),%xmm3           /* p* */
        mulsd   16(%rsp),%xmm3           /* p**q* */
        addsd   %xmm3,%xmm2
        movsd   32(%r13),%xmm3           /* pL */
        mulsd   8(%r13),%xmm3            /* pL*uL */
        subsd   %xmm3,%xmm2
        divsd   40(%rsp),%xmm2
        movsd   %xmm2,288(%rsp)          /* U*[4] */

        leaq    64(%rsp),%rax            /* F_L */
        leaq    256(%rsp),%rcx           /* U*_L */
        leaq    144(%rsp),%rdx           /* U_L */
        xorq    %rdi,%rdi
.LstarL_loop:
        movsd   (%rcx,%rdi,8),%xmm0
        subsd   (%rdx,%rdi,8),%xmm0
        mulsd   %xmm8,%xmm0              /* S_L*(U*_L - U_L) */
        addsd   (%rax,%rdi,8),%xmm0
        movsd   %xmm0,(%r15,%rdi,8)
        incq    %rdi
        cmpq    $5,%rdi
        jl      .LstarL_loop
        jmp     .Lface_done

/* ---- F_R + S_R (U*_R - U_R) ---- */
.Lhllc_starR:
        movsd   0(%r12),%xmm1
        mulsd   48(%rsp),%xmm1
        divsd   56(%rsp),%xmm1
        movsd   %xmm1,296(%rsp)          /* U*[0] */
        movapd  %xmm1,%xmm2
        mulsd   16(%rsp),%xmm2
        movsd   %xmm2,304(%rsp)          /* U*[1] */
        movsd   0(%r12),%xmm2
        mulsd   16(%r12),%xmm2
        mulsd   48(%rsp),%xmm2
        divsd   56(%rsp),%xmm2
        movsd   %xmm2,312(%rsp)          /* U*[2] */
        movsd   0(%r12),%xmm2
        mulsd   24(%r12),%xmm2
        mulsd   48(%rsp),%xmm2
        divsd   56(%rsp),%xmm2
        movsd   %xmm2,320(%rsp)          /* U*[3] */
        movsd   232(%rsp),%xmm2          /* E_R */
        mulsd   48(%rsp),%xmm2
        movsd   24(%rsp),%xmm3
        mulsd   16(%rsp),%xmm3
        addsd   %xmm3,%xmm2
        movsd   32(%r12),%xmm3
        mulsd   8(%r12),%xmm3
        subsd   %xmm3,%xmm2
        divsd   56(%rsp),%xmm2
        movsd   %xmm2,328(%rsp)          /* U*[4] */

        leaq    104(%rsp),%rax           /* F_R */
        leaq    296(%rsp),%rcx           /* U*_R */
        leaq    184(%rsp),%rdx           /* U_R */
        xorq    %rdi,%rdi
.LstarR_loop:
        movsd   (%rcx,%rdi,8),%xmm0
        subsd   (%rdx,%rdi,8),%xmm0
        mulsd   %xmm9,%xmm0              /* S_R*(U*_R - U_R) */
        addsd   (%rax,%rdi,8),%xmm0
        movsd   %xmm0,(%r15,%rdi,8)
        incq    %rdi
        cmpq    $5,%rdi
        jl      .LstarR_loop
        jmp     .Lface_done

/* ---- copy 5 doubles from (%rax) to (%r15) ---- */
.Lcopy5:
        movupd  0(%rax),%xmm0
        movupd  %xmm0,0(%r15)
        movupd  16(%rax),%xmm1
        movupd  %xmm1,16(%r15)
        movsd   32(%rax),%xmm2
        movsd   %xmm2,32(%r15)
        jmp     .Lface_done

/* ---- zero flux ---- */
.Lzero_flux:
        xorps   %xmm0,%xmm0
        movupd  %xmm0,0(%r15)
        movupd  %xmm0,16(%r15)
        movsd   %xmm0,32(%r15)

/* ---- next face ---- */
.Lface_done:
        addq    $56,%r12
        addq    $56,%r13
        addq    $40,%r15
        addq    $8,%r14
        incq    %rbx
        cmpq    %rbp,%rbx
        jle     .Lface

        addq    $336,%rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   spark_riemann,.-spark_riemann

        .section .rodata
        .align 8
.LC_half:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
