/*
 * spark_faceflux - x86-64 SysV, GNU as, AT&T syntax.
 * Scalar SSE2 only. No calls to other functions (no call instructions).
 */

        .section .rodata
        .p2align 4
ABSM:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
C0:     .double 0.0
C1:     .double 1.0
C2:     .double 2.0
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C11:    .double 11.0
C12:    .double 12.0
C13:    .double 13.0
Cm1:    .double -1.0
Cm7:    .double -7.0
C025:   .double 0.25
C05:    .double 0.5
C075:   .double 0.75
C085:   .double 0.85
C01:    .double 0.1
C03:    .double 0.3
C06:    .double 0.6
C1E36:  .double 1e-36
C1E99:  .double 1e-99

/* ---- frame layout (byte offsets from rsp) ---- */
        .equ K1312, 0
        .equ K2_6, 8
        .equ K5_6, 16
        .equ K11_6, 24
        .equ KN1_6, 32
        .equ KN7_6, 40
        .equ KF, 48
        .equ S0, 56
        .equ S1, 64
        .equ S2, 72
        .equ S3, 80
        .equ S4, 88
        .equ B1, 96
        .equ B2, 104
        .equ B3, 112
        .equ TAU, 120
        .equ A1, 128
        .equ A2, 136
        .equ A3, 144
        .equ INV, 152
        .equ UPV, 160
        .equ UMV, 168
        .equ FVAL, 176
        .equ SDEN, 184
        .equ SPRES, 192
        .equ TINY, 200
        .equ CVISC, 208
        .equ HYB, 216
        .equ FLUXP, 224
        .equ SHP, 232
        .equ QPARR, 240
        .equ QMARR, 296
        .equ PREVP, 352
        .equ OFFP, 408
        .equ CL, 416
        .equ CR, 424
        .equ SL, 432
        .equ SR, 440
        .equ QS, 448
        .equ NL, 456
        .equ DL, 464
        .equ NR, 472
        .equ DR, 480
        .equ PS, 488
        .equ ULA, 496
        .equ URA, 536
        .equ FLA, 576
        .equ FRA, 616
        .equ USA, 656
        .equ AV, 696
        .equ EA, 704
        .equ EB, 712
        .equ HLLF, 720
        .equ FSZ, 736

        .text
        .globl spark_faceflux
        .type spark_faceflux, @function

spark_faceflux:
        push %rbp
        push %r14
        push %r15
        sub $FSZ, %rsp

        mov %rdi, %r15                  /* n */
        mov %rdx, SHP(%rsp)             /* shock */
        mov %rcx, HYB(%rsp)             /* hybrid */
        mov %r8, FLUXP(%rsp)            /* flux */
        lea 168(%rsi), %rax             /* &Q(-1,0) = q + 7*3 */
        mov %rax, OFFP(%rsp)
        movsd %xmm0, TINY(%rsp)
        movsd %xmm1, SDEN(%rsp)
        movsd %xmm2, SPRES(%rsp)
        movsd %xmm3, CVISC(%rsp)

        /* runtime-computed constants (correctly rounded like the C folding) */
        movsd C13(%rip), %xmm0
        divsd C12(%rip), %xmm0
        movsd %xmm0, K1312(%rsp)
        movsd C2(%rip), %xmm0
        divsd C6(%rip), %xmm0
        movsd %xmm0, K2_6(%rsp)
        movsd C5(%rip), %xmm0
        divsd C6(%rip), %xmm0
        movsd %xmm0, K5_6(%rsp)
        movsd C11(%rip), %xmm0
        divsd C6(%rip), %xmm0
        movsd %xmm0, K11_6(%rsp)
        movsd Cm1(%rip), %xmm0
        divsd C6(%rip), %xmm0
        movsd %xmm0, KN1_6(%rsp)
        movsd Cm7(%rip), %xmm0
        divsd C6(%rip), %xmm0
        movsd %xmm0, KN7_6(%rsp)
        movsd C085(%rip), %xmm0
        subsd C075(%rip), %xmm0
        movsd %xmm0, KF(%rsp)

        mov $-1, %rbp                   /* c = -1 */

/* ================= main loop over faces/cells c = -1..n ================= */
cloop:
        mov OFFP(%rsp), %r11            /* r11 = &Q(c,0) */

/* ---------------- flattening(q, c) ---------------- */
        lea -56(%r11), %r9              /* ii = c-1 : &Q(ii,0) */
        lea 56(%r11), %r10              /* end = &Q(c+1,0) */
        movsd C1(%rip), %xmm8           /* m = 1.0 */
flat_loop:
        movsd 88(%r9), %xmm0            /* PRES(ii+1) */
        subsd -24(%r9), %xmm0           /* dp = PRES(ii+1)-PRES(ii-1) */
        andpd ABSM(%rip), %xmm0         /* ad = |dp| */
        movsd 144(%r9), %xmm1           /* PRES(ii+2) */
        subsd -80(%r9), %xmm1           /* dp2 = PRES(ii+2)-PRES(ii-2) */
        andpd ABSM(%rip), %xmm1         /* ad2 */
        maxsd C1E99(%rip), %xmm1        /* ad2 > 1e-99 ? ad2 : 1e-99 */
        movapd %xmm0, %xmm2
        divsd %xmm1, %xmm2              /* beta = ad / max */
        movsd 40(%r9), %xmm3            /* GAMC(ii) */
        mulsd 32(%r9), %xmm3            /* * PRES(ii) */
        divsd %xmm3, %xmm0              /* z = ad / (gamc*pres) */
        movsd C085(%rip), %xmm4
        subsd %xmm2, %xmm4              /* 0.85 - beta */
        divsd KF(%rsp), %xmm4           /* f */
        minsd C1(%rip), %xmm4           /* f < 1 ? f : 1 */
        maxsd C0(%rip), %xmm4           /* f > 0 ? f : 0 */
        movsd -48(%r9), %xmm5           /* VELX(ii-1) */
        ucomisd 64(%r9), %xmm5          /* VELX(ii-1) > VELX(ii+1) ? */
        jbe flat_else
        movsd C075(%rip), %xmm5
        subsd %xmm0, %xmm5              /* 0.75 - z */
        divsd C05(%rip), %xmm5          /* fz */
        minsd C1(%rip), %xmm5           /* fz < 1 ? fz : 1 */
        maxsd %xmm5, %xmm4              /* f > fz ? f : fz */
        jmp flat_join
flat_else:
        movsd C1(%rip), %xmm4           /* f = 1 */
flat_join:
        minsd %xmm4, %xmm8              /* m < f ? m : f */
        add $56, %r9
        cmp %r10, %r9
        jbe flat_loop
        movsd %xmm8, FVAL(%rsp)

/* ---------------- reconstruct(q, c, f) ---------------- */
        xor %r10, %r10                  /* r10 = 8*v */
recon_loop:
        movsd -112(%r11,%r10,1), %xmm0
        movsd %xmm0, S0(%rsp)
        movsd -56(%r11,%r10,1), %xmm0
        movsd %xmm0, S1(%rsp)
        movsd (%r11,%r10,1), %xmm0
        movsd %xmm0, S2(%rsp)
        movsd 56(%r11,%r10,1), %xmm0
        movsd %xmm0, S3(%rsp)
        movsd 112(%r11,%r10,1), %xmm0
        movsd %xmm0, S4(%rsp)

        /* b1 */
        movsd C2(%rip), %xmm1
        mulsd S1(%rsp), %xmm1           /* 2*s1 */
        movsd S0(%rsp), %xmm0
        subsd %xmm1, %xmm0              /* s0-2s1 */
        addsd S2(%rsp), %xmm0           /* t */
        mulsd %xmm0, %xmm0
        mulsd K1312(%rsp), %xmm0        /* 13/12*(t*t) */
        movsd C4(%rip), %xmm1
        mulsd S1(%rsp), %xmm1           /* 4*s1 */
        movsd S0(%rsp), %xmm2
        subsd %xmm1, %xmm2              /* s0-4s1 */
        movsd C3(%rip), %xmm1
        mulsd S2(%rsp), %xmm1           /* 3*s2 */
        addsd %xmm1, %xmm2              /* u */
        mulsd %xmm2, %xmm2
        mulsd C025(%rip), %xmm2         /* 0.25*(u*u) */
        addsd %xmm2, %xmm0
        movsd %xmm0, B1(%rsp)

        /* b2 */
        movsd C2(%rip), %xmm1
        mulsd S2(%rsp), %xmm1           /* 2*s2 */
        movsd S1(%rsp), %xmm0
        subsd %xmm1, %xmm0              /* s1-2s2 */
        addsd S3(%rsp), %xmm0           /* t */
        mulsd %xmm0, %xmm0
        mulsd K1312(%rsp), %xmm0
        movsd S1(%rsp), %xmm2
        subsd S3(%rsp), %xmm2           /* u = s1-s3 */
        mulsd %xmm2, %xmm2
        mulsd C025(%rip), %xmm2
        addsd %xmm2, %xmm0
        movsd %xmm0, B2(%rsp)

        /* b3 */
        movsd C2(%rip), %xmm1
        mulsd S3(%rsp), %xmm1           /* 2*s3 */
        movsd S2(%rsp), %xmm0
        subsd %xmm1, %xmm0              /* s2-2s3 */
        addsd S4(%rsp), %xmm0           /* t */
        mulsd %xmm0, %xmm0
        mulsd K1312(%rsp), %xmm0
        movsd C3(%rip), %xmm2
        mulsd S2(%rsp), %xmm2           /* 3*s2 */
        movsd C4(%rip), %xmm1
        mulsd S3(%rsp), %xmm1           /* 4*s3 */
        subsd %xmm1, %xmm2              /* 3s2-4s3 */
        addsd S4(%rsp), %xmm2           /* u */
        mulsd %xmm2, %xmm2
        mulsd C025(%rip), %xmm2
        addsd %xmm2, %xmm0
        movsd %xmm0, B3(%rsp)

        /* tau = |b1-b3| ; b_k = 1 + tau/(b_k+1e-36) */
        movsd B1(%rsp), %xmm0
        subsd B3(%rsp), %xmm0
        andpd ABSM(%rip), %xmm0
        movsd %xmm0, TAU(%rsp)

        movsd B1(%rsp), %xmm1
        addsd C1E36(%rip), %xmm1
        movsd TAU(%rsp), %xmm0
        divsd %xmm1, %xmm0
        addsd C1(%rip), %xmm0
        movsd %xmm0, B1(%rsp)

        movsd B2(%rsp), %xmm1
        addsd C1E36(%rip), %xmm1
        movsd TAU(%rsp), %xmm0
        divsd %xmm1, %xmm0
        addsd C1(%rip), %xmm0
        movsd %xmm0, B2(%rsp)

        movsd B3(%rsp), %xmm1
        addsd C1E36(%rip), %xmm1
        movsd TAU(%rsp), %xmm0
        divsd %xmm1, %xmm0
        addsd C1(%rip), %xmm0
        movsd %xmm0, B3(%rsp)

        /* up weights: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3 ; inv=1/((a1+a2)+a3) */
        movsd C01(%rip), %xmm0
        mulsd B1(%rsp), %xmm0
        movsd %xmm0, A1(%rsp)
        movsd C06(%rip), %xmm1
        mulsd B2(%rsp), %xmm1
        movsd %xmm1, A2(%rsp)
        movsd C03(%rip), %xmm2
        mulsd B3(%rsp), %xmm2
        movsd %xmm2, A3(%rsp)
        addsd %xmm1, %xmm0
        addsd %xmm2, %xmm0
        movsd C1(%rip), %xmm3
        divsd %xmm0, %xmm3
        movsd %xmm3, INV(%rsp)

        /* P1 = (2/6*s0 + -7/6*s1) + 11/6*s2 */
        movsd K2_6(%rsp), %xmm4
        mulsd S0(%rsp), %xmm4
        movsd KN7_6(%rsp), %xmm5
        mulsd S1(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd K11_6(%rsp), %xmm5
        mulsd S2(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd INV(%rsp), %xmm6
        mulsd A1(%rsp), %xmm6           /* inv*a1 */
        mulsd %xmm4, %xmm6              /* T1 */
        /* P2 = (-1/6*s1 + 5/6*s2) + 2/6*s3 */
        movsd KN1_6(%rsp), %xmm4
        mulsd S1(%rsp), %xmm4
        movsd K5_6(%rsp), %xmm5
        mulsd S2(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd K2_6(%rsp), %xmm5
        mulsd S3(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd INV(%rsp), %xmm5
        mulsd A2(%rsp), %xmm5           /* inv*a2 */
        mulsd %xmm4, %xmm5              /* T2 */
        addsd %xmm5, %xmm6
        /* P3 = (2/6*s2 + 5/6*s3) + -1/6*s4 */
        movsd K2_6(%rsp), %xmm4
        mulsd S2(%rsp), %xmm4
        movsd K5_6(%rsp), %xmm5
        mulsd S3(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd KN1_6(%rsp), %xmm5
        mulsd S4(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd INV(%rsp), %xmm5
        mulsd A3(%rsp), %xmm5           /* inv*a3 */
        mulsd %xmm4, %xmm5              /* T3 */
        addsd %xmm5, %xmm6
        /* up = f*up + (1-f)*s2 */
        movsd FVAL(%rsp), %xmm4
        mulsd %xmm4, %xmm6
        movsd C1(%rip), %xmm5
        subsd %xmm4, %xmm5
        mulsd S2(%rsp), %xmm5
        addsd %xmm5, %xmm6
        movsd %xmm6, UPV(%rsp)

        /* down weights: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 ; inv */
        movsd C03(%rip), %xmm0
        mulsd B1(%rsp), %xmm0
        movsd %xmm0, A1(%rsp)
        movsd C06(%rip), %xmm1
        mulsd B2(%rsp), %xmm1
        movsd %xmm1, A2(%rsp)
        movsd C01(%rip), %xmm2
        mulsd B3(%rsp), %xmm2
        movsd %xmm2, A3(%rsp)
        addsd %xmm1, %xmm0
        addsd %xmm2, %xmm0
        movsd C1(%rip), %xmm3
        divsd %xmm0, %xmm3
        movsd %xmm3, INV(%rsp)

        /* Q1 = (-1/6*s0 + 5/6*s1) + 2/6*s2 */
        movsd KN1_6(%rsp), %xmm4
        mulsd S0(%rsp), %xmm4
        movsd K5_6(%rsp), %xmm5
        mulsd S1(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd K2_6(%rsp), %xmm5
        mulsd S2(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd INV(%rsp), %xmm6
        mulsd A1(%rsp), %xmm6
        mulsd %xmm4, %xmm6              /* T1 */
        /* Q2 = (2/6*s1 + 5/6*s2) + -1/6*s3 */
        movsd K2_6(%rsp), %xmm4
        mulsd S1(%rsp), %xmm4
        movsd K5_6(%rsp), %xmm5
        mulsd S2(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd KN1_6(%rsp), %xmm5
        mulsd S3(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd INV(%rsp), %xmm5
        mulsd A2(%rsp), %xmm5
        mulsd %xmm4, %xmm5              /* T2 */
        addsd %xmm5, %xmm6
        /* Q3 = (11/6*s2 + -7/6*s3) + 2/6*s4 */
        movsd K11_6(%rsp), %xmm4
        mulsd S2(%rsp), %xmm4
        movsd KN7_6(%rsp), %xmm5
        mulsd S3(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd K2_6(%rsp), %xmm5
        mulsd S4(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movsd INV(%rsp), %xmm5
        mulsd A3(%rsp), %xmm5
        mulsd %xmm4, %xmm5              /* T3 */
        addsd %xmm5, %xmm6
        /* um = f*um + (1-f)*s2 */
        movsd FVAL(%rsp), %xmm4
        mulsd %xmm4, %xmm6
        movsd C1(%rip), %xmm5
        subsd %xmm4, %xmm5
        mulsd S2(%rsp), %xmm5
        addsd %xmm5, %xmm6
        movsd %xmm6, UMV(%rsp)

        /* if ((up-s2)*(s2-um) <= 0) up = um = s2 */
        movsd UPV(%rsp), %xmm0
        subsd S2(%rsp), %xmm0
        movsd S2(%rsp), %xmm1
        subsd UMV(%rsp), %xmm1
        mulsd %xmm1, %xmm0
        xorpd %xmm7, %xmm7
        ucomisd %xmm0, %xmm7            /* 0 >= prod (ordered) -> CF=0 */
        jb mono_skip
        movsd S2(%rsp), %xmm0
        movsd %xmm0, UPV(%rsp)
        movsd %xmm0, UMV(%rsp)
mono_skip:
        movsd UPV(%rsp), %xmm0
        movsd %xmm0, QPARR(%rsp,%r10,1)
        movsd UMV(%rsp), %xmm0
        movsd %xmm0, QMARR(%rsp,%r10,1)

        add $8, %r10
        cmp $56, %r10
        jb recon_loop

        /* floors */
        movsd SDEN(%rsp), %xmm0
        ucomisd QPARR+0(%rsp), %xmm0
        jbe fl1
        movsd %xmm0, QPARR+0(%rsp)
fl1:
        movsd SPRES(%rsp), %xmm0
        ucomisd QPARR+32(%rsp), %xmm0
        jbe fl2
        movsd %xmm0, QPARR+32(%rsp)
fl2:
        movsd SDEN(%rsp), %xmm0
        ucomisd QMARR+0(%rsp), %xmm0
        jbe fl3
        movsd %xmm0, QMARR+0(%rsp)
fl3:
        movsd SPRES(%rsp), %xmm0
        ucomisd QMARR+32(%rsp), %xmm0
        jbe fl4
        movsd %xmm0, QMARR+32(%rsp)
fl4:

        test %rbp, %rbp
        js skip_c                       /* c = -1 : no face */

/* ================= riemann + viscosity for face c ================= */
        mov %rbp, %rax
        imul $40, %rax, %rax
        add FLUXP(%rsp), %rax
        mov %rax, %r14                  /* r14 = &flux[5*c] */

        /* hll = hybrid && (shock[c] || shock[c+1]) */
        movq $0, HLLF(%rsp)
        cmpq $0, HYB(%rsp)
        je hll_set
        mov SHP(%rsp), %rdx
        cmpq $0, (%rdx,%rbp,8)
        jne hll_one
        cmpq $0, 8(%rdx,%rbp,8)
        je hll_set
hll_one:
        movq $1, HLLF(%rsp)
hll_set:

        /* tiny checks: (x < tiny && x > 0) for rL, rR, pL, pR */
        movsd TINY(%rsp), %xmm1
        movsd PREVP+0(%rsp), %xmm0
        ucomisd %xmm0, %xmm1            /* tiny > x ? */
        jbe chk_rR
        xorpd %xmm2, %xmm2
        ucomisd %xmm2, %xmm0            /* x > 0 ? */
        ja zero_F
chk_rR:
        movsd QMARR+0(%rsp), %xmm0
        ucomisd %xmm0, %xmm1
        jbe chk_pL
        xorpd %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        ja zero_F
chk_pL:
        movsd PREVP+32(%rsp), %xmm0
        ucomisd %xmm0, %xmm1
        jbe chk_pR
        xorpd %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        ja zero_F
chk_pR:
        movsd QMARR+32(%rsp), %xmm0
        ucomisd %xmm0, %xmm1
        jbe riem_go
        xorpd %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        ja zero_F
        jmp riem_go

zero_F:
        xorpd %xmm0, %xmm0
        movsd %xmm0, 0(%r14)
        movsd %xmm0, 8(%r14)
        movsd %xmm0, 16(%r14)
        movsd %xmm0, 24(%r14)
        movsd %xmm0, 32(%r14)
        jmp post_riemann

riem_go:
        /* cL, cR */
        movsd PREVP+40(%rsp), %xmm0
        mulsd PREVP+32(%rsp), %xmm0
        divsd PREVP+0(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, CL(%rsp)
        movsd QMARR+40(%rsp), %xmm0
        mulsd QMARR+32(%rsp), %xmm0
        divsd QMARR+0(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, CR(%rsp)

        /* SL = (uL-cL < uR-cR) ? uL-cL : uR-cR */
        movsd PREVP+8(%rsp), %xmm2
        subsd CL(%rsp), %xmm2
        movsd QMARR+8(%rsp), %xmm3
        subsd CR(%rsp), %xmm3
        movapd %xmm2, %xmm4
        minsd %xmm3, %xmm4
        movsd %xmm4, SL(%rsp)
        /* SR = (uL+cL > uR+cR) ? uL+cL : uR+cR */
        movsd PREVP+8(%rsp), %xmm2
        addsd CL(%rsp), %xmm2
        movsd QMARR+8(%rsp), %xmm3
        addsd CR(%rsp), %xmm3
        movapd %xmm2, %xmm4
        maxsd %xmm3, %xmm4
        movsd %xmm4, SR(%rsp)

        /* left conserved UL[] and flux FL[] */
        movsd PREVP+8(%rsp), %xmm0
        mulsd PREVP+8(%rsp), %xmm0
        movsd PREVP+16(%rsp), %xmm1
        mulsd PREVP+16(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd PREVP+24(%rsp), %xmm1
        mulsd PREVP+24(%rsp), %xmm1
        addsd %xmm1, %xmm0              /* u2L */
        movsd PREVP+0(%rsp), %xmm1
        mulsd C05(%rip), %xmm1          /* 0.5*rL */
        mulsd %xmm0, %xmm1
        addsd PREVP+48(%rsp), %xmm1     /* + eL */
        movsd %xmm1, ULA+32(%rsp)       /* UL[4] */
        movsd PREVP+0(%rsp), %xmm0
        movsd %xmm0, ULA+0(%rsp)        /* UL[0] = rL */
        movsd PREVP+0(%rsp), %xmm2
        mulsd PREVP+8(%rsp), %xmm2      /* rL*uL */
        movsd %xmm2, ULA+8(%rsp)
        movsd PREVP+0(%rsp), %xmm3
        mulsd PREVP+16(%rsp), %xmm3
        movsd %xmm3, ULA+16(%rsp)
        movsd PREVP+0(%rsp), %xmm3
        mulsd PREVP+24(%rsp), %xmm3
        movsd %xmm3, ULA+24(%rsp)
        movsd %xmm2, FLA+0(%rsp)        /* FL[0] = rL*uL */
        movapd %xmm2, %xmm3
        mulsd PREVP+8(%rsp), %xmm3
        addsd PREVP+32(%rsp), %xmm3
        movsd %xmm3, FLA+8(%rsp)        /* FL[1] */
        movapd %xmm2, %xmm3
        mulsd PREVP+16(%rsp), %xmm3
        movsd %xmm3, FLA+16(%rsp)       /* FL[2] */
        movapd %xmm2, %xmm3
        mulsd PREVP+24(%rsp), %xmm3
        movsd %xmm3, FLA+24(%rsp)       /* FL[3] */
        movsd ULA+32(%rsp), %xmm3
        addsd PREVP+32(%rsp), %xmm3
        mulsd PREVP+8(%rsp), %xmm3
        movsd %xmm3, FLA+32(%rsp)       /* FL[4] */

        /* right conserved UR[] and flux FR[] */
        movsd QMARR+8(%rsp), %xmm0
        mulsd QMARR+8(%rsp), %xmm0
        movsd QMARR+16(%rsp), %xmm1
        mulsd QMARR+16(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd QMARR+24(%rsp), %xmm1
        mulsd QMARR+24(%rsp), %xmm1
        addsd %xmm1, %xmm0              /* u2R */
        movsd QMARR+0(%rsp), %xmm1
        mulsd C05(%rip), %xmm1
        mulsd %xmm0, %xmm1
        addsd QMARR+48(%rsp), %xmm1
        movsd %xmm1, URA+32(%rsp)       /* UR[4] */
        movsd QMARR+0(%rsp), %xmm0
        movsd %xmm0, URA+0(%rsp)        /* UR[0] = rR */
        movsd QMARR+0(%rsp), %xmm2
        mulsd QMARR+8(%rsp), %xmm2      /* rR*uR */
        movsd %xmm2, URA+8(%rsp)
        movsd QMARR+0(%rsp), %xmm3
        mulsd QMARR+16(%rsp), %xmm3
        movsd %xmm3, URA+16(%rsp)
        movsd QMARR+0(%rsp), %xmm3
        mulsd QMARR+24(%rsp), %xmm3
        movsd %xmm3, URA+24(%rsp)
        movsd %xmm2, FRA+0(%rsp)
        movapd %xmm2, %xmm3
        mulsd QMARR+8(%rsp), %xmm3
        addsd QMARR+32(%rsp), %xmm3
        movsd %xmm3, FRA+8(%rsp)
        movapd %xmm2, %xmm3
        mulsd QMARR+16(%rsp), %xmm3
        movsd %xmm3, FRA+16(%rsp)
        movapd %xmm2, %xmm3
        mulsd QMARR+24(%rsp), %xmm3
        movsd %xmm3, FRA+24(%rsp)
        movsd URA+32(%rsp), %xmm3
        addsd QMARR+32(%rsp), %xmm3
        mulsd QMARR+8(%rsp), %xmm3
        movsd %xmm3, FRA+32(%rsp)

        /* ---- HLL (hybrid shock cells) ---- */
        cmpq $0, HLLF(%rsp)
        je hllc_path
        movsd SL(%rsp), %xmm0
        xorpd %xmm1, %xmm1
        ucomisd %xmm1, %xmm0            /* SL > 0 ? */
        ja copyFL
        movsd SR(%rsp), %xmm0
        ucomisd %xmm0, %xmm1            /* SR < 0 ? */
        ja copyFR
        xor %r10, %r10
hll_gen_loop:
        movsd SR(%rsp), %xmm0
        mulsd FLA(%rsp,%r10,1), %xmm0   /* SR*FL */
        movsd SL(%rsp), %xmm1
        mulsd FRA(%rsp,%r10,1), %xmm1   /* SL*FR */
        subsd %xmm1, %xmm0
        movsd SR(%rsp), %xmm2
        mulsd SL(%rsp), %xmm2           /* SR*SL */
        movsd URA(%rsp,%r10,1), %xmm3
        subsd ULA(%rsp,%r10,1), %xmm3   /* UR-UL */
        mulsd %xmm3, %xmm2
        addsd %xmm2, %xmm0
        movsd SR(%rsp), %xmm4
        subsd SL(%rsp), %xmm4           /* SR-SL */
        divsd %xmm4, %xmm0
        movsd %xmm0, (%r14,%r10,1)
        add $8, %r10
        cmp $40, %r10
        jb hll_gen_loop
        jmp post_riemann

        /* ---- HLLC ---- */
hllc_path:
        xorpd %xmm1, %xmm1
        movsd SL(%rsp), %xmm0
        ucomisd %xmm1, %xmm0            /* SL >= 0 ? */
        jae copyFL

        /* qs numerator: (rR*uR*(SR-uR) - rL*uL*(SL-uL)) + pL - pR */
        movsd QMARR+0(%rsp), %xmm0
        mulsd QMARR+8(%rsp), %xmm0      /* rR*uR */
        movsd SR(%rsp), %xmm1
        subsd QMARR+8(%rsp), %xmm1      /* SR-uR */
        mulsd %xmm1, %xmm0              /* X */
        movsd PREVP+0(%rsp), %xmm2
        mulsd PREVP+8(%rsp), %xmm2      /* rL*uL */
        movsd SL(%rsp), %xmm3
        subsd PREVP+8(%rsp), %xmm3      /* SL-uL */
        mulsd %xmm3, %xmm2              /* Y */
        subsd %xmm2, %xmm0              /* X-Y */
        addsd PREVP+32(%rsp), %xmm0     /* +pL */
        subsd QMARR+32(%rsp), %xmm0     /* -pR */
        /* denominator: rR*(SR-uR) - rL*(SL-uL) */
        movsd QMARR+0(%rsp), %xmm4
        mulsd %xmm1, %xmm4
        movsd PREVP+0(%rsp), %xmm5
        mulsd %xmm3, %xmm5
        subsd %xmm5, %xmm4
        divsd %xmm4, %xmm0
        movsd %xmm0, QS(%rsp)

        /* nL, dL, nR, dR */
        movsd SL(%rsp), %xmm0
        subsd PREVP+8(%rsp), %xmm0
        movsd %xmm0, NL(%rsp)
        movsd SL(%rsp), %xmm0
        subsd QS(%rsp), %xmm0
        movsd %xmm0, DL(%rsp)
        movsd SR(%rsp), %xmm0
        subsd QMARR+8(%rsp), %xmm0
        movsd %xmm0, NR(%rsp)
        movsd SR(%rsp), %xmm0
        subsd QS(%rsp), %xmm0
        movsd %xmm0, DR(%rsp)

        /* ps = rL*nL*(qs-uL) + pL */
        movsd QS(%rsp), %xmm0
        subsd PREVP+8(%rsp), %xmm0
        movsd PREVP+0(%rsp), %xmm1
        mulsd NL(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        addsd PREVP+32(%rsp), %xmm1
        movsd %xmm1, PS(%rsp)

        xorpd %xmm1, %xmm1
        movsd QS(%rsp), %xmm0
        ucomisd %xmm1, %xmm0            /* qs >= 0 ? */
        jb hllc_qs_neg

        /* qs >= 0 : left star state, S=SL, U=UL, FF=FL */
        movsd ULA+0(%rsp), %xmm0
        mulsd NL(%rsp), %xmm0
        divsd DL(%rsp), %xmm0
        movsd %xmm0, USA+0(%rsp)
        movsd USA+0(%rsp), %xmm0
        mulsd QS(%rsp), %xmm0
        movsd %xmm0, USA+8(%rsp)
        movsd ULA+16(%rsp), %xmm0
        mulsd NL(%rsp), %xmm0
        divsd DL(%rsp), %xmm0
        movsd %xmm0, USA+16(%rsp)
        movsd ULA+24(%rsp), %xmm0
        mulsd NL(%rsp), %xmm0
        divsd DL(%rsp), %xmm0
        movsd %xmm0, USA+24(%rsp)
        movsd ULA+32(%rsp), %xmm0
        mulsd NL(%rsp), %xmm0
        divsd DL(%rsp), %xmm0           /* (UL4*nL)/dL */
        movsd PS(%rsp), %xmm1
        mulsd QS(%rsp), %xmm1           /* ps*qs */
        movsd PREVP+32(%rsp), %xmm2
        mulsd PREVP+8(%rsp), %xmm2      /* pL*uL */
        subsd %xmm2, %xmm1
        divsd DL(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, USA+32(%rsp)
        xor %r10, %r10
hcL_loop:
        movsd USA(%rsp,%r10,1), %xmm0
        subsd ULA(%rsp,%r10,1), %xmm0   /* US - UL */
        mulsd SL(%rsp), %xmm0
        addsd FLA(%rsp,%r10,1), %xmm0   /* + FL */
        movsd %xmm0, (%r14,%r10,1)
        add $8, %r10
        cmp $40, %r10
        jb hcL_loop
        jmp post_riemann

hllc_qs_neg:
        /* qs < 0 (or NaN): if SR >= 0 use right star state, else F = FR */
        xorpd %xmm1, %xmm1
        movsd SR(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jb copyFR
        movsd URA+0(%rsp), %xmm0
        mulsd NR(%rsp), %xmm0
        divsd DR(%rsp), %xmm0
        movsd %xmm0, USA+0(%rsp)
        movsd USA+0(%rsp), %xmm0
        mulsd QS(%rsp), %xmm0
        movsd %xmm0, USA+8(%rsp)
        movsd URA+16(%rsp), %xmm0
        mulsd NR(%rsp), %xmm0
        divsd DR(%rsp), %xmm0
        movsd %xmm0, USA+16(%rsp)
        movsd URA+24(%rsp), %xmm0
        mulsd NR(%rsp), %xmm0
        divsd DR(%rsp), %xmm0
        movsd %xmm0, USA+24(%rsp)
        movsd URA+32(%rsp), %xmm0
        mulsd NR(%rsp), %xmm0
        divsd DR(%rsp), %xmm0           /* (UR4*nR)/dR */
        movsd PS(%rsp), %xmm1
        mulsd QS(%rsp), %xmm1           /* ps*qs */
        movsd QMARR+32(%rsp), %xmm2
        mulsd QMARR+8(%rsp), %xmm2      /* pR*uR */
        subsd %xmm2, %xmm1
        divsd DR(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, USA+32(%rsp)
        xor %r10, %r10
hcR_loop:
        movsd USA(%rsp,%r10,1), %xmm0
        subsd URA(%rsp,%r10,1), %xmm0   /* US - UR */
        mulsd SR(%rsp), %xmm0
        addsd FRA(%rsp,%r10,1), %xmm0   /* + FR */
        movsd %xmm0, (%r14,%r10,1)
        add $8, %r10
        cmp $40, %r10
        jb hcR_loop
        jmp post_riemann

copyFL:
        xor %r10, %r10
cpFL:
        movsd FLA(%rsp,%r10,1), %xmm0
        movsd %xmm0, (%r14,%r10,1)
        add $8, %r10
        cmp $40, %r10
        jb cpFL
        jmp post_riemann

copyFR:
        xor %r10, %r10
cpFR:
        movsd FRA(%rsp,%r10,1), %xmm0
        movsd %xmm0, (%r14,%r10,1)
        add $8, %r10
        cmp $40, %r10
        jb cpFR
        jmp post_riemann

/* ================= viscosity / flux correction ================= */
post_riemann:
        mov OFFP(%rsp), %r11            /* r11 = &Q(c,0) ; a = r11-56, b = r11 */
        /* avisc = cvisc * (d > 0 ? d : 0), d = a.vx - b.vx */
        movsd -48(%r11), %xmm0
        subsd 8(%r11), %xmm0
        xorpd %xmm1, %xmm1
        maxsd %xmm1, %xmm0
        mulsd CVISC(%rsp), %xmm0
        movsd %xmm0, AV(%rsp)

        /* ea = (a0*0.5)*((avx*avx+avy*avy)+avz*avz) + a6 */
        movsd -48(%r11), %xmm1
        mulsd -48(%r11), %xmm1
        movsd -40(%r11), %xmm2
        mulsd -40(%r11), %xmm2
        addsd %xmm2, %xmm1
        movsd -32(%r11), %xmm2
        mulsd -32(%r11), %xmm2
        addsd %xmm2, %xmm1
        movsd -56(%r11), %xmm2
        mulsd C05(%rip), %xmm2
        mulsd %xmm1, %xmm2
        addsd -8(%r11), %xmm2
        movsd %xmm2, EA(%rsp)

        /* eb = (b0*0.5)*((bvx*bvx+bvy*bvy)+bvz*bvz) + b6 */
        movsd 8(%r11), %xmm1
        mulsd 8(%r11), %xmm1
        movsd 16(%r11), %xmm2
        mulsd 16(%r11), %xmm2
        addsd %xmm2, %xmm1
        movsd 24(%r11), %xmm2
        mulsd 24(%r11), %xmm2
        addsd %xmm2, %xmm1
        movsd 0(%r11), %xmm2
        mulsd C05(%rip), %xmm2
        mulsd %xmm1, %xmm2
        addsd 48(%r11), %xmm2
        movsd %xmm2, EB(%rsp)

        movsd AV(%rsp), %xmm7
        /* F0 += avisc*(a0-b0) */
        movsd -56(%r11), %xmm0
        subsd 0(%r11), %xmm0
        mulsd %xmm7, %xmm0
        addsd 0(%r14), %xmm0
        movsd %xmm0, 0(%r14)
        /* F1 += avisc*(a0*avx - b0*bvx) */
        movsd -56(%r11), %xmm0
        mulsd -48(%r11), %xmm0
        movsd 0(%r11), %xmm1
        mulsd 8(%r11), %xmm1
        subsd %xmm1, %xmm0
        mulsd %xmm7, %xmm0
        addsd 8(%r14), %xmm0
        movsd %xmm0, 8(%r14)
        /* F2 += avisc*(a0*avy - b0*bvy) */
        movsd -56(%r11), %xmm0
        mulsd -40(%r11), %xmm0
        movsd 0(%r11), %xmm1
        mulsd 16(%r11), %xmm1
        subsd %xmm1, %xmm0
        mulsd %xmm7, %xmm0
        addsd 16(%r14), %xmm0
        movsd %xmm0, 16(%r14)
        /* F3 += avisc*(a0*avz - b0*bvz) */
        movsd -56(%r11), %xmm0
        mulsd -32(%r11), %xmm0
        movsd 0(%r11), %xmm1
        mulsd 24(%r11), %xmm1
        subsd %xmm1, %xmm0
        mulsd %xmm7, %xmm0
        addsd 24(%r14), %xmm0
        movsd %xmm0, 24(%r14)
        /* F4 += avisc*(ea - eb) */
        movsd EA(%rsp), %xmm0
        subsd EB(%rsp), %xmm0
        mulsd %xmm7, %xmm0
        addsd 32(%r14), %xmm0
        movsd %xmm0, 32(%r14)

/* ================= end of iteration ================= */
skip_c:
        xor %r10, %r10
cp_prev:
        movsd QPARR(%rsp,%r10,1), %xmm0
        movsd %xmm0, PREVP(%rsp,%r10,1)
        add $8, %r10
        cmp $56, %r10
        jb cp_prev

        addq $56, OFFP(%rsp)
        inc %rbp
        cmp %r15, %rbp
        jle cloop

done:
        add $FSZ, %rsp
        pop %r15
        pop %r14
        pop %rbp
        ret

        .size spark_faceflux, .-spark_faceflux
        .section .note.GNU-stack,"",@progbits
