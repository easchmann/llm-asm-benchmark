# spark_riemann: HLLC Riemann solver with HLLE switch (x86-64, SysV ABI, GNU as, AT&T)
# void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#                    long hybrid, double tiny, double *flux)
#   rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

    .text

# ---- macros ---------------------------------------------------------------

# If 0 < slot < tiny (slot is a stack variable), jump to .Lzero
.macro CHKPOS slot
    movsd \slot(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe 1f
    movsd 0(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jb .Lzero
1:
.endm

# out[k] = F[k] + S*(Us[k] - U[k])     (r8 = output base for this face)
.macro COMB1 k, Fb, Ub, Usb, Ss
    movsd (\Usb+8*\k)(%rsp), %xmm0
    subsd (\Ub+8*\k)(%rsp), %xmm0
    mulsd \Ss(%rsp), %xmm0
    addsd (\Fb+8*\k)(%rsp), %xmm0
    movsd %xmm0, 8*\k(%r8)
.endm

.macro COMB5 Fb, Ub, Usb, Ss
    COMB1 0, \Fb, \Ub, \Usb, \Ss
    COMB1 1, \Fb, \Ub, \Usb, \Ss
    COMB1 2, \Fb, \Ub, \Usb, \Ss
    COMB1 3, \Fb, \Ub, \Usb, \Ss
    COMB1 4, \Fb, \Ub, \Usb, \Ss
.endm

# out[k] = F[k]
.macro COPY1 k, Fb
    movsd (\Fb+8*\k)(%rsp), %xmm0
    movsd %xmm0, 8*\k(%r8)
.endm

.macro COPY5 Fb
    COPY1 0, \Fb
    COPY1 1, \Fb
    COPY1 2, \Fb
    COPY1 3, \Fb
    COPY1 4, \Fb
.endm

# HLLE general formula for component k:
# (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
.macro HLLE1 k
    movsd 160(%rsp), %xmm0
    mulsd (256+8*\k)(%rsp), %xmm0      # SR*FL[k]
    movsd 152(%rsp), %xmm1
    mulsd (296+8*\k)(%rsp), %xmm1      # SL*FR[k]
    subsd %xmm1, %xmm0
    movsd 160(%rsp), %xmm2
    mulsd 152(%rsp), %xmm2             # SR*SL
    movsd (376+8*\k)(%rsp), %xmm3      # UR[k]
    subsd (336+8*\k)(%rsp), %xmm3      # - UL[k]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    movsd 160(%rsp), %xmm1
    subsd 152(%rsp), %xmm1             # SR-SL
    divsd %xmm1, %xmm0
    movsd %xmm0, 8*\k(%r8)
.endm

.macro HLLE5
    HLLE1 0
    HLLE1 1
    HLLE1 2
    HLLE1 3
    HLLE1 4
.endm

# ---- function -------------------------------------------------------------
# Stack slots (offsets from rsp):
#   0 tiny | 8 rhoL uL vL wL pL gL eL cL EL | 80 rhoR uR vR wR pR gR eR cR ER
#   152 SL 160 SR 168 q* 176 NL 184 DL 192 NR 200 DR 208 p* 240 0.5
#   256 FL[5] 296 FR[5] 336 UL[5] 376 UR[5] 416 UsL[5] 456 UsR[5]

    .globl spark_riemann
    .type spark_riemann, @function
    .p2align 4
spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp

    mov %rdi, %r12          # n
    mov %rsi, %r13          # qm
    mov %rdx, %r14          # qp
    mov %rcx, %r15          # shock
    mov %r8, %rbx           # hybrid
    mov %r9, %rbp           # flux
    movsd %xmm0, 0(%rsp)    # tiny
    movabs $0x3FE0000000000000, %rax   # 0.5
    mov %rax, 240(%rsp)

    xor %r10, %r10          # f = 0

.Lface:
    cmp %r12, %r10
    jg .Ldone

    mov %r10, %rax
    imul $56, %rax, %rax            # 7 doubles * 8 bytes * f
    lea (%r14,%rax,1), %r11         # L state base: qp[7*f + v]
    lea 56(%r13,%rax,1), %rdx       # R state base: qm[7*(f+1) + v]

    # ---- load left state ----
    movsd 0(%r11), %xmm0
    movsd %xmm0, 8(%rsp)            # rhoL
    movsd 8(%r11), %xmm0
    movsd %xmm0, 16(%rsp)           # uL
    movsd 16(%r11), %xmm0
    movsd %xmm0, 24(%rsp)           # vL
    movsd 24(%r11), %xmm0
    movsd %xmm0, 32(%rsp)           # wL
    movsd 32(%r11), %xmm0
    movsd %xmm0, 40(%rsp)           # pL
    movsd 40(%r11), %xmm0
    movsd %xmm0, 48(%rsp)           # gL
    movsd 48(%r11), %xmm0
    movsd %xmm0, 56(%rsp)           # eL

    # ---- load right state ----
    movsd 0(%rdx), %xmm0
    movsd %xmm0, 80(%rsp)           # rhoR
    movsd 8(%rdx), %xmm0
    movsd %xmm0, 88(%rsp)           # uR
    movsd 16(%rdx), %xmm0
    movsd %xmm0, 96(%rsp)           # vR
    movsd 24(%rdx), %xmm0
    movsd %xmm0, 104(%rsp)          # wR
    movsd 32(%rdx), %xmm0
    movsd %xmm0, 112(%rsp)          # pR
    movsd 40(%rdx), %xmm0
    movsd %xmm0, 120(%rsp)          # gR
    movsd 48(%rdx), %xmm0
    movsd %xmm0, 128(%rsp)          # eR

    # ---- zero-flux test ----
    CHKPOS 8                        # rhoL
    CHKPOS 40                       # pL
    CHKPOS 80                       # rhoR
    CHKPOS 112                      # pR

    # ---- sound speeds ----
    movsd 48(%rsp), %xmm0           # gL
    mulsd 40(%rsp), %xmm0           # gL*pL
    divsd 8(%rsp), %xmm0            # /rhoL
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 64(%rsp)           # cL

    movsd 120(%rsp), %xmm0          # gR
    mulsd 112(%rsp), %xmm0          # gR*pR
    divsd 80(%rsp), %xmm0           # /rhoR
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 136(%rsp)          # cR

    # ---- total energies E_s = 0.5*rho*|u|^2 + eps ----
    movsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm0              # uL^2
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 8(%rsp), %xmm0            # *rhoL
    mulsd 240(%rsp), %xmm0          # *0.5
    addsd 56(%rsp), %xmm0           # +eL
    movsd %xmm0, 72(%rsp)           # EL

    movsd 88(%rsp), %xmm0
    mulsd %xmm0, %xmm0              # uR^2
    movsd 96(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 104(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 80(%rsp), %xmm0           # *rhoR
    mulsd 240(%rsp), %xmm0          # *0.5
    addsd 128(%rsp), %xmm0          # +eR
    movsd %xmm0, 144(%rsp)          # ER

    # ---- wave speeds ----
    movsd 16(%rsp), %xmm0
    subsd 64(%rsp), %xmm0           # uL - cL
    movsd 88(%rsp), %xmm1
    subsd 136(%rsp), %xmm1          # uR - cR
    minsd %xmm1, %xmm0
    movsd %xmm0, 152(%rsp)          # SL

    movsd 16(%rsp), %xmm0
    addsd 64(%rsp), %xmm0           # uL + cL
    movsd 88(%rsp), %xmm1
    addsd 136(%rsp), %xmm1          # uR + cR
    maxsd %xmm1, %xmm0
    movsd %xmm0, 160(%rsp)          # SR

    # NL = SL - uL, NR = SR - uR
    movsd 152(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)          # NL
    movsd 160(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)          # NR

    # ---- q* = (rhoR uR NR - rhoL uL NL + pL - pR) / (rhoR NR - rhoL NL) ----
    movsd 80(%rsp), %xmm0           # rhoR
    mulsd 88(%rsp), %xmm0           # *uR
    mulsd 192(%rsp), %xmm0          # *NR     -> a
    movsd 8(%rsp), %xmm1            # rhoL
    mulsd 16(%rsp), %xmm1           # *uL
    mulsd 176(%rsp), %xmm1          # *NL     -> b
    subsd %xmm1, %xmm0              # a - b
    addsd 40(%rsp), %xmm0          # + pL
    subsd 112(%rsp), %xmm0         # - pR     -> numerator
    movsd 80(%rsp), %xmm2
    mulsd 192(%rsp), %xmm2          # rhoR*NR
    movsd 8(%rsp), %xmm3
    mulsd 176(%rsp), %xmm3          # rhoL*NL
    subsd %xmm3, %xmm2              # denominator
    divsd %xmm2, %xmm0
    movsd %xmm0, 168(%rsp)          # q*

    # DL = SL - q*, DR = SR - q*
    movsd 152(%rsp), %xmm0
    subsd 168(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)          # DL
    movsd 160(%rsp), %xmm0
    subsd 168(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)          # DR

    # p* = rhoL*NL*(q* - uL) + pL
    movsd 8(%rsp), %xmm0
    mulsd 176(%rsp), %xmm0          # rhoL*NL
    movsd 168(%rsp), %xmm1
    subsd 16(%rsp), %xmm1           # q* - uL
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0           # + pL
    movsd %xmm0, 208(%rsp)          # p*

    # ---- U_L and F_L ----
    movsd 8(%rsp), %xmm0            # rhoL
    movsd %xmm0, 336(%rsp)          # UL[0]
    mulsd 16(%rsp), %xmm0           # rhoL*uL
    movsd %xmm0, 344(%rsp)          # UL[1]
    movsd 8(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0           # rhoL*vL
    movsd %xmm0, 352(%rsp)          # UL[2]
    movsd 8(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0           # rhoL*wL
    movsd %xmm0, 360(%rsp)          # UL[3]
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)          # UL[4] = EL

    movsd 344(%rsp), %xmm0          # rhoL*uL
    movsd %xmm0, 256(%rsp)          # FL[0]
    mulsd 16(%rsp), %xmm0           # rhoL*uL*uL
    addsd 40(%rsp), %xmm0           # + pL
    movsd %xmm0, 264(%rsp)          # FL[1]
    movsd 344(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0           # rhoL*uL*vL
    movsd %xmm0, 272(%rsp)          # FL[2]
    movsd 344(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0           # rhoL*uL*wL
    movsd %xmm0, 280(%rsp)          # FL[3]
    movsd 72(%rsp), %xmm0
    addsd 40(%rsp), %xmm0           # EL + pL
    mulsd 16(%rsp), %xmm0           # *uL
    movsd %xmm0, 288(%rsp)          # FL[4]

    # ---- U_R and F_R ----
    movsd 80(%rsp), %xmm0           # rhoR
    movsd %xmm0, 376(%rsp)          # UR[0]
    mulsd 88(%rsp), %xmm0           # rhoR*uR
    movsd %xmm0, 384(%rsp)          # UR[1]
    movsd 80(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0           # rhoR*vR
    movsd %xmm0, 392(%rsp)          # UR[2]
    movsd 80(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0          # rhoR*wR
    movsd %xmm0, 400(%rsp)          # UR[3]
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)          # UR[4] = ER

    movsd 384(%rsp), %xmm0          # rhoR*uR
    movsd %xmm0, 296(%rsp)          # FR[0]
    mulsd 88(%rsp), %xmm0           # rhoR*uR*uR
    addsd 112(%rsp), %xmm0          # + pR
    movsd %xmm0, 304(%rsp)          # FR[1]
    movsd 384(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0           # rhoR*uR*vR
    movsd %xmm0, 312(%rsp)          # FR[2]
    movsd 384(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0          # rhoR*uR*wR
    movsd %xmm0, 320(%rsp)          # FR[3]
    movsd 144(%rsp), %xmm0
    addsd 112(%rsp), %xmm0          # ER + pR
    mulsd 88(%rsp), %xmm0           # *uR
    movsd %xmm0, 328(%rsp)          # FR[4]

    # ---- U*_L ----
    movsd 8(%rsp), %xmm0
    mulsd 176(%rsp), %xmm0          # rhoL*NL
    divsd 184(%rsp), %xmm0          # /DL  -> c0
    movsd %xmm0, 416(%rsp)          # UsL[0]
    mulsd 168(%rsp), %xmm0          # c0*q*
    movsd %xmm0, 424(%rsp)          # UsL[1]
    movsd 416(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0           # c0*vL
    movsd %xmm0, 432(%rsp)          # UsL[2]
    movsd 416(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0           # c0*wL
    movsd %xmm0, 440(%rsp)          # UsL[3]
    movsd 72(%rsp), %xmm0
    mulsd 176(%rsp), %xmm0          # EL*NL
    movsd 208(%rsp), %xmm1
    mulsd 168(%rsp), %xmm1          # p*q*
    addsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm2
    mulsd 16(%rsp), %xmm2           # pL*uL
    subsd %xmm2, %xmm0
    divsd 184(%rsp), %xmm0          # /DL
    movsd %xmm0, 448(%rsp)          # UsL[4]

    # ---- U*_R ----
    movsd 80(%rsp), %xmm0
    mulsd 192(%rsp), %xmm0          # rhoR*NR
    divsd 200(%rsp), %xmm0          # /DR  -> c0
    movsd %xmm0, 456(%rsp)          # UsR[0]
    mulsd 168(%rsp), %xmm0          # c0*q*
    movsd %xmm0, 464(%rsp)          # UsR[1]
    movsd 456(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0           # c0*vR
    movsd %xmm0, 472(%rsp)          # UsR[2]
    movsd 456(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0          # c0*wR
    movsd %xmm0, 480(%rsp)          # UsR[3]
    movsd 144(%rsp), %xmm0
    mulsd 192(%rsp), %xmm0          # ER*NR
    movsd 208(%rsp), %xmm1
    mulsd 168(%rsp), %xmm1          # p*q*
    addsd %xmm1, %xmm0
    movsd 112(%rsp), %xmm2
    mulsd 88(%rsp), %xmm2           # pR*uR
    subsd %xmm2, %xmm0
    divsd 200(%rsp), %xmm0          # /DR
    movsd %xmm0, 488(%rsp)          # UsR[4]

    # ---- output pointer for this face: flux + 40*f ----
    mov %r10, %r8
    imul $40, %r8, %r8
    add %rbp, %r8

    # ---- choose HLLC or HLLE ----
    xor %esi, %esi                  # 0 = HLLC, 1 = HLLE
    test %rbx, %rbx
    jz 2f
    mov (%r15,%r10,8), %rax         # shock[f]   (cell f-1)
    or 8(%r15,%r10,8), %rax         # shock[f+1] (cell f)
    jz 2f
    mov $1, %esi
2:
    test %esi, %esi
    jnz .Lhlle

    # ================= HLLC =================
    movsd 152(%rsp), %xmm0          # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_FL                   # SL >= 0
    movsd 168(%rsp), %xmm0          # q*
    comisd %xmm1, %xmm0
    jae .Lhllc_midL                 # q* >= 0
    movsd 160(%rsp), %xmm0          # SR
    comisd %xmm1, %xmm0
    jae .Lhllc_midR                 # SR >= 0
    COPY5 256+0*0                   # placeholder replaced below
    jmp .Lnext

.Lhllc_FL:
    COPY5 256
    jmp .Lnext

.Lhllc_midL:
    COMB5 256, 336, 416, 152
    jmp .Lnext

.Lhllc_midR:
    COMB5 296, 376, 456, 160
    jmp .Lnext

    # ================= HLLE =================
.Lhlle:
    movsd 152(%rsp), %xmm0          # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhlle_FL                    # SL > 0
    movsd 160(%rsp), %xmm0          # SR
    comisd %xmm1, %xmm0
    jb .Lhlle_FR                    # SR < 0
    HLLE5
    jmp .Lnext

.Lhlle_FL:
    COPY5 256
    jmp .Lnext

.Lhlle_FR:
    COPY5 296
    jmp .Lnext

    # ================= zero flux =================
.Lzero:
    mov %r10, %r8
    imul $40, %r8, %r8
    add %rbp, %r8
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r8)
    movsd %xmm0, 8(%r8)
    movsd %xmm0, 16(%r8)
    movsd %xmm0, 24(%r8)
    movsd %xmm0, 32(%r8)

.Lnext:
    inc %r10
    jmp .Lface

.Ldone:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .note.GNU-stack,"",@progbits
