# ----------------------------------------------------------------------------
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny,
#                    double *flux);
#
# HLLC Riemann solver with HLLE switch.
# SysV args: rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
#            xmm0 = tiny, r9 = flux
# ----------------------------------------------------------------------------
        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

        # stack slots (rbp-relative)
        .set    SL_OS,  -48
        .set    SR_OS,  -56
        .set    EL_OS,  -64
        .set    ER_OS,  -72
        .set    FL0_OS, -80
        .set    FL1_OS, -88
        .set    FL2_OS, -96
        .set    FL3_OS, -104
        .set    FL4_OS, -112
        .set    FR0_OS, -120
        .set    FR1_OS, -128
        .set    FR2_OS, -136
        .set    FR3_OS, -144
        .set    FR4_OS, -152
        .set    QS_OS,  -160
        .set    NL_OS,  -168
        .set    NR_OS,  -176
        .set    DL_OS,  -184
        .set    DR_OS,  -192
        .set    PS_OS,  -200
        .set    RL_OS,  -208
        .set    RR_OS,  -216
        .set    TAU_OS, -224

spark_riemann:
        push    %rbp
        mov     %rsp, %rbp
        sub     $232, %rsp

        movsd   %xmm0, TAU_OS(%rbp)     # tau = tiny

        add     $56, %rsi               # rsi -> qm block of cell f (biased)
        lea     1(%rdi), %r11           # r11 = n+1 faces

.Lface_loop:
        # ---------------- load left state (qp of cell f-1) ----------------
        movsd   0(%rdx), %xmm1          # rhoL
        movsd   8(%rdx), %xmm2          # uxL
        movsd   16(%rdx), %xmm3         # uyL
        movsd   24(%rdx), %xmm4         # uzL
        movsd   32(%rdx), %xmm5         # pL
        # ---------------- load right state (qm of cell f) -----------------
        movsd   0(%rsi), %xmm6          # rhoR
        movsd   8(%rsi), %xmm7          # uxR
        movsd   16(%rsi), %xmm8         # uyR
        movsd   24(%rsi), %xmm9         # uzR
        movsd   32(%rsi), %xmm10        # pR

        # ---------------- 0 < x < tau check ----------------
        xorpd   %xmm15, %xmm15
        movsd   TAU_OS(%rbp), %xmm0
        comisd  %xmm15, %xmm1           # rhoL > 0 ?
        jna     .Lchk_pL
        comisd  %xmm0, %xmm1            # rhoL < tau ?
        jb      .Lzero
.Lchk_pL:
        comisd  %xmm15, %xmm5           # pL > 0 ?
        jna     .Lchk_rhoR
        comisd  %xmm0, %xmm5
        jb      .Lzero
.Lchk_rhoR:
        comisd  %xmm15, %xmm6
        jna     .Lchk_pR
        comisd  %xmm0, %xmm6
        jb      .Lzero
.Lchk_pR:
        comisd  %xmm15, %xmm10
        jna     .Lgo
        comisd  %xmm0, %xmm10
        jb      .Lzero
.Lgo:
        # ---------------- sound speeds ----------------
        movsd   40(%rdx), %xmm11        # gammaL
        mulsd   %xmm5, %xmm11           # gL*pL
        divsd   %xmm1, %xmm11           # /rhoL
        sqrtsd  %xmm11, %xmm11          # cL
        movsd   40(%rsi), %xmm12        # gammaR
        mulsd   %xmm10, %xmm12
        divsd   %xmm6, %xmm12
        sqrtsd  %xmm12, %xmm12          # cR

        # ---------------- wave speeds ----------------
        movapd  %xmm2, %xmm13
        subsd   %xmm11, %xmm13          # uxL - cL
        movapd  %xmm7, %xmm14
        subsd   %xmm12, %xmm14          # uxR - cR
        minsd   %xmm14, %xmm13
        movsd   %xmm13, SL_OS(%rbp)     # S_L
        movapd  %xmm2, %xmm13
        addsd   %xmm11, %xmm13          # uxL + cL
        movapd  %xmm7, %xmm14
        addsd   %xmm12, %xmm14          # uxR + cR
        maxsd   %xmm14, %xmm13
        movsd   %xmm13, SR_OS(%rbp)     # S_R

        # ---------------- energies ----------------
        movapd  %xmm2, %xmm13
        mulsd   %xmm2, %xmm13
        movapd  %xmm3, %xmm14
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm4, %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm1, %xmm13
        mulsd   .Lhalf(%rip), %xmm13
        addsd   48(%rdx), %xmm13
        movsd   %xmm13, EL_OS(%rbp)     # E_L

        movapd  %xmm7, %xmm13
        mulsd   %xmm7, %xmm13
        movapd  %xmm8, %xmm14
        mulsd   %xmm8, %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm9, %xmm14
        mulsd   %xmm9, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm6, %xmm13
        mulsd   .Lhalf(%rip), %xmm13
        addsd   48(%rsi), %xmm13
        movsd   %xmm13, ER_OS(%rbp)     # E_R

        # ---------------- physical fluxes F_L, F_R ----------------
        movapd  %xmm1, %xmm13
        mulsd   %xmm2, %xmm13           # rhoL*uxL
        movsd   %xmm13, FL0_OS(%rbp)
        movapd  %xmm13, %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm5, %xmm14
        movsd   %xmm14, FL1_OS(%rbp)
        movapd  %xmm13, %xmm14
        mulsd   %xmm3, %xmm14
        movsd   %xmm14, FL2_OS(%rbp)
        movapd  %xmm13, %xmm14
        mulsd   %xmm4, %xmm14
        movsd   %xmm14, FL3_OS(%rbp)
        movsd   EL_OS(%rbp), %xmm14
        addsd   %xmm5, %xmm14
        mulsd   %xmm2, %xmm14
        movsd   %xmm14, FL4_OS(%rbp)

        movapd  %xmm6, %xmm13
        mulsd   %xmm7, %xmm13           # rhoR*uxR
        movsd   %xmm13, FR0_OS(%rbp)
        movapd  %xmm13, %xmm14
        mulsd   %xmm7, %xmm14
        addsd   %xmm10, %xmm14
        movsd   %xmm14, FR1_OS(%rbp)
        movapd  %xmm13, %xmm14
        mulsd   %xmm8, %xmm14
        movsd   %xmm14, FR2_OS(%rbp)
        movapd  %xmm13, %xmm14
        mulsd   %xmm9, %xmm14
        movsd   %xmm14, FR3_OS(%rbp)
        movsd   ER_OS(%rbp), %xmm14
        addsd   %xmm10, %xmm14
        mulsd   %xmm7, %xmm14
        movsd   %xmm14, FR4_OS(%rbp)

        # ---------------- pick solver ----------------
        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, 0(%rcx)             # shock flag of cell f-1
        jne     .Lhlle
        cmpq    $0, 8(%rcx)             # shock flag of cell f
        jne     .Lhlle

        # ================= HLLC =================
.Lhllc:
        movsd   SL_OS(%rbp), %xmm11
        subsd   %xmm2, %xmm11           # N_L = S_L - u_L
        movsd   %xmm11, NL_OS(%rbp)
        movsd   SR_OS(%rbp), %xmm12
        subsd   %xmm7, %xmm12           # N_R = S_R - u_R
        movsd   %xmm12, NR_OS(%rbp)

        movapd  %xmm6, %xmm13           # rhoR*uR*N_R
        mulsd   %xmm7, %xmm13
        mulsd   %xmm12, %xmm13
        movapd  %xmm1, %xmm14           # rhoL*uL*N_L
        mulsd   %xmm2, %xmm14
        mulsd   %xmm11, %xmm14
        subsd   %xmm14, %xmm13
        addsd   %xmm5, %xmm13
        subsd   %xmm10, %xmm13          # numerator

        movapd  %xmm6, %xmm15
        mulsd   %xmm12, %xmm15          # A_R = rhoR*N_R
        movapd  %xmm1, %xmm0
        mulsd   %xmm11, %xmm0           # A_L = rhoL*N_L
        movapd  %xmm15, %xmm14
        subsd   %xmm0, %xmm14           # denominator
        divsd   %xmm14, %xmm13          # q*
        movsd   %xmm13, QS_OS(%rbp)

        movsd   SL_OS(%rbp), %xmm14
        subsd   %xmm13, %xmm14
        movsd   %xmm14, DL_OS(%rbp)     # D_L
        movsd   SR_OS(%rbp), %xmm14
        subsd   %xmm13, %xmm14
        movsd   %xmm14, DR_OS(%rbp)     # D_R

        movsd   QS_OS(%rbp), %xmm14     # p* = A_L*(q*-uL) + pL
        subsd   %xmm2, %xmm14
        mulsd   %xmm0, %xmm14
        addsd   %xmm5, %xmm14
        movsd   %xmm14, PS_OS(%rbp)

        movsd   DL_OS(%rbp), %xmm14
        divsd   %xmm14, %xmm0
        movsd   %xmm0, RL_OS(%rbp)      # rho*_L = A_L/D_L

        movsd   DR_OS(%rbp), %xmm14
        divsd   %xmm14, %xmm15
        movsd   %xmm15, RR_OS(%rbp)     # rho*_R = A_R/D_R

        xorpd   %xmm15, %xmm15
        movsd   SL_OS(%rbp), %xmm11
        comisd  %xmm15, %xmm11          # S_L >= 0 ?
        jae     .LhcFl
        movsd   QS_OS(%rbp), %xmm11
        comisd  %xmm15, %xmm11          # q* >= 0 ?
        jae     .LhcLstar
        movsd   SR_OS(%rbp), %xmm11
        comisd  %xmm15, %xmm11          # S_R >= 0 ?
        jae     .LhcRstar
        jmp     .LhcFr

.LhcFl:                                 # F = F_L
        movsd   FL0_OS(%rbp), %xmm0
        movsd   %xmm0, 0(%r9)
        movsd   FL1_OS(%rbp), %xmm0
        movsd   %xmm0, 8(%r9)
        movsd   FL2_OS(%rbp), %xmm0
        movsd   %xmm0, 16(%r9)
        movsd   FL3_OS(%rbp), %xmm0
        movsd   %xmm0, 24(%r9)
        movsd   FL4_OS(%rbp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lnext

.LhcLstar:                              # F = F_L + S_L*(U*_L - U_L)
        movsd   RL_OS(%rbp), %xmm0
        subsd   %xmm1, %xmm0            # rho*_L - rhoL
        movsd   SL_OS(%rbp), %xmm12
        movapd  %xmm0, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FL0_OS(%rbp), %xmm13
        movsd   %xmm13, 0(%r9)

        movsd   RL_OS(%rbp), %xmm13
        mulsd   QS_OS(%rbp), %xmm13     # rho*_L*q*
        movapd  %xmm1, %xmm14
        mulsd   %xmm2, %xmm14           # rhoL*uxL
        subsd   %xmm14, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FL1_OS(%rbp), %xmm13
        movsd   %xmm13, 8(%r9)

        movapd  %xmm0, %xmm13
        mulsd   %xmm3, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FL2_OS(%rbp), %xmm13
        movsd   %xmm13, 16(%r9)

        movapd  %xmm0, %xmm13
        mulsd   %xmm4, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FL3_OS(%rbp), %xmm13
        movsd   %xmm13, 24(%r9)

        movsd   EL_OS(%rbp), %xmm13
        mulsd   NL_OS(%rbp), %xmm13
        movsd   PS_OS(%rbp), %xmm14
        mulsd   QS_OS(%rbp), %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm5, %xmm14           # pL (not rhoL*uL*pL!)
        mulsd   %xmm2, %xmm14           # pL*uL
        subsd   %xmm14, %xmm13
        divsd   DL_OS(%rbp), %xmm13     # U*_L[4]
        movsd   EL_OS(%rbp), %xmm14
        subsd   %xmm14, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FL4_OS(%rbp), %xmm13
        movsd   %xmm13, 32(%r9)
        jmp     .Lnext

.LhcRstar:                              # F = F_R + S_R*(U*_R - U_R)
        movsd   RR_OS(%rbp), %xmm0
        subsd   %xmm6, %xmm0            # rho*_R - rhoR
        movsd   SR_OS(%rbp), %xmm12
        movapd  %xmm0, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FR0_OS(%rbp), %xmm13
        movsd   %xmm13, 0(%r9)

        movsd   RR_OS(%rbp), %xmm13
        mulsd   QS_OS(%rbp), %xmm13
        movapd  %xmm6, %xmm14
        mulsd   %xmm7, %xmm14           # rhoR*uxR
        subsd   %xmm14, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FR1_OS(%rbp), %xmm13
        movsd   %xmm13, 8(%r9)

        movapd  %xmm0, %xmm13
        mulsd   %xmm8, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FR2_OS(%rbp), %xmm13
        movsd   %xmm13, 16(%r9)

        movapd  %xmm0, %xmm13
        mulsd   %xmm9, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FR3_OS(%rbp), %xmm13
        movsd   %xmm13, 24(%r9)

        movsd   ER_OS(%rbp), %xmm13
        mulsd   NR_OS(%rbp), %xmm13
        movsd   PS_OS(%rbp), %xmm14
        mulsd   QS_OS(%rbp), %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm10, %xmm14          # pR (not rhoR*uR*pR!)
        mulsd   %xmm7, %xmm14           # pR*uR
        subsd   %xmm14, %xmm13
        divsd   DR_OS(%rbp), %xmm13     # U*_R[4]
        movsd   ER_OS(%rbp), %xmm14
        subsd   %xmm14, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   FR4_OS(%rbp), %xmm13
        movsd   %xmm13, 32(%r9)
        jmp     .Lnext

.LhcFr:                                 # F = F_R
        movsd   FR0_OS(%rbp), %xmm0
        movsd   %xmm0, 0(%r9)
        movsd   FR1_OS(%rbp), %xmm0
        movsd   %xmm0, 8(%r9)
        movsd   FR2_OS(%rbp), %xmm0
        movsd   %xmm0, 16(%r9)
        movsd   FR3_OS(%rbp), %xmm0
        movsd   %xmm0, 24(%r9)
        movsd   FR4_OS(%rbp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lnext

        # ================= HLLE =================
.Lhlle:
        xorpd   %xmm15, %xmm15
        movsd   SL_OS(%rbp), %xmm11
        comisd  %xmm15, %xmm11          # S_L > 0 ?
        ja      .LhFl
        movsd   SR_OS(%rbp), %xmm11
        comisd  %xmm15, %xmm11          # S_R < 0 ?
        jb      .LhFr

        movsd   SR_OS(%rbp), %xmm12     # S_R
        movsd   SL_OS(%rbp), %xmm13     # S_L
        movapd  %xmm12, %xmm14
        subsd   %xmm13, %xmm14          # S_R - S_L

        # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R[0]-U_L[0])) / (S_R - S_L)
        movsd   FL0_OS(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        movsd   FR0_OS(%rbp), %xmm15
        mulsd   %xmm13, %xmm15
        subsd   %xmm15, %xmm0
        movapd  %xmm6, %xmm15
        subsd   %xmm1, %xmm15
        mulsd   %xmm12, %xmm15
        mulsd   %xmm13, %xmm15
        addsd   %xmm15, %xmm0
        divsd   %xmm14, %xmm0
        movsd   %xmm0, 0(%r9)

        movsd   FL1_OS(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        movsd   FR1_OS(%rbp), %xmm15
        mulsd   %xmm13, %xmm15
        subsd   %xmm15, %xmm0
        movapd  %xmm6, %xmm15
        mulsd   %xmm7, %xmm15
        movapd  %xmm1, %xmm11
        mulsd   %xmm2, %xmm11
        subsd   %xmm11, %xmm15
        mulsd   %xmm12, %xmm15
        mulsd   %xmm13, %xmm15
        addsd   %xmm15, %xmm0
        divsd   %xmm14, %xmm0
        movsd   %xmm0, 8(%r9)

        movsd   FL2_OS(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        movsd   FR2_OS(%rbp), %xmm15
        mulsd   %xmm13, %xmm15
        subsd   %xmm15, %xmm0
        movapd  %xmm6, %xmm15
        mulsd   %xmm8, %xmm15
        movapd  %xmm1, %xmm11
        mulsd   %xmm3, %xmm11
        subsd   %xmm11, %xmm15
        mulsd   %xmm12, %xmm15
        mulsd   %xmm13, %xmm15
        addsd   %xmm15, %xmm0
        divsd   %xmm14, %xmm0
        movsd   %xmm0, 16(%r9)

        movsd   FL3_OS(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        movsd   FR3_OS(%rbp), %xmm15
        mulsd   %xmm13, %xmm15
        subsd   %xmm15, %xmm0
        movapd  %xmm6, %xmm15
        mulsd   %xmm9, %xmm15
        movapd  %xmm1, %xmm11
        mulsd   %xmm4, %xmm11
        subsd   %xmm11, %xmm15
        mulsd   %xmm12, %xmm15
        mulsd   %xmm13, %xmm15
        addsd   %xmm15, %xmm0
        divsd   %xmm14, %xmm0
        movsd   %xmm0, 24(%r9)

        movsd   FL4_OS(%rbp), %xmm0
        mulsd   %xmm12, %xmm0
        movsd   FR4_OS(%rbp), %xmm15
        mulsd   %xmm13, %xmm15
        subsd   %xmm15, %xmm0
        movsd   ER_OS(%rbp), %xmm15
        subsd   EL_OS(%rbp), %xmm15
        mulsd   %xmm12, %xmm15
        mulsd   %xmm13, %xmm15
        addsd   %xmm15, %xmm0
        divsd   %xmm14, %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lnext

.LhFl:
        jmp     .LhcFl
.LhFr:
        jmp     .LhcFr

        # ---------------- zero flux ----------------
.Lzero:
        xorpd   %xmm15, %xmm15
        movups  %xmm15, 0(%r9)
        movups  %xmm15, 16(%r9)
        movsd   %xmm15, 32(%r9)

        # ---------------- next face ----------------
.Lnext:
        add     $56, %rsi
        add     $56, %rdx
        add     $8, %rcx
        add     $40, %r9
        dec     %r11
        jnz     .Lface_loop

        mov     %rbp, %rsp
        pop     %rbp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5
