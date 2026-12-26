        .file   "ni_faceflux.s"
        .text

# ---------------------------------------------------------------------------
#   void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                    double tiny, double smalldens, double smallpres,
#                    double cvisc, double *flux);
#
#   q   : 7 doubles/cell, cells -3 .. n+2, cell i at q[7*(i+3) + v]
#   shock : shock[i+1] for cell i  (-1 <= i <= n)
#   flux  : 5 doubles/face, face f at flux[5*f + v], f = 0..n
#
#   cell C is accessed through a pointer to its first double:
#       cell C-2 : base - 112      cell C-1 : base - 56
#       cell C   : base +   0      cell C+1 : base +  56
#       cell C+2 : base + 112
#   within a cell: rho +0, u +8, v +16, w +24, p +32, gamma +40, eps +48
# ---------------------------------------------------------------------------

# ===========================================================================
#  FLAT  \base, \out
#   \base : register holding the pointer to cell C
#   \out  : memory location receiving the flattening factor f_C
# ===========================================================================
        .macro  FLAT base, out
        movsd   88(\base), %xmm0            # p_{C+1}
        subsd   -24(\base), %xmm0           # p_{C+1} - p_{C-1}
        andpd   .Labm(%rip), %xmm0          # dp = |p_{C+1} - p_{C-1}|
        movsd   144(\base), %xmm1           # p_{C+2}
        subsd   -80(\base), %xmm1           # p_{C+2} - p_{C-2}
        andpd   .Labm(%rip), %xmm1
        maxsd   .Leta(%rip), %xmm1          # max(1e-99, |p_{C+2} - p_{C-2}|)
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                # b
        movsd   40(\base), %xmm3            # gamma_C
        mulsd   32(\base), %xmm3            # gamma_C * p_C
        divsd   %xmm3, %xmm0                # Z
        # a = max(0, min(1, (0.85 - b)/0.1))
        movsd   .L085(%rip), %xmm3
        subsd   %xmm2, %xmm3                # 0.85 - b
        divsd   .L01(%rip), %xmm3           # /0.1
        minsd   .L1(%rip), %xmm3
        maxsd   .L0(%rip), %xmm3            # a
        movsd   64(\base), %xmm4            # u_{C+1}
        comisd  8(\base), %xmm4             # u_{C+1} ? u_C
        jae     .Lf1\@                      # u_{C+1} >= u_C -> f = 1
        movsd   .L075(%rip), %xmm4
        subsd   %xmm0, %xmm4                # 0.75 - Z
        divsd   .L05(%rip), %xmm4           # /0.5
        minsd   .L1(%rip), %xmm4
        maxsd   %xmm3, %xmm4                # max(a, min(1, ...))
        movsd   %xmm4, \out
        jmp     .Lf2\@
.Lf1\@: movsd   .L1(%rip), %xmm0
        movsd   %xmm0, \out
.Lf2\@:
        .endm

# ===========================================================================
#  RECON \base, \outp, \outm, \flt
#   \base : register with pointer to cell C
#   \outp : address of the 7-double array receiving Q+
#   \outm : address of the 7-double array receiving Q-
#   \flt  : memory location holding the flattening factor f_C
# ===========================================================================
        .macro  RECON base, outp, outm, flt
        movq    \base, %rax
        leaq    \outp, %r11
        leaq    \outm, %rdi
        movl    $7, %r10d                   # loop over the 7 variables
.Lrc\@:
        # ---------------- smoothness indicators ----------------
        movsd   -112(%rax), %xmm0           # a = q_{-2}
        movsd   -56(%rax), %xmm1            # b = q_{-1}
        movsd   0(%rax), %xmm2              # c = q_0
        movsd   56(%rax), %xmm3             # d = q_1
        movsd   112(%rax), %xmm4            # e = q_2

        # beta1 = 13/12 (a - 2b + c)^2 + 1/4 (a - 4b + 3c)^2
        movapd  %xmm0, %xmm5
        addsd   %xmm2, %xmm5                # a + c
        movapd  %xmm1, %xmm6
        addsd   %xmm1, %xmm6                # 2b
        subsd   %xmm6, %xmm5                # a - 2b + c
        movapd  %xmm2, %xmm6
        addsd   %xmm2, %xmm6                # 2c
        addsd   %xmm2, %xmm6                # 3c
        addsd   %xmm0, %xmm6                # a + 3c
        movapd  %xmm1, %xmm7
        addsd   %xmm1, %xmm7                # 2b
        addsd   %xmm7, %xmm7                # 4b
        subsd   %xmm7, %xmm6                # a - 4b + 3c
        movapd  %xmm5, %xmm7
        mulsd   %xmm5, %xmm7
        mulsd   .L1312(%rip), %xmm7
        mulsd   %xmm6, %xmm6
        mulsd   .L14(%rip), %xmm6
        addsd   %xmm6, %xmm7
        movapd  %xmm7, %xmm8                # beta1

        # beta2 = 13/12 (b - 2c + d)^2 + 1/4 (b - d)^2
        movapd  %xmm1, %xmm5
        addsd   %xmm3, %xmm5                # b + d
        movapd  %xmm2, %xmm6
        addsd   %xmm2, %xmm6                # 2c
        subsd   %xmm6, %xmm5                # b - 2c + d
        movapd  %xmm1, %xmm6
        subsd   %xmm3, %xmm6                # b - d
        movapd  %xmm5, %xmm7
        mulsd   %xmm5, %xmm7
        mulsd   .L1312(%rip), %xmm7
        mulsd   %xmm6, %xmm6
        mulsd   .L14(%rip), %xmm6
        addsd   %xmm6, %xmm7
        movapd  %xmm7, %xmm9                # beta2

        # beta3 = 13/12 (c - 2d + e)^2 + 1/4 (3c - 4d + e)^2
        movapd  %xmm2, %xmm5
        addsd   %xmm4, %xmm5                # c + e
        movapd  %xmm3, %xmm6
        addsd   %xmm3, %xmm6                # 2d
        subsd   %xmm6, %xmm5                # c - 2d + e
        movapd  %xmm2, %xmm6
        addsd   %xmm2, %xmm6                # 2c
        addsd   %xmm2, %xmm6                # 3c
        addsd   %xmm4, %xmm6                # 3c + e
        movapd  %xmm3, %xmm7
        addsd   %xmm3, %xmm7                # 2d
        addsd   %xmm7, %xmm7                # 4d
        subsd   %xmm7, %xmm6                # 3c - 4d + e
        movapd  %xmm5, %xmm7
        mulsd   %xmm5, %xmm7
        mulsd   .L1312(%rip), %xmm7
        mulsd   %xmm6, %xmm6
        mulsd   .L14(%rip), %xmm6
        addsd   %xmm6, %xmm7
        movapd  %xmm7, %xmm10               # beta3

        # tau5 = |beta1 - beta3|
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        andpd   .Labm(%rip), %xmm11

        # t_k = 1 + tau5 / (beta_k + 1e-36)     -> 56(%rsp), 64(%rsp), 72(%rsp)
        movapd  %xmm8, %xmm5
        addsd   .Le36(%rip), %xmm5
        movapd  %xmm11, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .L1(%rip), %xmm6
        movsd   %xmm6, 56(%rsp)
        movapd  %xmm9, %xmm5
        addsd   .Le36(%rip), %xmm5
        movapd  %xmm11, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .L1(%rip), %xmm6
        movsd   %xmm6, 64(%rsp)
        movapd  %xmm10, %xmm5
        addsd   .Le36(%rip), %xmm5
        movapd  %xmm11, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .L1(%rip), %xmm6
        movsd   %xmm6, 72(%rsp)

        # ---------------- weighted sums ----------------
        #  xmm8  = sum g+_k t_k P_k     xmm9  = sum g+_k t_k
        #  xmm10 = sum g-_k t_k M_k     xmm11 = sum g-_k t_k
        xorpd   %xmm8, %xmm8
        xorpd   %xmm9, %xmm9
        xorpd   %xmm10, %xmm10
        xorpd   %xmm11, %xmm11

        # ---- k = 1 (a, b, c) ----
        movsd   -112(%rax), %xmm2           # a
        movsd   -56(%rax), %xmm3            # b
        movsd   0(%rax), %xmm4              # c
        # P1 = a/3 - 7b/6 + 11c/6
        movsd   .L13(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .L76(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5
        movsd   .L116(%rip), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5                # P1
        # M1 = -a/6 + 5b/6 + c/3
        movsd   .L16(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        movsd   .L56(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        subsd   %xmm6, %xmm7
        movsd   .L13(%rip), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm7                # M1
        # weights
        movsd   56(%rsp), %xmm0             # t1
        movsd   .Lg01(%rip), %xmm1          # g+_1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, %xmm2
        mulsd   %xmm5, %xmm2
        addsd   %xmm2, %xmm8
        addsd   %xmm1, %xmm9
        movsd   .Lg03(%rip), %xmm1          # g-_1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, %xmm2
        mulsd   %xmm7, %xmm2
        addsd   %xmm2, %xmm10
        addsd   %xmm1, %xmm11

        # ---- k = 2 (b, c, d) ----
        movsd   -56(%rax), %xmm2            # b
        movsd   0(%rax), %xmm3              # c
        movsd   56(%rax), %xmm4             # d
        # P2 = -b/6 + 5c/6 + d/3
        movsd   .L16(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .L56(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm5, %xmm6
        movsd   .L13(%rip), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm6                # P2
        # M2 = b/3 + 5c/6 - d/6
        movsd   .L13(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .L56(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm5, %xmm7
        movsd   .L16(%rip), %xmm5
        mulsd   %xmm4, %xmm5
        subsd   %xmm5, %xmm7                # M2
        # weight 0.6 * t2 for both
        movsd   64(%rsp), %xmm0
        movsd   .Lg06(%rip), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, %xmm2
        mulsd   %xmm6, %xmm2
        addsd   %xmm2, %xmm8
        addsd   %xmm1, %xmm9
        movsd   %xmm1, %xmm2
        mulsd   %xmm7, %xmm2
        addsd   %xmm2, %xmm10
        addsd   %xmm1, %xmm11

        # ---- k = 3 (c, d, e) ----
        movsd   0(%rax), %xmm2              # c
        movsd   56(%rax), %xmm3             # d
        movsd   112(%rax), %xmm4            # e
        # P3 = c/3 + 5d/6 - e/6
        movsd   .L13(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .L56(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm5, %xmm6
        movsd   .L16(%rip), %xmm5
        mulsd   %xmm4, %xmm5
        subsd   %xmm5, %xmm6                # P3
        # M3 = 11c/6 - 7d/6 + e/3
        movsd   .L116(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .L76(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        subsd   %xmm7, %xmm5
        movsd   .L13(%rip), %xmm7
        mulsd   %xmm4, %xmm7
        addsd   %xmm7, %xmm5                # M3
        # weights: + with 0.3*t3, - with 0.1*t3
        movsd   72(%rsp), %xmm0
        movsd   .Lg03(%rip), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, %xmm2
        mulsd   %xmm6, %xmm2
        addsd   %xmm2, %xmm8
        addsd   %xmm1, %xmm9
        movsd   .Lg01(%rip), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, %xmm2
        mulsd   %xmm5, %xmm2
        addsd   %xmm2, %xmm10
        addsd   %xmm1, %xmm11

        # ---------------- limiter ----------------
        divsd   %xmm9, %xmm8                # Qp_raw
        divsd   %xmm11, %xmm10              # Qm_raw
        movsd   \flt, %xmm4                 # f
        movapd  %xmm4, %xmm0
        mulsd   %xmm8, %xmm0                # f * Qp_raw
        movapd  %xmm4, %xmm1
        mulsd   %xmm10, %xmm1               # f * Qm_raw
        movsd   .L1(%rip), %xmm2
        subsd   \flt, %xmm2                 # 1 - f
        movsd   0(%rax), %xmm3
        mulsd   %xmm2, %xmm3                # (1-f) * q_0
        addsd   %xmm3, %xmm0                # Q+
        addsd   %xmm3, %xmm1                # Q-
        movapd  %xmm0, %xmm2
        subsd   0(%rax), %xmm2              # Q+ - q_0
        movsd   0(%rax), %xmm3
        subsd   %xmm1, %xmm3                # q_0 - Q-
        mulsd   %xmm3, %xmm2
        comisd  .L0(%rip), %xmm2
        ja      .Lrd\@                      # product > 0 : keep
        movsd   0(%rax), %xmm0
        movsd   0(%rax), %xmm1
.Lrd\@: movsd   %xmm0, (%r11)
        movsd   %xmm1, (%rdi)
        addq    $8, %rax
        addq    $8, %r11
        addq    $8, %rdi
        decl    %r10d
        jnz     .Lrc\@
        .endm

# ===========================================================================
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $840, %rsp

        # ---- stack map -------------------------------------------------
        #   0   tiny        8  smalldens   16  smallpres   24  cvisc
        #  32  hybrid      40  f_A         48  f_B
        #  56  t1          64  t2          72  t3
        #  80  V_L (Q+ of A) 7 doubles          80..135
        # 136  Q- of A (scratch)                 136..191
        # 192  Q+ of B (scratch)                 192..247
        # 248  V_R (Q- of B) 7 doubles           248..303
        # 304..728  Riemann work space
        # ----------------------------------------------------------------
        movq    %rdi, %r12                  # n
        leaq    168(%rsi), %r15             # base of cell 0
        movq    %rdx, %r13                  # shock
        movq    %r8, %r14                   # flux (running pointer)
        movq    %rcx, 32(%rsp)              # hybrid
        movsd   %xmm0, 0(%rsp)              # tiny
        movsd   %xmm1, 8(%rsp)              # smalldens
        movsd   %xmm2, 16(%rsp)             # smallpres
        movsd   %xmm3, 24(%rsp)             # cvisc

        leaq    -56(%r15), %rbp             # cell A = f-1
        xorq    %rbx, %rbx                  # f = 0

.Lface:
        # -------------------------- cell A = f-1 -------------------------
        FLAT    %rbp, 40(%rsp)              # f_A
        RECON   %rbp, 80(%rsp), 136(%rsp), 40(%rsp)
        # -------------------------- cell B = f ---------------------------
        leaq    56(%rbp), %rsi
        FLAT    %rsi, 48(%rsp)              # f_B
        RECON   %rsi, 192(%rsp), 248(%rsp), 48(%rsp)

        # ================= face states (floored) =========================
        #  V_L at 80(%rsp) : rho 80, u 88, v 96, w 104, p 112, gam 120, eps 128
        #  V_R at 248(%rsp): rho 248, u 256, v 264, w 272, p 280, gam 288, eps 296
        movsd   80(%rsp), %xmm0             # rho_L
        maxsd   8(%rsp), %xmm0              # max(smalldens, .)
        movsd   %xmm0, 304(%rsp)
        movsd   112(%rsp), %xmm1            # p_L
        maxsd   16(%rsp), %xmm1             # max(smallpres, .)
        movsd   %xmm1, 312(%rsp)
        movsd   248(%rsp), %xmm2            # rho_R
        maxsd   8(%rsp), %xmm2
        movsd   %xmm2, 320(%rsp)
        movsd   280(%rsp), %xmm3            # p_R
        maxsd   16(%rsp), %xmm3
        movsd   %xmm3, 328(%rsp)

        # ---------------- degenerate check -> zero flux ------------------
        movsd   0(%rsp), %xmm4              # tau = tiny
        comisd  %xmm4, %xmm0
        jb      .Lzero
        comisd  %xmm4, %xmm1
        jb      .Lzero
        comisd  %xmm4, %xmm2
        jb      .Lzero
        comisd  %xmm4, %xmm3
        jb      .Lzero

        # ---------------- sound speeds ----------------------------------
        movsd   120(%rsp), %xmm0            # gamma_L
        mulsd   312(%rsp), %xmm0
        divsd   304(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, 368(%rsp)            # cL
        movsd   288(%rsp), %xmm1            # gamma_R
        mulsd   328(%rsp), %xmm1
        divsd   320(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   %xmm1, 376(%rsp)            # cR

        # ---------------- S_L, S_R --------------------------------------
        movsd   88(%rsp), %xmm2
        subsd   %xmm0, %xmm2                # uL - cL
        movsd   256(%rsp), %xmm3
        subsd   %xmm1, %xmm3                # uR - cR
        minsd   %xmm3, %xmm2
        movsd   %xmm2, 336(%rsp)            # S_L
        movsd   88(%rsp), %xmm2
        addsd   %xmm0, %xmm2                # uL + cL
        movsd   256(%rsp), %xmm3
        addsd   %xmm1, %xmm3                # uR + cR
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, 344(%rsp)            # S_R

        # ---------------- total energies --------------------------------
        movsd   88(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   96(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   104(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   304(%rsp), %xmm0
        mulsd   .L05(%rip), %xmm0
        addsd   128(%rsp), %xmm0
        movsd   %xmm0, 384(%rsp)            # E_L

        movsd   256(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   264(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   272(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   320(%rsp), %xmm0
        mulsd   .L05(%rip), %xmm0
        addsd   296(%rsp), %xmm0
        movsd   %xmm0, 392(%rsp)            # E_R

        # ---------------- U_L -------------------------------------------
        movsd   304(%rsp), %xmm0            # rho_L
        movsd   %xmm0, 400(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   88(%rsp), %xmm1
        movsd   %xmm1, 408(%rsp)            # rho u
        movapd  %xmm0, %xmm1
        mulsd   96(%rsp), %xmm1
        movsd   %xmm1, 416(%rsp)            # rho v
        movapd  %xmm0, %xmm1
        mulsd   104(%rsp), %xmm1
        movsd   %xmm1, 424(%rsp)            # rho w
        movsd   384(%rsp), %xmm1
        movsd   %xmm1, 432(%rsp)            # E_L

        # ---------------- F_L -------------------------------------------
        movsd   408(%rsp), %xmm0            # rho u
        movsd   %xmm0, 480(%rsp)            # F0
        movapd  %xmm0, %xmm1
        mulsd   88(%rsp), %xmm1             # rho u u
        addsd   312(%rsp), %xmm1            # + p
        movsd   %xmm1, 488(%rsp)            # F1
        movapd  %xmm0, %xmm1
        mulsd   96(%rsp), %xmm1
        movsd   %xmm1, 496(%rsp)            # F2
        movapd  %xmm0, %xmm1
        mulsd   104(%rsp), %xmm1
        movsd   %xmm1, 504(%rsp)            # F3
        movsd   384(%rsp), %xmm1
        addsd   312(%rsp), %xmm1            # E + p
        mulsd   88(%rsp), %xmm1
        movsd   %xmm1, 512(%rsp)            # F4

        # ---------------- U_R -------------------------------------------
        movsd   320(%rsp), %xmm0
        movsd   %xmm0, 440(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   256(%rsp), %xmm1
        movsd   %xmm1, 448(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   264(%rsp), %xmm1
        movsd   %xmm1, 456(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   272(%rsp), %xmm1
        movsd   %xmm1, 464(%rsp)
        movsd   392(%rsp), %xmm1
        movsd   %xmm1, 472(%rsp)

        # ---------------- F_R -------------------------------------------
        movsd   448(%rsp), %xmm0
        movsd   %xmm0, 520(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   256(%rsp), %xmm1
        addsd   328(%rsp), %xmm1
        movsd   %xmm1, 528(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   264(%rsp), %xmm1
        movsd   %xmm1, 536(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   272(%rsp), %xmm1
        movsd   %xmm1, 544(%rsp)
        movsd   392(%rsp), %xmm1
        addsd   328(%rsp), %xmm1
        mulsd   256(%rsp), %xmm1
        movsd   %xmm1, 552(%rsp)

        # ---------------- q* --------------------------------------------
        movsd   336(%rsp), %xmm0            # S_L
        subsd   88(%rsp), %xmm0             # S_L - u_L
        movsd   %xmm0, 680(%rsp)            # N_L
        movsd   344(%rsp), %xmm1            # S_R
        subsd   256(%rsp), %xmm1            # S_R - u_R
        movsd   %xmm1, 688(%rsp)            # N_R
        # den = rho_R N_R - rho_L N_L
        movsd   320(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   304(%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        subsd   %xmm3, %xmm2
        movsd   %xmm2, 696(%rsp)
        # num = rho_R u_R N_R - rho_L u_L N_L + p_L - p_R
        movsd   320(%rsp), %xmm3
        mulsd   256(%rsp), %xmm3
        mulsd   688(%rsp), %xmm3
        movsd   304(%rsp), %xmm4
        mulsd   88(%rsp), %xmm4
        mulsd   680(%rsp), %xmm4
        subsd   %xmm4, %xmm3
        addsd   312(%rsp), %xmm3
        subsd   328(%rsp), %xmm3
        movsd   %xmm3, 704(%rsp)            # num
        movapd  %xmm3, %xmm0
        divsd   %xmm2, %xmm0                # q*
        movsd   %xmm0, 352(%rsp)

        # ---------------- p* --------------------------------------------
        movsd   304(%rsp), %xmm1
        mulsd   680(%rsp), %xmm1            # rho_L N_L
        movsd   352(%rsp), %xmm2
        subsd   88(%rsp), %xmm2             # q* - u_L
        mulsd   %xmm2, %xmm1
        addsd   312(%rsp), %xmm1
        movsd   %xmm1, 360(%rsp)            # p*

        # ---------------- U*_L ------------------------------------------
        movsd   336(%rsp), %xmm0            # S_L
        subsd   352(%rsp), %xmm0            # D_L
        movsd   %xmm0, 712(%rsp)
        movsd   304(%rsp), %xmm1
        mulsd   680(%rsp), %xmm1            # rho_L N_L
        movapd  %xmm1, %xmm2
        divsd   %xmm0, %xmm2                # rho_L N_L / D_L
        movsd   %xmm2, 560(%rsp)
        mulsd   352(%rsp), %xmm2            # * q*
        movsd   %xmm2, 568(%rsp)
        movsd   560(%rsp), %xmm3
        mulsd   96(%rsp), %xmm3             # * v_L
        movsd   %xmm3, 576(%rsp)
        movsd   560(%rsp), %xmm3
        mulsd   104(%rsp), %xmm3            # * w_L
        movsd   %xmm3, 584(%rsp)
        movsd   384(%rsp), %xmm4            # E_L
        mulsd   680(%rsp), %xmm4            # E_L N_L
        movsd   360(%rsp), %xmm5
        mulsd   352(%rsp), %xmm5            # p* q*
        addsd   %xmm5, %xmm4
        movsd   312(%rsp), %xmm5
        mulsd   88(%rsp), %xmm5             # p_L u_L
        subsd   %xmm5, %xmm4
        divsd   712(%rsp), %xmm4
        movsd   %xmm4, 592(%rsp)            # U*4_L

        # ---------------- U*_R ------------------------------------------
        movsd   344(%rsp), %xmm0            # S_R
        subsd   352(%rsp), %xmm0            # D_R
        movsd   %xmm0, 720(%rsp)
        movsd   320(%rsp), %xmm1
        mulsd   688(%rsp), %xmm1
        movapd  %xmm1, %xmm2
        divsd   %xmm0, %xmm2
        movsd   %xmm2, 600(%rsp)
        mulsd   352(%rsp), %xmm2
        movsd   %xmm2, 608(%rsp)
        movsd   600(%rsp), %xmm3
        mulsd   264(%rsp), %xmm3
        movsd   %xmm3, 616(%rsp)
        movsd   600(%rsp), %xmm3
        mulsd   272(%rsp), %xmm3
        movsd   %xmm3, 624(%rsp)
        movsd   392(%rsp), %xmm4            # E_R
        mulsd   688(%rsp), %xmm4
        movsd   360(%rsp), %xmm5
        mulsd   352(%rsp), %xmm5
        addsd   %xmm5, %xmm4
        movsd   328(%rsp), %xmm5
        mulsd   256(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        divsd   720(%rsp), %xmm4
        movsd   %xmm4, 632(%rsp)

        # ---------------- flux selection --------------------------------
        movq    32(%rsp), %rax              # hybrid
        testq   %rax, %rax
        je      .Lstd
        movq    (%r13, %rbx, 8), %rax       # shock_A
        testq   %rax, %rax
        jne     .Lhyb
        movq    8(%r13, %rbx, 8), %rax      # shock_B
        testq   %rax, %rax
        jne     .Lhyb

        # ---- standard HLLC selection ----
.Lstd:  movsd   336(%rsp), %xmm0            # S_L
        comisd  .L0(%rip), %xmm0
        jae     .LcFL                       # S_L >= 0
        movsd   352(%rsp), %xmm0            # q*
        comisd  .L0(%rip), %xmm0
        jae     .LcLs                       # q* >= 0
        movsd   344(%rsp), %xmm0            # S_R
        comisd  .L0(%rip), %xmm0
        jae     .LcRs
        jmp     .LcFR

        # ---- hybrid (HLL) selection ----
.Lhyb:  movsd   336(%rsp), %xmm0            # S_L
        comisd  .L0(%rip), %xmm0
        ja      .LcFL                       # S_L > 0
        movsd   344(%rsp), %xmm1            # S_R
        comisd  .L0(%rip), %xmm1
        jb      .LcFR                       # S_R < 0
        jmp     .LcHLL

        # ---- F = F_L ----
.LcFL:  xorq    %rax, %rax
.LcFLl: movsd   480(%rsp, %rax, 8), %xmm0
        movsd   %xmm0, 640(%rsp, %rax, 8)
        addq    $1, %rax
        cmpq    $5, %rax
        jl      .LcFLl
        jmp     .Lvisc

        # ---- F = F_R ----
.LcFR:  xorq    %rax, %rax
.LcFRl: movsd   520(%rsp, %rax, 8), %xmm0
        movsd   %xmm0, 640(%rsp, %rax, 8)
        addq    $1, %rax
        cmpq    $5, %rax
        jl      .LcFRl
        jmp     .Lvisc

        # ---- F = F_L + S_L (U*_L - U_L) ----
.LcLs:  xorq    %rax, %rax
.LcLsl: movsd   560(%rsp, %rax, 8), %xmm0   # U*_L
        subsd   400(%rsp, %rax, 8), %xmm0   # - U_L
        mulsd   336(%rsp), %xmm0            # * S_L
        addsd   480(%rsp, %rax, 8), %xmm0   # + F_L
        movsd   %xmm0, 640(%rsp, %rax, 8)
        addq    $1, %rax
        cmpq    $5, %rax
        jl      .LcLsl
        jmp     .Lvisc

        # ---- F = F_R + S_R (U*_R - U_R) ----
.LcRs:  xorq    %rax, %rax
.LcRsl: movsd   600(%rsp, %rax, 8), %xmm0   # U*_R
        subsd   440(%rsp, %rax, 8), %xmm0   # - U_R
        mulsd   344(%rsp), %xmm0            # * S_R
        addsd   520(%rsp, %rax, 8), %xmm0   # + F_R
        movsd   %xmm0, 640(%rsp, %rax, 8)
        addq    $1, %rax
        cmpq    $5, %rax
        jl      .LcRsl
        jmp     .Lvisc

        # ---- hybrid: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) ----
.LcHLL: movsd   344(%rsp), %xmm7            # S_R
        movsd   %xmm7, %xmm6
        mulsd   336(%rsp), %xmm6            # S_R S_L
        movsd   %xmm7, %xmm5
        subsd   336(%rsp), %xmm5            # S_R - S_L
        xorq    %rax, %rax
.LcHLLl:
        movsd   480(%rsp, %rax, 8), %xmm0   # F_L
        mulsd   %xmm7, %xmm0                # S_R F_L
        movsd   520(%rsp, %rax, 8), %xmm1   # F_R
        mulsd   336(%rsp), %xmm1            # S_L F_R
        subsd   %xmm1, %xmm0
        movsd   440(%rsp, %rax, 8), %xmm1   # U_R
        subsd   400(%rsp, %rax, 8), %xmm1   # (U_R - U_L)
        mulsd   %xmm6, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, 640(%rsp, %rax, 8)
        addq    $1, %rax
        cmpq    $5, %rax
        jl      .LcHLLl
        jmp     .Lvisc

        # ---- degenerate states: zero Riemann flux ----
.Lzero: xorpd   %xmm0, %xmm0
        movsd   %xmm0, 640(%rsp)
        movsd   %xmm0, 648(%rsp)
        movsd   %xmm0, 656(%rsp)
        movsd   %xmm0, 664(%rsp)
        movsd   %xmm0, 672(%rsp)

        # ================= artificial viscosity + output ==================
        #  nu = cvisc * max(u_A - u_B, 0)
        #  W = (rho, rho u, rho v, rho w, 0.5 rho |u|^2 + eps)  (raw cells)
.Lvisc: movsd   24(%rsp), %xmm6             # cvisc
        movsd   8(%rbp), %xmm0              # u_A
        subsd   64(%rbp), %xmm0             # u_A - u_B
        maxsd   .L0(%rip), %xmm0
        mulsd   %xmm0, %xmm6                # nu

        # component 0 : mass
        movsd   0(%rbp), %xmm0
        subsd   56(%rbp), %xmm0             # rho_A - rho_B
        mulsd   %xmm6, %xmm0
        addsd   640(%rsp), %xmm0
        movsd   %xmm0, (%r14)

        # component 1 : x-momentum
        movsd   0(%rbp), %xmm0
        mulsd   8(%rbp), %xmm0
        movsd   56(%rbp), %xmm1
        mulsd   64(%rbp), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm6, %xmm0
        addsd   648(%rsp), %xmm0
        movsd   %xmm0, 8(%r14)

        # component 2 : y-momentum
        movsd   0(%rbp), %xmm0
        mulsd   16(%rbp), %xmm0
        movsd   56(%rbp), %xmm1
        mulsd   72(%rbp), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm6, %xmm0
        addsd   656(%rsp), %xmm0
        movsd   %xmm0, 16(%r14)

        # component 3 : z-momentum
        movsd   0(%rbp), %xmm0
        mulsd   24(%rbp), %xmm0
        movsd   56(%rbp), %xmm1
        mulsd   80(%rbp), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm6, %xmm0
        addsd   664(%rsp), %xmm0
        movsd   %xmm0, 24(%r14)

        # component 4 : energy
        movsd   0(%rbp), %xmm0
        movsd   8(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   .L05(%rip), %xmm1
        addsd   48(%rbp), %xmm1             # E^v_A
        movsd   56(%rbp), %xmm0
        movsd   64(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   72(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   80(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm0, %xmm2
        mulsd   .L05(%rip), %xmm2
        addsd   104(%rbp), %xmm2            # E^v_B
        subsd   %xmm2, %xmm1
        mulsd   %xmm6, %xmm1
        addsd   672(%rsp), %xmm1
        movsd   %xmm1, 32(%r14)

        # ---------------- next face -------------------------------------
        addq    $40, %r14                   # 5 doubles per face
        addq    $56, %rbp                   # next cell A
        addq    $1, %rbx                    # f++
        cmpq    %r12, %rbx
        jle     .Lface

        addq    $840, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

# ===========================================================================
        .section .rodata
        .align 16
.Labm:  .quad   0x7fffffffffffffff          # |x| mask (low double)
        .quad   0
.L0:    .double 0.0
.L1:    .double 1.0
.L05:   .double 0.5
.L01:   .double 0.1
.L085:  .double 0.85
.L075:  .double 0.75
.Leta:  .double 1e-99
.Le36:  .double 1e-36
.L13:   .double 0.3333333333333333333       # 1/3
.L16:   .double 0.1666666666666666666       # 1/6
.L56:   .double 0.8333333333333333333       # 5/6
.L76:   .double 1.1666666666666666667       # 7/6
.L116:  .double 1.8333333333333333333       # 11/6
.L1312: .double 1.0833333333333333333       # 13/12
.L14:   .double 0.25
.Lg01:  .double 0.1
.Lg03:  .double 0.3
.Lg06:  .double 0.6
