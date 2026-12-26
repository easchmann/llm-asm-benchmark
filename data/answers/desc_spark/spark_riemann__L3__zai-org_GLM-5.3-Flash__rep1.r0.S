# spark_riemann: HLLC / HLLE approximate Riemann solver.
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# System V AMD64: n=%rdi, qm=%rsi, qp=%rdx, shock=%rcx, hybrid=%r8,
#                 tiny=%xmm0, flux=%r9
# GNU assembler, AT&T syntax, SSE2 only.

    .text
    .globl  spark_riemann
    .type   spark_riemann, @function
    .p2align 4

# ---------------- stack frame layout (%rsp relative) ----------------
    .equ FL,   0        # left physical flux  (5 doubles)
    .equ FR,   40       # right physical flux (5 doubles)
    .equ UL,   80       # left conserved state (5 doubles)
    .equ UR,   120      # right conserved state (5 doubles)
    .equ ST,   160      # star state (5 doubles, scratch)
    .equ FX,   200      # final flux for this face (5 doubles)
    .equ Lrho, 240      # left raw state: rho,u,v,w,p,E
    .equ Lu,   248
    .equ Lv,   256
    .equ Lw,   264
    .equ Lp,   272
    .equ LE,   280
    .equ Rrho, 288      # right raw state: rho,u,v,w,p,E
    .equ Ru,   296
    .equ Rv,   304
    .equ Rw,   312
    .equ Rp,   320
    .equ RE,   328
    .equ SL,   336      # left wave speed
    .equ SR,   344      # right wave speed
    .equ QS,   352      # contact speed
    .equ PS,   360      # contact pressure
    .equ TINY, 368

# ---------------- star-state macro -----------------------------------
# %1 = base offset of raw state of chosen side (rho,u,v,w,p,E)
# %2 = base offset of that side's physical flux
# %3 = base offset of that side's conserved vector
# %4 = offset of S (SL or SR)
    .macro HLLC_STAR LBASE, FB, UB, SOFF
    movsd   \SOFF(%rsp), %xmm0          # S
    movsd   \LBASE+8(%rsp), %xmm1       # u
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2                # t = S - u
    movsd   %xmm0, %xmm3
    subsd   QS(%rsp), %xmm3             # S - qs
    movsd   %xmm2, %xmm4
    divsd   %xmm3, %xmm4                # r = (S-u)/(S-qs)
    movsd   \LBASE(%rsp), %xmm5         # rho
    mulsd   %xmm4, %xmm5                # rho*r
    movsd   %xmm5, ST(%rsp)             # star[0] = rho*r
    mulsd   QS(%rsp), %xmm5
    movsd   %xmm5, ST+8(%rsp)           # star[1] = rho*r*qs
    movsd   \LBASE(%rsp), %xmm5
    mulsd   \LBASE+16(%rsp), %xmm5      # rho*v
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, ST+16(%rsp)          # star[2] = rho*v*r
    movsd   \LBASE(%rsp), %xmm5
    mulsd   \LBASE+24(%rsp), %xmm5      # rho*w
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, ST+24(%rsp)          # star[3] = rho*w*r
    movsd   \LBASE+40(%rsp), %xmm5      # E
    mulsd   %xmm4, %xmm5                # E*r
    movsd   PS(%rsp), %xmm6
    mulsd   QS(%rsp), %xmm6             # ps*qs
    movsd   \LBASE+32(%rsp), %xmm7      # p
    mulsd   %xmm1, %xmm7                # p*u
    subsd   %xmm7, %xmm6                # ps*qs - p*u
    divsd   %xmm3, %xmm6                # /(S-qs)
    addsd   %xmm6, %xmm5
    movsd   %xmm5, ST+32(%rsp)          # star[4]
    # flux = physical flux + S*(star - conserved)
    movsd   \SOFF(%rsp), %xmm0          # S
    movsd   ST(%rsp), %xmm5
    subsd   \UB(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   \FB(%rsp), %xmm5
    movsd   %xmm5, FX(%rsp)
    movsd   ST+8(%rsp), %xmm5
    subsd   \UB+8(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   \FB+8(%rsp), %xmm5
    movsd   %xmm5, FX+8(%rsp)
    movsd   ST+16(%rsp), %xmm5
    subsd   \UB+16(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   \FB+16(%rsp), %xmm5
    movsd   %xmm5, FX+16(%rsp)
    movsd   ST+24(%rsp), %xmm5
    subsd   \UB+24(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   \FB+24(%rsp), %xmm5
    movsd   %xmm5, FX+24(%rsp)
    movsd   ST+32(%rsp), %xmm5
    subsd   \UB+32(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   \FB+32(%rsp), %xmm5
    movsd   %xmm5, FX+32(%rsp)
    .endm

spark_riemann:
    push    %rbx
    sub     $384, %rsp
    movsd   %xmm0, TINY(%rsp)           # save tiny
    movq    %r8, %rbx                   # hybrid flag
    add     $56, %rsi                   # %rsi -> right state of face 0 (qm[7])
    movq    %rdi, %r10                  # face counter (runs n+1 times)

.Lface:
    # -------- tiny check: if min(rho_l, p_l, rho_r, p_r) < tiny -> zero flux
    movsd   (%rdx), %xmm1               # rho_l
    movsd   32(%rdx), %xmm2             # p_l
    movsd   (%rsi), %xmm3               # rho_r
    movsd   32(%rsi), %xmm4             # p_r
    minsd   %xmm2, %xmm1
    minsd   %xmm4, %xmm3
    minsd   %xmm3, %xmm1
    movsd   TINY(%rsp), %xmm0
    comisd  %xmm1, %xmm0                # tiny > min ?
    ja      .Lzero

    # -------- left state ( qp + 7*f ) --------
    movsd   (%rdx), %xmm1               # rho_l
    movsd   8(%rdx), %xmm2              # u_l
    movsd   16(%rdx), %xmm3             # v_l
    movsd   24(%rdx), %xmm4             # w_l
    movsd   32(%rdx), %xmm5             # p_l
    movsd   40(%rdx), %xmm6             # gamma_l
    mulsd   %xmm5, %xmm6                # g*p
    divsd   %xmm1, %xmm6                # g*p/rho
    sqrtsd  %xmm6, %xmm6                # c_l
    movsd   %xmm2, %xmm7
    mulsd   %xmm7, %xmm7                # u^2
    movsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8                # v^2
    addsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8                # w^2
    addsd   %xmm8, %xmm7                # u^2+v^2+w^2
    mulsd   %xmm1, %xmm7                # rho*(...)
    movsd   .LChalf(%rip), %xmm8
    mulsd   %xmm8, %xmm7                # 0.5*rho*(...)
    addsd   48(%rdx), %xmm7             # E_l = ... + e_l
    movsd   %xmm1, Lrho(%rsp)
    movsd   %xmm2, Lu(%rsp)
    movsd   %xmm3, Lv(%rsp)
    movsd   %xmm4, Lw(%rsp)
    movsd   %xmm5, Lp(%rsp)
    movsd   %xmm7, LE(%rsp)
    # conserved U_l
    movsd   %xmm1, UL(%rsp)             # rho
    movsd   %xmm1, %xmm9
    mulsd   %xmm2, %xmm9                # rho*u
    movsd   %xmm9, UL+8(%rsp)
    movsd   %xmm1, %xmm10
    mulsd   %xmm3, %xmm10               # rho*v
    movsd   %xmm10, UL+16(%rsp)
    movsd   %xmm1, %xmm11
    mulsd   %xmm4, %xmm11               # rho*w
    movsd   %xmm11, UL+24(%rsp)
    movsd   %xmm7, UL+32(%rsp)          # E
    # physical flux F_l
    movsd   %xmm9, FL(%rsp)             # rho*u
    movsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12               # rho*u*u
    addsd   %xmm5, %xmm12               # + p
    movsd   %xmm12, FL+8(%rsp)
    movsd   %xmm9, %xmm8
    mulsd   %xmm3, %xmm8                # rho*u*v
    movsd   %xmm8, FL+16(%rsp)
    movsd   %xmm9, %xmm8
    mulsd   %xmm4, %xmm8                # rho*u*w
    movsd   %xmm8, FL+24(%rsp)
    movsd   %xmm7, %xmm8
    addsd   %xmm5, %xmm8                # E + p
    mulsd   %xmm2, %xmm8                # * u
    movsd   %xmm8, FL+32(%rsp)

    # -------- right state ( qm + 7*(f+1) ) --------
    movsd   (%rsi), %xmm1               # rho_r
    movsd   8(%rsi), %xmm2              # u_r
    movsd   16(%rsi), %xmm3             # v_r
    movsd   24(%rsi), %xmm4             # w_r
    movsd   32(%rsi), %xmm5             # p_r
    movsd   40(%rsi), %xmm15            # gamma_r
    mulsd   %xmm5, %xmm15
    divsd   %xmm1, %xmm15
    sqrtsd  %xmm15, %xmm15              # c_r
    movsd   %xmm2, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   .LChalf(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   48(%rsi), %xmm7             # E_r
    movsd   %xmm1, Rrho(%rsp)
    movsd   %xmm2, Ru(%rsp)
    movsd   %xmm3, Rv(%rsp)
    movsd   %xmm4, Rw(%rsp)
    movsd   %xmm5, Rp(%rsp)
    movsd   %xmm7, RE(%rsp)
    # conserved U_r
    movsd   %xmm1, UR(%rsp)
    movsd   %xmm1, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, UR+8(%rsp)
    movsd   %xmm1, %xmm10
    mulsd   %xmm3, %xmm10
    movsd   %xmm10, UR+16(%rsp)
    movsd   %xmm1, %xmm11
    mulsd   %xmm4, %xmm11
    movsd   %xmm11, UR+24(%rsp)
    movsd   %xmm7, UR+32(%rsp)
    # physical flux F_r
    movsd   %xmm9, FR(%rsp)
    movsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12
    addsd   %xmm5, %xmm12
    movsd   %xmm12, FR+8(%rsp)
    movsd   %xmm9, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, FR+16(%rsp)
    movsd   %xmm9, %xmm8
    mulsd   %xmm4, %xmm8
    movsd   %xmm8, FR+24(%rsp)
    movsd   %xmm7, %xmm8
    addsd   %xmm5, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   %xmm8, FR+32(%rsp)

    # -------- Davis wave speed estimates --------
    movsd   Lu(%rsp), %xmm13
    subsd   %xmm6, %xmm13               # u_l - c_l
    movsd   Ru(%rsp), %xmm0
    subsd   %xmm15, %xmm0               # u_r - c_r
    minsd   %xmm0, %xmm13               # SL
    movsd   Lu(%rsp), %xmm14
    addsd   %xmm6, %xmm14               # u_l + c_l
    movsd   Ru(%rsp), %xmm0
    addsd   %xmm15, %xmm0               # u_r + c_r
    maxsd   %xmm0, %xmm14               # SR
    movsd   %xmm13, SL(%rsp)
    movsd   %xmm14, SR(%rsp)

    # -------- HLLE or HLLC ? --------
    testq   %rbx, %rbx                  # hybrid != 0 ?
    jz      .Lhllc
    movq    (%rcx), %rax                # shock flag of cell f-1
    orq     8(%rcx), %rax               # shock flag of cell f
    jz      .Lhllc

    # ---------------- HLLE ----------------
    pxor    %xmm0, %xmm0
    comisd  %xmm0, %xmm13               # SL > 0 ?
    ja      .LfxFL
    comisd  %xmm0, %xmm14               # SR < 0 ?
    jb      .LfxFR
    movsd   %xmm13, %xmm0
    mulsd   %xmm14, %xmm0               # SL*SR
    movsd   %xmm14, %xmm15
    subsd   %xmm13, %xmm15              # SR - SL
    # (SR*Fl - SL*Fr + SR*SL*(Ur-Ul)) / (SR-SL), componentwise
    movsd   %xmm14, %xmm1
    mulsd   FL(%rsp), %xmm1
    movsd   %xmm13, %xmm2
    mulsd   FR(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   UR(%rsp), %xmm2
    subsd   UL(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, FX(%rsp)
    movsd   %xmm14, %xmm1
    mulsd   FL+8(%rsp), %xmm1
    movsd   %xmm13, %xmm2
    mulsd   FR+8(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   UR+8(%rsp), %xmm2
    subsd   UL+8(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, FX+8(%rsp)
    movsd   %xmm14, %xmm1
    mulsd   FL+16(%rsp), %xmm1
    movsd   %xmm13, %xmm2
    mulsd   FR+16(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   UR+16(%rsp), %xmm2
    subsd   UL+16(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, FX+16(%rsp)
    movsd   %xmm14, %xmm1
    mulsd   FL+24(%rsp), %xmm1
    movsd   %xmm13, %xmm2
    mulsd   FR+24(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   UR+24(%rsp), %xmm2
    subsd   UL+24(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, FX+24(%rsp)
    movsd   %xmm14, %xmm1
    mulsd   FL+32(%rsp), %xmm1
    movsd   %xmm13, %xmm2
    mulsd   FR+32(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   UR+32(%rsp), %xmm2
    subsd   UL+32(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, FX+32(%rsp)
    jmp     .Lwrite

    # ---------------- HLLC ----------------
.Lhllc:
    pxor    %xmm0, %xmm0
    comisd  %xmm0, %xmm13               # SL >= 0 -> left flux
    jae     .LfxFL
    movsd   SL(%rsp), %xmm0
    subsd   Lu(%rsp), %xmm0
    mulsd   Lrho(%rsp), %xmm0           # a_l = rho_l*(SL - u_l)
    movsd   SR(%rsp), %xmm1
    subsd   Ru(%rsp), %xmm1
    mulsd   Rrho(%rsp), %xmm1           # a_r = rho_r*(SR - u_r)
    movsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2                # denom = a_r - a_l
    movsd   Ru(%rsp), %xmm3
    mulsd   %xmm1, %xmm3                # u_r*a_r
    movsd   Lu(%rsp), %xmm4
    mulsd   %xmm0, %xmm4                # u_l*a_l
    subsd   %xmm4, %xmm3
    addsd   Lp(%rsp), %xmm3
    subsd   Rp(%rsp), %xmm3
    divsd   %xmm2, %xmm3                # qs
    movsd   %xmm3, QS(%rsp)
    movsd   %xmm3, %xmm4
    subsd   Lu(%rsp), %xmm4
    mulsd   %xmm0, %xmm4                # a_l*(qs - u_l)
    addsd   Lp(%rsp), %xmm4             # ps
    movsd   %xmm4, PS(%rsp)
    pxor    %xmm0, %xmm0
    comisd  %xmm0, %xmm3                # qs >= 0 -> left star state
    jae     .LstarL
    comisd  %xmm0, %xmm14               # SR >= 0 -> right star state
    jae     .LstarR
    jmp     .LfxFR                      # SR < 0 -> right flux

.LstarL:
    HLLC_STAR 240, 0, 80, 336             # left: raw@240, F@0, U@80, S=SL
    jmp     .Lwrite
.LstarR:
    HLLC_STAR 288, 40, 120, 344           # right: raw@288, F@40, U@120, S=SR
    jmp     .Lwrite

    # ---------------- physical-flux shortcuts ----------------
.LfxFL:
    movsd   FL(%rsp), %xmm1
    movsd   %xmm1, FX(%rsp)
    movsd   FL+8(%rsp), %xmm1
    movsd   %xmm1, FX+8(%rsp)
    movsd   FL+16(%rsp), %xmm1
    movsd   %xmm1, FX+16(%rsp)
    movsd   FL+24(%rsp), %xmm1
    movsd   %xmm1, FX+24(%rsp)
    movsd   FL+32(%rsp), %xmm1
    movsd   %xmm1, FX+32(%rsp)
    jmp     .Lwrite
.LfxFR:
    movsd   FR(%rsp), %xmm1
    movsd   %xmm1, FX(%rsp)
    movsd   FR+8(%rsp), %xmm1
    movsd   %xmm1, FX+8(%rsp)
    movsd   FR+16(%rsp), %xmm1
    movsd   %xmm1, FX+16(%rsp)
    movsd   FR+24(%rsp), %xmm1
    movsd   %xmm1, FX+24(%rsp)
    movsd   FR+32(%rsp), %xmm1
    movsd   %xmm1, FX+32(%rsp)
    jmp     .Lwrite

    # ---------------- store result, advance ----------------
.Lwrite:
    movsd   FX(%rsp), %xmm1
    movsd   %xmm1, (%r9)
    movsd   FX+8(%rsp), %xmm1
    movsd   %xmm1, 8(%r9)
    movsd   FX+16(%rsp), %xmm1
    movsd   %xmm1, 16(%r9)
    movsd   FX+24(%rsp), %xmm1
    movsd   %xmm1, 24(%r9)
    movsd   FX+32(%rsp), %xmm1
    movsd   %xmm1, 32(%r9)
    add     $56, %rdx
    add     $56, %rsi
    add     $8, %rcx
    add     $40, %r9
    decq    %r10
    jns     .Lface
    jmp     .Ldone

    # ---------------- degenerate face: zero flux ----------------
.Lzero:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, FX(%rsp)
    movsd   %xmm0, FX+8(%rsp)
    movsd   %xmm0, FX+16(%rsp)
    movsd   %xmm0, FX+24(%rsp)
    movsd   %xmm0, FX+32(%rsp)
    jmp     .Lwrite

.Ldone:
    add     $384, %rsp
    pop     %rbx
    ret

    .size   spark_riemann, . - spark_riemann

    .section .rodata
    .align 8
.LChalf:
    .double 0.5
