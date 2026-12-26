# =============================================================================
#  spark_riemann -- HLLC Riemann solver with an HLLE switch
#
#  void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny, double *flux)
#
#  System V AMD64: n=rdi, qm=rsi, qp=rdx, shock=rcx, hybrid=r8,
#                  tiny=xmm0, flux=r9.
#
#  GNU assembler, AT&T syntax, x86-64 Linux.  Leaf function: no calls.
#  SSE2 only.
#
#  Degeneracy test (note: this replicates the reference's semantics of
#  evaluating ((0. < v) < tau) for v in {rho_s, p_s} on either side, i.e.
#  the value is converted to 0.0/1.0 depending on v > 0 and that result
#  is compared with tau):
#      b = (0 < v) ? 1.0 : 0.0 ;   test  b < tau  for any v
# =============================================================================

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

# --------------------- per-face stack scratch block ------------------------
        .set    FLB,   0        # F_L[5]
        .set    FRB,  40        # F_R[5]
        .set    ULB,  80        # U_L[5]
        .set    URB, 120        # U_R[5]
        .set    ULL, 160        # u_L
        .set    VLL, 168        # v_L
        .set    WLL, 176        # w_L
        .set    PLL, 184        # p_L
        .set    URL, 192        # u_R
        .set    VRL, 200        # v_R
        .set    WRL, 208        # w_R
        .set    PRL, 216        # p_R
        .set    SLL, 224        # S_L
        .set    SRR, 232        # S_R
        .set    QST, 240        # q*
        .set    PST, 248        # p*
        .set    NLL, 256        # N_L
        .set    NRR, 264        # N_R
        .set    DLL, 272        # D_L
        .set    DRR, 280        # D_R
        .set    HCB, 288        # F_HLLC[5]
        .set    HLB, 328        # F_HLLE[5]

        .section .rodata
        .align  16
.Lones: .double 1.0
        .double 1.0
.Lhalf: .double 0.5

        .text
spark_riemann:
        sub     $384, %rsp
        movsd   %xmm0, %xmm15           # xmm15 = { tau, tau }
        unpcklpd %xmm15, %xmm15
        lea     56(%rsi), %rsi          # rsi -> &qm[7]: right state of face 0

.Lface:
        # ------------------ degeneracy test --------------------------------
        # flux = 0 if ((0.<rho_s)<tau) or ((0.<p_s)<tau) for either side
        # (reference semantics: v is first mapped to 0.0/1.0 by "0 < v",
        #  then compared against tau)
        movsd   (%rdx), %xmm0           # rho_L
        movsd   32(%rdx), %xmm4         # p_L
        movsd   (%rsi), %xmm8           # rho_R
        movsd   32(%rsi), %xmm12        # p_R

        movsd   %xmm0, %xmm7
        unpcklpd %xmm4, %xmm7          # { rho_L, p_L }
        movsd   %xmm8, %xmm9
        unpcklpd %xmm12, %xmm9         # { rho_R, p_R }

        pxor    %xmm10, %xmm10
        cmpltpd %xmm7, %xmm10          # masks: 0 < rho_L, 0 < p_L
        andpd   .Lones(%rip), %xmm10   # b_L in {0.0, 1.0}
        pxor    %xmm13, %xmm13
        cmpltpd %xmm9, %xmm13          # masks: 0 < rho_R, 0 < p_R
        andpd   .Lones(%rip), %xmm13   # b_R in {0.0, 1.0}
        cmpltpd %xmm15, %xmm10         # b_L < tau
        cmpltpd %xmm15, %xmm13         # b_R < tau
        orpd    %xmm13, %xmm10
        movmskpd %xmm10, %eax
        testl   %eax, %eax
        jnz     .Lzero

        # ------------------ velocities, sound speeds ------------------------
        movsd   8(%rdx), %xmm1          # u_L
        movsd   8(%rsi), %xmm9          # u_R
        movsd   %xmm1, ULL(%rsp)
        movsd   %xmm9, URL(%rsp)
        movsd   %xmm4, PLL(%rsp)
        movsd   %xmm12, PRL(%rsp)

        # c_L = sqrt(gamma_L p_L / rho_L), c_R likewise
        movsd   40(%rdx), %xmm5         # gamma_L
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5            # c_L
        movsd   40(%rsi), %xmm7         # gamma_R
        mulsd   %xmm12, %xmm7
        divsd   %xmm8, %xmm7
        sqrtsd  %xmm7, %xmm7            # c_R

        # S_L = min(u_L - c_L, u_R - c_R);  S_R = max(u_L + c_L, u_R + c_R)
        movsd   %xmm1, %xmm2
        subsd   %xmm5, %xmm2            # u_L - c_L
        movsd   %xmm9, %xmm3
        subsd   %xmm7, %xmm3            # u_R - c_R
        minsd   %xmm3, %xmm2
        movsd   %xmm2, SLL(%rsp)        # S_L
        addsd   %xmm5, %xmm1            # u_L + c_L
        addsd   %xmm7, %xmm9            # u_R + c_R
        maxsd   %xmm9, %xmm1
        movsd   %xmm1, SRR(%rsp)        # S_R

        # ------------------ total energies ----------------------------------
        # E_L = 0.5*rho_L*|u_L|^2 + eps_L ; also save v_L, w_L
        movsd   48(%rdx), %xmm5         # eps_L
        movsd   8(%rdx), %xmm1          # u_L
        movsd   %xmm1, %xmm2
        mulsd   %xmm1, %xmm2            # u^2
        movsd   16(%rdx), %xmm3
        movsd   %xmm3, VLL(%rsp)
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rdx), %xmm3
        movsd   %xmm3, WLL(%rsp)
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2            # |u_L|^2
        mulsd   %xmm0, %xmm2
        mulsd   .Lhalf(%rip), %xmm2
        addsd   %xmm5, %xmm2            # E_L
        movsd   %xmm2, ULB+32(%rsp)

        # E_R likewise
        movsd   48(%rsi), %xmm5         # eps_R
        movsd   8(%rsi), %xmm1          # u_R
        movsd   %xmm1, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   16(%rsi), %xmm3
        movsd   %xmm3, VRL(%rsp)
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rsi), %xmm3
        movsd   %xmm3, WRL(%rsp)
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm8, %xmm2
        mulsd   .Lhalf(%rip), %xmm2
        addsd   %xmm5, %xmm2            # E_R
        movsd   %xmm2, URB+32(%rsp)

        # ------------------ U_L and F_L --------------------------------------
        movsd   8(%rdx), %xmm1          # u_L
        movsd   %xmm0, ULB(%rsp)        # U_L[0] = rho_L
        mulsd   %xmm1, %xmm0            # rho_L u_L
        movsd   %xmm0, ULB+8(%rsp)      # U_L[1]
        movsd   %xmm0, FLB(%rsp)        # F_L[0]
        movsd   %xmm0, %xmm5
        mulsd   %xmm1, %xmm5            # rho_L u_L^2
        addsd   %xmm4, %xmm5            # + p_L
        movsd   %xmm5, FLB+8(%rsp)      # F_L[1]
        movsd   VLL(%rsp), %xmm3        # v_L
        movsd   (%rdx), %xmm6           # rho_L
        mulsd   %xmm3, %xmm6            # rho_L v_L
        movsd   %xmm6, ULB+16(%rsp)     # U_L[2]
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, FLB+16(%rsp)     # F_L[2]
        movsd   (%rdx), %xmm5
        movsd   WLL(%rsp), %xmm6        # w_L
        mulsd   %xmm6, %xmm5            # rho_L w_L
        movsd   %xmm5, ULB+24(%rsp)     # U_L[3]
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, FLB+24(%rsp)     # F_L[3]
        movsd   ULB+32(%rsp), %xmm5     # E_L
        addsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, FLB+32(%rsp)     # F_L[4] = (E_L+p_L) u_L

        # ------------------ U_R and F_R --------------------------------------
        movsd   8(%rsi), %xmm1          # u_R
        movsd   %xmm8, URB(%rsp)        # U_R[0]
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, URB+8(%rsp)      # U_R[1]
        movsd   %xmm8, FRB(%rsp)        # F_R[0]
        movsd   %xmm8, %xmm5
        mulsd   %xmm1, %xmm5
        addsd   %xmm12, %xmm5
        movsd   %xmm5, FRB+8(%rsp)      # F_R[1]
        movsd   VRL(%rsp), %xmm3        # v_R
        movsd   (%rsi), %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, URB+16(%rsp)     # U_R[2]
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, FRB+16(%rsp)     # F_R[2]
        movsd   (%rsi), %xmm5
        movsd   WRL(%rsp), %xmm6        # w_R
        mulsd   %xmm6, %xmm5
        movsd   %xmm5, URB+24(%rsp)     # U_R[3]
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, FRB+24(%rsp)     # F_R[3]
        movsd   URB+32(%rsp), %xmm5     # E_R
        addsd   %xmm12, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, FRB+32(%rsp)     # F_R[4]

        # ------------------ N_L, N_R, q*, D_L, D_R, p* -----------------------
        movsd   SLL(%rsp), %xmm0
        subsd   ULL(%rsp), %xmm0        # N_L = S_L - u_L
        movsd   %xmm0, NLL(%rsp)
        movsd   SRR(%rsp), %xmm1
        subsd   URL(%rsp), %xmm1        # N_R = S_R - u_R
        movsd   %xmm1, NRR(%rsp)

        # q* = (rho_R u_R N_R - rho_L u_L N_L + p_L - p_R)
        #      / (rho_R N_R - rho_L N_L)
        movsd   URB+8(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   ULB+8(%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        subsd   %xmm3, %xmm2
        addsd   PLL(%rsp), %xmm2
        subsd   PRL(%rsp), %xmm2        # numerator
        movsd   URB(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   ULB(%rsp), %xmm5
        mulsd   %xmm0, %xmm5
        subsd   %xmm5, %xmm4            # denominator
        divsd   %xmm4, %xmm2            # q*
        movsd   %xmm2, QST(%rsp)

        movsd   SLL(%rsp), %xmm3
        subsd   %xmm2, %xmm3
        movsd   %xmm3, DLL(%rsp)        # D_L = S_L - q*
        movsd   SRR(%rsp), %xmm4
        subsd   %xmm2, %xmm4
        movsd   %xmm4, DRR(%rsp)        # D_R = S_R - q*

        # p* = rho_L N_L (q* - u_L) + p_L
        movsd   ULB(%rsp), %xmm0
        mulsd   NLL(%rsp), %xmm0
        movsd   QST(%rsp), %xmm1
        subsd   ULL(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   PLL(%rsp), %xmm0
        movsd   %xmm0, PST(%rsp)

        # ------------------ F_HLLC -------------------------------------------
        pxor    %xmm3, %xmm3
        movsd   SLL(%rsp), %xmm1
        comisd  %xmm3, %xmm1
        jae     .LhA                    # S_L >= 0 -> F_L
        movsd   QST(%rsp), %xmm1
        comisd  %xmm3, %xmm1
        jae     .LhB                    # S_L < 0, q* >= 0
        movsd   SRR(%rsp), %xmm1
        comisd  %xmm3, %xmm1
        jae     .LhC                    # S_L < 0, q* < 0, S_R >= 0
        jmp     .LhD

.LhA:   # F_HLLC = F_L
        movups  FLB(%rsp), %xmm0
        movups  FLB+16(%rsp), %xmm1
        movsd   FLB+32(%rsp), %xmm2
        movups  %xmm0, HCB(%rsp)
        movups  %xmm1, HCB+16(%rsp)
        movsd   %xmm2, HCB+32(%rsp)
        jmp     .Lhdone

.LhB:   # F_HLLC = F_L + S_L (U*_L - U_L)
        movsd   ULB(%rsp), %xmm0
        mulsd   NLL(%rsp), %xmm0
        divsd   DLL(%rsp), %xmm0        # r*_L = rho_L N_L / D_L
        movsd   QST(%rsp), %xmm1        # q*
        movsd   SLL(%rsp), %xmm2        # S_L
        # k = 0
        movsd   FLB(%rsp), %xmm3
        movsd   %xmm0, %xmm4
        subsd   ULB(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   %xmm4, %xmm3
        movsd   %xmm3, HCB(%rsp)
        # k = 1: r* q* - rho_L u_L
        movsd   %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        subsd   ULB+8(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   FLB+8(%rsp), %xmm4
        movsd   %xmm4, HCB+8(%rsp)
        # k = 2: r* v_L - rho_L v_L
        movsd   VLL(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        subsd   ULB+16(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   FLB+16(%rsp), %xmm4
        movsd   %xmm4, HCB+16(%rsp)
        # k = 3: r* w_L - rho_L w_L
        movsd   WLL(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        subsd   ULB+24(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   FLB+24(%rsp), %xmm4
        movsd   %xmm4, HCB+24(%rsp)
        # k = 4: (E_L N_L + p* q* - p_L u_L)/D_L - E_L
        movsd   ULB+32(%rsp), %xmm3
        mulsd   NLL(%rsp), %xmm3
        movsd   PST(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        addsd   %xmm4, %xmm3
        movsd   PLL(%rsp), %xmm4
        mulsd   ULL(%rsp), %xmm4
        subsd   %xmm4, %xmm3
        divsd   DLL(%rsp), %xmm3
        subsd   ULB+32(%rsp), %xmm3
        mulsd   %xmm2, %xmm3
        addsd   FLB+32(%rsp), %xmm3
        movsd   %xmm3, HCB+32(%rsp)
        jmp     .Lhdone

.LhC:   # F_HLLC = F_R + S_R (U*_R - U_R)
        movsd   URB(%rsp), %xmm0
        mulsd   NRR(%rsp), %xmm0
        divsd   DRR(%rsp), %xmm0        # r*_R = rho_R N_R / D_R
        movsd   QST(%rsp), %xmm1        # q*
        movsd   SRR(%rsp), %xmm2        # S_R
        # k = 0
        movsd   FRB(%rsp), %xmm3
        movsd   %xmm0, %xmm4
        subsd   URB(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   %xmm4, %xmm3
        movsd   %xmm3, HCB(%rsp)
        # k = 1
        movsd   %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        subsd   URB+8(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   FRB+8(%rsp), %xmm4
        movsd   %xmm4, HCB+8(%rsp)
        # k = 2: v_R
        movsd   VRL(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        subsd   URB+16(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   FRB+16(%rsp), %xmm4
        movsd   %xmm4, HCB+16(%rsp)
        # k = 3: w_R
        movsd   WRL(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        subsd   URB+24(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   FRB+24(%rsp), %xmm4
        movsd   %xmm4, HCB+24(%rsp)
        # k = 4: (E_R N_R + p* q* - p_R u_R)/D_R - E_R
        movsd   URB+32(%rsp), %xmm3
        mulsd   NRR(%rsp), %xmm3
        movsd   PST(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        addsd   %xmm4, %xmm3
        movsd   PRL(%rsp), %xmm4
        mulsd   URL(%rsp), %xmm4
        subsd   %xmm4, %xmm3
        divsd   DRR(%rsp), %xmm3
        subsd   URB+32(%rsp), %xmm3
        mulsd   %xmm2, %xmm3
        addsd   FRB+32(%rsp), %xmm3
        movsd   %xmm3, HCB+32(%rsp)
        jmp     .Lhdone

.LhD:   # F_HLLC = F_R
        movups  FRB(%rsp), %xmm0
        movups  FRB+16(%rsp), %xmm1
        movsd   FRB+32(%rsp), %xmm2
        movups  %xmm0, HCB(%rsp)
        movups  %xmm1, HCB+16(%rsp)
        movsd   %xmm2, HCB+32(%rsp)

.Lhdone:
        # ------------------ F_HLLE -------------------------------------------
        pxor    %xmm3, %xmm3
        movsd   SLL(%rsp), %xmm1
        comisd  %xmm3, %xmm1
        ja      .LlA                    # S_L > 0 -> F_L
        movsd   SRR(%rsp), %xmm1
        comisd  %xmm3, %xmm1
        jb      .LlB                    # S_L <= 0 && S_R < 0 -> F_R
        # mixed: F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
        movsd   SRR(%rsp), %xmm1        # S_R
        movsd   SLL(%rsp), %xmm2        # S_L
        movsd   %xmm1, %xmm0
        mulsd   %xmm2, %xmm0            # S_R S_L
        movsd   %xmm1, %xmm3
        subsd   %xmm2, %xmm3            # S_R - S_L
        # k = 0
        movsd   FLB(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   FRB(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        subsd   %xmm5, %xmm4
        movsd   URB(%rsp), %xmm5
        subsd   ULB(%rsp), %xmm5
        mulsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, HLB(%rsp)
        # k = 1
        movsd   FLB+8(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   FRB+8(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        subsd   %xmm5, %xmm4
        movsd   URB+8(%rsp), %xmm5
        subsd   ULB+8(%rsp), %xmm5
        mulsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, HLB+8(%rsp)
        # k = 2
        movsd   FLB+16(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   FRB+16(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        subsd   %xmm5, %xmm4
        movsd   URB+16(%rsp), %xmm5
        subsd   ULB+16(%rsp), %xmm5
        mulsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, HLB+16(%rsp)
        # k = 3
        movsd   FLB+24(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   FRB+24(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        subsd   %xmm5, %xmm4
        movsd   URB+24(%rsp), %xmm5
        subsd   ULB+24(%rsp), %xmm5
        mulsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, HLB+24(%rsp)
        # k = 4
        movsd   FLB+32(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   FRB+32(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        subsd   %xmm5, %xmm4
        movsd   URB+32(%rsp), %xmm5
        subsd   ULB+32(%rsp), %xmm5
        mulsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, HLB+32(%rsp)
        jmp     .Lldone

.LlA:   # F_HLLE = F_L
        movups  FLB(%rsp), %xmm0
        movups  FLB+16(%rsp), %xmm1
        movsd   FLB+32(%rsp), %xmm2
        movups  %xmm0, HLB(%rsp)
        movups  %xmm1, HLB+16(%rsp)
        movsd   %xmm2, HLB+32(%rsp)
        jmp     .Lldone

.LlB:   # F_HLLE = F_R
        movups  FRB(%rsp), %xmm0
        movups  FRB+16(%rsp), %xmm1
        movsd   FRB+32(%rsp), %xmm2
        movups  %xmm0, HLB(%rsp)
        movups  %xmm1, HLB+16(%rsp)
        movsd   %xmm2, HLB+32(%rsp)

.Lldone:
        # ------------------ select F_HLLE vs F_HLLC and store ----------------
        # F_HLLE iff hybrid != 0 and (shock flag of cell f-1 or cell f != 0)
        mov     (%rcx), %rax            # shock flag of cell f-1
        or      8(%rcx), %rax           # | shock flag of cell f
        jz      .LselC
        test    %r8, %r8
        jz      .LselC
        movups  HLB(%rsp), %xmm0
        movups  HLB+16(%rsp), %xmm1
        movsd   HLB+32(%rsp), %xmm2
        jmp     .Lstore
.LselC:
        movups  HCB(%rsp), %xmm0
        movups  HCB+16(%rsp), %xmm1
        movsd   HCB+32(%rsp), %xmm2
.Lstore:
        movups  %xmm0, (%r9)
        movups  %xmm1, 16(%r9)
        movsd   %xmm2, 32(%r9)

.Ladvance:
        add     $56, %rdx               # next left state (qp of next cell)
        add     $56, %rsi               # next right state (qm of next cell)
        add     $8, %rcx                # next shock pair
        add     $40, %r9                # next flux face
        dec     %rdi
        jns     .Lface
        add     $384, %rsp
        ret

.Lzero:                                 # degenerate face: flux = 0
        pxor    %xmm0, %xmm0
        movups  %xmm0, (%r9)
        movups  %xmm0, 16(%r9)
        movsd   %xmm0, 32(%r9)
        jmp     .Ladvance

        .size   spark_riemann, .-spark_riemann
