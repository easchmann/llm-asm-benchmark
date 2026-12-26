#  ni_faceflux -- x86-64 (System V), GNU assembler (AT&T)
#
#  Stack layout (offsets from %rsp, frame is 512 bytes):
#     0   flat coefficient of the current cell
#     8   LBUF : left state  of the current cell  (7 doubles)
#    64   RBUF : right state of the current cell  (7 doubles)
#   120   PBUF : right state of the previous cell (7 doubles)  (= L of the face)
#   176   SL , 184 SR
#   192   UL0..UL4,  232 UR0..UR4
#   272   FL0..FL4,  312 FR0..FR4
#   352   F0..F4     (5 own flux values of the current face)
#   392   CL , 400 CR
#   408   tiny, 416 smalldens, 424 smallpres, 432 cvisc, 440 hybrid
#   448   temporaries DEN,T1..T6
# ---------------------------------------------------------------------------

        .set FLAT,   0
        .set LBUF,   8
        .set RBUF,   64
        .set PBUF,   120
        .set SLV,    176
        .set SRV,    184
        .set UL0,    192
        .set UL1,    200
        .set UL2,    208
        .set UL3,    216
        .set UL4,    224
        .set UR0,    232
        .set UR1,    240
        .set UR2,    248
        .set UR3,    256
        .set UR4,    264
        .set FL0,    272
        .set FL1,    280
        .set FL2,    288
        .set FL3,    296
        .set FL4,    304
        .set FR0,    312
        .set FR1,    320
        .set FR2,    328
        .set FR3,    336
        .set FR4,    344
        .set FV0,    352
        .set FV1,    360
        .set FV2,    368
        .set FV3,    376
        .set FV4,    384
        .set CLV,    392
        .set CRV,    400
        .set TINY,   408
        .set SMALLD, 416
        .set SMALLP, 424
        .set CVIS,   432
        .set HYB,    440
        .set DEN,    448
        .set T1,     456
        .set T2,     464
        .set T3,     472
        .set T4,     480
        .set T5,     488
        .set T6,     496
        .set TMAX,   512

# ---------------------------------------------------------------------------
#  WENO face state for one variable.
#    %rax : pointer to s0 of the variable (cell c-2)
#    %rdi : destination for left[c][k]  (written at (%rdi))
#    %rsi : destination for right[c][k] (written at (%rsi))
#    results (after blackness and flattening) :
#       left  -> %xmm15 , right -> %xmm14
# ---------------------------------------------------------------------------
        .macro WENO
        movsd   0(%rax), %xmm0              # s0
        movsd   56(%rax), %xmm1             # s1
        movsd   112(%rax), %xmm2            # s2
        movsd   168(%rax), %xmm3            # s3
        movsd   224(%rax), %xmm4            # s4

        # ---- beta1 -------------------------------------------------------
        movaps  %xmm0, %xmm5
        movaps  %xmm1, %xmm6
        mulsd   LCTWO(%rip), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm2, %xmm5
        movaps  %xmm0, %xmm6
        movaps  %xmm1, %xmm7
        mulsd   LCFOUR(%rip), %xmm7
        subsd   %xmm7, %xmm6
        movaps  %xmm2, %xmm7
        mulsd   LCTHREE(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movaps  %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   LCTHIRT(%rip), %xmm7
        movaps  %xmm6, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   LCQUART(%rip), %xmm8
        addsd   %xmm8, %xmm7                # b1

        # ---- beta2 ------------------------------------------------------
        movaps  %xmm1, %xmm5
        movaps  %xmm2, %xmm6
        mulsd   LCTWO(%rip), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm3, %xmm5
        movaps  %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        movaps  %xmm5, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   LCTHIRT(%rip), %xmm8
        movaps  %xmm6, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   LCQUART(%rip), %xmm9
        addsd   %xmm9, %xmm8                # b2

        # ---- beta3 ------------------------------------------------------
        movaps  %xmm2, %xmm5
        movaps  %xmm3, %xmm6
        mulsd   LCTWO(%rip), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        movaps  %xmm2, %xmm6
        mulsd   LCTHREE(%rip), %xmm6
        movaps  %xmm3, %xmm9
        mulsd   LCFOUR(%rip), %xmm9
        subsd   %xmm9, %xmm6
        addsd   %xmm4, %xmm6
        movaps  %xmm5, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   LCTHIRT(%rip), %xmm9
        movaps  %xmm6, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   LCQUART(%rip), %xmm10
        addsd   %xmm10, %xmm9               # b3

        # ---- tau and c1,c2,c3 -------------------------------------------
        movaps  %xmm7, %xmm10
        subsd   %xmm9, %xmm10
        andpd   LCABS(%rip), %xmm10         # tau

        movaps  %xmm7, %xmm11
        addsd   LCSMAL36(%rip), %xmm11
        movaps  %xmm10, %xmm5
        divsd   %xmm11, %xmm5
        addsd   LCONE(%rip), %xmm5
        movaps  %xmm5, %xmm11               # c1

        movaps  %xmm8, %xmm12
        addsd   LCSMAL36(%rip), %xmm12
        movaps  %xmm10, %xmm5
        divsd   %xmm12, %xmm5
        addsd   LCONE(%rip), %xmm5
        movaps  %xmm5, %xmm12               # c2

        movaps  %xmm9, %xmm13
        addsd   LCSMAL36(%rip), %xmm13
        movaps  %xmm10, %xmm5
        divsd   %xmm13, %xmm5
        addsd   LCONE(%rip), %xmm5
        movaps  %xmm5, %xmm13               # c3

        # ---- right state -----------------------------------------------
        movaps  %xmm11, %xmm5
        mulsd   LCPT1(%rip), %xmm5
        movaps  %xmm12, %xmm6
        mulsd   LCPT6(%rip), %xmm6
        movaps  %xmm13, %xmm7
        mulsd   LCPT3(%rip), %xmm7
        movaps  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8                # sum of right weights

        movaps  %xmm0, %xmm9
        mulsd   LCTWO(%rip), %xmm9
        movaps  %xmm1, %xmm10
        mulsd   LCSEVEN(%rip), %xmm10
        subsd   %xmm10, %xmm9
        movaps  %xmm2, %xmm10
        mulsd   LCELEVEN(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   LCSIX(%rip), %xmm9
        mulsd   %xmm5, %xmm9
        movaps  %xmm9, %xmm14               # w1*R1

        xorpd   %xmm9, %xmm9
        subsd   %xmm1, %xmm9
        movaps  %xmm2, %xmm10
        mulsd   LCFIVE(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movaps  %xmm3, %xmm10
        mulsd   LCTWO(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   LCSIX(%rip), %xmm9
        mulsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm14

        movaps  %xmm2, %xmm9
        mulsd   LCTWO(%rip), %xmm9
        movaps  %xmm3, %xmm10
        mulsd   LCFIVE(%rip), %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm4, %xmm9
        divsd   LCSIX(%rip), %xmm9
        mulsd   %xmm7, %xmm9
        addsd   %xmm9, %xmm14
        divsd   %xmm8, %xmm14               # r

        # ---- left state -------------------------------------------------
        movaps  %xmm11, %xmm5
        mulsd   LCPT3(%rip), %xmm5
        movaps  %xmm12, %xmm6
        mulsd   LCPT6(%rip), %xmm6
        movaps  %xmm13, %xmm7
        mulsd   LCPT1(%rip), %xmm7
        movaps  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8                # sum of left weights

        xorpd   %xmm9, %xmm9
        subsd   %xmm0, %xmm9
        movaps  %xmm1, %xmm10
        mulsd   LCFIVE(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movaps  %xmm2, %xmm10
        mulsd   LCTWO(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   LCSIX(%rip), %xmm9
        mulsd   %xmm5, %xmm9
        movaps  %xmm9, %xmm15               # w1*L1

        movaps  %xmm1, %xmm9
        mulsd   LCTWO(%rip), %xmm9
        movaps  %xmm2, %xmm10
        mulsd   LCFIVE(%rip), %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm3, %xmm9
        divsd   LCSIX(%rip), %xmm9
        mulsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm15

        movaps  %xmm2, %xmm9
        mulsd   LCELEVEN(%rip), %xmm9
        movaps  %xmm3, %xmm10
        mulsd   LCSEVEN(%rip), %xmm10
        subsd   %xmm10, %xmm9
        movaps  %xmm4, %xmm10
        mulsd   LCTWO(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   LCSIX(%rip), %xmm9
        mulsd   %xmm7, %xmm9
        addsd   %xmm9, %xmm15
        divsd   %xmm8, %xmm15               # l

        # ---- flattening: l <- flat*l + (1-flat)*s2 (same for r) ----------
        movsd   FLAT(%rsp), %xmm9
        movsd   LCONE(%rip), %xmm10
        subsd   %xmm9, %xmm10               # 1-flat

        movaps  %xmm15, %xmm11
        mulsd   %xmm9, %xmm11
        movaps  %xmm2, %xmm12
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm11
        movaps  %xmm11, %xmm15              # l

        movaps  %xmm14, %xmm11
        mulsd   %xmm9, %xmm11
        mulsd   %xmm2, %xmm10               # (1-flat)*s2 (xmm10 still holds 1-flat)
        addsd   %xmm11, %xmm10
        movaps  %xmm10, %xmm14              # r

        # ---- blackness : (r - s2)*(s2 - l) <= 0 --------------------------
        movaps  %xmm14, %xmm10
        subsd   %xmm2, %xmm10
        movaps  %xmm2, %xmm11
        subsd   %xmm15, %xmm11
        mulsd   %xmm11, %xmm10
        xorpd   %xmm12, %xmm12
        ucomisd %xmm12, %xmm10
        ja      .Lbkn\@
        movaps  %xmm2, %xmm14
        movaps  %xmm2, %xmm15
.Lbkn\@:
        movsd   %xmm15, (%rdi)              # left[c][k]
        movsd   %xmm14, (%rsi)              # right[c][k]
        .endm

# ===========================================================================
        .text
        .p2align 4
        .globl ni_faceflux
        .type ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $TMAX, %rsp

        # arguments:  %rdi n  %rsi q  %rdx shock  %rcx hybrid
        #             %xmm0 tiny  %xmm1 smalldens  %xmm2 smallpres  %xmm3 cvisc
        #             %r8 flux
        movsd   %xmm0, TINY(%rsp)
        movsd   %xmm1, SMALLD(%rsp)
        movsd   %xmm2, SMALLP(%rsp)
        movsd   %xmm3, CVIS(%rsp)
        movq    %rcx, HYB(%rsp)

        leaq    112(%rsi), %r12             # base of cell c = -1
        leaq    -8(%rdx), %r14              # &shock[c] (c = -1 at start, never read)
        leaq    -40(%r8), %r13              # &flux[5*c] (c = -1 at start, never written)
        leaq    2(%rdi), %rbx               # number of loop iterations: n + 2
        leaq    LBUF(%rsp), %r8
        leaq    RBUF(%rsp), %r9
        leaq    PBUF(%rsp), %r10
        xorl    %r15d, %r15d                # first iteration flag

# ---------------------------------------------------------------------------
.Lnext:
        # ---------------- flattening coefficient for cell c ----------------
        movsd   88(%r12), %xmm0             # p[c+1]
        movsd   -24(%r12), %xmm1            # p[c-1]
        subsd   %xmm1, %xmm0
        andpd   LCABS(%rip), %xmm0          # d1
        movsd   144(%r12), %xmm2            # p[c+2]
        movsd   -80(%r12), %xmm3            # p[c-2]
        subsd   %xmm3, %xmm2
        andpd   LCABS(%rip), %xmm2          # d2

        movaps  %xmm2, %xmm4
        maxsd   LCSMAL99(%rip), %xmm4       # max(d2, 1e-99)
        movaps  %xmm0, %xmm5
        divsd   %xmm4, %xmm5                # b

        movsd   40(%r12), %xmm6             # gamma[c]
        mulsd   32(%r12), %xmm6             # gamma[c]*p[c]
        movaps  %xmm0, %xmm7
        divsd   %xmm6, %xmm7                # z

        movsd   LC085(%rip), %xmm8
        subsd   %xmm5, %xmm8
        divsd   LCPT1(%rip), %xmm8          # (0.85 - b)/0.10
        minsd   LCONE(%rip), %xmm8
        maxsd   LCZERO(%rip), %xmm8         # a

        movsd   LCONE(%rip), %xmm9          # g = 1
        movsd   64(%r12), %xmm10            # u[c+1]
        movsd   8(%r12), %xmm11             # u[c]
        ucomisd %xmm10, %xmm11              # u[c] ? u[c+1]
        jbe     .Lnoshock
        movsd   LC075(%rip), %xmm10
        subsd   %xmm7, %xmm10
        divsd   LCHALF(%rip), %xmm10        # (0.75 - z)/0.50
        minsd   LCONE(%rip), %xmm10
        maxsd   %xmm8, %xmm10
        movaps  %xmm10, %xmm9
.Lnoshock:
        minsd   LCONE(%rip), %xmm9          # min(1, g)
        movsd   %xmm9, FLAT(%rsp)

        # ---------------- WENO face states for k = 0..6 -------------------
        leaq    -112(%r12), %rax            # s0 of variable 0
        movq    %r8, %rdi
        movq    %r9, %rsi
        WENO
        addq    $8, %rax
        addq    $8, %rdi
        addq    $8, %rsi
        WENO
        addq    $8, %rax
        addq    $8, %rdi
        addq    $8, %rsi
        WENO
        addq    $8, %rax
        addq    $8, %rdi
        addq    $8, %rsi
        WENO
        addq    $8, %rax
        addq    $8, %rdi
        addq    $8, %rsi
        WENO
        addq    $8, %rax
        addq    $8, %rdi
        addq    $8, %rsi
        WENO
        addq    $8, %rax
        addq    $8, %rdi
        addq    $8, %rsi
        WENO

        # ---------------- minimums for density / pressure ----------------
        movsd   (%r8), %xmm0
        maxsd   SMALLD(%rsp), %xmm0
        movsd   %xmm0, (%r8)
        movsd   32(%r8), %xmm0
        maxsd   SMALLP(%rsp), %xmm0
        movsd   %xmm0, 32(%r8)

        movsd   (%r9), %xmm0
        maxsd   SMALLD(%rsp), %xmm0
        movsd   %xmm0, (%r9)
        movsd   32(%r9), %xmm0
        maxsd   SMALLP(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)

        # ---------------- Riemann flux of face f = c ---------------------
        test    %r15, %r15
        jz      .Lnocface

        # L = right[c-1] (PBUF, %r10), R = left[c] (LBUF, %r8)
        movsd   0(%r10), %xmm0              # rho_L
        movsd   0(%r8), %xmm1               # rho_R
        movsd   32(%r10), %xmm2             # p_L
        movsd   32(%r8), %xmm3              # p_R
        movaps  %xmm0, %xmm4
        minsd   %xmm1, %xmm4
        minsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4
        movsd   TINY(%rsp), %xmm5
        ucomisd %xmm5, %xmm4
        jb      .Lzero

        # sound speeds
        movsd   40(%r10), %xmm0             # gamma_L
        mulsd   32(%r10), %xmm0
        divsd   0(%r10), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, CLV(%rsp)
        movsd   40(%r8), %xmm1              # gamma_R
        mulsd   32(%r8), %xmm1
        divsd   0(%r8), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   %xmm1, CRV(%rsp)

        # SL, SR
        movsd   8(%r10), %xmm2
        subsd   %xmm0, %xmm2
        movsd   8(%r8), %xmm3
        subsd   %xmm1, %xmm3
        movaps  %xmm2, %xmm4
        minsd   %xmm3, %xmm4
        movsd   %xmm4, SLV(%rsp)

        movsd   8(%r10), %xmm5
        addsd   %xmm0, %xmm5
        movsd   8(%r8), %xmm6
        addsd   %xmm1, %xmm6
        movaps  %xmm5, %xmm7
        maxsd   %xmm6, %xmm7
        movsd   %xmm7, SRV(%rsp)

        # U_L
        movsd   0(%r10), %xmm0
        movsd   %xmm0, UL0(%rsp)
        movsd   8(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, UL1(%rsp)
        movsd   16(%r10), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, UL2(%rsp)
        movsd   24(%r10), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, UL3(%rsp)
        movsd   8(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm4
        mulsd   %xmm0, %xmm4
        mulsd   LCHALF(%rip), %xmm4
        addsd   48(%r10), %xmm4
        movsd   %xmm4, UL4(%rsp)

        # U_R
        movsd   0(%r8), %xmm0
        movsd   %xmm0, UR0(%rsp)
        movsd   8(%r8), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, UR1(%rsp)
        movsd   16(%r8), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, UR2(%rsp)
        movsd   24(%r8), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, UR3(%rsp)
        movsd   8(%r8), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%r8), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%r8), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm4
        mulsd   %xmm0, %xmm4
        mulsd   LCHALF(%rip), %xmm4
        addsd   48(%r8), %xmm4
        movsd   %xmm4, UR4(%rsp)

        # F_L
        movsd   UL0(%rsp), %xmm0
        mulsd   8(%r10), %xmm0
        movsd   %xmm0, FL0(%rsp)
        movsd   UL1(%rsp), %xmm0
        mulsd   8(%r10), %xmm0
        addsd   32(%r10), %xmm0
        movsd   %xmm0, FL1(%rsp)
        movsd   UL2(%rsp), %xmm0
        mulsd   8(%r10), %xmm0
        movsd   %xmm0, FL2(%rsp)
        movsd   UL3(%rsp), %xmm0
        mulsd   8(%r10), %xmm0
        movsd   %xmm0, FL3(%rsp)
        movsd   UL4(%rsp), %xmm0
        addsd   32(%r10), %xmm0
        mulsd   8(%r10), %xmm0
        movsd   %xmm0, FL4(%rsp)

        # F_R
        movsd   UR0(%rsp), %xmm0
        mulsd   8(%r8), %xmm0
        movsd   %xmm0, FR0(%rsp)
        movsd   UR1(%rsp), %xmm0
        mulsd   8(%r8), %xmm0
        addsd   32(%r8), %xmm0
        movsd   %xmm0, FR1(%rsp)
        movsd   UR2(%rsp), %xmm0
        mulsd   8(%r8), %xmm0
        movsd   %xmm0, FR2(%rsp)
        movsd   UR3(%rsp), %xmm0
        mulsd   8(%r8), %xmm0
        movsd   %xmm0, FR3(%rsp)
        movsd   UR4(%rsp), %xmm0
        addsd   32(%r8), %xmm0
        mulsd   8(%r8), %xmm0
        movsd   %xmm0, FR4(%rsp)

        # ---------------- select the wave pattern -----------------------
        movq    HYB(%rsp), %rcx
        test    %rcx, %rcx
        je      .Lstd
        movq    0(%r14), %rax
        orq     8(%r14), %rax
        je      .Lstd

        # ---------------- hybrid pattern -------------------------------
        xorpd   %xmm0, %xmm0
        movsd   SLV(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        ja      .LsetFL                     # SL > 0
        movsd   SRV(%rsp), %xmm2
        ucomisd %xmm0, %xmm2
        jb      .LsetFR                     # SR < 0

        # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
        movsd   SRV(%rsp), %xmm3
        mulsd   SLV(%rsp), %xmm3            # SR*SL
        movsd   SRV(%rsp), %xmm4
        subsd   SLV(%rsp), %xmm4            # SR - SL
        movsd   %xmm4, DEN(%rsp)

        movsd   FL0(%rsp), %xmm5
        mulsd   SRV(%rsp), %xmm5
        movsd   FR0(%rsp), %xmm6
        mulsd   SLV(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        movsd   UR0(%rsp), %xmm6
        subsd   UL0(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, FV0(%rsp)

        movsd   FL1(%rsp), %xmm5
        mulsd   SRV(%rsp), %xmm5
        movsd   FR1(%rsp), %xmm6
        mulsd   SLV(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        movsd   UR1(%rsp), %xmm6
        subsd   UL1(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, FV1(%rsp)

        movsd   FL2(%rsp), %xmm5
        mulsd   SRV(%rsp), %xmm5
        movsd   FR2(%rsp), %xmm6
        mulsd   SLV(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        movsd   UR2(%rsp), %xmm6
        subsd   UL2(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, FV2(%rsp)

        movsd   FL3(%rsp), %xmm5
        mulsd   SRV(%rsp), %xmm5
        movsd   FR3(%rsp), %xmm6
        mulsd   SLV(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        movsd   UR3(%rsp), %xmm6
        subsd   UL3(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, FV3(%rsp)

        movsd   FL4(%rsp), %xmm5
        mulsd   SRV(%rsp), %xmm5
        movsd   FR4(%rsp), %xmm6
        mulsd   SLV(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        movsd   UR4(%rsp), %xmm6
        subsd   UL4(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, FV4(%rsp)

        jmp     .Lvisc

        # ---------------- standard pattern ------------------------------
.Lstd:
        xorpd   %xmm0, %xmm0
        movsd   SLV(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jae     .LsetFL                     # SL >= 0
        movsd   SRV(%rsp), %xmm2
        ucomisd %xmm0, %xmm2
        jb      .LsetFR                     # SR < 0

        # ---- two shock contact wave solver ----------------------------
        movsd   SLV(%rsp), %xmm0
        subsd   8(%r10), %xmm0
        mulsd   0(%r10), %xmm0
        movsd   %xmm0, T1(%rsp)             # lm

        movsd   SRV(%rsp), %xmm1
        subsd   8(%r8), %xmm1
        mulsd   0(%r8), %xmm1
        movsd   %xmm1, T2(%rsp)             # rm

        movaps  %xmm1, %xmm2
        mulsd   8(%r8), %xmm2               # rm*u_R
        movsd   T1(%rsp), %xmm3
        mulsd   8(%r10), %xmm3              # lm*u_L
        subsd   %xmm3, %xmm2
        addsd   32(%r10), %xmm2
        subsd   32(%r8), %xmm2
        movaps  %xmm1, %xmm4
        subsd   T1(%rsp), %xmm4
        divsd   %xmm4, %xmm2
        movsd   %xmm2, T3(%rsp)             # qs

        movaps  %xmm2, %xmm5
        subsd   8(%r10), %xmm5
        mulsd   T1(%rsp), %xmm5
        addsd   32(%r10), %xmm5
        movsd   %xmm5, T4(%rsp)             # ps

        # choose K and S
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm2
        jae     .LKL
        movq    %r8, %rdi                   # K = R
        leaq    UR0(%rsp), %rsi
        leaq    FR0(%rsp), %r11
        movsd   SRV(%rsp), %xmm6
        jmp     .LKdone
.LKL:
        movq    %r10, %rdi                  # K = L
        leaq    UL0(%rsp), %rsi
        leaq    FL0(%rsp), %r11
        movsd   SLV(%rsp), %xmm6
.LKdone:
        # nK = S-uK , dK = S-qs
        movaps  %xmm6, %xmm7
        subsd   8(%rdi), %xmm7
        movaps  %xmm6, %xmm8
        subsd   T3(%rsp), %xmm8

        # Us
        movsd   0(%rdi), %xmm9
        mulsd   %xmm7, %xmm9
        divsd   %xmm8, %xmm9                # Us0

        movaps  %xmm9, %xmm10
        mulsd   T3(%rsp), %xmm10            # Us1

        movsd   16(%rsi), %xmm11
        mulsd   %xmm7, %xmm11
        divsd   %xmm8, %xmm11               # Us2

        movsd   24(%rsi), %xmm12
        mulsd   %xmm7, %xmm12
        divsd   %xmm8, %xmm12               # Us3

        movsd   32(%rsi), %xmm13
        mulsd   %xmm7, %xmm13
        movsd   T4(%rsp), %xmm14
        mulsd   T3(%rsp), %xmm14
        addsd   %xmm14, %xmm13
        movsd   32(%rdi), %xmm15
        mulsd   8(%rdi), %xmm15
        subsd   %xmm15, %xmm13
        divsd   %xmm8, %xmm13               # Us4

        # F = F_K + S*(Us - U_K)
        movaps  %xmm9, %xmm0
        subsd   0(%rsi), %xmm0
        mulsd   %xmm6, %xmm0
        addsd   0(%r11), %xmm0
        movsd   %xmm0, FV0(%rsp)

        movaps  %xmm10, %xmm0
        subsd   8(%rsi), %xmm0
        mulsd   %xmm6, %xmm0
        addsd   8(%r11), %xmm0
        movsd   %xmm0, FV1(%rsp)

        movaps  %xmm11, %xmm0
        subsd   16(%rsi), %xmm0
        mulsd   %xmm6, %xmm0
        addsd   16(%r11), %xmm0
        movsd   %xmm0, FV2(%rsp)

        movaps  %xmm12, %xmm0
        subsd   24(%rsi), %xmm0
        mulsd   %xmm6, %xmm0
        addsd   24(%r11), %xmm0
        movsd   %xmm0, FV3(%rsp)

        movaps  %xmm13, %xmm0
        subsd   32(%rsi), %xmm0
        mulsd   %xmm6, %xmm0
        addsd   32(%r11), %xmm0
        movsd   %xmm0, FV4(%rsp)

        jmp     .Lvisc

        # ---------------- tiny degenerates to a zero flux -----------------
.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, FV0(%rsp)
        movsd   %xmm0, FV1(%rsp)
        movsd   %xmm0, FV2(%rsp)
        movsd   %xmm0, FV3(%rsp)
        movsd   %xmm0, FV4(%rsp)
        jmp     .Lvisc

        # ---------------- copy the appropriate flux -----------------------
.LsetFL:
        movsd   FL0(%rsp), %xmm0
        movsd   %xmm0, FV0(%rsp)
        movsd   FL1(%rsp), %xmm0
        movsd   %xmm0, FV1(%rsp)
        movsd   FL2(%rsp), %xmm0
        movsd   %xmm0, FV2(%rsp)
        movsd   FL3(%rsp), %xmm0
        movsd   %xmm0, FV3(%rsp)
        movsd   FL4(%rsp), %xmm0
        movsd   %xmm0, FV4(%rsp)
        jmp     .Lvisc

.LsetFR:
        movsd   FR0(%rsp), %xmm0
        movsd   %xmm0, FV0(%rsp)
        movsd   FR1(%rsp), %xmm0
        movsd   %xmm0, FV1(%rsp)
        movsd   FR2(%rsp), %xmm0
        movsd   %xmm0, FV2(%rsp)
        movsd   FR3(%rsp), %xmm0
        movsd   %xmm0, FV3(%rsp)
        movsd   FR4(%rsp), %xmm0
        movsd   %xmm0, FV4(%rsp)

        # ---------------- artificial viscosity and store flux -------------
.Lvisc:
        movsd   CVIS(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        je      .Lstore

        # nu = cvisc * max(u_A - u_B, 0)   A = cell c-1 , B = cell c
        movsd   -48(%r12), %xmm2
        subsd   8(%r12), %xmm2
        maxsd   %xmm1, %xmm2
        mulsd   %xmm0, %xmm2

        movsd   -56(%r12), %xmm3
        subsd   0(%r12), %xmm3
        mulsd   %xmm2, %xmm3
        addsd   FV0(%rsp), %xmm3
        movsd   %xmm3, FV0(%rsp)

        movsd   -56(%r12), %xmm3
        mulsd   -48(%r12), %xmm3
        movsd   0(%r12), %xmm4
        mulsd   8(%r12), %xmm4
        subsd   %xmm4, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   FV1(%rsp), %xmm3
        movsd   %xmm3, FV1(%rsp)

        movsd   -56(%r12), %xmm3
        mulsd   -40(%r12), %xmm3
        movsd   0(%r12), %xmm4
        mulsd   16(%r12), %xmm4
        subsd   %xmm4, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   FV2(%rsp), %xmm3
        movsd   %xmm3, FV2(%rsp)

        movsd   -56(%r12), %xmm3
        mulsd   -32(%r12), %xmm3
        movsd   0(%r12), %xmm4
        mulsd   24(%r12), %xmm4
        subsd   %xmm4, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   FV3(%rsp), %xmm3
        movsd   %xmm3, FV3(%rsp)

        # energy part
        movsd   -48(%r12), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   -40(%r12), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   -32(%r12), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm3
        mulsd   -56(%r12), %xmm3
        mulsd   LCHALF(%rip), %xmm3
        addsd   -8(%r12), %xmm3

        movsd   8(%r12), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%r12), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%r12), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm4
        mulsd   0(%r12), %xmm4
        mulsd   LCHALF(%rip), %xmm4
        addsd   48(%r12), %xmm4

        subsd   %xmm4, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   FV4(%rsp), %xmm3
        movsd   %xmm3, FV4(%rsp)

.Lstore:
        movsd   FV0(%rsp), %xmm0
        movsd   %xmm0, 0(%r13)
        movsd   FV1(%rsp), %xmm0
        movsd   %xmm0, 8(%r13)
        movsd   FV2(%rsp), %xmm0
        movsd   %xmm0, 16(%r13)
        movsd   FV3(%rsp), %xmm0
        movsd   %xmm0, 24(%r13)
        movsd   FV4(%rsp), %xmm0
        movsd   %xmm0, 32(%r13)

        # ---------------- advance to the next centre ---------------------
.Lnocface:
        movsd   (%r9), %xmm0
        movsd   %xmm0, (%r10)
        movsd   8(%r9), %xmm0
        movsd   %xmm0, 8(%r10)
        movsd   16(%r9), %xmm0
        movsd   %xmm0, 16(%r10)
        movsd   24(%r9), %xmm0
        movsd   %xmm0, 24(%r10)
        movsd   32(%r9), %xmm0
        movsd   %xmm0, 32(%r10)
        movsd   40(%r9), %xmm0
        movsd   %xmm0, 40(%r10)
        movsd   48(%r9), %xmm0
        movsd   %xmm0, 48(%r10)

        addq    $56, %r12
        addq    $40, %r13
        addq    $8, %r14
        movl    $1, %r15d
        decq    %rbx
        jnz     .Lnext

        addq    $TMAX, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size ni_faceflux, .-ni_faceflux

# ---------------------------------------------------------------------------
        .section .rodata
        .align 16
LCABS:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .align 8
LCZERO:   .double 0.0
LCONE:    .double 1.0
LCTWO:    .double 2.0
LCTHREE:  .double 3.0
LCFOUR:   .double 4.0
LCFIVE:   .double 5.0
LCSIX:    .double 6.0
LCSEVEN:  .double 7.0
LCELEVEN: .double 11.0
LCQUART:  .double 0.25
LCTHIRT:  .double 1.0833333333333333   # 13/12
LCPT1:    .double 0.1
LCPT3:    .double 0.3
LCPT6:    .double 0.6
LCHALF:   .double 0.5
LC085:    .double 0.85
LC075:    .double 0.75
LCSMAL99: .double 1e-99
LCSMAL36: .double 1e-36
