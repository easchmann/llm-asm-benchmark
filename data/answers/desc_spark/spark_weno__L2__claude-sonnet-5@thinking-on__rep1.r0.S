/* spark_weno: WENO-Z reconstruction for 7-variable primitive states.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp);
 *
 * SysV AMD64 calling convention:
 *   n        -> rdi
 *   q        -> rsi
 *   flat     -> rdx
 *   smalldens-> xmm0
 *   smallpres-> xmm1
 *   qm       -> rcx
 *   qp       -> r8
 */

        .section .rodata
        .balign 16
c_absmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .balign 8
c_one:    .double 1.0
c_three:  .double 3.0
c_four:   .double 4.0
c_eps:    .double 1e-36
c_01:     .double 0.1
c_03:     .double 0.3
c_06:     .double 0.6
c_1_3:    .double 0.3333333333333333
c_7_6:    .double 1.1666666666666667
c_11_6:   .double 1.8333333333333333
c_1_6:    .double 0.16666666666666666
c_5_6:    .double 0.8333333333333334
c_13_12:  .double 1.0833333333333333
c_1_4:    .double 0.25

        /* stack frame offsets (relative to %rsp after prologue) */
        .equ OFF_P1,   0
        .equ OFF_P2,   8
        .equ OFF_P3,   16
        .equ OFF_M1,   24
        .equ OFF_M2,   32
        .equ OFF_M3,   40
        .equ OFF_B1,   48
        .equ OFF_B2,   56
        .equ OFF_B3,   64
        .equ OFF_TAU,  72
        .equ OFF_QC,   80
        .equ OFF_AP1,  88
        .equ OFF_AP2,  96
        .equ OFF_AP3,  104
        .equ OFF_AM1,  112
        .equ OFF_AM2,  120
        .equ OFF_AM3,  128
        .equ OFF_UP,   136
        .equ OFF_UM,   144
        .equ OFF_SMALLDENS, 152
        .equ OFF_SMALLPRES, 160
        .equ FRAME_SIZE, 192

        .text
        .globl spark_weno
        .type spark_weno,@function
spark_weno:
        push    %r12
        push    %r13
        sub     $FRAME_SIZE, %rsp

        movsd   %xmm0, OFF_SMALLDENS(%rsp)
        movsd   %xmm1, OFF_SMALLPRES(%rsp)

        xor     %r9, %r9                 /* i = 0 */

Li_loop:
        cmp     %rdi, %r9
        jge     Li_end

        imul    $56, %r9, %r11           /* r11 = i*56 */
        lea     (%rsi,%r11,1), %rax      /* rax = base for q, cell (i-2) start */
        lea     (%rcx,%r11,1), %r12      /* r12 = base for qm cell i */
        lea     (%r8,%r11,1), %r13       /* r13 = base for qp cell i */

        movsd   (%rdx,%r9,8), %xmm14     /* f = flat[i] */
        movsd   c_one(%rip), %xmm15
        subsd   %xmm14, %xmm15           /* xmm15 = 1 - f */

        xor     %r10, %r10               /* v byte offset = 0 */

Lv_loop:
        cmp     $56, %r10
        jge     Lv_end

        movsd   (%rax,%r10,1), %xmm0      /* qm2 */
        movsd   56(%rax,%r10,1), %xmm1    /* qm1 */
        movsd   112(%rax,%r10,1), %xmm2   /* qc  */
        movsd   168(%rax,%r10,1), %xmm3   /* qp1 */
        movsd   224(%rax,%r10,1), %xmm4   /* qp2 */
        movsd   %xmm2, OFF_QC(%rsp)

        /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 qc */
        movsd   %xmm0, %xmm5
        mulsd   c_1_3(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   c_7_6(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   c_11_6(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, OFF_P1(%rsp)

        /* P2 = -1/6 qm1 + 5/6 qc + 1/3 qp1 */
        movsd   %xmm1, %xmm5
        mulsd   c_1_6(%rip), %xmm5
        movsd   %xmm2, %xmm6
        mulsd   c_5_6(%rip), %xmm6
        subsd   %xmm5, %xmm6
        movsd   %xmm3, %xmm5
        mulsd   c_1_3(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, OFF_P2(%rsp)

        /* P3 = 1/3 qc + 5/6 qp1 - 1/6 qp2 */
        movsd   %xmm2, %xmm5
        mulsd   c_1_3(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   c_5_6(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm4, %xmm6
        mulsd   c_1_6(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm5, OFF_P3(%rsp)

        /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 qc */
        movsd   %xmm0, %xmm5
        mulsd   c_1_6(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   c_5_6(%rip), %xmm6
        subsd   %xmm5, %xmm6
        movsd   %xmm2, %xmm5
        mulsd   c_1_3(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, OFF_M1(%rsp)

        /* M2 = 1/3 qm1 + 5/6 qc - 1/6 qp1 */
        movsd   %xmm1, %xmm5
        mulsd   c_1_3(%rip), %xmm5
        movsd   %xmm2, %xmm6
        mulsd   c_5_6(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm3, %xmm6
        mulsd   c_1_6(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm5, OFF_M2(%rsp)

        /* M3 = 11/6 qc - 7/6 qp1 + 1/3 qp2 */
        movsd   %xmm2, %xmm5
        mulsd   c_11_6(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   c_7_6(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm4, %xmm6
        mulsd   c_1_3(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, OFF_M3(%rsp)

        /* beta1 = 13/12*(qm2-2qm1+qc)^2 + 1/4*(qm2-4qm1+3qc)^2 */
        movsd   %xmm1, %xmm5
        addsd   %xmm1, %xmm5              /* 2*qm1 */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6              /* qm2-2qm1 */
        addsd   %xmm2, %xmm6              /* +qc = a */
        mulsd   %xmm6, %xmm6
        mulsd   c_13_12(%rip), %xmm6

        movsd   %xmm1, %xmm5
        mulsd   c_four(%rip), %xmm5       /* 4*qm1 */
        movsd   %xmm2, %xmm7
        mulsd   c_three(%rip), %xmm7      /* 3*qc */
        movsd   %xmm0, %xmm8
        subsd   %xmm5, %xmm8              /* qm2-4qm1 */
        addsd   %xmm7, %xmm8              /* +3qc = b */
        mulsd   %xmm8, %xmm8
        mulsd   c_1_4(%rip), %xmm8

        addsd   %xmm8, %xmm6
        movsd   %xmm6, OFF_B1(%rsp)

        /* beta2 = 13/12*(qm1-2qc+qp1)^2 + 1/4*(qm1-qp1)^2 */
        movsd   %xmm2, %xmm5
        addsd   %xmm2, %xmm5              /* 2*qc */
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6              /* qm1-2qc */
        addsd   %xmm3, %xmm6              /* +qp1 = a */
        mulsd   %xmm6, %xmm6
        mulsd   c_13_12(%rip), %xmm6

        movsd   %xmm1, %xmm7
        subsd   %xmm3, %xmm7              /* qm1-qp1 = b */
        mulsd   %xmm7, %xmm7
        mulsd   c_1_4(%rip), %xmm7

        addsd   %xmm7, %xmm6
        movsd   %xmm6, OFF_B2(%rsp)

        /* beta3 = 13/12*(qc-2qp1+qp2)^2 + 1/4*(3qc-4qp1+qp2)^2 */
        movsd   %xmm3, %xmm5
        addsd   %xmm3, %xmm5              /* 2*qp1 */
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6              /* qc-2qp1 */
        addsd   %xmm4, %xmm6              /* +qp2 = a */
        mulsd   %xmm6, %xmm6
        mulsd   c_13_12(%rip), %xmm6

        movsd   %xmm2, %xmm7
        mulsd   c_three(%rip), %xmm7      /* 3*qc */
        movsd   %xmm3, %xmm8
        mulsd   c_four(%rip), %xmm8       /* 4*qp1 */
        subsd   %xmm8, %xmm7              /* 3qc-4qp1 */
        addsd   %xmm4, %xmm7              /* +qp2 = b */
        mulsd   %xmm7, %xmm7
        mulsd   c_1_4(%rip), %xmm7

        addsd   %xmm7, %xmm6
        movsd   %xmm6, OFF_B3(%rsp)

        /* tau5 = |beta1 - beta3| */
        movsd   OFF_B1(%rsp), %xmm5
        movsd   OFF_B3(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        andpd   c_absmask(%rip), %xmm5
        movsd   %xmm5, OFF_TAU(%rsp)

        /* k = 1 : beta1, gammaP=0.1, gammaM=0.3 */
        movsd   OFF_B1(%rsp), %xmm0
        addsd   c_eps(%rip), %xmm0
        movsd   c_one(%rip), %xmm1
        divsd   %xmm0, %xmm1              /* 1/(beta1+eps) */
        movsd   OFF_TAU(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   c_one(%rip), %xmm2        /* 1 + tau5/(beta1+eps) */
        movsd   %xmm2, %xmm3
        mulsd   c_01(%rip), %xmm3
        movsd   %xmm3, OFF_AP1(%rsp)
        movsd   %xmm2, %xmm3
        mulsd   c_03(%rip), %xmm3
        movsd   %xmm3, OFF_AM1(%rsp)

        /* k = 2 : beta2, gammaP=gammaM=0.6 */
        movsd   OFF_B2(%rsp), %xmm0
        addsd   c_eps(%rip), %xmm0
        movsd   c_one(%rip), %xmm1
        divsd   %xmm0, %xmm1
        movsd   OFF_TAU(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   c_one(%rip), %xmm2
        movsd   %xmm2, %xmm3
        mulsd   c_06(%rip), %xmm3
        movsd   %xmm3, OFF_AP2(%rsp)
        movsd   %xmm3, OFF_AM2(%rsp)

        /* k = 3 : beta3, gammaP=0.3, gammaM=0.1 */
        movsd   OFF_B3(%rsp), %xmm0
        addsd   c_eps(%rip), %xmm0
        movsd   c_one(%rip), %xmm1
        divsd   %xmm0, %xmm1
        movsd   OFF_TAU(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   c_one(%rip), %xmm2
        movsd   %xmm2, %xmm3
        mulsd   c_03(%rip), %xmm3
        movsd   %xmm3, OFF_AP3(%rsp)
        movsd   %xmm2, %xmm3
        mulsd   c_01(%rip), %xmm3
        movsd   %xmm3, OFF_AM3(%rsp)

        /* sums */
        movsd   OFF_AP1(%rsp), %xmm0
        addsd   OFF_AP2(%rsp), %xmm0
        addsd   OFF_AP3(%rsp), %xmm0      /* sumP */

        movsd   OFF_AM1(%rsp), %xmm1
        addsd   OFF_AM2(%rsp), %xmm1
        addsd   OFF_AM3(%rsp), %xmm1      /* sumM */

        /* weighted P sum / sumP */
        movsd   OFF_AP1(%rsp), %xmm2
        mulsd   OFF_P1(%rsp), %xmm2
        movsd   OFF_AP2(%rsp), %xmm3
        mulsd   OFF_P2(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   OFF_AP3(%rsp), %xmm3
        mulsd   OFF_P3(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        divsd   %xmm0, %xmm2              /* up_recon */

        /* weighted M sum / sumM */
        movsd   OFF_AM1(%rsp), %xmm3
        mulsd   OFF_M1(%rsp), %xmm3
        movsd   OFF_AM2(%rsp), %xmm4
        mulsd   OFF_M2(%rsp), %xmm4
        addsd   %xmm4, %xmm3
        movsd   OFF_AM3(%rsp), %xmm4
        mulsd   OFF_M3(%rsp), %xmm4
        addsd   %xmm4, %xmm3
        divsd   %xmm1, %xmm3              /* um_recon */

        /* up = f*up_recon + (1-f)*qc */
        movsd   %xmm14, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm15, %xmm6
        mulsd   OFF_QC(%rsp), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, OFF_UP(%rsp)

        /* um = f*um_recon + (1-f)*qc */
        movsd   %xmm14, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm15, %xmm6
        mulsd   OFF_QC(%rsp), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, OFF_UM(%rsp)

        /* monotonicity check: (up-qc)*(qc-um) <= 0 -> reset both to qc */
        movsd   OFF_UP(%rsp), %xmm0
        subsd   OFF_QC(%rsp), %xmm0
        movsd   OFF_QC(%rsp), %xmm1
        subsd   OFF_UM(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        xorpd   %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        ja      Lskip_reset
        movsd   OFF_QC(%rsp), %xmm0
        movsd   %xmm0, OFF_UP(%rsp)
        movsd   %xmm0, OFF_UM(%rsp)
Lskip_reset:

        /* clamp density */
        cmp     $0, %r10
        jne     Lnot_rho
        movsd   OFF_SMALLDENS(%rsp), %xmm1
        movsd   OFF_UP(%rsp), %xmm0
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, OFF_UP(%rsp)
        movsd   OFF_UM(%rsp), %xmm0
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, OFF_UM(%rsp)
Lnot_rho:
        /* clamp pressure */
        cmp     $32, %r10
        jne     Lnot_pres
        movsd   OFF_SMALLPRES(%rsp), %xmm1
        movsd   OFF_UP(%rsp), %xmm0
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, OFF_UP(%rsp)
        movsd   OFF_UM(%rsp), %xmm0
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, OFF_UM(%rsp)
Lnot_pres:

        movsd   OFF_UP(%rsp), %xmm0
        movsd   %xmm0, (%r13,%r10,1)      /* qp[i*7+v] */
        movsd   OFF_UM(%rsp), %xmm0
        movsd   %xmm0, (%r12,%r10,1)      /* qm[i*7+v] */

        add     $8, %r10
        jmp     Lv_loop
Lv_end:

        inc     %r9
        jmp     Li_loop
Li_end:

        add     $FRAME_SIZE, %rsp
        pop     %r13
        pop     %r12
        ret
        .size spark_weno,.-spark_weno
