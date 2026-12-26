# spark_faceflux - x86-64 (SSE2 scalar), System V, AT&T syntax
#
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux)
#
# rdi=n rsi=q rdx=shock rcx=hybrid xmm0=tiny xmm1=smalldens xmm2=smallpres
# xmm3=cvisc r8=flux

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

# ---------------- stack frame layout (rsp relative) ----------------
    .set LS0, 0            # left state: rho,u,v,w,p,gamma,e   (face state L)
    .set LS1, 8
    .set LS2, 16
    .set LS3, 24
    .set LS4, 32
    .set LS5, 40
    .set LS6, 48
    .set RS0, 56           # right state (face state R)
    .set RS1, 64
    .set RS2, 72
    .set RS3, 80
    .set RS4, 88
    .set RS5, 96
    .set RS6, 104
    .set TINY, 112
    .set SDENS, 120
    .set SPRES, 128
    .set CVISC, 136
    .set SLV, 176
    .set SRV, 184
    .set QSV, 192
    .set PSV, 200
    .set ELV, 208
    .set ERV, 216
    .set SRSL, 224
    .set INVSLR, 232
    .set COEFA, 240        # flattening coef of cell f-1
    .set COEFB, 248        # flattening coef of cell f
    .set SSTV, 256         # HLLC S
    .set RSTV, 264         # rho_side * r
    .set TST4V, 272        # (ps*qs - p*u)/(S-qs)
    .set RLV, 280          # r = (S-u)/(S-qs)
    .set CLV, 288          # sound speed left
    .set CRV, 296          # sound speed right
    .set FRAMESZ, 304

# ---------------- constants ----------------
    .section .rodata
    .align 8
LC_one:      .double 1.0
LC_zero:     .double 0.0
LC_half:     .double 0.5
LC_q4:       .double 0.25
LC_p1:       .double 0.1
LC_p3:       .double 0.3
LC_p6:       .double 0.6
LC_p85:      .double 0.85
LC_p75:      .double 0.75
LC_1em99:    .double 1e-99
LC_1ep36:    .double 1e-36
LC_c13_12:   .double 1.0833333333333333
LC_three:    .double 3.0
LC_four:     .double 4.0
LC_five:     .double 5.0
LC_seven:    .double 7.0
LC_eleven:   .double 11.0
LC_six:      .double 6.0
LC_absmask:  .quad 0x7fffffffffffffff

# ---------------- macros ----------------

# FLATJ off: one j for the flattener. rsi = cell j base (var0).
# xmm15 = |abs| mask, xmm0 = running min (result).
.macro FLATJ off
    lea  \off(%rdi), %rsi
    movsd 88(%rsi), %xmm1            # p(j+1)
    subsd -24(%rsi), %xmm1           # - p(j-1)
    movsd %xmm1, %xmm3
    andpd %xmm15, %xmm3              # d
    movsd 144(%rsi), %xmm2           # p(j+2)
    subsd -80(%rsi), %xmm2           # - p(j-2)
    andpd %xmm15, %xmm2
    maxsd LC_1em99(%rip), %xmm2      # denominator >= 1e-99
    movsd %xmm3, %xmm1
    divsd %xmm2, %xmm1               # beta
    movsd 40(%rsi), %xmm4            # gamma_j
    mulsd 32(%rsi), %xmm4            # gamma_j * p_j
    divsd %xmm4, %xmm3               # z
    movsd 64(%rsi), %xmm5            # u(j+1)
    comisd -48(%rsi), %xmm5          # cmp with u(j-1)
    jae 90f
    movsd LC_p85(%rip), %xmm6
    subsd %xmm1, %xmm6               # 0.85 - beta
    divsd LC_p1(%rip), %xmm6         # /0.1
    maxsd LC_zero(%rip), %xmm6       # clamp low
    minsd LC_one(%rip), %xmm6        # clamp high
    movsd LC_p75(%rip), %xmm7
    subsd %xmm3, %xmm7               # 0.75 - z
    divsd LC_half(%rip), %xmm7       # /0.5
    minsd LC_one(%rip), %xmm7        # cap at 1
    maxsd %xmm7, %xmm6               # val = max
    jmp 91f
90:
    movsd LC_one(%rip), %xmm6
91:
    minsd %xmm6, %xmm0
.endm

# CHKZ m: zero-flux trigger check for one quantity
.macro CHKZ m
    movsd \m, %xmm6
    comisd LC_zero(%rip), %xmm6
    jbe 7f                           # <=0: not a trigger
    comisd TINY(%rsp), %xmm6
    jb .Lzeroflux                    # 0 < x < tiny: flux = 0
7:
.endm

# RIEM_APPLY c foff : xmm0=UL, xmm1=UR, xmm2=FL, xmm3=FR, mode in r11d
# mode 0: FL   1: FR   2: HLL   3: HLLC-left   4: HLLC-right
.macro RIEM_APPLY c foff
    testl %r11d, %r11d
    jz   51\@
    cmpl $1, %r11d
    je   52\@
    cmpl $2, %r11d
    je   53\@
    cmpl $3, %r11d
    je   61\@
    # ---- mode 4 : HLLC on right state ----
    .if \c == 0
        movsd RSTV(%rsp), %xmm5
    .elseif \c == 1
        movsd RSTV(%rsp), %xmm5
        mulsd QSV(%rsp), %xmm5
    .elseif \c == 2
        movsd RSTV(%rsp), %xmm5
        mulsd RS2(%rsp), %xmm5
    .elseif \c == 3
        movsd RSTV(%rsp), %xmm5
        mulsd RS3(%rsp), %xmm5
    .else
        movsd ERV(%rsp), %xmm5
        mulsd RLV(%rsp), %xmm5
        addsd TST4V(%rsp), %xmm5
    .endif
    movsd SSTV(%rsp), %xmm4
    subsd %xmm1, %xmm5               # Ustar - UR
    mulsd %xmm5, %xmm4
    addsd %xmm3, %xmm4               # FR + S*(Ustar-UR)
    jmp 55\@
61\@:
    # ---- mode 3 : HLLC on left state ----
    .if \c == 0
        movsd RSTV(%rsp), %xmm5
    .elseif \c == 1
        movsd RSTV(%rsp), %xmm5
        mulsd QSV(%rsp), %xmm5
    .elseif \c == 2
        movsd RSTV(%rsp), %xmm5
        mulsd LS2(%rsp), %xmm5
    .elseif \c == 3
        movsd RSTV(%rsp), %xmm5
        mulsd LS3(%rsp), %xmm5
    .else
        movsd ELV(%rsp), %xmm5
        mulsd RLV(%rsp), %xmm5
        addsd TST4V(%rsp), %xmm5
    .endif
    movsd SSTV(%rsp), %xmm4
    subsd %xmm0, %xmm5               # Ustar - UL
    mulsd %xmm5, %xmm4
    addsd %xmm2, %xmm4               # FL + S*(Ustar-UL)
55\@:
    movsd %xmm4, \foff(%rbp)
    jmp 59\@
51\@:
    movsd %xmm2, \foff(%rbp)         # FL
    jmp 59\@
52\@:
    movsd %xmm3, \foff(%rbp)         # FR
    jmp 59\@
53\@:
    # HLL: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
    movsd SRV(%rsp), %xmm4
    mulsd %xmm2, %xmm4
    movsd SLV(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    subsd %xmm0, %xmm1
    movsd SRSL(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    mulsd INVSLR(%rsp), %xmm4
    movsd %xmm4, \foff(%rbp)
59\@:
.endm

# ---------------- code ----------------
    .text

# coef_calc: rdi = &var0 of cell c ; rax = return label ; result xmm0
coef_calc:
    movsd LC_one(%rip), %xmm0
    movsd LC_absmask(%rip), %xmm15
    FLATJ -56                        # j = c-1
    FLATJ 0                          # j = c
    FLATJ 56                         # j = c+1
    jmp *%rax

# weno_reco: rsi = &s0 (var v of cell c-2), xmm0 = flattening coef of cell c,
#            rdx = v ; rax = return label
# out: xmm0 = right-face value, xmm1 = left-face value (mixed, flipped, clamped)
weno_reco:
    movsd (%rsi), %xmm1              # s0
    movsd 56(%rsi), %xmm2            # s1
    movsd 112(%rsi), %xmm3           # s2
    movsd 168(%rsi), %xmm4           # s3
    movsd 224(%rsi), %xmm5           # s4

    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6               # 2s1
    movsd %xmm1, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm1, %xmm8
    subsd %xmm6, %xmm8
    subsd %xmm6, %xmm8               # s0-4s1
    movsd %xmm3, %xmm9
    mulsd LC_three(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    mulsd LC_c13_12(%rip), %xmm7
    mulsd LC_q4(%rip), %xmm8
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10              # b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6               # 2s2
    movsd %xmm2, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm2, %xmm8
    subsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd LC_c13_12(%rip), %xmm7
    mulsd LC_q4(%rip), %xmm8
    movsd %xmm7, %xmm11
    addsd %xmm8, %xmm11              # b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd %xmm4, %xmm6
    addsd %xmm4, %xmm6               # 2s3
    movsd %xmm3, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm3, %xmm8
    mulsd LC_three(%rip), %xmm8      # 3s2
    movsd %xmm4, %xmm9
    mulsd LC_four(%rip), %xmm9       # 4s3
    subsd %xmm9, %xmm8
    addsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    mulsd LC_c13_12(%rip), %xmm7
    mulsd LC_q4(%rip), %xmm8
    movsd %xmm7, %xmm12
    addsd %xmm8, %xmm12              # b3

    # tau = |b1-b3|
    movsd %xmm10, %xmm9
    subsd %xmm12, %xmm9
    movsd LC_absmask(%rip), %xmm15
    andpd %xmm15, %xmm9              # tau

    # c_k = 1 + tau/(b_k+1e-36)
    movsd %xmm10, %xmm6
    addsd LC_1ep36(%rip), %xmm6
    movsd %xmm9, %xmm13
    divsd %xmm6, %xmm13
    addsd LC_one(%rip), %xmm13       # c1
    movsd %xmm11, %xmm6
    addsd LC_1ep36(%rip), %xmm6
    movsd %xmm9, %xmm14
    divsd %xmm6, %xmm14
    addsd LC_one(%rip), %xmm14       # c2
    movsd %xmm12, %xmm6
    addsd LC_1ep36(%rip), %xmm6
    divsd %xmm6, %xmm9
    addsd LC_one(%rip), %xmm9        # c3

    # right-face value: weights 0.1c1, 0.6c2, 0.3c3
    # num_r = xmm10, den_r = xmm11, num_l = xmm12, den_l = xmm15
    # A_r = (2s0-7s1+11s2)/6
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd LC_seven(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd LC_eleven(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd LC_six(%rip), %xmm6
    movsd %xmm13, %xmm7
    mulsd LC_p1(%rip), %xmm7
    addsd %xmm7, %xmm11
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm10
    # B_r = (-s1+5s2+2s3)/6
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6               # 2s3
    movsd %xmm2, %xmm7
    mulsd LC_five(%rip), %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm2, %xmm6
    divsd LC_six(%rip), %xmm6
    movsd %xmm14, %xmm7
    mulsd LC_p6(%rip), %xmm7
    addsd %xmm7, %xmm11
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm10
    # C_r = (2s2+5s3-s4)/6
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6               # 2s2
    movsd %xmm4, %xmm7
    mulsd LC_five(%rip), %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm5, %xmm6
    divsd LC_six(%rip), %xmm6
    movsd %xmm9, %xmm7
    mulsd LC_p3(%rip), %xmm7
    addsd %xmm7, %xmm11
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm10
    # A_l = (-s0+5s1+2s2)/6
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6               # 2s2
    movsd %xmm2, %xmm7
    mulsd LC_five(%rip), %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm1, %xmm6
    divsd LC_six(%rip), %xmm6
    movsd %xmm13, %xmm7
    mulsd LC_p3(%rip), %xmm7
    addsd %xmm7, %xmm15
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm12
    # B_l = (2s1+5s2-s3)/6
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6               # 2s1
    movsd %xmm3, %xmm7
    mulsd LC_five(%rip), %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm4, %xmm6
    divsd LC_six(%rip), %xmm6
    movsd %xmm14, %xmm7
    mulsd LC_p6(%rip), %xmm7
    addsd %xmm7, %xmm15
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm12
    # C_l = (11s2-7s3+2s4)/6
    movsd %xmm3, %xmm6
    mulsd LC_eleven(%rip), %xmm6
    movsd %xmm4, %xmm7
    mulsd LC_seven(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    addsd %xmm5, %xmm7               # 2s4
    addsd %xmm7, %xmm6
    divsd LC_six(%rip), %xmm6
    movsd %xmm9, %xmm7
    mulsd LC_p1(%rip), %xmm7
    addsd %xmm7, %xmm15
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm12

    divsd %xmm11, %xmm10             # right raw
    divsd %xmm15, %xmm12             # left raw

    # mix with cell value: coef*value + (1-coef)*s2
    movsd LC_one(%rip), %xmm7
    subsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7               # (1-coef)*s2
    movsd %xmm0, %xmm6
    mulsd %xmm10, %xmm6
    addsd %xmm7, %xmm6               # right
    movsd %xmm0, %xmm8
    mulsd %xmm12, %xmm8
    addsd %xmm7, %xmm8               # left

    # if (right-s2)*(s2-left) <= 0 : both = s2
    movsd %xmm6, %xmm10
    subsd %xmm3, %xmm10
    movsd %xmm3, %xmm11
    subsd %xmm8, %xmm11
    mulsd %xmm11, %xmm10
    comisd LC_zero(%rip), %xmm10
    ja 1f
    movsd %xmm3, %xmm6
    movsd %xmm3, %xmm8
1:
    # clamps: v==0 -> smalldens ; v==4 -> smallpres
    testq %rdx, %rdx
    jnz 2f
    maxsd SDENS(%rsp), %xmm6
    maxsd SDENS(%rsp), %xmm8
    jmp 3f
2:
    cmpq $4, %rdx
    jne 3f
    maxsd SPRES(%rsp), %xmm6
    maxsd SPRES(%rsp), %xmm8
3:
    movsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    jmp *%rax

# ---------------- main ----------------
spark_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $FRAMESZ, %rsp

    movq %rcx, %r15                  # hybrid
    movsd %xmm0, TINY(%rsp)
    movsd %xmm1, SDENS(%rsp)
    movsd %xmm2, SPRES(%rsp)
    movsd %xmm3, CVISC(%rsp)
    movq %rdi, %r13                  # n
    movq %rsi, %r12                  # q
    movq %rdx, %r14                  # shock
    movq %r8, %rbp                   # flux
    leaq 224(%r12), %rcx             # q + 56*4 : base of cell f (f=0)
    xorl %ebx, %ebx                  # f = 0

.Lface_loop:
    # ---- step 1: flattening coefficients of cells f-1 and f ----
    leaq -56(%rcx), %rdi
    leaq .LcoefA(%rip), %rax
    jmp coef_calc
.LcoefA:
    movsd %xmm0, COEFA(%rsp)
    movq %rcx, %rdi
    leaq .LcoefB(%rip), %rax
    jmp coef_calc
.LcoefB:
    movsd %xmm0, COEFB(%rsp)

    # ---- step 2: WENO reconstruction of both cells (7 variables) ----
    xorl %r10d, %r10d
.Lreco:
    # left state = right-face value of cell f-1
    leaq -168(%rcx,%r10,8), %rsi     # s0 = cell f-3
    movq %r10, %rdx
    movsd COEFA(%rsp), %xmm0
    leaq .LrecoL(%rip), %rax
    jmp weno_reco
.LrecoL:
    movsd %xmm0, (%rsp,%r10,8)
    # right state = left-face value of cell f
    leaq -112(%rcx,%r10,8), %rsi     # s0 = cell f-2
    movq %r10, %rdx
    movsd COEFB(%rsp), %xmm0
    leaq .LrecoR(%rip), %rax
    jmp weno_reco
.LrecoR:
    movsd %xmm1, 56(%rsp,%r10,8)
    incq %r10
    cmpq $7, %r10
    jl .Lreco

    # total energies of both face states
    movsd LS1(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    movsd LS2(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd LS3(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd LS0(%rsp), %xmm6
    mulsd LC_half(%rip), %xmm6
    addsd LS6(%rsp), %xmm6
    movsd %xmm6, ELV(%rsp)
    movsd RS1(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    movsd RS2(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd RS3(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd RS0(%rsp), %xmm6
    mulsd LC_half(%rip), %xmm6
    addsd RS6(%rsp), %xmm6
    movsd %xmm6, ERV(%rsp)

    # sound speeds (Davis)
    movsd LS5(%rsp), %xmm6
    mulsd LS4(%rsp), %xmm6
    divsd LS0(%rsp), %xmm6
    sqrtsd %xmm6, %xmm6
    movsd %xmm6, CLV(%rsp)
    movsd RS5(%rsp), %xmm6
    mulsd RS4(%rsp), %xmm6
    divsd RS0(%rsp), %xmm6
    sqrtsd %xmm6, %xmm6
    movsd %xmm6, CRV(%rsp)

    # SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR)
    movsd LS1(%rsp), %xmm6
    subsd CLV(%rsp), %xmm6
    movsd RS1(%rsp), %xmm7
    subsd CRV(%rsp), %xmm7
    minsd %xmm7, %xmm6
    movsd %xmm6, SLV(%rsp)
    movsd LS1(%rsp), %xmm6
    addsd CLV(%rsp), %xmm6
    movsd RS1(%rsp), %xmm7
    addsd CRV(%rsp), %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm6, SRV(%rsp)

    movsd SRV(%rsp), %xmm6
    mulsd SLV(%rsp), %xmm6
    movsd %xmm6, SRSL(%rsp)
    movsd SRV(%rsp), %xmm6
    subsd SLV(%rsp), %xmm6
    movsd LC_one(%rip), %xmm7
    divsd %xmm6, %xmm7
    movsd %xmm7, INVSLR(%rsp)

    # ---- step 3: zero-flux check ----
    CHKZ LS0(%rsp)                   # rhoL
    CHKZ RS0(%rsp)                   # rhoR
    CHKZ LS4(%rsp)                   # pL
    CHKZ RS4(%rsp)                   # pR

    # ---- mode selection ----
    testq %r15, %r15
    jz .Lnshock
    movq (%r14,%rbx,8), %rax         # shock flag of cell f-1
    orq 8(%r14,%rbx,8), %rax         # shock flag of cell f
    jz .Lnshock
    # shock path: FL if SL>0, FR if SR<0, else HLL
    movsd SLV(%rsp), %xmm6
    comisd LC_zero(%rip), %xmm6
    ja .Lmode0
    movsd SRV(%rsp), %xmm6
    comisd LC_zero(%rip), %xmm6
    jb .Lmode1
    jmp .Lmode2
.Lnshock:
    # non-shock path: FL if SL>=0 else HLLC
    movsd SLV(%rsp), %xmm6
    comisd LC_zero(%rip), %xmm6
    jae .Lmode0
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
    #      / (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd SRV(%rsp), %xmm1
    subsd RS1(%rsp), %xmm1           # SR-uR
    movsd RS0(%rsp), %xmm2
    mulsd %xmm1, %xmm2               # rhoR*(SR-uR)
    movsd %xmm2, %xmm3
    mulsd RS1(%rsp), %xmm3           # rhoR*uR*(SR-uR)
    movsd SLV(%rsp), %xmm4
    subsd LS1(%rsp), %xmm4           # SL-uL
    movsd LS0(%rsp), %xmm5
    mulsd %xmm4, %xmm5               # rhoL*(SL-uL)
    movsd %xmm5, %xmm6
    mulsd LS1(%rsp), %xmm6           # rhoL*uL*(SL-uL)
    subsd %xmm5, %xmm2               # denominator
    subsd %xmm6, %xmm3
    addsd LS4(%rsp), %xmm3
    subsd RS4(%rsp), %xmm3
    divsd %xmm2, %xmm3               # qs
    movsd %xmm3, QSV(%rsp)
    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd QSV(%rsp), %xmm7
    subsd LS1(%rsp), %xmm7
    mulsd %xmm7, %xmm5
    addsd LS4(%rsp), %xmm5
    movsd %xmm5, PSV(%rsp)
    comisd LC_zero(%rip), %xmm3
    jae .Lmode3
    movsd SRV(%rsp), %xmm6
    comisd LC_zero(%rip), %xmm6
    jae .Lmode4
    jmp .Lmode1

.Lmode0:
    movl $0, %r11d
    jmp .Lriemann
.Lmode1:
    movl $1, %r11d
    jmp .Lriemann
.Lmode2:
    movl $2, %r11d
    jmp .Lriemann
.Lmode3:
    movl $3, %r11d
    movsd SLV(%rsp), %xmm6
    movsd %xmm6, SSTV(%rsp)
    movsd SLV(%rsp), %xmm8
    subsd LS1(%rsp), %xmm8           # SL-uL
    movsd SLV(%rsp), %xmm9
    subsd QSV(%rsp), %xmm9           # SL-qs
    divsd %xmm9, %xmm8               # r
    movsd %xmm8, RLV(%rsp)
    mulsd LS0(%rsp), %xmm8           # rhoL*r
    movsd %xmm8, RSTV(%rsp)
    movsd PSV(%rsp), %xmm10
    mulsd %xmm3, %xmm10              # ps*qs
    movsd LS1(%rsp), %xmm11
    mulsd LS4(%rsp), %xmm11          # pL*uL
    subsd %xmm11, %xmm10
    divsd %xmm9, %xmm10
    movsd %xmm10, TST4V(%rsp)
    jmp .Lriemann
.Lmode4:
    movl $4, %r11d
    movsd SRV(%rsp), %xmm6
    movsd %xmm6, SSTV(%rsp)
    movsd SRV(%rsp), %xmm8
    subsd RS1(%rsp), %xmm8           # SR-uR
    movsd SRV(%rsp), %xmm9
    subsd QSV(%rsp), %xmm9           # SR-qs
    divsd %xmm9, %xmm8               # r
    movsd %xmm8, RLV(%rsp)
    mulsd RS0(%rsp), %xmm8           # rhoR*r
    movsd %xmm8, RSTV(%rsp)
    movsd PSV(%rsp), %xmm10
    mulsd %xmm3, %xmm10              # ps*qs
    movsd RS1(%rsp), %xmm11
    mulsd RS4(%rsp), %xmm11          # pR*uR
    subsd %xmm11, %xmm10
    divsd %xmm9, %xmm10
    movsd %xmm10, TST4V(%rsp)
    jmp .Lriemann

.Lriemann:
    # component 0: mass
    movsd LS0(%rsp), %xmm0           # UL
    movsd RS0(%rsp), %xmm1           # UR
    movsd LS0(%rsp), %xmm2
    mulsd LS1(%rsp), %xmm2           # FL = rhoL*uL
    movsd RS0(%rsp), %xmm3
    mulsd RS1(%rsp), %xmm3
    RIEM_APPLY 0, 0
    # component 1: x-momentum
    movsd LS0(%rsp), %xmm0
    mulsd LS1(%rsp), %xmm0           # UL = rhoL*uL
    movsd RS0(%rsp), %xmm1
    mulsd RS1(%rsp), %xmm1
    movsd LS0(%rsp), %xmm2
    mulsd LS1(%rsp), %xmm2
    mulsd LS1(%rsp), %xmm2
    addsd LS4(%rsp), %xmm2           # FL = rhoL*uL^2 + pL
    movsd RS0(%rsp), %xmm3
    mulsd RS1(%rsp), %xmm3
    mulsd RS1(%rsp), %xmm3
    addsd RS4(%rsp), %xmm3
    RIEM_APPLY 1, 8
    # component 2: y-momentum
    movsd LS0(%rsp), %xmm0
    mulsd LS2(%rsp), %xmm0           # UL = rhoL*vL
    movsd %xmm0, %xmm2
    mulsd LS1(%rsp), %xmm2           # FL = rhoL*uL*vL
    movsd RS0(%rsp), %xmm1
    mulsd RS2(%rsp), %xmm1
    movsd %xmm1, %xmm3
    mulsd RS1(%rsp), %xmm3
    RIEM_APPLY 2, 16
    # component 3: z-momentum
    movsd LS0(%rsp), %xmm0
    mulsd LS3(%rsp), %xmm0
    movsd %xmm0, %xmm2
    mulsd LS1(%rsp), %xmm2
    movsd RS0(%rsp), %xmm1
    mulsd RS3(%rsp), %xmm1
    movsd %xmm1, %xmm3
    mulsd RS1(%rsp), %xmm3
    RIEM_APPLY 3, 24
    # component 4: energy
    movsd ELV(%rsp), %xmm0           # UL = EL
    movsd ERV(%rsp), %xmm1
    movsd ELV(%rsp), %xmm2
    addsd LS4(%rsp), %xmm2
    mulsd LS1(%rsp), %xmm2           # FL = (EL+pL)*uL
    movsd ERV(%rsp), %xmm3
    addsd RS4(%rsp), %xmm3
    mulsd RS1(%rsp), %xmm3
    RIEM_APPLY 4, 32
    jmp .Lvisc

.Lzeroflux:
    xorpd %xmm15, %xmm15
    movsd %xmm15, 0(%rbp)
    movsd %xmm15, 8(%rbp)
    movsd %xmm15, 16(%rbp)
    movsd %xmm15, 24(%rbp)
    movsd %xmm15, 32(%rbp)

    # ---- step 4: viscosity ----
.Lvisc:
    # nu = cvisc*max(uA-uB,0), A = cell f-1, B = cell f
    movsd CVISC(%rsp), %xmm0
    movsd -48(%rcx), %xmm1           # uA
    subsd 8(%rcx), %xmm1             # - uB
    maxsd LC_zero(%rip), %xmm1
    mulsd %xmm0, %xmm1               # nu
    # rho
    movsd -56(%rcx), %xmm2
    subsd (%rcx), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, 0(%rbp)
    # rho*u
    movsd -56(%rcx), %xmm2
    mulsd -48(%rcx), %xmm2
    movsd (%rcx), %xmm3
    mulsd 8(%rcx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, 8(%rbp)
    # rho*v
    movsd -56(%rcx), %xmm2
    mulsd -40(%rcx), %xmm2
    movsd (%rcx), %xmm3
    mulsd 16(%rcx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, 16(%rbp)
    # rho*w
    movsd -56(%rcx), %xmm2
    mulsd -32(%rcx), %xmm2
    movsd (%rcx), %xmm3
    mulsd 24(%rcx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, 24(%rbp)
    # energy
    movsd -48(%rcx), %xmm2
    mulsd %xmm2, %xmm2
    movsd -40(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -32(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -56(%rcx), %xmm4
    mulsd %xmm2, %xmm4
    mulsd LC_half(%rip), %xmm4
    addsd -8(%rcx), %xmm4            # EA
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm2
    movsd 8(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 16(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd (%rcx), %xmm5
    mulsd %xmm2, %xmm5
    mulsd LC_half(%rip), %xmm5
    addsd 48(%rcx), %xmm5            # EB
    subsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, 32(%rbp)

    # next face
    addq $40, %rbp
    addq $56, %rcx
    incq %rbx
    cmpq %r13, %rbx
    jle .Lface_loop

.Ldone:
    addq $FRAMESZ, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
