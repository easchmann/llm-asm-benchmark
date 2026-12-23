# spark_riemann - HLLC/HLLE Riemann solver for SPARK-like finite-volume code
# x86-64 SysV AT&T syntax, SSE2 scalar double precision arithmetic.

    .section .rodata
    .align 8
.LCzero:
    .double 0.0
.LChalf:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function

# ---- helper macros: compute flux/conserved components ----
# dst = rho*u
.macro CALC_FLUX0 rho, u, dst
    movsd \rho, \dst
    mulsd \u, \dst
.endm
# dst = rho*u*u + p
.macro CALC_FLUX1 rho, u, p, dst
    movsd \rho, \dst
    mulsd \u, \dst
    mulsd \u, \dst
    addsd \p, \dst
.endm
# dst = rho*u*v
.macro CALC_FLUX2 rho, u, v, dst
    movsd \rho, \dst
    mulsd \u, \dst
    mulsd \v, \dst
.endm
# dst = rho*u*w
.macro CALC_FLUX3 rho, u, w, dst
    movsd \rho, \dst
    mulsd \u, \dst
    mulsd \w, \dst
.endm
# dst = (E+p)*u
.macro CALC_FLUX4 Emem, p, u, dst
    movsd \Emem, \dst
    addsd \p, \dst
    mulsd \u, \dst
.endm

.macro CALC_CON0 rho, dst
    movsd \rho, \dst
.endm
.macro CALC_CON1 rho, u, dst
    movsd \rho, \dst
    mulsd \u, \dst
.endm
.macro CALC_CON2 rho, v, dst
    movsd \rho, \dst
    mulsd \v, \dst
.endm
.macro CALC_CON3 rho, w, dst
    movsd \rho, \dst
    mulsd \w, \dst
.endm
.macro CALC_CON4 Emem, dst
    movsd \Emem, \dst
.endm

# Stack layout (offsets from rsp inside the loop, 128 bytes reserved):
#  0  : tiny
#  8  : EL
# 16  : ER
# 24  : SL
# 32  : SR
# 40  : scratch (CSL, then SRmuR)
# 48  : scratch (CSR, then SLmuL)
# 56  : QS
# 64  : PS
# 72  : scratch (numerator / S)
# 80  : scratch (TMP0 / SmQS)
# 88  : scratch (TMP1 / r)
# 96  : scratch (DENOM / star0)
# 104 : scratch (SRSL)
# 112,120 : unused reserve

# Registers across the loop:
#  rbx = counter (n+1 .. 0)
#  rbp = qp_ptr (left-face state, cell f-1)
#  r12 = qm_ptr (right-face state, cell f)
#  r13 = shock_ptr -> shock[f]; shock[f+1] at r13+8
#  r14 = flux_ptr
#  r15 = hybrid

spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp

    movsd %xmm0, (%rsp)        # save tiny
    leaq 1(%rdi), %rbx         # counter = n+1
    movq %rdx, %rbp            # qp_ptr = qp
    leaq 56(%rsi), %r12        # qm_ptr = qm+56
    movq %rcx, %r13            # shock_ptr = shock
    movq %r9, %r14             # flux_ptr = flux
    movq %r8, %r15             # hybrid

.Lloop:
    testq %rbx, %rbx
    jz .Ldone

    # load left state (qp) into xmm0..xmm6
    movsd 0(%rbp), %xmm0
    movsd 8(%rbp), %xmm1
    movsd 16(%rbp), %xmm2
    movsd 24(%rbp), %xmm3
    movsd 32(%rbp), %xmm4
    movsd 40(%rbp), %xmm5
    movsd 48(%rbp), %xmm6

    # load right state (qm) into xmm7..xmm13
    movsd 0(%r12), %xmm7
    movsd 8(%r12), %xmm8
    movsd 16(%r12), %xmm9
    movsd 24(%r12), %xmm10
    movsd 32(%r12), %xmm11
    movsd 40(%r12), %xmm12
    movsd 48(%r12), %xmm13

    movsd (%rsp), %xmm14       # tiny

    ucomisd .LCzero(%rip), %xmm0
    jbe .Lskip1
    ucomisd %xmm14, %xmm0
    jb .Lzero
.Lskip1:
    ucomisd .LCzero(%rip), %xmm7
    jbe .Lskip2
    ucomisd %xmm14, %xmm7
    jb .Lzero
.Lskip2:
    ucomisd .LCzero(%rip), %xmm4
    jbe .Lskip3
    ucomisd %xmm14, %xmm4
    jb .Lzero
.Lskip3:
    ucomisd .LCzero(%rip), %xmm11
    jbe .Lskip4
    ucomisd %xmm14, %xmm11
    jb .Lzero
.Lskip4:

    # csL = sqrt(gL*pL/rhoL)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 40(%rsp)

    # csR = sqrt(gR*pR/rhoR)
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, 48(%rsp)

    # EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eL
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm0, %xmm14
    mulsd .LChalf(%rip), %xmm14
    addsd %xmm6, %xmm14
    movsd %xmm14, 8(%rsp)

    # ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + eR
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm7, %xmm14
    mulsd .LChalf(%rip), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 16(%rsp)

    # SL = min(uL-csL, uR-csR)
    movsd %xmm1, %xmm14
    subsd 40(%rsp), %xmm14
    movsd %xmm8, %xmm15
    subsd 48(%rsp), %xmm15
    minsd %xmm15, %xmm14
    movsd %xmm14, 24(%rsp)

    # SR = max(uL+csL, uR+csR)
    movsd %xmm1, %xmm14
    addsd 40(%rsp), %xmm14
    movsd %xmm8, %xmm15
    addsd 48(%rsp), %xmm15
    maxsd %xmm15, %xmm14
    movsd %xmm14, 32(%rsp)

    testq %r15, %r15
    jz .Lhllc
    movq (%r13), %rax
    movq 8(%r13), %rdx
    testq %rax, %rax
    jnz .Lhlle
    testq %rdx, %rdx
    jnz .Lhlle
    jmp .Lhllc

# ------------- HLLE -------------
.Lhlle:
    movsd 24(%rsp), %xmm14
    ucomisd .LCzero(%rip), %xmm14
    ja .Lstore_fluxL
    movsd 32(%rsp), %xmm14
    ucomisd .LCzero(%rip), %xmm14
    jb .Lstore_fluxR

    movsd 32(%rsp), %xmm14
    mulsd 24(%rsp), %xmm14
    movsd %xmm14, 104(%rsp)        # SRSL
    movsd 32(%rsp), %xmm14
    subsd 24(%rsp), %xmm14
    movsd %xmm14, 96(%rsp)         # DENOM

    # component 0 : mass
    CALC_FLUX0 %xmm0, %xmm1, %xmm14
    movsd %xmm14, 80(%rsp)
    CALC_FLUX0 %xmm7, %xmm8, %xmm14
    movsd %xmm14, 88(%rsp)
    CALC_CON0 %xmm7, %xmm14
    CALC_CON0 %xmm0, %xmm15
    subsd %xmm15, %xmm14
    mulsd 104(%rsp), %xmm14
    movsd 32(%rsp), %xmm15
    mulsd 80(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd 24(%rsp), %xmm15
    mulsd 88(%rsp), %xmm15
    subsd %xmm15, %xmm14
    divsd 96(%rsp), %xmm14
    movsd %xmm14, 0(%r14)

    # component 1 : x-momentum
    CALC_FLUX1 %xmm0, %xmm1, %xmm4, %xmm14
    movsd %xmm14, 80(%rsp)
    CALC_FLUX1 %xmm7, %xmm8, %xmm11, %xmm14
    movsd %xmm14, 88(%rsp)
    CALC_CON1 %xmm7, %xmm8, %xmm14
    CALC_CON1 %xmm0, %xmm1, %xmm15
    subsd %xmm15, %xmm14
    mulsd 104(%rsp), %xmm14
    movsd 32(%rsp), %xmm15
    mulsd 80(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd 24(%rsp), %xmm15
    mulsd 88(%rsp), %xmm15
    subsd %xmm15, %xmm14
    divsd 96(%rsp), %xmm14
    movsd %xmm14, 8(%r14)

    # component 2 : y-momentum
    CALC_FLUX2 %xmm0, %xmm1, %xmm2, %xmm14
    movsd %xmm14, 80(%rsp)
    CALC_FLUX2 %xmm7, %xmm8, %xmm9, %xmm14
    movsd %xmm14, 88(%rsp)
    CALC_CON2 %xmm7, %xmm9, %xmm14
    CALC_CON2 %xmm0, %xmm2, %xmm15
    subsd %xmm15, %xmm14
    mulsd 104(%rsp), %xmm14
    movsd 32(%rsp), %xmm15
    mulsd 80(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd 24(%rsp), %xmm15
    mulsd 88(%rsp), %xmm15
    subsd %xmm15, %xmm14
    divsd 96(%rsp), %xmm14
    movsd %xmm14, 16(%r14)

    # component 3 : z-momentum
    CALC_FLUX3 %xmm0, %xmm1, %xmm3, %xmm14
    movsd %xmm14, 80(%rsp)
    CALC_FLUX3 %xmm7, %xmm8, %xmm10, %xmm14
    movsd %xmm14, 88(%rsp)
    CALC_CON3 %xmm7, %xmm10, %xmm14
    CALC_CON3 %xmm0, %xmm3, %xmm15
    subsd %xmm15, %xmm14
    mulsd 104(%rsp), %xmm14
    movsd 32(%rsp), %xmm15
    mulsd 80(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd 24(%rsp), %xmm15
    mulsd 88(%rsp), %xmm15
    subsd %xmm15, %xmm14
    divsd 96(%rsp), %xmm14
    movsd %xmm14, 24(%r14)

    # component 4 : energy
    CALC_FLUX4 8(%rsp), %xmm4, %xmm1, %xmm14
    movsd %xmm14, 80(%rsp)
    CALC_FLUX4 16(%rsp), %xmm11, %xmm8, %xmm14
    movsd %xmm14, 88(%rsp)
    CALC_CON4 16(%rsp), %xmm14
    CALC_CON4 8(%rsp), %xmm15
    subsd %xmm15, %xmm14
    mulsd 104(%rsp), %xmm14
    movsd 32(%rsp), %xmm15
    mulsd 80(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd 24(%rsp), %xmm15
    mulsd 88(%rsp), %xmm15
    subsd %xmm15, %xmm14
    divsd 96(%rsp), %xmm14
    movsd %xmm14, 32(%r14)
    jmp .Lnext

# ------------- HLLC -------------
.Lhllc:
    movsd 24(%rsp), %xmm14
    ucomisd .LCzero(%rip), %xmm14
    jae .Lstore_fluxL

    movsd 32(%rsp), %xmm14
    subsd %xmm8, %xmm14
    movsd %xmm14, 40(%rsp)          # SRmuR
    movsd 24(%rsp), %xmm15
    subsd %xmm1, %xmm15
    movsd %xmm15, 48(%rsp)          # SLmuL

    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd 40(%rsp), %xmm14
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd 48(%rsp), %xmm15
    subsd %xmm15, %xmm14
    addsd %xmm4, %xmm14
    subsd %xmm11, %xmm14
    movsd %xmm14, 72(%rsp)           # numerator

    movsd %xmm7, %xmm14
    mulsd 40(%rsp), %xmm14
    movsd %xmm0, %xmm15
    mulsd 48(%rsp), %xmm15
    subsd %xmm15, %xmm14             # denom

    movsd 72(%rsp), %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, 56(%rsp)           # QS

    movsd %xmm0, %xmm14
    mulsd 48(%rsp), %xmm14
    movsd 56(%rsp), %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, 64(%rsp)           # PS

    movsd 56(%rsp), %xmm14
    ucomisd .LCzero(%rip), %xmm14
    jae .Lhllc_star_left
    movsd 32(%rsp), %xmm14
    ucomisd .LCzero(%rip), %xmm14
    jae .Lhllc_star_right
    jmp .Lstore_fluxR

.Lhllc_star_left:
    movsd 24(%rsp), %xmm14          # S = SL
    movsd %xmm14, 72(%rsp)
    movsd %xmm14, %xmm15
    subsd 56(%rsp), %xmm15          # S-qs
    movsd %xmm15, 80(%rsp)
    movsd %xmm14, %xmm15
    subsd %xmm1, %xmm15             # S-uL
    divsd 80(%rsp), %xmm15          # r
    movsd %xmm15, 88(%rsp)
    movsd %xmm0, %xmm15
    mulsd 88(%rsp), %xmm15          # star0
    movsd %xmm15, 96(%rsp)

    CALC_FLUX0 %xmm0, %xmm1, %xmm7
    movsd 96(%rsp), %xmm15
    subsd %xmm0, %xmm15
    mulsd 72(%rsp), %xmm15
    addsd %xmm15, %xmm7
    movsd %xmm7, 0(%r14)

    CALC_FLUX1 %xmm0, %xmm1, %xmm4, %xmm7
    movsd 96(%rsp), %xmm15
    mulsd 56(%rsp), %xmm15
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    subsd %xmm8, %xmm15
    mulsd 72(%rsp), %xmm15
    addsd %xmm15, %xmm7
    movsd %xmm7, 8(%r14)

    CALC_FLUX2 %xmm0, %xmm1, %xmm2, %xmm7
    movsd 96(%rsp), %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    subsd %xmm8, %xmm15
    mulsd 72(%rsp), %xmm15
    addsd %xmm15, %xmm7
    movsd %xmm7, 16(%r14)

    CALC_FLUX3 %xmm0, %xmm1, %xmm3, %xmm7
    movsd 96(%rsp), %xmm15
    mulsd %xmm3, %xmm15
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm15
    mulsd 72(%rsp), %xmm15
    addsd %xmm15, %xmm7
    movsd %xmm7, 24(%r14)

    CALC_FLUX4 8(%rsp), %xmm4, %xmm1, %xmm7
    movsd 64(%rsp), %xmm15
    mulsd 56(%rsp), %xmm15
    movsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    subsd %xmm8, %xmm15
    divsd 80(%rsp), %xmm15
    movsd 8(%rsp), %xmm8
    mulsd 88(%rsp), %xmm8
    addsd %xmm15, %xmm8
    subsd 8(%rsp), %xmm8
    mulsd 72(%rsp), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, 32(%r14)
    jmp .Lnext

.Lhllc_star_right:
    movsd 32(%rsp), %xmm14          # S = SR
    movsd %xmm14, 72(%rsp)
    movsd %xmm14, %xmm15
    subsd 56(%rsp), %xmm15          # S-qs
    movsd %xmm15, 80(%rsp)
    movsd %xmm14, %xmm15
    subsd %xmm8, %xmm15             # S-uR
    divsd 80(%rsp), %xmm15          # r
    movsd %xmm15, 88(%rsp)
    movsd %xmm7, %xmm15
    mulsd 88(%rsp), %xmm15          # star0
    movsd %xmm15, 96(%rsp)

    CALC_FLUX0 %xmm7, %xmm8, %xmm0
    movsd 96(%rsp), %xmm15
    subsd %xmm7, %xmm15
    mulsd 72(%rsp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 0(%r14)

    CALC_FLUX1 %xmm7, %xmm8, %xmm11, %xmm0
    movsd 96(%rsp), %xmm15
    mulsd 56(%rsp), %xmm15
    movsd %xmm7, %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm15
    mulsd 72(%rsp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 8(%r14)

    CALC_FLUX2 %xmm7, %xmm8, %xmm9, %xmm0
    movsd 96(%rsp), %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm7, %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm15
    mulsd 72(%rsp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 16(%r14)

    CALC_FLUX3 %xmm7, %xmm8, %xmm10, %xmm0
    movsd 96(%rsp), %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm7, %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm15
    mulsd 72(%rsp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 24(%r14)

    CALC_FLUX4 16(%rsp), %xmm11, %xmm8, %xmm0
    movsd 64(%rsp), %xmm15
    mulsd 56(%rsp), %xmm15
    movsd %xmm11, %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm15
    divsd 80(%rsp), %xmm15
    movsd 16(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    addsd %xmm15, %xmm1
    subsd 16(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r14)
    jmp .Lnext

# ------------- plain left / right physical flux -------------
.Lstore_fluxL:
    CALC_FLUX0 %xmm0, %xmm1, %xmm14
    movsd %xmm14, 0(%r14)
    CALC_FLUX1 %xmm0, %xmm1, %xmm4, %xmm14
    movsd %xmm14, 8(%r14)
    CALC_FLUX2 %xmm0, %xmm1, %xmm2, %xmm14
    movsd %xmm14, 16(%r14)
    CALC_FLUX3 %xmm0, %xmm1, %xmm3, %xmm14
    movsd %xmm14, 24(%r14)
    CALC_FLUX4 8(%rsp), %xmm4, %xmm1, %xmm14
    movsd %xmm14, 32(%r14)
    jmp .Lnext

.Lstore_fluxR:
    CALC_FLUX0 %xmm7, %xmm8, %xmm14
    movsd %xmm14, 0(%r14)
    CALC_FLUX1 %xmm7, %xmm8, %xmm11, %xmm14
    movsd %xmm14, 8(%r14)
    CALC_FLUX2 %xmm7, %xmm8, %xmm9, %xmm14
    movsd %xmm14, 16(%r14)
    CALC_FLUX3 %xmm7, %xmm8, %xmm10, %xmm14
    movsd %xmm14, 24(%r14)
    CALC_FLUX4 16(%rsp), %xmm11, %xmm8, %xmm14
    movsd %xmm14, 32(%r14)
    jmp .Lnext

.Lzero:
    xorpd %xmm14, %xmm14
    movsd %xmm14, 0(%r14)
    movsd %xmm14, 8(%r14)
    movsd %xmm14, 16(%r14)
    movsd %xmm14, 24(%r14)
    movsd %xmm14, 32(%r14)
    jmp .Lnext

.Lnext:
    addq $56, %rbp
    addq $56, %r12
    addq $8, %r13
    addq $40, %r14
    decq %rbx
    jmp .Lloop

.Ldone:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size spark_riemann, .-spark_riemann
