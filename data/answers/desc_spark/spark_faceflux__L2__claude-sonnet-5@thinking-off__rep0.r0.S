/* call-id: 045018 */
.section .rodata
.align 16
CONST_ABSMASK:  .quad 0x7fffffffffffffff
                .quad 0x7fffffffffffffff
.align 8
CONST_ETA:      .double 1e-99
CONST_085:      .double 0.85
CONST_075:      .double 0.75
CONST_1:        .double 1.0
CONST_ZERO:     .double 0.0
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

 Integer args (SysV): rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
 FP args: xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc

 q cell i (i = -4..n+3) base = q + 56*(i+4); fields: 0 rho,1 u,2 v,3 w,4 p,5 gamma,6 eps
 shock[i+1] for i=-1..n (base shock, index i+1)
 flux[5*f+v], f=0..n, v=0..4 (mass,px,py,pz,energy)
*/

.set S_TINY,       0
.set S_SMALLDENS,  8
.set S_SMALLPRES, 16
.set S_CVISC,     24
.set S_FT,        32
.set S_FC,        40
.set S_QP,        48
.set S_QM,        56
.set S_FCVAL,     64   /* scratch: fC value for current C */
.set S_OMFC,      72   /* scratch: 1 - fC */
.set S_SIZE,      80

spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $S_SIZE, %rsp
    mov %rsp, %rbp          /* rbp = fixed scratch block base, stable for rest of function */

    movsd %xmm0, S_TINY(%rbp)
    movsd %xmm1, S_SMALLDENS(%rbp)
    movsd %xmm2, S_SMALLPRES(%rbp)
    movsd %xmm3, S_CVISC(%rbp)

    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8,  %rbx

    /* allocate scratch arrays */
    mov %r12, %rax
    add $4, %rax
    mov %rax, %r10
    shl $3, %r10              /* bytes_ft */

    mov %r12, %rax
    add $2, %rax
    mov %rax, %r11
    mov %r11, %rcx
    shl $3, %rcx               /* bytes_fc */

    mov %r11, %rax
    imul $56, %rax, %rax
    mov %rax, %rdx              /* bytes_qp == bytes_qm */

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
    movsd -80(%rcx), %xmm5          /* p_{j-2} = -112+32 */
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

    maxsd %xmm10, %xmm11            /* candidate */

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

    /* P1 */
    movsd CONST_1_3(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd CONST_7_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd CONST_11_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm8                  /* P1 */

    /* P2 */
    movsd CONST_1_6(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd CONST_5_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    movsd CONST_1_3(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, %xmm9                  /* P2 */

    /* P3 */
    movsd CONST_1_3(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd CONST_5_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd CONST_1_6(%rip), %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm10                 /* P3 */

    /* M1 */
    movsd CONST_1_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd CONST_5_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    movsd CONST_1_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, %xmm11                 /* M1 */

    /* M2 */
    movsd CONST_1_3(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd CONST_5_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd CONST_1_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm12                 /* M2 */

    /* M3 */
    movsd CONST_11_6(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd CONST_7_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    movsd CONST_1_3(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm13                 /* M3 */

    /* beta1 = 13/12*(q_{-2}-2q_{-1}+q0)^2 + 1/4*(q_{-2}-4q_{-1}+3q0)^2 */
    movsd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm2, %xmm6                  /* q-2 -2q-1+q0 */
    mulsd %xmm6, %xmm6
    movsd CONST_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6                  /* term1 */

    movsd %xmm1, %xmm7
    mulsd CONST_1(%rip), %xmm7
    movsd %xmm0, %xmm14
    movsd %xmm1, %xmm15
    addsd %xmm15, %xmm15
    addsd %xmm15, %xmm15                /* 4*q-1 */
    movsd %xmm0, %xmm7
    subsd %xmm15, %xmm7
    movsd %xmm2, %xmm15
    addsd %xmm2, %xmm15
    addsd %xmm2, %xmm15                 /* 3*q0 */
    addsd %xmm15, %xmm7                 /* q-2 -4q-1+3q0 */
    mulsd %xmm7, %xmm7
    movsd CONST_1_4(%rip), %xmm15
    mulsd %xmm15, %xmm7
    addsd %xmm7, %xmm6                  /* beta1 */
    movsd %xmm6, %xmm14                 /* save beta1 */

    /* beta2 = 13/12*(q_{-1}-2q0+q1)^2 + 1/4*(q_{-1}-q1)^2 */
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6                  /* q-1 -2q0+q1 */
    mulsd %xmm6, %xmm6
    movsd CONST_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7                  /* q-1 - q1 */
    mulsd %xmm7, %xmm7
    movsd CONST_1_4(%rip), %xmm15
    mulsd %xmm15, %xmm7
    addsd %xmm7, %xmm6                  /* beta2 */
    movsd %xmm6, %xmm15                 /* save beta2 */

    /* beta3 = 13/12*(q0-2q1+q2)^2 + 1/4*(3q0-4q1+q2)^2 */
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6                  /* q0-2q1+q2 */
    mulsd %xmm6, %xmm6
    movsd CONST_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6

    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7                  /* 3q0 */
    movsd %xmm3, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm3, %xmm0                  /* 4q1 */
    subsd %xmm0, %xmm7                  /* 3q0-4q1 */
    addsd %xmm4, %xmm7                  /* 3q0-4q1+q2 */
    mulsd %xmm7, %xmm7
    movsd CONST_1_4(%rip), %xmm0
    mulsd %xmm0, %xmm7
    addsd %xmm7, %xmm6                  /* beta3 */

    /* beta1=xmm14, beta2=xmm15, beta3=xmm6 */
    movsd %xmm14, %xmm0
    subsd %xmm6, %xmm0
    movdqa CONST_ABSMASK(%rip), %xmm1
    andpd %xmm1, %xmm0                   /* tau5 = |beta1-beta3| */

    movsd CONST_EPS36(%rip), %xmm1

    /* alpha^+_k = g+_k * (1 + tau5/(beta_k+eps)) ; k=1 beta1,k=2 beta2,k=3 beta3 */
    movsd %xmm14, %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    movsd CONST_1(%rip), %xmm4
    addsd %xmm4, %xmm3
    movsd CONST_GP0(%rip), %xmm5
    mulsd %xmm5, %xmm3
    movsd %xmm3, %xmm7                   /* alphaP1 */

    movsd %xmm15, %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    movsd CONST_GP1(%rip), %xmm5
    mulsd %xmm5, %xmm3
    movsd %xmm3, %xmm2b_P2 = %xmm3       /* placeholder, fix below */
    /* We'll store alphaP2 into xmm11? but xmm11 holds M1. Need more care: use stack spill. */

    jmp spill_alphas

spill_alphas:
    /* store intermediate alpha values to stack to free registers;
       use a small local spill area within S block won't fit many entries,
       so extend scratch stack usage via sub rsp at function entry already done
       for big arrays; for small per-iteration temporaries we use a dedicated
       16-slot buffer allocated once below S_OMFC. We add that now by reusing
       part of already-subtracted big scratch? Simpler: push/pop. */
    sub $128, %rsp
    movsd %xmm7, 0(%rsp)      /* alphaP1 */
    movsd %xmm3, 8(%rsp)      /* alphaP2 */

    movsd %xmm6, %xmm2         /* beta3 */
    addsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    movsd CONST_GP2(%rip), %xmm5
    mulsd %xmm5, %xmm3
    movsd %xmm3, 16(%rsp)      /* alphaP3 */

    movsd 0(%rsp), %xmm7
    addsd 8(%rsp), %xmm7
    addsd 16(%rsp), %xmm7       /* sumP */

    movsd 0(%rsp), %xmm3
    divsd %xmm7, %xmm3
    movsd %xmm3, 24(%rsp)        /* omegaP1 */
    movsd 8(%rsp), %xmm3
    divsd %xmm7, %xmm3
    movsd %xmm3, 32(%rsp)        /* omegaP2 */
    movsd 16(%rsp), %xmm3
    divsd %xmm7, %xmm3
    movsd %xmm3, 40(%rsp)        /* omegaP3 */

    /* alpha^-_k: g- = (0.3,0.6,0.1) matching beta1,beta2,beta3 */
    movsd %xmm14, %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    movsd CONST_GM0(%rip), %xmm5
    mulsd %xmm5, %xmm3
    movsd %xmm3, 48(%rsp)         /* alphaM1 */

    movsd %xmm15, %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    movsd CONST_GM1(%rip), %xmm5
    mulsd %xmm5, %xmm3
    movsd %xmm3, 56(%rsp)         /* alphaM2 */

    movsd %xmm6, %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    movsd CONST_GM2(%rip), %xmm5
    mulsd %xmm5, %xmm3
    movsd %xmm3, 64(%rsp)         /* alphaM3 */

    movsd 48(%rsp), %xmm7
    addsd 56(%rsp), %xmm7
    addsd 64(%rsp), %xmm7          /* sumM */

    movsd 48(%rsp), %xmm3
    divsd %xmm7, %xmm3
    movsd %xmm3, 72(%rsp)           /* omegaM1 */
    movsd 56(%rsp), %xmm3
    divsd %xmm7, %xmm3
    movsd %xmm3, 80(%rsp)           /* omegaM2 */
    movsd 64(%rsp), %xmm3
    divsd %xmm7, %xmm3
    movsd %xmm3, 88(%rsp)           /* omegaM3 */

    /* recompute P1,P2,P3,M1,M2,M3 (we still have them in xmm8,9,10,11,12,13) */
    movsd 24(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm10, %xmm1
    addsd %xmm1, %xmm0                /* sum omegaP*P = reconstructed plus (before blend) */

    movsd 72(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm12, %xmm2
    addsd %xmm2, %xmm1
    movsd 88(%rsp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm1                /* sum omegaM*M */

    add $128, %rsp

    /* q0 is in original xmm2 slot but we clobbered xmm2 a lot; reload q0 */
    lea 0(%rcx), %rax
    add $4, %rax
    imul $56, %rax, %rax
    add %r13, %rax
    movsd (%rax, %rdx, 8), %xmm2       /* q_0 reloaded */

    movsd S_FCVAL(%rbp), %xmm3
    movsd S_OMFC(%rbp), %xmm4

    /* qplus = fC*sumP + (1-fC)*q0 */
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5                 /* qplus */

    /* qminus = fC*sumM + (1-fC)*q0 */
    movsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6                 /* qminus */

    /* monotonicity check: if (qplus-q0)*(q0-qminus) <= 0 then both = q0 */
    movsd %xmm5, %xmm7
    subsd %xmm2, %xmm7                  /* qplus - q0 */
    movsd %xmm2, %xmm0
    subsd %xmm6, %xmm0                  /* q0 - qminus */
    mulsd %xmm0, %xmm7                  /* product */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm7
    ja mono_ok
    movsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
mono_ok:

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

    /* A = f-1, B = f ; indices into Qp/Qm arrays: A+1 = f, B+1 = f+1 */
    mov %rcx, %rax
    imul $7, %rax, %r8          /* base index for A row = f*7 */
    mov %rcx, %rax
    inc %rax
    imul $7, %rax, %r9           /* base index for B row = (f+1)*7 */

    mov S_QP(%rbp), %rsi
    mov S_QM(%rbp), %rdi

    /* V_L = Qp[A] (7 vars), V_R = Qm[B] (7 vars) */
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

    /* clamp rho,p to mins */
    movsd S_SMALLDENS(%rbp), %xmm14
    maxsd %xmm14, %xmm0
    maxsd %xmm14, %xmm7
    movsd S_SMALLPRES(%rbp), %xmm15
    maxsd %xmm15, %xmm4
    maxsd %xmm15, %xmm11

    /* spill L/R state to a local buffer since we need many regs for riemann math */
    sub $256, %rsp
    movsd %xmm0, 0(%rsp)    /* rhoL */
    movsd %xmm1, 8(%rsp)    /* uL */
    movsd %xmm2, 16(%rsp)   /* vL */
    movsd %xmm3, 24(%rsp)   /* wL */
    movsd %xmm4, 32(%rsp)   /* pL */
    movsd %xmm5, 40(%rsp)   /* gammaL */
    movsd %xmm6, 48(%rsp)   /* epsL */
    movsd %xmm7, 56(%rsp)   /* rhoR */
    movsd %xmm8, 64(%rsp)   /* uR */
    movsd %xmm9, 72(%rsp)   /* vR */
    movsd %xmm10, 80(%rsp)  /* wR */
    movsd %xmm11, 88(%rsp)  /* pR */
    movsd %xmm12, 96(%rsp)  /* gammaR */
    movsd %xmm13, 104(%rsp) /* epsR */

    /* shock flags: H = shock[A+1] != 0 or shock[B+1] != 0 ; shock index i+1 for cell i.
       A = f-1 -> index A+1 = f ; B = f -> index B+1 = f+1 */
    mov (%r14, %rcx, 8), %rax           /* shock[f]   = shock for cell A */
    mov 8(%r14, %rcx, 8), %rdx          /* shock[f+1] = shock for cell B */
    or %rdx, %rax
    mov %rax, 112(%rsp)                  /* H (nonzero if either nonzero) */

    /* tiny check: if (0<rhoL<tiny)or(0<rhoR<tiny)or(0<pL<tiny)or(0<pR<tiny) => zero flux */
    movsd S_TINY(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    xor %r15d, %r15d      /* reuse r15? NO - r15 holds hybrid! use another reg */
    jmp tiny_check_fixed

tiny_check_fixed:
    /* use rax as zero-flux flag */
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
    mov %eax, 120(%rsp)        /* zero_flux flag */

    cmp $0, %eax
    jne do_zero_flux

    /* ---- full Riemann solve ---- */
    movsd 40(%rsp), %xmm0        /* gammaL */
    mulsd 32(%rsp), %xmm0        /* * pL */
    divsd 0(%rsp), %xmm0         /* a_L^2 */
    sqrtsd %xmm0, %xmm0          /* c_L */
    movsd %xmm0, 128(%rsp)

    movsd 96(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    divsd 56(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 136(%rsp)       /* c_R */

    movsd 8(%rsp), %xmm2
    subsd 128(%rsp), %xmm2       /* uL - cL */
    movsd 64(%rsp), %xmm3
    subsd 136(%rsp), %xmm3       /* uR - cR */
    minsd %xmm3, %xmm2
    movsd %xmm2, 144(%rsp)       /* S_L */

    movsd 8(%rsp), %xmm4
    addsd 128(%rsp), %xmm4
    movsd 64(%rsp), %xmm5
    addsd 136(%rsp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, 152(%rsp)       /* S_R */

    /* q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd 152(%rsp), %xmm0
    subsd 64(%rsp), %xmm0         /* SR - uR */
    movsd %xmm0, %xmm6            /* save (SR-uR) */
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd %xmm0, %xmm1             /* rhoR*uR*(SR-uR) */

    movsd 144(%rsp), %xmm2
    subsd 8(%rsp), %xmm2          /* SL - uL */
    movsd %xmm2, %xmm7            /* save (SL-uL) */
    movsd 0(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    mulsd %xmm2, %xmm3              /* rhoL*uL*(SL-uL) */

    subsd %xmm3, %xmm1
    movsd 32(%rsp), %xmm4
    addsd %xmm4, %xmm1
    movsd 88(%rsp), %xmm5
    subsd %xmm5, %xmm1             /* numerator */

    movsd 56(%rsp), %xmm4
    mulsd %xmm6, %xmm4             /* rhoR*(SR-uR) */
    movsd 0(%rsp), %xmm5
    mulsd %xmm7, %xmm5             /* rhoL*(SL-uL) */
    subsd %xmm5, %xmm4              /* denominator */

    divsd %xmm4, %xmm1
    movsd %xmm1, 160(%rsp)         /* q* */

    /* p* = rhoL*N_L*(q*-uL) + pL ; N_L = S_L - u_L (already in xmm7) */
    movsd 160(%rsp), %xmm2
    subsd 8(%rsp), %xmm2            /* q*-uL */
    movsd 0(%rsp), %xmm3
    mulsd %xmm7, %xmm3               /* rhoL*N_L */
    mulsd %xmm2, %xmm3
    addsd 32(%rsp), %xmm3
    movsd %xmm3, 168(%rsp)          /* p* */

    /* Compute E_s, U_s, F_s for L and R; and U*_s for L,R */
    /* E_L = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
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

    /* F_L: (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (E_L+pL)*uL) -> store 192..232 */
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)             /* F_L mass */
    movsd 0(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    movsd %xmm1, 200(%rsp)             /* F_L px */
    movsd 0(%rsp), %xmm2
    mulsd 8(%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    movsd %xmm2, 208(%rsp)             /* F_L py */
    movsd 0(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    mulsd 24(%rsp), %xmm3
    movsd %xmm3, 216(%rsp)             /* F_L pz */
    movsd 176(%rsp), %xmm4
    addsd 32(%rsp), %xmm4
    mulsd 8(%rsp), %xmm4
    movsd %xmm4, 224(%rsp)             /* F_L energy */

    /* F_R -> store 232..272 */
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

    /* We need more stack space for U_L,U_R,Ustar_L,Ustar_R (5 doubles each) -> extend */
    sub $256, %rsp
    /* new offsets relative to new rsp: everything previously at X(rsp_old) is now at X+256(rsp) */
    /* We'll just use absolute helper: define macro offsets via base = rsp, old_base = rsp+256 */
    /* For clarity, recompute needed previous values via [old_off+256](%rsp) */

    /* U_L = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, E_L) at new 0..40 */
    movsd 0+256(%rsp), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd 0+256(%rsp), %xmm0
    mulsd 8+256(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 0+256(%rsp), %xmm0
    mulsd 16+256(%rsp), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 0+256(%rsp), %xmm0
    mulsd 24+256(%rsp), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 176+256(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)             /* U_L */

    /* U_R at 40..80 */
    movsd 56+256(%rsp), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 56+256(%rsp), %xmm0
    mulsd 64+256(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd 56+256(%rsp), %xmm0
    mulsd 72+256(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd 56+256(%rsp), %xmm0
    mulsd 80+256(%rsp), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 184+256(%rsp), %xmm0
    movsd %xmm0, 72(%rsp)             /* U_R */

    /* N_L = S_L - u_L, D_L = S_L - q* */
    movsd 144+256(%rsp), %xmm0
    subsd 8+256(%rsp), %xmm0
    movsd %xmm0, 80(%rsp)              /* N_L */
    movsd 144+256(%rsp), %xmm1
    subsd 160+256(%rsp), %xmm1
    movsd %xmm1, 88(%rsp)              /* D_L */

    movsd 152+256(%rsp), %xmm0
    subsd 64+256(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)              /* N_R */
    movsd 152+256(%rsp), %xmm1
    subsd 160+256(%rsp), %xmm1
    movsd %xmm1, 104(%rsp)             /* D_R */

    /* Ustar_L: rho* = rhoL*N_L/D_L */
    movsd 0+256(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    divsd 88(%rsp), %xmm0
    movsd %xmm0, 112(%rsp)             /* rho*_L */
    mulsd 160+256(%rsp), %xmm0
    movsd %xmm0, 120(%rsp)             /* (rho*_L)*q*  -- WRONG: xmm0 already multiplied, rho*_L lost. fix: */
    movsd 112(%rsp), %xmm0
    mulsd 160+256(%rsp), %xmm0
    movsd %xmm0, 120(%rsp)             /* px*_L = rho*_L * q* */

    movsd 112(%rsp), %xmm0
    mulsd 16+256(%rsp), %xmm0          /* * vL */
    mulsd 80(%rsp), %xmm0               /* WRONG: double counted N_L. recompute properly: */
    /* correct formula: py*_L = rhoL * vL * N_L / D_L = rho*_L * vL (since rho*_L already = rhoL*N_L/D_L) */
    movsd 112(%rsp), %xmm0
    mulsd 16+256(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)             /* py*_L */

    movsd 112(%rsp), %xmm0
    mulsd 24+256(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)             /* pz*_L */

    /* E*_L = (E_L*N_L + p* q* - p_L u_L) / D_L */
    movsd 176+256(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd 168+256(%rsp), %xmm1
    mulsd 160+256(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32+256(%rsp), %xmm1
    mulsd 8+256(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 88(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)              /* E*_L */

    /* Ustar_R */
    movsd 56+256(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)               /* rho*_R */
    movsd 152(%rsp), %xmm0
    mulsd 160+256(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)               /* px*_R */

    movsd 152(%rsp), %xmm0
    mulsd 72+256(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)               /* py*_R */
    movsd 152(%rsp), %xmm0
    mulsd 80+256(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)                /* pz*_R */

    movsd 184+256(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    movsd 168+256(%rsp), %xmm1
    mulsd 160+256(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 88+256(%rsp), %xmm1
    mulsd 64+256(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)                 /* E*_R */

    /* Now select flux based on S_L, q*, S_R and hybrid/H */
    movsd 144+256(%rsp), %xmm0            /* S_L */
    xorpd %xmm1, %xmm1
    movsd 152+256(%rsp), %xmm2            /* S_R */
    movsd 160+256(%rsp), %xmm3            /* q* */

    cmp $0, %r15
    je riemann_hllc
    mov 112+256(%rsp), %eax
    cmp $0, %eax
    je riemann_hllc

    /* HLL branch (hybrid && H) */
    comisd %xmm1, %xmm0
    ja hll_FL
    comisd %xmm1, %xmm2
    jb hll_FR
    /* general HLL combo */
    xor %edi, %edi
    /* result_v = (SR*FL_v - SL*FR_v + SR*SL*(UR_v - UL_v)) / (SR - SL) */
    mov $0, %r8d
hll_loop:
    cmp $5, %r8d
    jge hll_done
    movsd 192+256(%rsp,%r8,8), %xmm4     /* F_L_v */
    mulsd %xmm2, %xmm4
    movsd 232+256(%rsp,%r8,8), %xmm5     /* F_R_v */
    mulsd %xmm0, %xmm5
    subsd %xmm5, %xmm4
    movsd 40(%rsp,%r8,8), %xmm6          /* U_R_v (but v=4 energy at 72) index mismatch for mass/mom vs energy layout differs (U arrays have 5 slots each at 0.. and 40..) */
    /* U_L at 0..32 step8 (5 entries), U_R at 40..72 */
    movsd 0(%rsp,%r8,8), %xmm7
    movsd 40(%rsp,%r8,8), %xmm6
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    mulsd %xmm8, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm2, %xmm9
    subsd %xmm0, %xmm9
    divsd %xmm9, %xmm4
    movsd %xmm4, 200(%rsp,%r8,8)          /* reuse space beyond for result - but careful overlap; use separate result buffer below */
    inc %r8
    jmp hll_loop
hll_done:
    /* copy results from 200+256(rsp) offsets? We overwrote F_R area. To be safe, write results to flux now directly. */
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hll_write:
    cmp $5, %r8d
    jge riemann_done
    movsd 200(%rsp,%r8,8), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %r8d
    add $0, %rax
    jmp hll_write_adv
hll_write_adv:
    inc %rax
    jmp hll_write
hll_write:
    jmp riemann_done

hll_FL:
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hllfl_loop:
    cmp $5, %r8d
    jge riemann_done
    movsd 192+256(%rsp,%r8,8), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hllfl_loop

hll_FR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hllfr_loop:
    cmp $5, %r8d
    jge riemann_done
    movsd 232+256(%rsp,%r8,8), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hllfr_loop

riemann_hllc:
    comisd %xmm1, %xmm0
    jae hllc_FL
    comisd %xmm1, %xmm3
    jb hllc_right_branch
    /* SL<0, q*>=0: F_L + S_L*(Ustar_L - U_L) */
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hllc_left_star:
    cmp $5, %r8d
    jge riemann_done
    movsd 192+256(%rsp,%r8,8), %xmm4
    movsd 112(%rsp,%r8,8), %xmm5          /* Ustar_L entries at 112..144 step8 (5 entries) */
    movsd 0(%rsp,%r8,8), %xmm6             /* U_L entries 0..32 */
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
    /* SL<0,q*<0,SR>=0: F_R + S_R*(Ustar_R - U_R) */
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hllc_right_star:
    cmp $5, %r8d
    jge riemann_done
    movsd 232+256(%rsp,%r8,8), %xmm4
    movsd 152(%rsp,%r8,8), %xmm5
    movsd 40(%rsp,%r8,8), %xmm6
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
hllcfl_loop:
    cmp $5, %r8d
    jge riemann_done
    movsd 192+256(%rsp,%r8,8), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hllcfl_loop

hllc_FR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    mov $0, %r8d
hllcfr_loop:
    cmp $5, %r8d
    jge riemann_done
    movsd 232+256(%rsp,%r8,8), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %r8d
    inc %rax
    jmp hllcfr_loop

riemann_done:
    add $256, %rsp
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
    add $256, %rsp     /* pop the 256-byte L/R state buffer */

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

    /* E_A, E_B */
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

    /* W_A = (rhoA, rhoA*uA, rhoA*vA, rhoA*wA, E_A), W_B similarly */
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

    /* epilogue: deallocate big scratch (rsi bytes) then fixed scratch, restore regs */
    mov S_FT(%rbp), %rax  /* unused, just to show rbp still valid */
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
