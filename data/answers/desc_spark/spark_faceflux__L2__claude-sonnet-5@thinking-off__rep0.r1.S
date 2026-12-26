/* call-id: 070223 */
.section .rodata
.align 16
CONST_ABSMASK:  .quad 0x7fffffffffffffff
                .quad 0x7fffffffffffffff
.align 8
CONST_ETA:      .double 1e-99
CONST_085:      .double 0.85
CONST_075:      .double 0.75
CONST_1:        .double 1.0
CONST_HALF:     .double 0.5
CONST_INV010:   .double 10.0
CONST_INV050:   .double 2.0
CONST_1_3:      .double 0.3333333333333333
CONST_7_6:      .double 1.1666666666666667
CONST_11_6:     .double 1.8333333333333333
CONST_1_6:      .double 0.16666666666666666
CONST_5_6:      .double 0.8333333333333333
CONST_13_12:    .double 1.0833333333333333
CONST_1_4:      .double 0.25
CONST_EPS36:    .double 1e-36
CONST_GP0:      .double 0.1
CONST_GP1:      .double 0.6
CONST_GP2:      .double 0.3
CONST_GM0:      .double 0.3
CONST_GM1:      .double 0.6
CONST_GM2:      .double 0.1

.text
.globl spark_faceflux
.type spark_faceflux,@function

/*
 void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
                      double tiny, double smalldens, double smallpres,
                      double cvisc, double *flux)

 rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
 xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc

 q cell i (i=-4..n+3) base = q + 56*(i+4); fields 0 rho,1 u,2 v,3 w,4 p,5 gamma,6 eps
 shock[i+1] for i=-1..n
 flux[5*f+v], f=0..n
*/

.set S_TINY,       0
.set S_SMALLDENS,  8
.set S_SMALLPRES, 16
.set S_CVISC,     24
.set S_FT,        32
.set S_FC,        40
.set S_QP,        48
.set S_QM,        56
.set S_FCVAL,     64
.set S_OMFC,      72
.set S_N,         80
.set S_Q,         88
.set S_SHOCK,     96
.set S_HYBRID,   104
.set S_FLUX,     112
.set S_SIZE,     128

spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $S_SIZE, %rsp
    mov %rsp, %rbp

    movsd %xmm0, S_TINY(%rbp)
    movsd %xmm1, S_SMALLDENS(%rbp)
    movsd %xmm2, S_SMALLPRES(%rbp)
    movsd %xmm3, S_CVISC(%rbp)

    mov %rdi, S_N(%rbp)
    mov %rsi, S_Q(%rbp)
    mov %rdx, S_SHOCK(%rbp)
    mov %rcx, S_HYBRID(%rbp)
    mov %r8,  S_FLUX(%rbp)

    mov %rdi, %r12          /* n */
    mov %rsi, %r13          /* q */
    mov %rdx, %r14          /* shock */
    mov %r8,  %rbx          /* flux */

    /* allocate scratch arrays: ft[n+4], fc[n+2], qp[(n+2)*7], qm[(n+2)*7] */
    mov %r12, %rax
    add $4, %rax
    shl $3, %rax
    mov %rax, %r10            /* bytes_ft */

    mov %r12, %rax
    add $2, %rax
    mov %rax, %r11             /* count_fc = n+2 */
    mov %r11, %rcx
    shl $3, %rcx                /* bytes_fc */

    mov %r11, %rax
    imul $56, %rax, %rax
    mov %rax, %rdx               /* bytes_qp == bytes_qm */

    mov %r10, %rsi
    add %rcx, %rsi
    add %rdx, %rsi
    add %rdx, %rsi
    add $16, %rsi
    and $-16, %rsi
    sub %rsi, %rsp

    mov %rsp, %rax
    mov %rax, S_FT(%rbp)
    add %r10, %rax
    mov %rax, S_FC(%rbp)
    add %rcx, %rax
    mov %rax, S_QP(%rbp)
    add %rdx, %rax
    mov %rax, S_QM(%rbp)

    /* ===================== Pass 1: ftilde[j], j = -2 .. n+1 ===================== */
    mov $-2, %r10
ft_loop:
    mov %r12, %rax
    inc %rax
    cmp %rax, %r10
    jg ft_loop_end

    lea 4(%r10), %rcx
    imul $56, %rcx
    add %r13, %rcx            /* &q[j] */

    movsd 32(%rcx), %xmm7          /* p_j */
    movsd 88(%rcx), %xmm0           /* p_{j+1} */
    movsd -24(%rcx), %xmm1          /* p_{j-1} */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movdqa CONST_ABSMASK(%rip), %xmm3
    andpd %xmm3, %xmm2             /* Delta p_j */

    movsd 144(%rcx), %xmm4         /* p_{j+2} */
    movsd -80(%rcx), %xmm5          /* p_{j-2} */
    subsd %xmm5, %xmm4
    andpd %xmm3, %xmm4
    movsd CONST_ETA(%rip), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm2, %xmm6
    divsd %xmm4, %xmm6              /* b_j */

    movsd 40(%rcx), %xmm8           /* gamma_j */
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm9
    divsd %xmm8, %xmm9              /* Z_j */

    movsd CONST_085(%rip), %xmm10
    subsd %xmm6, %xmm10
    movsd CONST_INV010(%rip), %xmm11
    mulsd %xmm11, %xmm10
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm10
    movsd CONST_1(%rip), %xmm13
    minsd %xmm13, %xmm10            /* a_j */

    movsd CONST_075(%rip), %xmm11
    subsd %xmm9, %xmm11
    movsd CONST_INV050(%rip), %xmm12
    mulsd %xmm12, %xmm11
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm11
    minsd %xmm13, %xmm11

    maxsd %xmm10, %xmm11            /* candidate (reused into result) */

    movsd 64(%rcx), %xmm14          /* u_{j+1} */
    movsd -48(%rcx), %xmm15         /* u_{j-1} */
    comisd %xmm15, %xmm14
    jb ft_store
    movsd CONST_1(%rip), %xmm11
ft_store:
    mov S_FT(%rbp), %rax
    lea 2(%r10), %rdx
    movsd %xmm11, (%rax, %rdx, 8)

    inc %r10
    jmp ft_loop
ft_loop_end:

    /* ===================== Pass 2: fC[C], C = -1 .. n ===================== */
    mov S_FT(%rbp), %r8
    mov S_FC(%rbp), %r9
    mov $-1, %r10
fc_loop2:
    cmp %r12, %r10
    jg fc_loop2_end
    lea 1(%r10), %rax
    movsd (%r8, %rax, 8), %xmm0
    lea 2(%r10), %rax
    movsd (%r8, %rax, 8), %xmm1
    minsd %xmm1, %xmm0
    lea 3(%r10), %rax
    movsd (%r8, %rax, 8), %xmm1
    minsd %xmm1, %xmm0
    lea 1(%r10), %rax
    movsd %xmm0, (%r9, %rax, 8)
    inc %r10
    jmp fc_loop2
fc_loop2_end:

    /* ===================== Pass 3: Qp,Qm for C = -1..n, var = 0..6 ===================== */
    mov S_FC(%rbp), %r9
    mov S_QP(%rbp), %r10
    mov S_QM(%rbp), %r11
    mov $-1, %rcx
rec_loop_C:
    cmp %r12, %rcx
    jg rec_loop_C_end

    lea 1(%rcx), %rax
    movsd (%r9, %rax, 8), %xmm0        /* fC */
    movsd %xmm0, S_FCVAL(%rbp)
    movsd CONST_1(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, S_OMFC(%rbp)          /* 1 - fC */

    xor %rdx, %rdx
rec_loop_v:
    cmp $7, %rdx
    jge rec_loop_v_end

    lea -2(%rcx), %rax
    add $4, %rax
    imul $56, %rax, %rax
    add %r13, %rax
    movsd (%rax, %rdx, 8), %xmm0        /* q_{-2} */

    lea -1(%rcx), %rax
    add $4, %rax
    imul $56, %rax, %rax
    add %r13, %rax
    movsd (%rax, %rdx, 8), %xmm1        /* q_{-1} */

    lea 0(%rcx), %rax
    add $4, %rax
    imul $56, %rax, %rax
    add %r13, %rax
    movsd (%rax, %rdx, 8), %xmm2        /* q_0 */

    lea 1(%rcx), %rax
    add $4, %rax
    imul $56, %rax, %rax
    add %r13, %rax
    movsd (%rax, %rdx, 8), %xmm3        /* q_1 */

    lea 2(%rcx), %rax
    add $4, %rax
    imul $56, %rax, %rax
    add %r13, %rax
    movsd (%rax, %rdx, 8), %xmm4        /* q_2 */

    /* spill q_{-2..2} to stack for reliable reuse */
    sub $200, %rsp
    movsd %xmm0, 0(%rsp)   /* q-2 */
    movsd %xmm1, 8(%rsp)   /* q-1 */
    movsd %xmm2, 16(%rsp)  /* q0  */
    movsd %xmm3, 24(%rsp)  /* q1  */
    movsd %xmm4, 32(%rsp)  /* q2  */

    /* P1 = 1/3 q-2 - 7/6 q-1 + 11/6 q0 */
    movsd 0(%rsp), %xmm0
    mulsd CONST_1_3(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd CONST_7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd CONST_11_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)   /* P1 */

    /* P2 = -1/6 q-1 + 5/6 q0 + 1/3 q1 */
    movsd 8(%rsp), %xmm0
    mulsd CONST_1_6(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd CONST_5_6(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0
    mulsd CONST_1_3(%rip), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)   /* P2 */

    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movsd 16(%rsp), %xmm0
    mulsd CONST_1_3(%rip), %xmm0
    movsd 24(%rsp), %xmm1
    mulsd CONST_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd CONST_1_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)   /* P3 */

    /* M1 = -1/6 q-2 + 5/6 q-1 + 1/3 q0 */
    movsd 0(%rsp), %xmm0
    mulsd CONST_1_6(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd CONST_5_6(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd 16(%rsp), %xmm0
    mulsd CONST_1_3(%rip), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)   /* M1 */

    /* M2 = 1/3 q-1 + 5/6 q0 - 1/6 q1 */
    movsd 8(%rsp), %xmm0
    mulsd CONST_1_3(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd CONST_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd CONST_1_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)   /* M2 */

    /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
    movsd 16(%rsp), %xmm0
    mulsd CONST_11_6(%rip), %xmm0
    movsd 24(%rsp), %xmm1
    mulsd CONST_7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd CONST_1_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 80(%rsp)   /* M3 */

    /* beta1 = 13/12*(q-2-2q-1+q0)^2 + 1/4*(q-2-4q-1+3q0)^2 */
    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    addsd %xmm1, %xmm1       /* 2*q-1 */
    subsd %xmm1, %xmm0
    addsd 16(%rsp), %xmm0     /* q-2-2q-1+q0 */
    mulsd %xmm0, %xmm0
    mulsd CONST_13_12(%rip), %xmm0

    movsd 8(%rsp), %xmm1
    movsd %xmm1, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2        /* 4*q-1 */
    movsd 0(%rsp), %xmm3
    subsd %xmm2, %xmm3
    movsd 16(%rsp), %xmm4
    movsd %xmm4, %xmm5
    addsd %xmm5, %xmm5
    addsd %xmm4, %xmm5         /* 3*q0 */
    addsd %xmm5, %xmm3          /* q-2-4q-1+3q0 */
    mulsd %xmm3, %xmm3
    mulsd CONST_1_4(%rip), %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 88(%rsp)       /* beta1 */

    /* beta2 = 13/12*(q-1-2q0+q1)^2 + 1/4*(q-1-q1)^2 */
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd 24(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd CONST_13_12(%rip), %xmm0

    movsd 8(%rsp), %xmm1
    subsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd CONST_1_4(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 96(%rsp)        /* beta2 */

    /* beta3 = 13/12*(q0-2q1+q2)^2 + 1/4*(3q0-4q1+q2)^2 */
    movsd 16(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd CONST_13_12(%rip), %xmm0

    movsd 16(%rsp), %xmm1
    movsd %xmm1, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm1, %xmm2          /* 3*q0 */
    movsd 24(%rsp), %xmm3
    movsd %xmm3, %xmm4
    addsd %xmm4, %xmm4
    addsd %xmm3, %xmm4
    addsd %xmm3, %xmm4           /* 4*q1 */
    subsd %xmm4, %xmm2            /* 3q0-4q1 */
    addsd 32(%rsp), %xmm2          /* 3q0-4q1+q2 */
    mulsd %xmm2, %xmm2
    mulsd CONST_1_4(%rip), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 104(%rsp)          /* beta3 */

    /* tau5 = |beta1 - beta3| */
    movsd 88(%rsp), %xmm0
    subsd 104(%rsp), %xmm0
    movdqa CONST_ABSMASK(%rip), %xmm1
    andpd %xmm1, %xmm0
    movsd %xmm0, 112(%rsp)           /* tau5 */

    /* alpha^+ : g = (0.1,0.6,0.3) for beta1,beta2,beta3 */
    movsd 88(%rsp), %xmm0
    addsd CONST_EPS36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd CONST_1(%rip), %xmm1
    mulsd CONST_GP0(%rip), %xmm1
    movsd %xmm1, 120(%rsp)             /* alphaP1 */

    movsd 96(%rsp), %xmm0
    addsd CONST_EPS36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd CONST_1(%rip), %xmm1
    mulsd CONST_GP1(%rip), %xmm1
    movsd %xmm1, 128(%rsp)             /* alphaP2 */

    movsd 104(%rsp), %xmm0
    addsd CONST_EPS36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd CONST_1(%rip), %xmm1
    mulsd CONST_GP2(%rip), %xmm1
    movsd %xmm1, 136(%rsp)             /* alphaP3 */

    movsd 120(%rsp), %xmm0
    addsd 128(%rsp), %xmm0
    addsd 136(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)             /* sumP */

    movsd 120(%rsp), %xmm0
    divsd 144(%rsp), %xmm0
    movsd %xmm0, 120(%rsp)             /* omegaP1 */
    movsd 128(%rsp), %xmm0
    divsd 144(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)             /* omegaP2 */
    movsd 136(%rsp), %xmm0
    divsd 144(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)             /* omegaP3 */

    /* alpha^- : g = (0.3,0.6,0.1) for beta1,beta2,beta3 */
    movsd 88(%rsp), %xmm0
    addsd CONST_EPS36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd CONST_1(%rip), %xmm1
    mulsd CONST_GM0(%rip), %xmm1
    movsd %xmm1, 152(%rsp)             /* alphaM1 */

    movsd 96(%rsp), %xmm0
    addsd CONST_EPS36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd CONST_1(%rip), %xmm1
    mulsd CONST_GM1(%rip), %xmm1
    movsd %xmm1, 160(%rsp)             /* alphaM2 */

    movsd 104(%rsp), %xmm0
    addsd CONST_EPS36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd CONST_1(%rip), %xmm1
    mulsd CONST_GM2(%rip), %xmm1
    movsd %xmm1, 168(%rsp)             /* alphaM3 */

    movsd 152(%rsp), %xmm0
    addsd 160(%rsp), %xmm0
    addsd 168(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)             /* sumM */

    movsd 152(%rsp), %xmm0
    divsd 176(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)             /* omegaM1 */
    movsd 160(%rsp), %xmm0
    divsd 176(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)             /* omegaM2 */
    movsd 168(%rsp), %xmm0
    divsd 176(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)             /* omegaM3 */

    /* sumP_poly = omegaP1*P1+omegaP2*P2+omegaP3*P3 */
    movsd 120(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd 48(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 136(%rsp), %xmm1
    mulsd 56(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 184(%rsp)              /* sumP_poly */

    /* sumM_poly = omegaM1*M1+omegaM2*M2+omegaM3*M3 */
    movsd 152(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd 160(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 168(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 192(%rsp)               /* sumM_poly */

    movsd S_FCVAL(%rbp), %xmm3
    movsd S_OMFC(%rbp), %xmm4
    movsd 16(%rsp), %xmm2                /* q0 */

    /* qplus = fC*sumP_poly + (1-fC)*q0 */
    movsd 184(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5                   /* qplus */

    /* qminus = fC*sumM_poly + (1-fC)*q0 */
    movsd 192(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6                    /* qminus */

    /* monotonicity check */
    movsd %xmm5, %xmm7
    subsd %xmm2, %xmm7                     /* qplus - q0 */
    movsd %xmm2, %xmm0
    subsd %xmm6, %xmm0                     /* q0 - qminus */
    mulsd %xmm0, %xmm7
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm7
    ja mono_ok
    movsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
mono_ok:

    add $200, %rsp

    /* store into Qp,Qm arrays: index = (C+1)*7 + v */
    lea 1(%rcx), %rax
    imul $7, %rax, %rax
    add %rdx, %rax
    movsd %xmm5, (%r10, %rax, 8)
    movsd %xmm6, (%r11, %rax, 8)

    inc %rdx
    jmp rec_loop_v
rec_loop_v_end:

    inc %rcx
    jmp rec_loop_C
rec_loop_C_end:

    /* ===================== Pass 4: faces f = 0..n ===================== */
    xor %rcx, %rcx            /* f */
face_loop:
    cmp %r12, %rcx
    jg face_loop_end

    mov %rcx, %rax
    imul $7, %rax, %r8          /* A row index = f*7 */
    mov %rcx, %rax
    inc %rax
    imul $7, %rax, %r9           /* B row index = (f+1)*7 */

    mov S_QP(%rbp), %rsi
    mov S_QM(%rbp), %rdi

    movsd (%rsi, %r8, 8), %xmm0        /* rho_L */
    movsd 8(%rsi, %r8, 8), %xmm1       /* u_L */
    movsd 16(%rsi, %r8, 8), %xmm2      /* v_L */
    movsd 24(%rsi, %r8, 8), %xmm3      /* w_L */
    movsd 32(%rsi, %r8, 8), %xmm4      /* p_L */
    movsd 40(%rsi, %r8, 8), %xmm5      /* gamma_L */
    movsd 48(%rsi, %r8, 8), %xmm6      /* eps_L */

    movsd (%rdi, %r9, 8), %xmm7        /* rho_R */
    movsd 8(%rdi, %r9, 8), %xmm8       /* u_R */
    movsd 16(%rdi, %r9, 8), %xmm9      /* v_R */
    movsd 24(%rdi, %r9, 8), %xmm10     /* w_R */
    movsd 32(%rdi, %r9, 8), %xmm11     /* p_R */
    movsd 40(%rdi, %r9, 8), %xmm12     /* gamma_R */
    movsd 48(%rdi, %r9, 8), %xmm13     /* eps_R */

    movsd S_SMALLDENS(%rbp), %xmm14
    maxsd %xmm14, %xmm0
    maxsd %xmm14, %xmm7
    movsd S_SMALLPRES(%rbp), %xmm15
    maxsd %xmm15, %xmm4
    maxsd %xmm15, %xmm11

    /* layout of per-face stack buffer (size 384):
       0 rhoL 8 uL 16 vL 24 wL 32 pL 40 gammaL 48 epsL
       56 rhoR 64 uR 72 vR 80 wR 88 pR 96 gammaR 104 epsR
       112 H(int32 as qword) 120 zero_flux(int)
       128 cL 136 cR 144 SL 152 SR 160 qstar 168 pstar
       176 E_L 184 E_R
       192 F_L[5] (192..232)  232 F_R[5] (232..272)
       272 U_L[5] (272..312) 312 U_R[5] (312..352)
       352 N_L 360 D_L  (reuse separate smaller block below extended)
    */
    sub $512, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm5, 40(%rsp)
    movsd %xmm6, 48(%rsp)
    movsd %xmm7, 56(%rsp)
    movsd %xmm8, 64(%rsp)
    movsd %xmm9, 72(%rsp)
    movsd %xmm10, 80(%rsp)
    movsd %xmm11, 88(%rsp)
    movsd %xmm12, 96(%rsp)
    movsd %xmm13, 104(%rsp)

    mov (%r14, %rcx, 8), %rax           /* shock[f]   = A */
    mov 8(%r14, %rcx, 8), %rdx          /* shock[f+1] = B */
    or %rdx, %rax
    mov %rax, 112(%rsp)                  /* H */

    movsd S_TINY(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    xor %eax, %eax
    movsd 0(%rsp), %xmm2
    comisd %xmm1, %xmm2
    jbe tc_1
    comisd %xmm0, %xmm2
    jae tc_1
    mov $1, %eax
tc_1:
    movsd 56(%rsp), %xmm2
    comisd %xmm1, %xmm2
    jbe tc_2
    comisd %xmm0, %xmm2
    jae tc_2
    mov $1, %eax
tc_2:
    movsd 32(%rsp), %xmm2
    comisd %xmm1, %xmm2
    jbe tc_3
    comisd %xmm0, %xmm2
    jae tc_3
    mov $1, %eax
tc_3:
    movsd 88(%rsp), %xmm2
    comisd %xmm1, %xmm2
    jbe tc_4
    comisd %xmm0, %xmm2
    jae tc_4
    mov $1, %eax
tc_4:
    mov %eax, 120(%rsp)

    cmp $0, %eax
    jne do_zero_flux

    /* c_L, c_R */
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 128(%rsp)

    movsd 96(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    divsd 56(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 136(%rsp)

    /* S_L, S_R */
    movsd 8(%rsp), %xmm2
    subsd 128(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    subsd 136(%rsp), %xmm3
    minsd %xmm3, %xmm2
    movsd %xmm2, 144(%rsp)

    movsd 8(%rsp), %xmm4
    addsd 128(%rsp), %xmm4
    movsd 64(%rsp), %xmm5
    addsd 136(%rsp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, 152(%rsp)

    /* q* */
    movsd 152(%rsp), %xmm0
    subsd 64(%rsp), %xmm0         /* SR-uR */
    movsd %xmm0, %xmm6
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd %xmm0, %xmm1             /* rhoR*uR*(SR-uR) */

    movsd 144(%rsp), %xmm2
    subsd 8(%rsp), %xmm2          /* SL-uL */
    movsd %xmm2, %xmm7
    movsd 0(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    mulsd %xmm2, %xmm3              /* rhoL*uL*(SL-uL) */

    subsd %xmm3, %xmm1
    addsd 32(%rsp), %xmm1
    subsd 88(%rsp), %xmm1           /* numerator */

    movsd 56(%rsp), %xmm4
    mulsd %xmm6, %xmm4             /* rhoR*(SR-uR) */
    movsd 0(%rsp), %xmm5
    mulsd %xmm7, %xmm5             /* rhoL*(SL-uL) */
    subsd %xmm5, %xmm4              /* denominator */

    divsd %xmm4, %xmm1
    movsd %xmm1, 160(%rsp)         /* q* */

    /* p* = rhoL*N_L*(q*-uL) + pL ; N_L = SL-uL in xmm7 */
    movsd 160(%rsp), %xmm2
    subsd 8(%rsp), %xmm2
    movsd 0(%rsp), %xmm3
    mulsd %xmm7, %xmm3
    mulsd %xmm2, %xmm3
    addsd 32(%rsp), %xmm3
    movsd %xmm3, 168(%rsp)          /* p* */

    /* E_L, E_R */
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rsp), %xmm0
    mulsd CONST_HALF(%rip), %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)           /* E_L */

    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rsp), %xmm0
    mulsd CONST_HALF(%rip), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)            /* E_R */

    /* F_L -> 192..232 */
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    movsd 0(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    movsd %xmm1, 200(%rsp)
    movsd 0(%rsp), %xmm2
    mulsd 8(%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    movsd %xmm2, 208(%rsp)
    movsd 0(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    mulsd 24(%rsp), %xmm3
    movsd %xmm3, 216(%rsp)
    movsd 176(%rsp), %xmm4
    addsd 32(%rsp), %xmm4
    mulsd 8(%rsp), %xmm4
    movsd %xmm4, 224(%rsp)

    /* F_R -> 232..272 */
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)
    movsd 56(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    mulsd 72(%rsp), %xmm2
    movsd %xmm2, 248(%rsp)
    movsd 56(%rsp), %xmm3
    mulsd 64(%rsp), %xmm3
    mulsd 80(%rsp), %xmm3
    movsd %xmm3, 256(%rsp)
    movsd 184(%rsp), %xmm4
    addsd 88(%rsp), %xmm4
    mulsd 64(%rsp), %xmm4
    movsd %xmm4, 264(%rsp)

    /* U_L -> 272..312 */
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)

    /* U_R -> 312..352 */
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)

    /* N_L, D_L, N_R, D_R -> 352,360,368,376 */
    movsd 144(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)              /* N_L */
    movsd 144(%rsp), %xmm1
    subsd 160(%rsp), %xmm1
    movsd %xmm1, 360(%rsp)              /* D_L */

    movsd 152(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)              /* N_R */
    movsd 152(%rsp), %xmm1
    subsd 160(%rsp), %xmm1
    movsd %xmm1, 376(%rsp)              /* D_R */

    /* Ustar_L -> 384..424 */
    movsd 0(%rsp), %xmm0
    mulsd 352(%rsp), %xmm0
    divsd 360(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)               /* rho*_L */
    movsd 384(%rsp), %xmm0
    mulsd 160(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)               /* px*_L */
    movsd 384(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 400(%rsp)               /* py*_L */
    movsd 384(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)               /* pz*_L */

    movsd 176(%rsp), %xmm0
    mulsd 352(%rsp), %xmm0
    movsd 168(%rsp), %xmm1
    mulsd 160(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 360(%rsp), %xmm0
    movsd %xmm0, 416(%rsp)                /* E*_L */

    /* Ustar_R -> 424..464 */
    movsd 56(%rsp), %xmm0
    mulsd 368(%rsp), %xmm0
    divsd 376(%rsp), %xmm0
    movsd %xmm0, 424(%rsp)                /* rho*_R */
    movsd 424(%rsp), %xmm0
    mulsd 160(%rsp), %xmm0
    movsd %xmm0, 432(%rsp)                /* px*_R */
    movsd 424(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 440(%rsp)                /* py*_R */
    movsd 424(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 448(%rsp)                 /* pz*_R */

    movsd 184(%rsp), %xmm0
    mulsd 368(%rsp), %xmm0
    movsd 168(%rsp), %xmm1
    mulsd 160(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 376(%rsp), %xmm0
    movsd %xmm0, 456(%rsp)                  /* E*_R */

    movsd 144(%rsp), %xmm0            /* S_L */
    xorpd %xmm1, %xmm1
    movsd 152(%rsp), %xmm2            /* S_R */
    movsd 160(%rsp), %xmm3            /* q* */

    mov S_HYBRID(%rbp), %r15
    cmp $0, %r15
    je riemann_hllc
    mov 112(%rsp), %eax
    cmp $0, %eax
    je riemann_hllc

    /* ---- HLL branch (hybrid && H) ---- */
    comisd %xmm1, %xmm0
    ja hll_FL
    comisd %xmm1, %xmm2
    jb hll_FR

    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hll_loop:
    cmp $5, %r8d
    jge riemann_done
    mov %r8, %r9
    shl $3, %r9
    movsd 192(%rsp,%r9,1), %xmm4     /* F_L_v */
    mulsd %xmm2, %xmm4
    movsd 232(%rsp,%r9,1), %xmm5     /* F_R_v */
    mulsd %xmm0, %xmm5
    subsd %xmm5, %xmm4
    movsd 312(%rsp,%r9,1), %xmm6     /* U_R_v */
    movsd 272(%rsp,%r9,1), %xmm7     /* U_L_v */
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    mulsd %xmm8, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm2, %xmm9
    subsd %xmm0, %xmm9
    divsd %xmm9, %xmm4
    movsd %xmm4, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hll_loop

hll_FL:
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hll_fl_loop:
    cmp $5, %r8d
    jge riemann_done
    mov %r8, %r9
    shl $3, %r9
    movsd 192(%rsp,%r9,1), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hll_fl_loop

hll_FR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hll_fr_loop:
    cmp $5, %r8d
    jge riemann_done
    mov %r8, %r9
    shl $3, %r9
    movsd 232(%rsp,%r9,1), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hll_fr_loop

riemann_hllc:
    comisd %xmm1, %xmm0
    jae hllc_FL
    comisd %xmm1, %xmm3
    jb hllc_right_branch

    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hllc_left_star:
    cmp $5, %r8d
    jge riemann_done
    mov %r8, %r9
    shl $3, %r9
    movsd 192(%rsp,%r9,1), %xmm4
    movsd 384(%rsp,%r9,1), %xmm5
    movsd 272(%rsp,%r9,1), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hllc_left_star

hllc_right_branch:
    comisd %xmm1, %xmm2
    jb hllc_FR

    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hllc_right_star:
    cmp $5, %r8d
    jge riemann_done
    mov %r8, %r9
    shl $3, %r9
    movsd 232(%rsp,%r9,1), %xmm4
    movsd 424(%rsp,%r9,1), %xmm5
    movsd 312(%rsp,%r9,1), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hllc_right_star

hllc_FL:
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hllc_fl_loop:
    cmp $5, %r8d
    jge riemann_done
    mov %r8, %r9
    shl $3, %r9
    movsd 192(%rsp,%r9,1), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hllc_fl_loop

hllc_FR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hllc_fr_loop:
    cmp $5, %r8d
    jge riemann_done
    mov %r8, %r9
    shl $3, %r9
    movsd 232(%rsp,%r9,1), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hllc_fr_loop

riemann_done:
    jmp after_riemann

do_zero_flux:
    mov %rcx, %rax
    imul $5, %rax, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    movsd %xmm0, 8(%rbx, %rax, 8)
    movsd %xmm0, 16(%rbx, %rax, 8)
    movsd %xmm0, 24(%rbx, %rax, 8)
    movsd %xmm0, 32(%rbx, %rax, 8)

after_riemann:
    add $512, %rsp

    /* ---- Artificial viscosity using unreconstructed cells A=f-1, B=f ---- */
    lea -1(%rcx), %rax
    add $4, %rax
    imul $56, %rax, %rax
    add %r13, %rax               /* &q[A] */
    lea 0(%rcx), %rdx
    add $4, %rdx
    imul $56, %rdx, %rdx
    add %r13, %rdx                /* &q[B] */

    movsd 8(%rax), %xmm0            /* u_A */
    movsd 8(%rdx), %xmm1             /* u_B */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2                /* u_A - u_B */
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2                 /* max(uA-uB,0) */
    movsd S_CVISC(%rbp), %xmm4
    mulsd %xmm4, %xmm2                  /* nu */

    movsd (%rax), %xmm5         /* rho_A */
    movsd 8(%rax), %xmm6
    mulsd %xmm6, %xmm6
    movsd 16(%rax), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd 24(%rax), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm5, %xmm6
    mulsd CONST_HALF(%rip), %xmm6
    addsd 48(%rax), %xmm6
    movsd %xmm6, %xmm15             /* E_A */

    movsd (%rdx), %xmm8         /* rho_B */
    movsd 8(%rdx), %xmm9
    mulsd %xmm9, %xmm9
    movsd 16(%rdx), %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm9
    movsd 24(%rdx), %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm8, %xmm9
    mulsd CONST_HALF(%rip), %xmm9
    addsd 48(%rdx), %xmm9
    movsd %xmm9, %xmm14              /* E_B */

    mov %rcx, %r8
    imul $5, %r8, %r8

    /* mass */
    movsd (%rax), %xmm0
    movsd (%rdx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd (%rbx, %r8, 8), %xmm0
    movsd %xmm0, (%rbx, %r8, 8)

    /* px */
    movsd (%rax), %xmm0
    mulsd 8(%rax), %xmm0
    movsd (%rdx), %xmm1
    mulsd 8(%rdx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 8(%rbx, %r8, 8), %xmm0
    movsd %xmm0, 8(%rbx, %r8, 8)

    /* py */
    movsd (%rax), %xmm0
    mulsd 16(%rax), %xmm0
    movsd (%rdx), %xmm1
    mulsd 16(%rdx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 16(%rbx, %r8, 8), %xmm0
    movsd %xmm0, 16(%rbx, %r8, 8)

    /* pz */
    movsd (%rax), %xmm0
    mulsd 24(%rax), %xmm0
    movsd (%rdx), %xmm1
    mulsd 24(%rdx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 24(%rbx, %r8, 8), %xmm0
    movsd %xmm0, 24(%rbx, %r8, 8)

    /* energy */
    movsd %xmm15, %xmm0
    subsd %xmm14, %xmm0
    mulsd %xmm2, %xmm0
    addsd 32(%rbx, %r8, 8), %xmm0
    movsd %xmm0, 32(%rbx, %r8, 8)

    inc %rcx
    jmp face_loop
face_loop_end:

    mov %rbp, %rsp
    add $S_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size spark_faceflux, .-spark_faceflux
