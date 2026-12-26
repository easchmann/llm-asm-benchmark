/*
 * spark_weno -- WENO-Z reconstruction with flattening for a 7-variable
 * HD primitive state.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * System V AMD64: n->rdi, q->rsi, flat->rdx, smalldens->xmm0,
 *                 smallpres->xmm1, qm->rcx, qp->r8
 *
 * For every cell, all 7 variables are processed together in two
 * vector blocks (variables 0..3 and 4..6).
 */

    .text
    .globl  spark_weno
    .type   spark_weno, @function

/* ------------------------------------------------------------------ */
/*  WB off, thr, mode                                                 */
/*    off  : byte offset of first variable of the group within a cell */
/*    thr  : stack slot holding the floor (density or pressure)       */
/*    mode : 0 -> four lanes, plain loads/stores                      */
/*           1 -> three lanes, masked load of s4 / masked stores      */
/*                                                                    */
/* register usage inside WB:                                          */
/*   ymm0-4  : s0..s4            ymm6,ymm9,ymm10 : c1,c2,c3           */
/*   ymm13   : f (flattener)     ymm14            : 1-f                */
/*   ymm5,7,8,11,12,15 : scratch                                       */
/* ------------------------------------------------------------------ */
    .macro  WB off, thr, mode
        /* ---- load the five stencil points ------------------------- */
        vmovupd     \off(%rsi), %ymm0
        vmovupd     56+\off(%rsi), %ymm1
        vmovupd     112+\off(%rsi), %ymm2
        vmovupd     168+\off(%rsi), %ymm3
        .if \mode == 1
        vpxor       %ymm4, %ymm4, %ymm4
        vmovapd     L_MS3(%rip), %ymm8
        vmaskmovpd  224+\off(%rsi), %ymm8, %ymm4
        .else
        vmovupd     224+\off(%rsi), %ymm4
        .endif

        /* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 -------- */
        vaddpd      %ymm1, %ymm1, %ymm5          /* 2*s1            */
        vsubpd      %ymm5, %ymm0, %ymm5          /* s0-2s1          */
        vaddpd      %ymm2, %ymm5, %ymm5          /* s0-2s1+s2       */
        vmulpd      %ymm5, %ymm5, %ymm6
        vmulpd      L_F1312(%rip), %ymm6, %ymm6
        vaddpd      %ymm1, %ymm1, %ymm7
        vaddpd      %ymm7, %ymm7, %ymm7          /* 4*s1            */
        vaddpd      %ymm2, %ymm2, %ymm8          /* 2*s2            */
        vaddpd      %ymm2, %ymm8, %ymm8          /* 3*s2            */
        vsubpd      %ymm7, %ymm0, %ymm7          /* s0-4s1          */
        vaddpd      %ymm8, %ymm7, %ymm7          /* s0-4s1+3s2      */
        vmulpd      %ymm7, %ymm7, %ymm8
        vmulpd      L_F025(%rip), %ymm8, %ymm8
        vaddpd      %ymm8, %ymm6, %ymm6          /* b1              */

        /* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ------------- */
        vaddpd      %ymm2, %ymm2, %ymm5
        vsubpd      %ymm5, %ymm1, %ymm5
        vaddpd      %ymm3, %ymm5, %ymm5          /* s1-2s2+s3       */
        vmulpd      %ymm5, %ymm5, %ymm10
        vmulpd      L_F1312(%rip), %ymm10, %ymm10
        vsubpd      %ymm3, %ymm1, %ymm5          /* s1-s3           */
        vmulpd      %ymm5, %ymm5, %ymm5
        vmulpd      L_F025(%rip), %ymm5, %ymm5
        vaddpd      %ymm5, %ymm10, %ymm9         /* b2              */

        /* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 -------- */
        vaddpd      %ymm3, %ymm3, %ymm5
        vsubpd      %ymm5, %ymm2, %ymm5
        vaddpd      %ymm4, %ymm5, %ymm5          /* s2-2s3+s4       */
        vmulpd      %ymm5, %ymm5, %ymm10
        vmulpd      L_F1312(%rip), %ymm10, %ymm10
        vaddpd      %ymm2, %ymm2, %ymm7          /* 2*s2            */
        vaddpd      %ymm2, %ymm7, %ymm7          /* 3*s2            */
        vaddpd      %ymm3, %ymm3, %ymm8          /* 2*s3            */
        vaddpd      %ymm8, %ymm8, %ymm8          /* 4*s3            */
        vsubpd      %ymm8, %ymm7, %ymm7          /* 3s2-4s3         */
        vaddpd      %ymm4, %ymm7, %ymm7          /* 3s2-4s3+s4      */
        vmulpd      %ymm7, %ymm7, %ymm8
        vmulpd      L_F025(%rip), %ymm8, %ymm8
        vaddpd      %ymm8, %ymm10, %ymm10        /* b3              */

        /* ---- tau = |b1 - b3| -------------------------------------- */
        vsubpd      %ymm10, %ymm6, %ymm5
        vandpd      L_ABS(%rip), %ymm5, %ymm5    /* tau             */

        /* ---- ck = 1 + tau/(bk + 1e-36) ---------------------------- */
        vaddpd      L_EPS(%rip), %ymm6, %ymm12
        vdivpd      %ymm12, %ymm5, %ymm12
        vaddpd      L_ONE(%rip), %ymm12, %ymm6   /* c1              */
        vaddpd      L_EPS(%rip), %ymm9, %ymm12
        vdivpd      %ymm12, %ymm5, %ymm12
        vaddpd      L_ONE(%rip), %ymm12, %ymm9   /* c2              */
        vaddpd      L_EPS(%rip), %ymm10, %ymm12
        vdivpd      %ymm12, %ymm5, %ymm12
        vaddpd      L_ONE(%rip), %ymm12, %ymm10  /* c3              */

        /* ---- right-face weights (d1,d2,d3) = (0.1,0.6,0.3) -------- */
        vmulpd      L_P1(%rip), %ymm6, %ymm12    /* 0.1*c1          */
        vmulpd      L_P6(%rip), %ymm9, %ymm7     /* 0.6*c2          */
        vmulpd      L_P3(%rip), %ymm10, %ymm8    /* 0.3*c3          */
        vaddpd      %ymm7, %ymm12, %ymm11
        vaddpd      %ymm8, %ymm11, %ymm11        /* a1+a2+a3        */
        vdivpd      %ymm11, %ymm12, %ymm12       /* w1              */
        vdivpd      %ymm11, %ymm7, %ymm7         /* w2              */
        vdivpd      %ymm11, %ymm8, %ymm8         /* w3              */

        /* ---- r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6          */
        /*         + w3*(2s2+5s3-s4)/6                                */
        vmulpd      L_TWO(%rip), %ymm0, %ymm15
        vmulpd      L_M7(%rip), %ymm1, %ymm5
        vaddpd      %ymm5, %ymm15, %ymm15
        vmulpd      L_11(%rip), %ymm2, %ymm5
        vaddpd      %ymm5, %ymm15, %ymm15
        vdivpd      L_6(%rip), %ymm15, %ymm15
        vmulpd      %ymm12, %ymm15, %ymm15       /* w1*T1           */
        vmulpd      L_M1(%rip), %ymm1, %ymm12
        vmulpd      L_5(%rip), %ymm2, %ymm5
        vaddpd      %ymm5, %ymm12, %ymm12
        vmulpd      L_TWO(%rip), %ymm3, %ymm5
        vaddpd      %ymm5, %ymm12, %ymm12
        vdivpd      L_6(%rip), %ymm12, %ymm12
        vmulpd      %ymm7, %ymm12, %ymm12        /* w2*T2           */
        vaddpd      %ymm12, %ymm15, %ymm15
        vmulpd      L_TWO(%rip), %ymm2, %ymm12
        vmulpd      L_5(%rip), %ymm3, %ymm5
        vaddpd      %ymm5, %ymm12, %ymm12
        vmulpd      L_M1(%rip), %ymm4, %ymm5
        vaddpd      %ymm5, %ymm12, %ymm12
        vdivpd      L_6(%rip), %ymm12, %ymm12
        vmulpd      %ymm8, %ymm12, %ymm12        /* w3*T3           */
        vaddpd      %ymm12, %ymm15, %ymm15       /* r               */

        /* ---- left-face weights (d1,d2,d3) = (0.3,0.6,0.1) --------- */
        vmulpd      L_P3(%rip), %ymm6, %ymm5     /* 0.3*c1          */
        vmulpd      L_P6(%rip), %ymm9, %ymm7     /* 0.6*c2          */
        vmulpd      L_P1(%rip), %ymm10, %ymm8    /* 0.1*c3          */
        vaddpd      %ymm7, %ymm5, %ymm11
        vaddpd      %ymm8, %ymm11, %ymm11        /* a1+a2+a3        */
        vdivpd      %ymm11, %ymm5, %ymm5         /* w1'             */
        vdivpd      %ymm11, %ymm7, %ymm7         /* w2'             */
        vdivpd      %ymm11, %ymm8, %ymm8         /* w3'             */

        /* ---- l = w1'*(-s0+5s1+2s2)/6 + w2'*(2s1+5s2-s3)/6          */
        /*         + w3'*(11s2-7s3+2s4)/6                             */
        vmulpd      L_M1(%rip), %ymm0, %ymm12
        vmulpd      L_5(%rip), %ymm1, %ymm11
        vaddpd      %ymm11, %ymm12, %ymm12
        vmulpd      L_TWO(%rip), %ymm2, %ymm11
        vaddpd      %ymm11, %ymm12, %ymm12
        vdivpd      L_6(%rip), %ymm12, %ymm12
        vmulpd      %ymm5, %ymm12, %ymm12        /* w1'*T1'         */
        vmulpd      L_TWO(%rip), %ymm1, %ymm11
        vmulpd      L_5(%rip), %ymm2, %ymm5
        vaddpd      %ymm5, %ymm11, %ymm11
        vmulpd      L_M1(%rip), %ymm3, %ymm5
        vaddpd      %ymm5, %ymm11, %ymm11
        vdivpd      L_6(%rip), %ymm11, %ymm11
        vmulpd      %ymm7, %ymm11, %ymm11        /* w2'*T2'         */
        vaddpd      %ymm11, %ymm12, %ymm12
        vmulpd      L_11(%rip), %ymm2, %ymm11
        vmulpd      L_M7(%rip), %ymm3, %ymm5
        vaddpd      %ymm5, %ymm11, %ymm11
        vmulpd      L_TWO(%rip), %ymm4, %ymm5
        vaddpd      %ymm5, %ymm11, %ymm11
        vdivpd      L_6(%rip), %ymm11, %ymm11
        vmulpd      %ymm8, %ymm11, %ymm11        /* w3'*T3'         */
        vaddpd      %ymm11, %ymm12, %ymm11       /* l               */

        /* ---- flatten: r <- f*r + (1-f)*s2 ; l likewise ------------ */
        vmulpd      %ymm13, %ymm15, %ymm12       /* f*r             */
        vmulpd      %ymm14, %ymm2, %ymm15        /* (1-f)*s2        */
        vaddpd      %ymm15, %ymm12, %ymm15       /* r               */
        vmulpd      %ymm13, %ymm11, %ymm12       /* f*l             */
        vmulpd      %ymm14, %ymm2, %ymm11        /* (1-f)*s2        */
        vaddpd      %ymm11, %ymm12, %ymm11       /* l               */

        /* ---- if (r-s2)*(s2-l) <= 0 -> r = l = s2 ------------------ */
        vsubpd      %ymm2, %ymm15, %ymm12        /* r - s2          */
        vsubpd      %ymm11, %ymm2, %ymm5         /* s2 - l          */
        vmulpd      %ymm5, %ymm12, %ymm12
        vxorpd      %ymm5, %ymm5, %ymm5
        vcmppd      $2, %ymm5, %ymm12, %ymm12    /* mask = prod<=0  */
        vblendvpd   %ymm12, %ymm2, %ymm15, %ymm15
        vblendvpd   %ymm12, %ymm2, %ymm11, %ymm11

        /* ---- floor on variable 0 of this block -------------------- */
        vmovsd      \thr, %xmm8
        vbroadcastsd %xmm8, %ymm8
        vmaxpd      %ymm8, %ymm15, %ymm5
        vblendpd    $1, %ymm5, %ymm15, %ymm15
        vmaxpd      %ymm8, %ymm11, %ymm5
        vblendpd    $1, %ymm5, %ymm11, %ymm11

        /* ---- store ------------------------------------------------ */
        .if \mode == 1
        vmovapd     L_MS3(%rip), %ymm8
        vmaskmovpd  %ymm15, %ymm8, \off(%r8)
        vmaskmovpd  %ymm11, %ymm8, \off(%rcx)
        .else
        vmovupd     %ymm15, \off(%r8)
        vmovupd     %ymm11, \off(%rcx)
        .endif
    .endm

spark_weno:
    subq    $32, %rsp
    vmovsd  %xmm0, (%rsp)               /* smalldens  */
    vmovsd  %xmm1, 8(%rsp)              /* smallpres  */

.Lloop:
    /* f = flat[i],  1-f */
    vmovsd      (%rdx), %xmm13
    vbroadcastsd %xmm13, %ymm13
    vmovapd     L_ONE(%rip), %ymm14
    vsubpd      %ymm13, %ymm14, %ymm14

    WB 0, (%rsp), 0                   /* variables 0..3 : density floor */
    WB 32, 8(%rsp), 1                 /* variables 4..6 : pressure floor */

    addq    $56, %rsi
    addq    $56, %rcx
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop

    addq    $32, %rsp
    vzeroupper
    ret

    .size   spark_weno, .-spark_weno

/* ------------------------------------------------------------------ */
    .section .rodata
    .align 32
L_F1312:    .double 1.0833333333333333333   /* 13/12 */
            .double 1.0833333333333333333
            .double 1.0833333333333333333
            .double 1.0833333333333333333
    .align 32
L_F025:     .double 0.25
            .double 0.25
            .double 0.25
            .double 0.25
    .align 32
L_EPS:      .double 1.0e-36
            .double 1.0e-36
            .double 1.0e-36
            .double 1.0e-36
    .align 32
L_ONE:      .double 1.0
            .double 1.0
            .double 1.0
            .double 1.0
    .align 32
L_TWO:      .double 2.0
            .double 2.0
            .double 2.0
            .double 2.0
    .align 32
L_M1:       .double -1.0
            .double -1.0
            .double -1.0
            .double -1.0
    .align 32
L_5:        .double 5.0
            .double 5.0
            .double 5.0
            .double 5.0
    .align 32
L_6:        .double 6.0
            .double 6.0
            .double 6.0
            .double 6.0
    .align 32
L_11:       .double 11.0
            .double 11.0
            .double 11.0
            .double 11.0
    .align 32
L_M7:       .double -7.0
            .double -7.0
            .double -7.0
            .double -7.0
    .align 32
L_P1:       .double 0.1
            .double 0.1
            .double 0.1
            .double 0.1
    .align 32
L_P3:       .double 0.3
            .double 0.3
            .double 0.3
            .double 0.3
    .align 32
L_P6:       .double 0.6
            .double 0.6
            .double 0.6
            .double 0.6
    .align 32
L_ABS:      .quad 0x7fffffffffffffff        /* |x| mask */
            .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
    .align 32
L_MS3:      .quad -1                        /* mask: lanes 0,1,2 on, 3 off */
            .quad -1
            .quad -1
            .quad 0

    .section .note.GNU-stack,"",@progbits
