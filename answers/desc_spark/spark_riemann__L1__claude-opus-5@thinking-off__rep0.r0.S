    .text
    .globl spark_riemann
    .type spark_riemann, @function

# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux
#
# Stack frame (all offsets from %rsp, frame size 448, 16-byte aligned):
#   0   : FL[5]      (0..32)
#   48  : FR[5]      (48..80)
#   96  : UL[5]      (96..128)
#   144 : UR[5]      (144..176)
#   192 : qs
#   200 : ps
#   208 : stateL[7]  (208..256)   rho,u,v,w,p,gamma,re
#   264 : stateR[7]  (264..312)
#   320 : tiny
#   328 : n
#   336 : qm
#   344 : qp
#   352 : shock
#   360 : hybrid
#   368 : flux
#   376 : SL
#   384 : SR
#   392 : E_L
#   400 : E_R
#   408 : rho_L*u_L
#   416 : rho_R*u_R

    .set FL,     0
    .set FR,     48
    .set UL,     96
    .set UR,     144
    .set QS,     192
    .set PS,     200
    .set SL_,    208
    .set SR_,    264
    .set V_TINY, 320
    .set V_N,    328
    .set V_QM,   336
    .set V_QP,   344
    .set V_SH,   352
    .set V_HY,   360
    .set V_FX,   368
    .set S_SL,   376
    .set S_SR,   384
    .set S_EL,   392
    .set S_ER,   400
    .set S_RUL,  408
    .set S_RUR,  416

spark_riemann:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $448, %rsp

    movsd   %xmm0, V_TINY(%rsp)
    mov     %rdi, V_N(%rsp)
    mov     %rsi, V_QM(%rsp)
    mov     %rdx, V_QP(%rsp)
    mov     %rcx, V_SH(%rsp)
    mov     %r8,  V_HY(%rsp)
    mov     %r9,  V_FX(%rsp)

    xor     %rbx, %rbx                  # f = 0

.Lface_loop:
    cmp     V_N(%rsp), %rbx
    jg      .Ldone

    mov     %rbx, %rax
    imul    $56, %rax, %rax             # 56*f
    mov     V_QP(%rsp), %r12
    add     %rax, %r12                  # &qp[7*f]      -> L state
    mov     V_QM(%rsp), %r13
    lea     56(%r13,%rax), %r13         # &qm[7*(f+1)]  -> R state

    mov     %rbx, %rax
    imul    $40, %rax, %rax
    mov     V_FX(%rsp), %r14
    add     %rax, %r14                  # &flux[5*f]

    # ---- copy the two states into the frame ----
    movsd    0(%r12), %xmm0
    movsd    %xmm0, SL_+0(%rsp)
    movsd    8(%r12), %xmm0
    movsd    %xmm0, SL_+8(%rsp)
    movsd   16(%r12), %xmm0
    movsd    %xmm0, SL_+16(%rsp)
    movsd   24(%r12), %xmm0
    movsd    %xmm0, SL_+24(%rsp)
    movsd   32(%r12), %xmm0
    movsd    %xmm0, SL_+32(%rsp)
    movsd   40(%r12), %xmm0
    movsd    %xmm0, SL_+40(%rsp)
    movsd   48(%r12), %xmm0
    movsd    %xmm0, SL_+48(%rsp)

    movsd    0(%r13), %xmm0
    movsd    %xmm0, SR_+0(%rsp)
    movsd    8(%r13), %xmm0
    movsd    %xmm0, SR_+8(%rsp)
    movsd   16(%r13), %xmm0
    movsd    %xmm0, SR_+16(%rsp)
    movsd   24(%r13), %xmm0
    movsd    %xmm0, SR_+24(%rsp)
    movsd   32(%r13), %xmm0
    movsd    %xmm0, SR_+32(%rsp)
    movsd   40(%r13), %xmm0
    movsd    %xmm0, SR_+40(%rsp)
    movsd   48(%r13), %xmm0
    movsd    %xmm0, SR_+48(%rsp)

    # ---- tiny guard: any of rho_L, rho_R, p_L, p_R with 0 < x < tiny ----
    movsd   V_TINY(%rsp), %xmm15
    pxor    %xmm14, %xmm14

    movsd   SL_+0(%rsp), %xmm1          # rho_L
    ucomisd %xmm14, %xmm1
    jbe     .Lchk2
    ucomisd %xmm15, %xmm1
    jb      .Lzeroflux
.Lchk2:
    movsd   SR_+0(%rsp), %xmm1          # rho_R
    ucomisd %xmm14, %xmm1
    jbe     .Lchk3
    ucomisd %xmm15, %xmm1
    jb      .Lzeroflux
.Lchk3:
    movsd   SL_+32(%rsp), %xmm1         # p_L
    ucomisd %xmm14, %xmm1
    jbe     .Lchk4
    ucomisd %xmm15, %xmm1
    jb      .Lzeroflux
.Lchk4:
    movsd   SR_+32(%rsp), %xmm1         # p_R
    ucomisd %xmm14, %xmm1
    jbe     .Lchecks_ok
    ucomisd %xmm15, %xmm1
    jb      .Lzeroflux
.Lchecks_ok:

    # ---- sound speeds, SL, SR ----
    movsd   SL_+40(%rsp), %xmm0         # gamma_L
    mulsd   SL_+32(%rsp), %xmm0         # * p_L
    divsd   SL_+0(%rsp), %xmm0          # / rho_L
    sqrtsd  %xmm0, %xmm0                # c_L

    movsd   SR_+40(%rsp), %xmm1         # gamma_R
    mulsd   SR_+32(%rsp), %xmm1
    divsd   SR_+0(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1                # c_R

    movsd   SL_+8(%rsp), %xmm2          # u_L
    subsd   %xmm0, %xmm2                # u_L - c_L
    movsd   SR_+8(%rsp), %xmm3          # u_R
    subsd   %xmm1, %xmm3                # u_R - c_R
    minsd   %xmm3, %xmm2
    movsd   %xmm2, S_SL(%rsp)           # SL

    movsd   SL_+8(%rsp), %xmm2
    addsd   %xmm0, %xmm2                # u_L + c_L
    movsd   SR_+8(%rsp), %xmm3
    addsd   %xmm1, %xmm3                # u_R + c_R
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, S_SR(%rsp)           # SR

    # ---- L side: E_L, U_L, F_L ----
    movsd   SL_+8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   SL_+16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   SL_+24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0                # u^2+v^2+w^2
    mulsd   SL_+0(%rsp), %xmm0
    mulsd   .LChalf(%rip), %xmm0
    addsd   SL_+48(%rsp), %xmm0         # + re_L
    movsd   %xmm0, S_EL(%rsp)           # E_L

    movsd   SL_+0(%rsp), %xmm1          # rho_L
    movsd   SL_+8(%rsp), %xmm2          # u_L
    movsd   %xmm1, UL+0(%rsp)
    movsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3                # rho*u
    movsd   %xmm3, UL+8(%rsp)
    movsd   %xmm3, S_RUL(%rsp)
    movsd   %xmm1, %xmm4
    mulsd   SL_+16(%rsp), %xmm4
    movsd   %xmm4, UL+16(%rsp)
    movsd   %xmm1, %xmm5
    mulsd   SL_+24(%rsp), %xmm5
    movsd   %xmm5, UL+24(%rsp)
    movsd   %xmm0, UL+32(%rsp)          # E_L

    movsd   %xmm3, FL+0(%rsp)           # rho*u
    movsd   %xmm3, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   SL_+32(%rsp), %xmm6         # rho*u*u + p
    movsd   %xmm6, FL+8(%rsp)
    movsd   %xmm3, %xmm6
    mulsd   SL_+16(%rsp), %xmm6
    movsd   %xmm6, FL+16(%rsp)
    movsd   %xmm3, %xmm6
    mulsd   SL_+24(%rsp), %xmm6
    movsd   %xmm6, FL+24(%rsp)
    movsd   %xmm0, %xmm6
    addsd   SL_+32(%rsp), %xmm6
    mulsd   %xmm2, %xmm6                # (E+p)*u
    movsd   %xmm6, FL+32(%rsp)

    # ---- R side: E_R, U_R, F_R ----
    movsd   SR_+8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   SR_+16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   SR_+24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   SR_+0(%rsp), %xmm0
    mulsd   .LChalf(%rip), %xmm0
    addsd   SR_+48(%rsp), %xmm0
    movsd   %xmm0, S_ER(%rsp)           # E_R

    movsd   SR_+0(%rsp), %xmm1
    movsd   SR_+8(%rsp), %xmm2
    movsd   %xmm1, UR+0(%rsp)
    movsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, UR+8(%rsp)
    movsd   %xmm3, S_RUR(%rsp)
    movsd   %xmm1, %xmm4
    mulsd   SR_+16(%rsp), %xmm4
    movsd   %xmm4, UR+16(%rsp)
    movsd   %xmm1, %xmm5
    mulsd   SR_+24(%rsp), %xmm5
    movsd   %xmm5, UR+24(%rsp)
    movsd   %xmm0, UR+32(%rsp)

    movsd   %xmm3, FR+0(%rsp)
    movsd   %xmm3, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   SR_+32(%rsp), %xmm6
    movsd   %xmm6, FR+8(%rsp)
    movsd   %xmm3, %xmm6
    mulsd   SR_+16(%rsp), %xmm6
    movsd   %xmm6, FR+16(%rsp)
    movsd   %xmm3, %xmm6
    mulsd   SR_+24(%rsp), %xmm6
    movsd   %xmm6, FR+24(%rsp)
    movsd   %xmm0, %xmm6
    addsd   SR_+32(%rsp), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, FR+32(%rsp)

    # ---- solver selection ----
    cmpq    $0, V_HY(%rsp)
    je      .Lhllc
    mov     V_SH(%rsp), %r15
    cmpq    $0, (%r15,%rbx,8)           # shock[f]   (cell f-1)
    jne     .Lhlle
    cmpq    $0, 8(%r15,%rbx,8)          # shock[f+1] (cell f)
    jne     .Lhlle

# ===================== HLLC =====================
.Lhllc:
    pxor    %xmm0, %xmm0
    movsd   S_SL(%rsp), %xmm1
    ucomisd %xmm0, %xmm1                # SL vs 0
    jb      .Lhllc_star
    jp      .Lhllc_star
    jmp     .Lflux_FL                   # SL >= 0

.Lhllc_star:
    movsd   S_SR(%rsp), %xmm2
    subsd   SR_+8(%rsp), %xmm2          # SR - u_R
    movsd   S_SL(%rsp), %xmm3
    subsd   SL_+8(%rsp), %xmm3          # SL - u_L

    movsd   S_RUR(%rsp), %xmm0          # rho_R*u_R
    mulsd   %xmm2, %xmm0
    movsd   S_RUL(%rsp), %xmm1          # rho_L*u_L
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    addsd   SL_+32(%rsp), %xmm0         # + p_L
    subsd   SR_+32(%rsp), %xmm0         # - p_R

    movsd   SR_+0(%rsp), %xmm4
    mulsd   %xmm2, %xmm4                # rho_R*(SR-u_R)
    movsd   SL_+0(%rsp), %xmm5
    mulsd   %xmm3, %xmm5                # rho_L*(SL-u_L)
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm0                # qs
    movsd   %xmm0, QS(%rsp)

    movsd   SL_+0(%rsp), %xmm6
    mulsd   %xmm3, %xmm6                # rho_L*(SL-u_L)
    movsd   %xmm0, %xmm7
    subsd   SL_+8(%rsp), %xmm7          # qs - u_L
    mulsd   %xmm7, %xmm6
    addsd   SL_+32(%rsp), %xmm6         # ps
    movsd   %xmm6, PS(%rsp)

    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0                # qs vs 0
    jb      .Lhllc_try_R
    jp      .Lhllc_try_R
    # K = L, S = SL
    lea     SL_(%rsp), %r15
    movsd   S_SL(%rsp), %xmm2
    movsd   S_EL(%rsp), %xmm3
    mov     $FL, %r10d
    mov     $UL, %r11d
    jmp     .Lhllc_build

.Lhllc_try_R:
    movsd   S_SR(%rsp), %xmm2           # SR
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm2                # SR vs 0
    jb      .Lflux_FR
    jp      .Lflux_FR
    lea     SR_(%rsp), %r15
    movsd   S_ER(%rsp), %xmm3
    mov     $FR, %r10d
    mov     $UR, %r11d

.Lhllc_build:
    # xmm2 = S, xmm3 = E_K, r15 = &state_K, r10 = F_K offset, r11 = U_K offset
    movsd   QS(%rsp), %xmm0             # qs
    movsd   %xmm2, %xmm4
    subsd   %xmm0, %xmm4                # d = S - qs
    movsd   %xmm2, %xmm5
    subsd   8(%r15), %xmm5              # S - u_K
    divsd   %xmm4, %xmm5                # t = (S-u_K)/d

    movsd   0(%r15), %xmm6
    mulsd   %xmm5, %xmm6                # Us0
    movsd   %xmm6, %xmm7
    mulsd   %xmm0, %xmm7                # Us1 = Us0*qs
    movsd   0(%r15), %xmm8
    mulsd   16(%r15), %xmm8
    mulsd   %xmm5, %xmm8                # Us2
    movsd   0(%r15), %xmm9
    mulsd   24(%r15), %xmm9
    mulsd   %xmm5, %xmm9                # Us3
    movsd   %xmm3, %xmm10
    mulsd   %xmm5, %xmm10               # E_K*t
    movsd   PS(%rsp), %xmm11
    mulsd   %xmm0, %xmm11               # ps*qs
    movsd   32(%r15), %xmm12
    mulsd   8(%r15), %xmm12             # p_K*u_K
    subsd   %xmm12, %xmm11
    divsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm10              # Us4

    # F = F_K + S*(Us - U_K)
    movsd   %xmm6, %xmm13
    subsd   (%rsp,%r11), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   (%rsp,%r10), %xmm13
    movsd   %xmm13, 0(%r14)

    movsd   %xmm7, %xmm13
    subsd   8(%rsp,%r11), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   8(%rsp,%r10), %xmm13
    movsd   %xmm13, 8(%r14)

    movsd   %xmm8, %xmm13
    subsd   16(%rsp,%r11), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   16(%rsp,%r10), %xmm13
    movsd   %xmm13, 16(%r14)

    movsd   %xmm9, %xmm13
    subsd   24(%rsp,%r11), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   24(%rsp,%r10), %xmm13
    movsd   %xmm13, 24(%r14)

    movsd   %xmm10, %xmm13
    subsd   32(%rsp,%r11), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   32(%rsp,%r10), %xmm13
    movsd   %xmm13, 32(%r14)
    jmp     .Lnext_face

# ===================== HLLE =====================
.Lhlle:
    pxor    %xmm0, %xmm0
    movsd   S_SL(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    ja      .Lflux_FL                   # SL > 0
    movsd   S_SR(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lflux_FR                   # SR < 0

    movsd   S_SR(%rsp), %xmm14          # SR
    movsd   S_SL(%rsp), %xmm15          # SL
    movsd   %xmm14, %xmm12
    mulsd   %xmm15, %xmm12              # SR*SL
    movsd   %xmm14, %xmm13
    subsd   %xmm15, %xmm13              # SR-SL

    xor     %rax, %rax
.Lhlle_loop:
    movsd   FL(%rsp,%rax), %xmm0
    mulsd   %xmm14, %xmm0               # SR*F_L
    movsd   FR(%rsp,%rax), %xmm1
    mulsd   %xmm15, %xmm1               # SL*F_R
    subsd   %xmm1, %xmm0
    movsd   UR(%rsp,%rax), %xmm2
    subsd   UL(%rsp,%rax), %xmm2        # U_R - U_L
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, (%r14,%rax)
    add     $8, %rax
    cmp     $40, %rax
    jne     .Lhlle_loop
    jmp     .Lnext_face

# ===================== tails =====================
.Lflux_FL:
    movsd   FL+0(%rsp), %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   FL+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r14)
    movsd   FL+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r14)
    movsd   FL+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r14)
    movsd   FL+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext_face

.Lflux_FR:
    movsd   FR+0(%rsp), %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   FR+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r14)
    movsd   FR+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r14)
    movsd   FR+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r14)
    movsd   FR+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext_face

.Lzeroflux:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)

.Lnext_face:
    inc     %rbx
    jmp     .Lface_loop

.Ldone:
    add     $448, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
