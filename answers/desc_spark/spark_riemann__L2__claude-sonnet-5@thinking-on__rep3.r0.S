# spark_riemann: HLLC/HLLE Riemann solver with hybrid shock switch
# void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny,
#                     double *flux)
#
# SysV AMD64 calling convention:
#   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, r9 = flux
#   xmm0 = tiny
#
# Per-cell state layout (7 doubles): rho=0, u=8, v=16, w=24, p=32,
# gamma=40, eps=48 (byte offsets).
#
# Persistent registers through the per-face loop:
#   r10 = pointer to L state (qp of cell f-1)
#   r11 = pointer to R state (qm of cell f)
#   r12 = pointer to shock[f]  (shock[f+1] is at 8(%r12))
#   r13 = pointer to flux[5*f]
#   r14 = remaining face count (starts at n+1)
#   r8  = hybrid flag (read only)
#   xmm12 = 0.5, xmm13 = tiny, xmm14 = 0.0

.section .rodata
.align 8
.LC_half:
    .double 0.5

.section .text
.globl spark_riemann
.type spark_riemann,@function
spark_riemann:
    push %r12
    push %r13
    push %r14
    sub  $336, %rsp

    movsd %xmm0, %xmm13              # tiny
    movsd .LC_half(%rip), %xmm12     # 0.5
    pxor  %xmm14, %xmm14             # 0.0

    mov  %rdx, %r10                  # L ptr = qp + 0
    lea  56(%rsi), %r11              # R ptr = qm + 56
    mov  %rcx, %r12                  # shock ptr
    mov  %r9,  %r13                  # flux ptr
    lea  1(%rdi), %r14               # loop count = n+1

.Lface_loop:
    # ---------------- skip condition check ----------------
    movsd 0(%r10), %xmm1             # rho_L
    comisd %xmm14, %xmm1
    seta  %al
    comisd %xmm13, %xmm1
    setb  %cl
    andb  %cl, %al

    movsd 32(%r10), %xmm1            # p_L
    comisd %xmm14, %xmm1
    seta  %cl
    comisd %xmm13, %xmm1
    setb  %dl
    andb  %dl, %cl
    orb   %cl, %al

    movsd 0(%r11), %xmm1             # rho_R
    comisd %xmm14, %xmm1
    seta  %cl
    comisd %xmm13, %xmm1
    setb  %dl
    andb  %dl, %cl
    orb   %cl, %al

    movsd 32(%r11), %xmm1            # p_R
    comisd %xmm14, %xmm1
    seta  %cl
    comisd %xmm13, %xmm1
    setb  %dl
    andb  %dl, %cl
    orb   %cl, %al

    testb %al, %al
    jnz   .Lzero

    # ---------------- c_L, c_R ----------------
    movsd 40(%r10), %xmm0
    mulsd 32(%r10), %xmm0
    divsd 0(%r10), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 0(%rsp)             # cL

    movsd 40(%r11), %xmm0
    mulsd 32(%r11), %xmm0
    divsd 0(%r11), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 8(%rsp)             # cR

    # ---------------- S_L, S_R ----------------
    movsd 8(%r10), %xmm0
    movsd %xmm0, %xmm1
    subsd 0(%rsp), %xmm0             # u_L - cL
    addsd 0(%rsp), %xmm1             # u_L + cL

    movsd 8(%r11), %xmm2
    movsd %xmm2, %xmm3
    subsd 8(%rsp), %xmm2             # u_R - cR
    addsd 8(%rsp), %xmm3             # u_R + cR

    minsd %xmm2, %xmm0                # SL
    movsd %xmm0, 16(%rsp)
    maxsd %xmm3, %xmm1                # SR
    movsd %xmm1, 24(%rsp)

    # ---------------- E_L, E_R ----------------
    movsd 8(%r10), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r10), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r10), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%r10), %xmm0
    mulsd %xmm12, %xmm0
    addsd 48(%r10), %xmm0
    movsd %xmm0, 80(%rsp)             # EL

    movsd 8(%r11), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%r11), %xmm0
    mulsd %xmm12, %xmm0
    addsd 48(%r11), %xmm0
    movsd %xmm0, 88(%rsp)             # ER

    # ---------------- F_L ----------------
    movsd 0(%r10), %xmm0
    mulsd 8(%r10), %xmm0               # rho_L*u_L
    movsd %xmm0, 96(%rsp)              # FL0

    movsd %xmm0, %xmm1
    mulsd 8(%r10), %xmm1
    addsd 32(%r10), %xmm1
    movsd %xmm1, 104(%rsp)             # FL1

    movsd %xmm0, %xmm1
    mulsd 16(%r10), %xmm1
    movsd %xmm1, 112(%rsp)             # FL2

    movsd %xmm0, %xmm1
    mulsd 24(%r10), %xmm1
    movsd %xmm1, 120(%rsp)             # FL3

    movsd 80(%rsp), %xmm1
    addsd 32(%r10), %xmm1
    mulsd 8(%r10), %xmm1
    movsd %xmm1, 128(%rsp)             # FL4

    # ---------------- F_R ----------------
    movsd 0(%r11), %xmm0
    mulsd 8(%r11), %xmm0
    movsd %xmm0, 136(%rsp)             # FR0

    movsd %xmm0, %xmm1
    mulsd 8(%r11), %xmm1
    addsd 32(%r11), %xmm1
    movsd %xmm1, 144(%rsp)             # FR1

    movsd %xmm0, %xmm1
    mulsd 16(%r11), %xmm1
    movsd %xmm1, 152(%rsp)             # FR2

    movsd %xmm0, %xmm1
    mulsd 24(%r11), %xmm1
    movsd %xmm1, 160(%rsp)             # FR3

    movsd 88(%rsp), %xmm1
    addsd 32(%r11), %xmm1
    mulsd 8(%r11), %xmm1
    movsd %xmm1, 168(%rsp)             # FR4

    # ---------------- U_L ----------------
    movsd 0(%r10), %xmm0
    movsd %xmm0, 176(%rsp)             # UL0
    movsd %xmm0, %xmm1
    mulsd 8(%r10), %xmm1
    movsd %xmm1, 184(%rsp)             # UL1
    movsd %xmm0, %xmm1
    mulsd 16(%r10), %xmm1
    movsd %xmm1, 192(%rsp)             # UL2
    movsd %xmm0, %xmm1
    mulsd 24(%r10), %xmm1
    movsd %xmm1, 200(%rsp)             # UL3
    movsd 80(%rsp), %xmm1
    movsd %xmm1, 208(%rsp)             # UL4

    # ---------------- U_R ----------------
    movsd 0(%r11), %xmm0
    movsd %xmm0, 216(%rsp)             # UR0
    movsd %xmm0, %xmm1
    mulsd 8(%r11), %xmm1
    movsd %xmm1, 224(%rsp)             # UR1
    movsd %xmm0, %xmm1
    mulsd 16(%r11), %xmm1
    movsd %xmm1, 232(%rsp)             # UR2
    movsd %xmm0, %xmm1
    mulsd 24(%r11), %xmm1
    movsd %xmm1, 240(%rsp)             # UR3
    movsd 88(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)             # UR4

    # ---------------- choose HLLC or HLLE ----------------
    testq %r8, %r8
    jz    .Lhllc_path
    movq  (%r12), %rax
    orq   8(%r12), %rax
    testq %rax, %rax
    jnz   .Lhlle_path
    jmp   .Lhllc_path

.Lhlle_path:
    movsd 16(%rsp), %xmm0             # SL
    comisd %xmm14, %xmm0
    ja    .Lhlle_copyFL

    movsd 24(%rsp), %xmm0             # SR
    comisd %xmm14, %xmm0
    jb    .Lhlle_copyFR

    movsd 24(%rsp), %xmm10            # SR
    movsd 16(%rsp), %xmm11            # SL
    movsd %xmm10, %xmm9
    subsd %xmm11, %xmm9               # SR-SL
    movsd %xmm10, %xmm8
    mulsd %xmm11, %xmm8                # SR*SL

    movsd 96(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 136(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd 216(%rsp), %xmm1
    subsd 176(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm9, %xmm0
    movsd %xmm0, 0(%r13)

    movsd 104(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd 224(%rsp), %xmm1
    subsd 184(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm9, %xmm0
    movsd %xmm0, 8(%r13)

    movsd 112(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 152(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd 232(%rsp), %xmm1
    subsd 192(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm9, %xmm0
    movsd %xmm0, 16(%r13)

    movsd 120(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 160(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd 240(%rsp), %xmm1
    subsd 200(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm9, %xmm0
    movsd %xmm0, 24(%r13)

    movsd 128(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd 168(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd 248(%rsp), %xmm1
    subsd 208(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm9, %xmm0
    movsd %xmm0, 32(%r13)

    jmp .Lnext

.Lhlle_copyFL:
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd 120(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext

.Lhlle_copyFR:
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext

.Lhllc_path:
    movsd 16(%rsp), %xmm0             # SL
    subsd 8(%r10), %xmm0
    movsd %xmm0, 48(%rsp)             # NL

    movsd 24(%rsp), %xmm0             # SR
    subsd 8(%r11), %xmm0
    movsd %xmm0, 56(%rsp)             # NR

    movsd 0(%r11), %xmm0
    mulsd 8(%r11), %xmm0
    mulsd 56(%rsp), %xmm0              # rho_R*u_R*NR
    movsd 0(%r10), %xmm1
    mulsd 8(%r10), %xmm1
    mulsd 48(%rsp), %xmm1              # rho_L*u_L*NL
    subsd %xmm1, %xmm0
    addsd 32(%r10), %xmm0
    movsd 32(%r11), %xmm1
    subsd %xmm1, %xmm0                 # numerator

    movsd 0(%r11), %xmm1
    mulsd 56(%rsp), %xmm1              # rho_R*NR
    movsd 0(%r10), %xmm2
    mulsd 48(%rsp), %xmm2              # rho_L*NL
    subsd %xmm2, %xmm1                 # denom

    divsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)              # qstar

    movsd 32(%rsp), %xmm0
    subsd 8(%r10), %xmm0               # qstar - uL
    movsd 0(%r10), %xmm1
    mulsd 48(%rsp), %xmm1              # rho_L*NL
    mulsd %xmm1, %xmm0
    addsd 32(%r10), %xmm0
    movsd %xmm0, 40(%rsp)              # pstar

    movsd 16(%rsp), %xmm0
    subsd 32(%rsp), %xmm0
    movsd %xmm0, 64(%rsp)              # DL
    movsd 24(%rsp), %xmm0
    subsd 32(%rsp), %xmm0
    movsd %xmm0, 72(%rsp)              # DR

    movsd 16(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jae .Lhllc_copyFL

    movsd 32(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jae .Lhllc_br2

    movsd 24(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jae .Lhllc_br3

    jmp .Lhllc_copyFR

.Lhllc_br2:
    movsd 0(%r10), %xmm5
    mulsd 48(%rsp), %xmm5
    divsd 64(%rsp), %xmm5              # rhostarL
    movsd %xmm5, 256(%rsp)             # UsL0

    movsd %xmm5, %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)             # UsL1

    movsd %xmm5, %xmm0
    mulsd 16(%r10), %xmm0
    movsd %xmm0, 272(%rsp)             # UsL2

    movsd %xmm5, %xmm0
    mulsd 24(%r10), %xmm0
    movsd %xmm0, 280(%rsp)             # UsL3

    movsd 80(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    mulsd 32(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%r10), %xmm1
    mulsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    divsd 64(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)             # UsL4

    movsd 256(%rsp), %xmm0
    subsd 176(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 0(%r13)

    movsd 264(%rsp), %xmm0
    subsd 184(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 8(%r13)

    movsd 272(%rsp), %xmm0
    subsd 192(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd %xmm0, 16(%r13)

    movsd 280(%rsp), %xmm0
    subsd 200(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    addsd 120(%rsp), %xmm0
    movsd %xmm0, 24(%r13)

    movsd 288(%rsp), %xmm0
    subsd 208(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    addsd 128(%rsp), %xmm0
    movsd %xmm0, 32(%r13)

    jmp .Lnext

.Lhllc_br3:
    movsd 0(%r11), %xmm5
    mulsd 56(%rsp), %xmm5
    divsd 72(%rsp), %xmm5              # rhostarR
    movsd %xmm5, 296(%rsp)             # UsR0

    movsd %xmm5, %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)             # UsR1

    movsd %xmm5, %xmm0
    mulsd 16(%r11), %xmm0
    movsd %xmm0, 312(%rsp)             # UsR2

    movsd %xmm5, %xmm0
    mulsd 24(%r11), %xmm0
    movsd %xmm0, 320(%rsp)             # UsR3

    movsd 88(%rsp), %xmm0
    mulsd 56(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    mulsd 32(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%r11), %xmm1
    mulsd 8(%r11), %xmm1
    subsd %xmm1, %xmm0
    divsd 72(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)             # UsR4

    movsd 296(%rsp), %xmm0
    subsd 216(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    addsd 136(%rsp), %xmm0
    movsd %xmm0, 0(%r13)

    movsd 304(%rsp), %xmm0
    subsd 224(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    addsd 144(%rsp), %xmm0
    movsd %xmm0, 8(%r13)

    movsd 312(%rsp), %xmm0
    subsd 232(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    addsd 152(%rsp), %xmm0
    movsd %xmm0, 16(%r13)

    movsd 320(%rsp), %xmm0
    subsd 240(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    addsd 160(%rsp), %xmm0
    movsd %xmm0, 24(%r13)

    movsd 328(%rsp), %xmm0
    subsd 248(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    addsd 168(%rsp), %xmm0
    movsd %xmm0, 32(%r13)

    jmp .Lnext

.Lhllc_copyFL:
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd 120(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext

.Lhllc_copyFR:
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext

.Lzero:
    movsd %xmm14, 0(%r13)
    movsd %xmm14, 8(%r13)
    movsd %xmm14, 16(%r13)
    movsd %xmm14, 24(%r13)
    movsd %xmm14, 32(%r13)

.Lnext:
    add $56, %r10
    add $56, %r11
    add $8,  %r12
    add $40, %r13
    dec %r14
    jnz .Lface_loop

    add  $336, %rsp
    pop  %r14
    pop  %r13
    pop  %r12
    ret
.size spark_riemann, .-spark_riemann
