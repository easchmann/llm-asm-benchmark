/*
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * SysV AMD64: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid,
 *             xmm0=tiny, r9=flux
 *
 * Stack frame slots (offsets from rsp):
 *   0..48   left  state: rho,u,v,w,p,gamma,eps
 *   56..104 right state: rho,u,v,w,p,gamma,eps
 *   112 tiny, 120 hybrid, 128 flux output pointer for this face
 *   136 cL, 144 cR, 152 SL, 160 SR, 168 EL, 176 ER
 *   184 q*, 192 p*, 200 NL, 208 NR, 216 DL, 224 DR, 232 use-HLLE flag
 *   240..272 F_L, 280..312 F_R, 320..352 U_L, 360..392 U_R
 *   400..432 U*_L, 440..472 U*_R
 */

    .text
    .globl spark_riemann
    .type  spark_riemann, @function

/* zero-flux test on slot \off: branch to \lbl if 0 < x < tiny */
    .macro CHKPOS off, lbl
    movsd  \off(%rsp), %xmm1
    xorpd  %xmm2, %xmm2
    comisd %xmm2, %xmm1          # xmm1 vs 0
    jbe    .Lskip\@
    movsd  112(%rsp), %xmm2      # tiny
    comisd %xmm2, %xmm1          # xmm1 vs tiny
    jb     \lbl
.Lskip\@:
    .endm

/* eps-energy: dst = 0.5*rho*|u|^2 + eps for state base \b */
    .macro ENERGY b, dst
    movsd  (\b+8)(%rsp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  (\b+16)(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  (\b+24)(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  (\b)(%rsp), %xmm0
    mulsd  .Lhalf(%rip), %xmm0
    addsd  (\b+48)(%rsp), %xmm0
    movsd  %xmm0, \dst(%rsp)
    .endm

/* U[0..4] and F[0..4] for state base \b, energy slot \eslot */
    .macro FSTATE b, eslot, uoff, foff
    movsd  (\b)(%rsp), %xmm0      # rho
    movsd  (\b+8)(%rsp), %xmm1    # u
    movsd  (\b+16)(%rsp), %xmm2   # v
    movsd  (\b+24)(%rsp), %xmm3   # w
    movsd  (\b+32)(%rsp), %xmm4   # p
    movapd %xmm0, %xmm5
    mulsd  %xmm1, %xmm5           # rho*u
    movsd  %xmm0, (\uoff+0)(%rsp)
    movsd  %xmm5, (\uoff+8)(%rsp)
    movapd %xmm0, %xmm6
    mulsd  %xmm2, %xmm6           # rho*v
    movsd  %xmm6, (\uoff+16)(%rsp)
    movapd %xmm0, %xmm7
    mulsd  %xmm3, %xmm7           # rho*w
    movsd  %xmm7, (\uoff+24)(%rsp)
    movsd  \eslot(%rsp), %xmm8    # E
    movsd  %xmm8, (\uoff+32)(%rsp)
    # fluxes
    movsd  %xmm5, (\foff+0)(%rsp)
    movapd %xmm5, %xmm9
    mulsd  %xmm1, %xmm9
    addsd  %xmm4, %xmm9
    movsd  %xmm9, (\foff+8)(%rsp)
    movapd %xmm5, %xmm10
    mulsd  %xmm2, %xmm10
    movsd  %xmm10, (\foff+16)(%rsp)
    movapd %xmm5, %xmm11
    mulsd  %xmm3, %xmm11
    movsd  %xmm11, (\foff+24)(%rsp)
    movapd %xmm8, %xmm12
    addsd  %xmm4, %xmm12
    mulsd  %xmm1, %xmm12
    movsd  %xmm12, (\foff+32)(%rsp)
    .endm

    .align 16
spark_riemann:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $488, %rsp

    movq  %rdi, %r12              # n
    movq  %rsi, %r13              # qm
    movq  %rdx, %r14              # qp
    movq  %rcx, %r15              # shock
    movq  %r9,  %rbp              # flux
    movq  %r8, 120(%rsp)          # hybrid
    movsd %xmm0, 112(%rsp)       # tiny
    xorl  %ebx, %ebx              # f = 0

.Lloop:
    cmpq  %r12, %rbx
    jg    .Ldone

    # r10 = &qp[7f] (left state),  r11 = &qm[7(f+1)] (right state)
    movq  %rbx, %rax
    imulq $56, %rax, %rax
    leaq  (%r14,%rax), %r10
    leaq  56(%r13,%rax), %r11

    # copy both states to the stack frame
    xorl  %edi, %edi
.Lcopy:
    movsd (%r10,%rdi,8), %xmm0
    movsd %xmm0, (%rsp,%rdi,8)
    movsd (%r11,%rdi,8), %xmm0
    movsd %xmm0, 56(%rsp,%rdi,8)
    incq  %rdi
    cmpq  $7, %rdi
    jb    .Lcopy

    # shock flag for this face: shock[f] | shock[f+1], only if hybrid
    xorl  %eax, %eax
    cmpq  $0, 120(%rsp)
    je    .Lnosh
    movq  (%r15,%rbx,8), %rax
    orq   8(%r15,%rbx,8), %rax
.Lnosh:
    movq  %rax, 232(%rsp)

    # output pointer flux + 5*f doubles
    movq  %rbx, %rax
    imulq $40, %rax, %rax
    addq  %rbp, %rax
    movq  %rax, 128(%rsp)

    # zero-flux checks: rho_L, p_L, rho_R, p_R
    CHKPOS 0,  .Lzero
    CHKPOS 32, .Lzero
    CHKPOS 56, .Lzero
    CHKPOS 88, .Lzero

    # sound speeds
    movsd 40(%rsp), %xmm0         # gL
    mulsd 32(%rsp), %xmm0         # gL*pL
    divsd 0(%rsp), %xmm0          # /rhoL
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 136(%rsp)        # cL
    movsd 96(%rsp), %xmm0         # gR
    mulsd 88(%rsp), %xmm0         # gR*pR
    divsd 56(%rsp), %xmm0         # /rhoR
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 144(%rsp)        # cR

    # SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
    movsd 8(%rsp), %xmm0
    subsd 136(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 144(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 152(%rsp)        # SL
    movsd 8(%rsp), %xmm0
    addsd 136(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 144(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 160(%rsp)        # SR

    # total energies
    ENERGY 0, 168                 # EL
    ENERGY 56, 176                # ER

    # U_s and F_s
    FSTATE 0,  168, 320, 240
    FSTATE 56, 176, 360, 280

    # NL = SL - uL, NR = SR - uR
    movsd 152(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)        # NL
    movsd 160(%rsp), %xmm1
    subsd 64(%rsp), %xmm1
    movsd %xmm1, 208(%rsp)        # NR

    # q* = (rhoR uR NR - rhoL uL NL + pL - pR) / (rhoR NR - rhoL NL)
    movsd 56(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    mulsd %xmm1, %xmm2            # rhoR uR NR
    movsd 0(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    mulsd %xmm0, %xmm3            # rhoL uL NL
    subsd %xmm3, %xmm2
    addsd 32(%rsp), %xmm2         # + pL
    subsd 88(%rsp), %xmm2         # - pR
    movsd 56(%rsp), %xmm4
    mulsd %xmm1, %xmm4            # rhoR NR
    movsd 0(%rsp), %xmm5
    mulsd %xmm0, %xmm5            # rhoL NL
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 184(%rsp)        # q*

    # DL = SL - q*, DR = SR - q*
    movsd 152(%rsp), %xmm0
    subsd 184(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 160(%rsp), %xmm0
    subsd 184(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)

    # p* = rhoL NL (q* - uL) + pL
    movsd 0(%rsp), %xmm0
    mulsd 200(%rsp), %xmm0
    movsd 184(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)        # p*

    # U*_L
    movsd 0(%rsp), %xmm0
    mulsd 200(%rsp), %xmm0
    divsd 216(%rsp), %xmm0        # rhoL NL / DL
    movsd %xmm0, 400(%rsp)
    movapd %xmm0, %xmm1
    mulsd 184(%rsp), %xmm1
    movsd %xmm1, 408(%rsp)
    movapd %xmm0, %xmm1
    mulsd 16(%rsp), %xmm1         # * vL
    movsd %xmm1, 416(%rsp)
    movapd %xmm0, %xmm1
    mulsd 24(%rsp), %xmm1         # * wL
    movsd %xmm1, 424(%rsp)
    movsd 168(%rsp), %xmm1        # EL
    mulsd 200(%rsp), %xmm1        # EL NL
    movsd 192(%rsp), %xmm2
    mulsd 184(%rsp), %xmm2        # p* q*
    addsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm2
    mulsd 8(%rsp), %xmm2          # pL uL
    subsd %xmm2, %xmm1
    divsd 216(%rsp), %xmm1        # / DL
    movsd %xmm1, 432(%rsp)

    # U*_R
    movsd 56(%rsp), %xmm0
    mulsd 208(%rsp), %xmm0
    divsd 224(%rsp), %xmm0        # rhoR NR / DR
    movsd %xmm0, 440(%rsp)
    movapd %xmm0, %xmm1
    mulsd 184(%rsp), %xmm1
    movsd %xmm1, 448(%rsp)
    movapd %xmm0, %xmm1
    mulsd 72(%rsp), %xmm1         # * vR
    movsd %xmm1, 456(%rsp)
    movapd %xmm0, %xmm1
    mulsd 80(%rsp), %xmm1         # * wR
    movsd %xmm1, 464(%rsp)
    movsd 176(%rsp), %xmm1        # ER
    mulsd 208(%rsp), %xmm1        # ER NR
    movsd 192(%rsp), %xmm2
    mulsd 184(%rsp), %xmm2        # p* q*
    addsd %xmm2, %xmm1
    movsd 88(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2         # pR uR
    subsd %xmm2, %xmm1
    divsd 224(%rsp), %xmm1        # / DR
    movsd %xmm1, 472(%rsp)

    # select flux
    cmpq  $0, 232(%rsp)
    jne   .Lhlle

    # ---- HLLC ----
    xorpd %xmm1, %xmm1
    movsd 152(%rsp), %xmm0        # SL
    comisd %xmm1, %xmm0
    jae   .Lcopy_FL
    movsd 184(%rsp), %xmm0        # q*
    comisd %xmm1, %xmm0
    jae   .Lmid_L
    movsd 160(%rsp), %xmm0        # SR
    comisd %xmm1, %xmm0
    jae   .Lmid_R
    jmp   .Lcopy_FR

    # ---- HLLE ----
.Lhlle:
    xorpd %xmm1, %xmm1
    movsd 152(%rsp), %xmm0        # SL
    comisd %xmm1, %xmm0
    ja    .Lcopy_FL
    movsd 160(%rsp), %xmm0        # SR
    comisd %xmm1, %xmm0
    jb    .Lcopy_FR
    movsd 160(%rsp), %xmm13
    mulsd 152(%rsp), %xmm13       # SR*SL
    movsd 160(%rsp), %xmm14
    subsd 152(%rsp), %xmm14       # SR-SL
    movq  128(%rsp), %rdx
    xorl  %edi, %edi
.Lhl:
    movsd 240(%rsp,%rdi,8), %xmm0
    mulsd 160(%rsp), %xmm0        # SR*F_L
    movsd 280(%rsp,%rdi,8), %xmm1
    mulsd 152(%rsp), %xmm1        # SL*F_R
    subsd %xmm1, %xmm0
    movsd 360(%rsp,%rdi,8), %xmm2
    subsd 320(%rsp,%rdi,8), %xmm2 # U_R - U_L
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, (%rdx,%rdi,8)
    incq  %rdi
    cmpq  $5, %rdi
    jb    .Lhl
    jmp   .Lnext

    # ---- output blocks ----
.Lcopy_FL:
    movq  128(%rsp), %rdx
    xorl  %edi, %edi
.Lcpl:
    movsd 240(%rsp,%rdi,8), %xmm0
    movsd %xmm0, (%rdx,%rdi,8)
    incq  %rdi
    cmpq  $5, %rdi
    jb    .Lcpl
    jmp   .Lnext

.Lcopy_FR:
    movq  128(%rsp), %rdx
    xorl  %edi, %edi
.Lcpr:
    movsd 280(%rsp,%rdi,8), %xmm0
    movsd %xmm0, (%rdx,%rdi,8)
    incq  %rdi
    cmpq  $5, %rdi
    jb    .Lcpr
    jmp   .Lnext

.Lmid_L:                          # F_L + SL (U*_L - U_L)
    movq  128(%rsp), %rdx
    xorl  %edi, %edi
.Lmidl:
    movsd 400(%rsp,%rdi,8), %xmm0
    subsd 320(%rsp,%rdi,8), %xmm0
    mulsd 152(%rsp), %xmm0
    addsd 240(%rsp,%rdi,8), %xmm0
    movsd %xmm0, (%rdx,%rdi,8)
    incq  %rdi
    cmpq  $5, %rdi
    jb    .Lmidl
    jmp   .Lnext

.Lmid_R:                          # F_R + SR (U*_R - U_R)
    movq  128(%rsp), %rdx
    xorl  %edi, %edi
.Lmidr:
    movsd 440(%rsp,%rdi,8), %xmm0
    subsd 360(%rsp,%rdi,8), %xmm0
    mulsd 160(%rsp), %xmm0
    addsd 280(%rsp,%rdi,8), %xmm0
    movsd %xmm0, (%rdx,%rdi,8)
    incq  %rdi
    cmpq  $5, %rdi
    jb    .Lmidr
    jmp   .Lnext

.Lzero:
    movq  128(%rsp), %rdx
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rdx)
    movsd %xmm0, 8(%rdx)
    movsd %xmm0, 16(%rdx)
    movsd %xmm0, 24(%rdx)
    movsd %xmm0, 32(%rdx)
    # fall through

.Lnext:
    incq  %rbx
    jmp   .Lloop

.Ldone:
    addq  $488, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
