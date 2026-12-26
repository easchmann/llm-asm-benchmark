/* spark_faceflux: x86-64 SysV, GNU as (AT&T). Scalar SSE2 only, no calls. */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---- stack frame offsets ---- */
    .equ TINY_O,   0
    .equ SDENS_O,  8
    .equ SPRES_O,  16
    .equ CVISC_O,  24
    .equ HYB_O,    32
    .equ FLUXP_O,  40
    .equ FLAT_O,   48
    .equ UPT_O,    56
    .equ CL_O,     64
    .equ CR_O,     72
    .equ SL_O,     80
    .equ SR_O,     88
    .equ QS_O,     96
    .equ NL_O,     104
    .equ DL_O,     112
    .equ NR_O,     120
    .equ DR_O,     128
    .equ PS_O,     136
    .equ SS_O,     144
    .equ NN_O,     152
    .equ DD_O,     160
    .equ PP_O,     168
    .equ UU_O,     176
    .equ PV_O,     192     /* prevp[7] */
    .equ QM_O,     248     /* qm[7]    */
    .equ QP_O,     304     /* qp[7]    */
    .equ UL_O,     360     /* UL[5]    */
    .equ UR_O,     400     /* UR[5]    */
    .equ FL_O,     440     /* FL[5]    */
    .equ FR_O,     480     /* FR[5]    */
    .equ US_O,     520     /* US[5]    */
    .equ FRAME,    560

/* U and F of a primitive state at src (7 doubles): U -> uo[5], F -> fo[5] */
    .macro STATEUF src, uo, fo
    movsd \src+0(%rsp), %xmm0          /* r */
    movsd \src+8(%rsp), %xmm1          /* u */
    movsd \src+16(%rsp), %xmm2         /* vy */
    movsd \src+24(%rsp), %xmm3         /* vz */
    movsd \src+32(%rsp), %xmm4         /* p */
    movsd \src+48(%rsp), %xmm5         /* rhoe */
    movapd %xmm1, %xmm6
    mulsd %xmm1, %xmm6                 /* vx*vx */
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6                 /* + vy*vy */
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6                 /* u2 */
    movsd %xmm0, \uo+0(%rsp)           /* U0 = r */
    movapd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, \uo+8(%rsp)           /* U1 = r*vx */
    movapd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, \uo+16(%rsp)          /* U2 = r*vy */
    movapd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, \uo+24(%rsp)          /* U3 = r*vz */
    movsd .LC05(%rip), %xmm7
    mulsd %xmm0, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm5, %xmm7                 /* U4 = (0.5*r)*u2 + rhoe */
    movsd %xmm7, \uo+32(%rsp)
    movapd %xmm0, %xmm8
    mulsd %xmm1, %xmm8                 /* F0 = r*u */
    movsd %xmm8, \fo+0(%rsp)
    movapd %xmm8, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9                 /* F1 = F0*u + p */
    movsd %xmm9, \fo+8(%rsp)
    movapd %xmm8, %xmm9
    mulsd %xmm2, %xmm9                 /* F2 = F0*vy */
    movsd %xmm9, \fo+16(%rsp)
    movapd %xmm8, %xmm9
    mulsd %xmm3, %xmm9                 /* F3 = F0*vz */
    movsd %xmm9, \fo+24(%rsp)
    movapd %xmm7, %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9                 /* F4 = (U4+p)*u */
    movsd %xmm9, \fo+32(%rsp)
    .endm

spark_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $FRAME, %rsp
    movq %rdi, %r12                    /* n */
    movq %rsi, %r13                    /* q */
    movq %rdx, %r14                    /* shock */
    movq %rcx, HYB_O(%rsp)
    movq %r8, FLUXP_O(%rsp)
    movsd %xmm0, TINY_O(%rsp)
    movsd %xmm1, SDENS_O(%rsp)
    movsd %xmm2, SPRES_O(%rsp)
    movsd %xmm3, CVISC_O(%rsp)
    movq $-1, %rbx                     /* c */

/* ================= main loop over faces-cells c = -1..n ================= */
.Lmain:
    cmpq %r12, %rbx
    jg .Ldone

    /* r11 = pointer to cell c */
    leaq 4(%rbx), %rax
    imulq $56, %rax, %rax
    leaq (%r13,%rax), %r11

    /* ---- flattening(q, c) -> FLAT ---- */
    movsd .LC1(%rip), %xmm14           /* m = 1.0 */
    leaq -56(%r11), %r9                /* ii = c-1 */
    movl $3, %ecx
.Lfl:
    movsd 88(%r9), %xmm0               /* P(ii+1) */
    subsd -24(%r9), %xmm0              /* dp */
    movsd 144(%r9), %xmm1              /* P(ii+2) */
    subsd -80(%r9), %xmm1              /* dp2 */
    andpd .LCABS(%rip), %xmm0          /* ad */
    andpd .LCABS(%rip), %xmm1          /* ad2 */
    maxsd .LC1e99(%rip), %xmm1         /* max(ad2, 1e-99) */
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2                 /* beta */
    movsd 40(%r9), %xmm3               /* gamc(ii) */
    mulsd 32(%r9), %xmm3               /* gamc*pres */
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4                 /* z */
    movsd .LC085(%rip), %xmm5
    subsd %xmm2, %xmm5                 /* 0.85 - beta */
    movsd .LC085(%rip), %xmm6
    subsd .LC075(%rip), %xmm6          /* 0.85 - 0.75 */
    divsd %xmm6, %xmm5                 /* f */
    minsd .LC1(%rip), %xmm5
    maxsd .LC0(%rip), %xmm5
    movsd -48(%r9), %xmm6              /* VX(ii-1) */
    comisd 64(%r9), %xmm6              /* VX(ii-1) > VX(ii+1) ? */
    jbe .Lflelse
    movsd .LC075(%rip), %xmm6
    subsd %xmm4, %xmm6                 /* 0.75 - z */
    divsd .LC05(%rip), %xmm6
    minsd .LC1(%rip), %xmm6            /* fz */
    maxsd %xmm6, %xmm5                 /* f = f > fz ? f : fz */
    jmp .Lflmin
.Lflelse:
    movsd .LC1(%rip), %xmm5
.Lflmin:
    minsd %xmm5, %xmm14                /* m = m < f ? m : f */
    addq $56, %r9
    decl %ecx
    jnz .Lfl
    movsd %xmm14, FLAT_O(%rsp)

    /* ---- reconstruct(q, c, f) for v = 0..6 ---- */
    xorl %r10d, %r10d
.Lrec:
    movsd -112(%r11,%r10), %xmm0       /* s0 */
    movsd -56(%r11,%r10), %xmm1        /* s1 */
    movsd (%r11,%r10), %xmm2           /* s2 */
    movsd 56(%r11,%r10), %xmm3         /* s3 */
    movsd 112(%r11,%r10), %xmm4        /* s4 */

    /* b1 */
    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5                 /* t1 */
    movapd %xmm1, %xmm6
    mulsd .LC4(%rip), %xmm6
    movapd %xmm0, %xmm7
    subsd %xmm6, %xmm7
    movapd %xmm2, %xmm6
    mulsd .LC3(%rip), %xmm6
    addsd %xmm6, %xmm7                 /* u1 */
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5
    mulsd %xmm7, %xmm7
    mulsd .LC025(%rip), %xmm7
    addsd %xmm7, %xmm5
    movapd %xmm5, %xmm9                /* b1 */

    /* b2 */
    movapd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5                 /* t2 */
    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7                 /* u2 */
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5
    mulsd %xmm7, %xmm7
    mulsd .LC025(%rip), %xmm7
    addsd %xmm7, %xmm5
    movapd %xmm5, %xmm10               /* b2 */

    /* b3 */
    movapd %xmm2, %xmm5
    movapd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5                 /* t3 */
    movapd %xmm2, %xmm7
    mulsd .LC3(%rip), %xmm7
    movapd %xmm3, %xmm6
    mulsd .LC4(%rip), %xmm6
    subsd %xmm6, %xmm7
    addsd %xmm4, %xmm7                 /* u3 */
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5
    mulsd %xmm7, %xmm7
    mulsd .LC025(%rip), %xmm7
    addsd %xmm7, %xmm5
    movapd %xmm5, %xmm11               /* b3 */

    /* tau = |b1 - b3| */
    movapd %xmm9, %xmm12
    subsd %xmm11, %xmm12
    andpd .LCABS(%rip), %xmm12

    /* b_k = 1 + tau/(b_k + 1e-36) */
    movapd %xmm9, %xmm5
    addsd .LC1e36(%rip), %xmm5
    movapd %xmm12, %xmm6
    divsd %xmm5, %xmm6
    addsd .LC1(%rip), %xmm6
    movapd %xmm6, %xmm9
    movapd %xmm10, %xmm5
    addsd .LC1e36(%rip), %xmm5
    movapd %xmm12, %xmm6
    divsd %xmm5, %xmm6
    addsd .LC1(%rip), %xmm6
    movapd %xmm6, %xmm10
    movapd %xmm11, %xmm5
    addsd .LC1e36(%rip), %xmm5
    movapd %xmm12, %xmm6
    divsd %xmm5, %xmm6
    addsd .LC1(%rip), %xmm6
    movapd %xmm6, %xmm11

    /* ---- up: a = (0.1 b1, 0.6 b2, 0.3 b3), w = inv*a ---- */
    movapd %xmm9, %xmm13
    mulsd .LC01(%rip), %xmm13
    movapd %xmm10, %xmm14
    mulsd .LC06(%rip), %xmm14
    movapd %xmm11, %xmm15
    mulsd .LC03(%rip), %xmm15
    movapd %xmm13, %xmm5
    addsd %xmm14, %xmm5
    addsd %xmm15, %xmm5
    movsd .LC1(%rip), %xmm6
    divsd %xmm5, %xmm6                 /* inv */
    mulsd %xmm6, %xmm13
    mulsd %xmm6, %xmm14
    mulsd %xmm6, %xmm15

    /* X1 = 2/6 s0 - 7/6 s1 + 11/6 s2 */
    movapd %xmm0, %xmm7
    mulsd .LC13(%rip), %xmm7
    movapd %xmm1, %xmm8
    mulsd .LCM76(%rip), %xmm8
    addsd %xmm8, %xmm7
    movapd %xmm2, %xmm8
    mulsd .LC116(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm13, %xmm7                /* T1 */
    /* X2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
    movapd %xmm1, %xmm8
    mulsd .LCM16(%rip), %xmm8
    movapd %xmm2, %xmm5
    mulsd .LC56(%rip), %xmm5
    addsd %xmm5, %xmm8
    movapd %xmm3, %xmm5
    mulsd .LC13(%rip), %xmm5
    addsd %xmm5, %xmm8
    mulsd %xmm14, %xmm8                /* T2 */
    addsd %xmm8, %xmm7
    /* X3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
    movapd %xmm2, %xmm8
    mulsd .LC13(%rip), %xmm8
    movapd %xmm3, %xmm5
    mulsd .LC56(%rip), %xmm5
    addsd %xmm5, %xmm8
    movapd %xmm4, %xmm5
    mulsd .LCM16(%rip), %xmm5
    addsd %xmm5, %xmm8
    mulsd %xmm15, %xmm8                /* T3 */
    addsd %xmm8, %xmm7
    /* up = f*up + (1-f)*s2 */
    movsd FLAT_O(%rsp), %xmm5
    mulsd %xmm5, %xmm7
    movsd .LC1(%rip), %xmm6
    subsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, UPT_O(%rsp)

    /* ---- um: a = (0.3 b1, 0.6 b2, 0.1 b3) ---- */
    movapd %xmm9, %xmm13
    mulsd .LC03(%rip), %xmm13
    movapd %xmm10, %xmm14
    mulsd .LC06(%rip), %xmm14
    movapd %xmm11, %xmm15
    mulsd .LC01(%rip), %xmm15
    movapd %xmm13, %xmm5
    addsd %xmm14, %xmm5
    addsd %xmm15, %xmm5
    movsd .LC1(%rip), %xmm6
    divsd %xmm5, %xmm6
    mulsd %xmm6, %xmm13
    mulsd %xmm6, %xmm14
    mulsd %xmm6, %xmm15
    /* X1' = -1/6 s0 + 5/6 s1 + 2/6 s2 */
    movapd %xmm0, %xmm7
    mulsd .LCM16(%rip), %xmm7
    movapd %xmm1, %xmm8
    mulsd .LC56(%rip), %xmm8
    addsd %xmm8, %xmm7
    movapd %xmm2, %xmm8
    mulsd .LC13(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm13, %xmm7
    /* X2' = 2/6 s1 + 5/6 s2 - 1/6 s3 */
    movapd %xmm1, %xmm8
    mulsd .LC13(%rip), %xmm8
    movapd %xmm2, %xmm5
    mulsd .LC56(%rip), %xmm5
    addsd %xmm5, %xmm8
    movapd %xmm3, %xmm5
    mulsd .LCM16(%rip), %xmm5
    addsd %xmm5, %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm8, %xmm7
    /* X3' = 11/6 s2 - 7/6 s3 + 2/6 s4 */
    movapd %xmm2, %xmm8
    mulsd .LC116(%rip), %xmm8
    movapd %xmm3, %xmm5
    mulsd .LCM76(%rip), %xmm5
    addsd %xmm5, %xmm8
    movapd %xmm4, %xmm5
    mulsd .LC13(%rip), %xmm5
    addsd %xmm5, %xmm8
    mulsd %xmm15, %xmm8
    addsd %xmm8, %xmm7
    /* um = f*um + (1-f)*s2 */
    movsd FLAT_O(%rsp), %xmm5
    mulsd %xmm5, %xmm7
    movsd .LC1(%rip), %xmm6
    subsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm7                 /* um in xmm7 */

    /* monotonicity: if ((up-s2)*(s2-um) <= 0) up = um = s2 */
    movsd UPT_O(%rsp), %xmm8           /* up */
    movapd %xmm8, %xmm5
    subsd %xmm2, %xmm5
    movapd %xmm2, %xmm6
    subsd %xmm7, %xmm6
    mulsd %xmm6, %xmm5                 /* prod */
    xorpd %xmm6, %xmm6
    comisd %xmm5, %xmm6                /* 0 vs prod */
    jb .Lstore
    movapd %xmm2, %xmm8
    movapd %xmm2, %xmm7
.Lstore:
    movsd %xmm8, QP_O(%rsp,%r10)
    movsd %xmm7, QM_O(%rsp,%r10)
    addq $8, %r10
    cmpq $56, %r10
    jb .Lrec

    /* density / pressure floors on qp and qm */
    movsd SDENS_O(%rsp), %xmm0
    movsd QP_O+0(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lk1
    movsd %xmm0, QP_O+0(%rsp)
.Lk1:
    movsd QM_O+0(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lk2
    movsd %xmm0, QM_O+0(%rsp)
.Lk2:
    movsd SPRES_O(%rsp), %xmm0
    movsd QP_O+32(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lk3
    movsd %xmm0, QP_O+32(%rsp)
.Lk3:
    movsd QM_O+32(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lk4
    movsd %xmm0, QM_O+32(%rsp)
.Lk4:

    /* c == -1: no face flux */
    cmpq $0, %rbx
    jl .Lcopy_prev

    /* ================= riemann + flux ================= */
    /* r15 = flux + 40*c */
    movq FLUXP_O(%rsp), %r15
    leaq (%rbx,%rbx,4), %rax
    leaq (%r15,%rax,8), %r15

    /* rbp = hll flag = hybrid && (shock[c] || shock[c+1]) */
    xorl %ebp, %ebp
    cmpq $0, HYB_O(%rsp)
    je .Lnohll
    movq (%r14,%rbx,8), %rax
    orq 8(%r14,%rbx,8), %rax
    setne %bpl
.Lnohll:

    /* tiny check */
    movsd TINY_O(%rsp), %xmm0
    xorpd %xmm2, %xmm2
    movsd PV_O+0(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lt1
    comisd %xmm2, %xmm1
    ja .Ltinyzero
.Lt1:
    movsd QM_O+0(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lt2
    comisd %xmm2, %xmm1
    ja .Ltinyzero
.Lt2:
    movsd PV_O+32(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lt3
    comisd %xmm2, %xmm1
    ja .Ltinyzero
.Lt3:
    movsd QM_O+32(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lt4
    comisd %xmm2, %xmm1
    ja .Ltinyzero
.Lt4:

    /* cL, cR */
    movsd PV_O+40(%rsp), %xmm0
    mulsd PV_O+32(%rsp), %xmm0
    divsd PV_O+0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CL_O(%rsp)
    movsd QM_O+40(%rsp), %xmm0
    mulsd QM_O+32(%rsp), %xmm0
    divsd QM_O+0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CR_O(%rsp)

    /* SL, SR */
    movsd PV_O+8(%rsp), %xmm0
    subsd CL_O(%rsp), %xmm0
    movsd QM_O+8(%rsp), %xmm1
    subsd CR_O(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SL_O(%rsp)
    movsd PV_O+8(%rsp), %xmm0
    addsd CL_O(%rsp), %xmm0
    movsd QM_O+8(%rsp), %xmm1
    addsd CR_O(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SR_O(%rsp)

    /* U and F for both sides */
    STATEUF PV_O, UL_O, FL_O
    STATEUF QM_O, UR_O, FR_O

    testq %rbp, %rbp
    jz .Lhllc

    /* ---------------- HLL ---------------- */
    movsd SL_O(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0                /* SL > 0 */
    ja .Lcopy_FL
    movsd SR_O(%rsp), %xmm0
    comisd %xmm0, %xmm1                /* SR < 0 */
    ja .Lcopy_FR
    movsd SR_O(%rsp), %xmm8
    movsd SL_O(%rsp), %xmm9
    movapd %xmm8, %xmm10
    subsd %xmm9, %xmm10                /* SR - SL */
    movapd %xmm8, %xmm11
    mulsd %xmm9, %xmm11                /* SR*SL */
    xorl %r10d, %r10d
.Lhll_loop:
    movapd %xmm8, %xmm0
    mulsd FL_O(%rsp,%r10), %xmm0       /* SR*FL */
    movapd %xmm9, %xmm1
    mulsd FR_O(%rsp,%r10), %xmm1       /* SL*FR */
    subsd %xmm1, %xmm0
    movsd UR_O(%rsp,%r10), %xmm2
    subsd UL_O(%rsp,%r10), %xmm2       /* UR-UL */
    mulsd %xmm11, %xmm2                /* (SR*SL)*(UR-UL) */
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, (%r15,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lhll_loop
    jmp .Lvisc

    /* ---------------- HLLC ---------------- */
.Lhllc:
    movsd SL_O(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0                /* SL >= 0 */
    jae .Lcopy_FL

    movsd SR_O(%rsp), %xmm8
    movsd SL_O(%rsp), %xmm9
    movsd QM_O+8(%rsp), %xmm10         /* uR */
    movsd PV_O+8(%rsp), %xmm11         /* uL */
    movsd QM_O+0(%rsp), %xmm12         /* rR */
    movsd PV_O+0(%rsp), %xmm13         /* rL */
    movapd %xmm8, %xmm14
    subsd %xmm10, %xmm14               /* SR-uR */
    movapd %xmm9, %xmm15
    subsd %xmm11, %xmm15               /* SL-uL */
    /* numerator: rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR */
    movapd %xmm12, %xmm0
    mulsd %xmm10, %xmm0
    mulsd %xmm14, %xmm0
    movapd %xmm13, %xmm1
    mulsd %xmm11, %xmm1
    mulsd %xmm15, %xmm1
    subsd %xmm1, %xmm0
    addsd PV_O+32(%rsp), %xmm0
    subsd QM_O+32(%rsp), %xmm0
    /* denominator: rR*(SR-uR) - rL*(SL-uL) */
    movapd %xmm12, %xmm2
    mulsd %xmm14, %xmm2
    movapd %xmm13, %xmm3
    mulsd %xmm15, %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm0                 /* qs */
    movapd %xmm0, %xmm4
    movsd %xmm4, QS_O(%rsp)
    movsd %xmm15, NL_O(%rsp)
    movsd %xmm14, NR_O(%rsp)
    movapd %xmm9, %xmm5
    subsd %xmm4, %xmm5                 /* dL = SL - qs */
    movsd %xmm5, DL_O(%rsp)
    movapd %xmm8, %xmm5
    subsd %xmm4, %xmm5                 /* dR = SR - qs */
    movsd %xmm5, DR_O(%rsp)
    /* ps = rL*nL*(qs-uL) + pL */
    movsd PV_O+0(%rsp), %xmm5
    mulsd %xmm15, %xmm5
    movapd %xmm4, %xmm6
    subsd %xmm11, %xmm6
    mulsd %xmm6, %xmm5
    addsd PV_O+32(%rsp), %xmm5
    movsd %xmm5, PS_O(%rsp)

    /* branch on qs */
    movsd QS_O(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0                /* qs >= 0 */
    jae .Lhllc_L
    movsd SR_O(%rsp), %xmm0
    comisd %xmm1, %xmm0                /* SR >= 0 */
    jae .Lhllc_R
    jmp .Lcopy_FR

.Lhllc_L:
    movsd NL_O(%rsp), %xmm0
    movsd %xmm0, NN_O(%rsp)
    movsd DL_O(%rsp), %xmm0
    movsd %xmm0, DD_O(%rsp)
    movsd PV_O+32(%rsp), %xmm0
    movsd %xmm0, PP_O(%rsp)
    movsd PV_O+8(%rsp), %xmm0
    movsd %xmm0, UU_O(%rsp)
    movsd SL_O(%rsp), %xmm0
    movsd %xmm0, SS_O(%rsp)
    leaq UL_O(%rsp), %r11
    leaq FL_O(%rsp), %r9
    jmp .Lhllc_common

.Lhllc_R:
    movsd NR_O(%rsp), %xmm0
    movsd %xmm0, NN_O(%rsp)
    movsd DR_O(%rsp), %xmm0
    movsd %xmm0, DD_O(%rsp)
    movsd QM_O+32(%rsp), %xmm0
    movsd %xmm0, PP_O(%rsp)
    movsd QM_O+8(%rsp), %xmm0
    movsd %xmm0, UU_O(%rsp)
    movsd SR_O(%rsp), %xmm0
    movsd %xmm0, SS_O(%rsp)
    leaq UR_O(%rsp), %r11
    leaq FR_O(%rsp), %r9

.Lhllc_common:
    /* US[0] = U0*n/d */
    movsd 0(%r11), %xmm0
    mulsd NN_O(%rsp), %xmm0
    divsd DD_O(%rsp), %xmm0
    movsd %xmm0, US_O+0(%rsp)
    /* US[1] = US[0]*qs */
    mulsd QS_O(%rsp), %xmm0
    movsd %xmm0, US_O+8(%rsp)
    /* US[2] */
    movsd 16(%r11), %xmm0
    mulsd NN_O(%rsp), %xmm0
    divsd DD_O(%rsp), %xmm0
    movsd %xmm0, US_O+16(%rsp)
    /* US[3] */
    movsd 24(%r11), %xmm0
    mulsd NN_O(%rsp), %xmm0
    divsd DD_O(%rsp), %xmm0
    movsd %xmm0, US_O+24(%rsp)
    /* US[4] = U4*n/d + (ps*qs - p*u)/d */
    movsd 32(%r11), %xmm0
    mulsd NN_O(%rsp), %xmm0
    divsd DD_O(%rsp), %xmm0
    movsd PS_O(%rsp), %xmm1
    mulsd QS_O(%rsp), %xmm1
    movsd PP_O(%rsp), %xmm2
    mulsd UU_O(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd DD_O(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, US_O+32(%rsp)
    /* F[v] = FF[v] + S*(US[v] - U[v]) */
    movsd SS_O(%rsp), %xmm8
    xorl %r10d, %r10d
.Lhllc_fin:
    movsd US_O(%rsp,%r10), %xmm0
    subsd (%r11,%r10), %xmm0
    mulsd %xmm8, %xmm0
    addsd (%r9,%r10), %xmm0
    movsd %xmm0, (%r15,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lhllc_fin
    jmp .Lvisc

    /* ---------------- copy helpers ---------------- */
.Lcopy_FL:
    leaq FL_O(%rsp), %r11
    jmp .Lcopy_arr
.Lcopy_FR:
    leaq FR_O(%rsp), %r11
.Lcopy_arr:
    xorl %r10d, %r10d
.Lcpa:
    movq (%r11,%r10), %rax
    movq %rax, (%r15,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lcpa
    jmp .Lvisc

.Ltinyzero:
    xorl %eax, %eax
    movq %rax, 0(%r15)
    movq %rax, 8(%r15)
    movq %rax, 16(%r15)
    movq %rax, 24(%r15)
    movq %rax, 32(%r15)
    /* falls through to .Lvisc */

/* ================= viscosity ================= */
.Lvisc:
    leaq 4(%rbx), %rax
    imulq $56, %rax, %rax
    leaq (%r13,%rax), %r11             /* cell b = c */
    leaq -56(%r11), %r10               /* cell a = c-1 */

    /* d = -(b.vx - a.vx) ; avisc = cvisc * (d > 0 ? d : 0) */
    movsd 8(%r10), %xmm0
    subsd 8(%r11), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd CVISC_O(%rsp), %xmm0
    movapd %xmm0, %xmm15               /* avisc */

    /* ea -> xmm3 */
    movsd 0(%r10), %xmm3
    mulsd .LC05(%rip), %xmm3
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm1, %xmm3
    addsd 48(%r10), %xmm3
    /* eb -> xmm4 */
    movsd 0(%r11), %xmm4
    mulsd .LC05(%rip), %xmm4
    movsd 8(%r11), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm1, %xmm4
    addsd 48(%r11), %xmm4
    subsd %xmm4, %xmm3                 /* ea - eb */
    mulsd %xmm15, %xmm3
    addsd 32(%r15), %xmm3
    movsd %xmm3, 32(%r15)

    /* F[0] += avisc*(a.d - b.d) */
    movsd 0(%r10), %xmm0
    subsd 0(%r11), %xmm0
    mulsd %xmm15, %xmm0
    addsd 0(%r15), %xmm0
    movsd %xmm0, 0(%r15)

    /* F[1] += avisc*(a.d*a.vx - b.d*b.vx) */
    movsd 0(%r10), %xmm0
    mulsd 8(%r10), %xmm0
    movsd 0(%r11), %xmm1
    mulsd 8(%r11), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 8(%r15), %xmm0
    movsd %xmm0, 8(%r15)

    /* F[2] += avisc*(a.d*a.vy - b.d*b.vy) */
    movsd 0(%r10), %xmm0
    mulsd 16(%r10), %xmm0
    movsd 0(%r11), %xmm1
    mulsd 16(%r11), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 16(%r15), %xmm0
    movsd %xmm0, 16(%r15)

    /* F[3] += avisc*(a.d*a.vz - b.d*b.vz) */
    movsd 0(%r10), %xmm0
    mulsd 24(%r10), %xmm0
    movsd 0(%r11), %xmm1
    mulsd 24(%r11), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 24(%r15), %xmm0
    movsd %xmm0, 24(%r15)

    /* ---- prevp = qp ---- */
.Lcopy_prev:
    xorl %r10d, %r10d
.Lcp:
    movq QP_O(%rsp,%r10), %rax
    movq %rax, PV_O(%rsp,%r10)
    addq $8, %r10
    cmpq $56, %r10
    jb .Lcp
    incq %rbx
    jmp .Lmain

.Ldone:
    addq $FRAME, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

/* ================= constants ================= */
    .section .rodata
    .p2align 4
.LCABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC0:    .double 0.0
.LC1:    .double 1.0
.LC3:    .double 3.0
.LC4:    .double 4.0
.LC05:   .double 0.5
.LC025:  .double 0.25
.LC085:  .double 0.85
.LC075:  .double 0.75
.LC1e99: .double 1e-99
.LC1e36: .double 1e-36
.LC1312: .double 1.0833333333333333
.LC01:   .double 0.1
.LC03:   .double 0.3
.LC06:   .double 0.6
.LC13:   .double 0.33333333333333331
.LCM76:  .double -1.1666666666666667
.LC116:  .double 1.8333333333333333
.LCM16:  .double -0.16666666666666666
.LC56:   .double 0.83333333333333337

    .section .note.GNU-stack,"",@progbits
