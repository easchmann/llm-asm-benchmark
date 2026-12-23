# spark_riemann: HLLC / HLLE Riemann solver (scalar AVX), x86-64 SysV, AT&T syntax
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi=n rsi=qm rdx=qp rcx=shock r8=hybrid xmm0=tiny r9=flux

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

# Zero test: if 0 < x < tiny  -> jump to .Lzero
.macro TCHK ptr, off
        vmovsd  \off(\ptr), %xmm0
        vucomisd %xmm14, %xmm0          # x vs 0
        jbe     1f                      # not (x > 0)
        vucomisd %xmm0, %xmm15          # tiny vs x
        ja      .Lzero                  # tiny > x
1:
.endm

# Compute conserved vector U (at uoff(%rsp)) and flux F (at uoff+40(%rsp))
# for the state at ptr; sm = u - c, sp = u + c
.macro SIDE ptr, uoff, sm, sp
        vmovsd  0(\ptr), %xmm0          # rho
        vmovsd  8(\ptr), %xmm1          # u
        vmovsd  16(\ptr), %xmm2         # v
        vmovsd  24(\ptr), %xmm3         # w
        vmovsd  32(\ptr), %xmm4         # p
        vmulsd  40(\ptr), %xmm4, %xmm5  # gamma*p
        vdivsd  %xmm0, %xmm5, %xmm5     # /rho
        vsqrtsd %xmm5, %xmm5, %xmm5     # c
        vsubsd  %xmm5, %xmm1, \sm       # u - c
        vaddsd  %xmm5, %xmm1, \sp       # u + c
        vmulsd  %xmm1, %xmm1, %xmm5     # u*u
        vmulsd  %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5     # + v*v
        vmulsd  %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5     # + w*w
        vmulsd  .Lhalf(%rip), %xmm0, %xmm6   # 0.5*rho
        vmulsd  %xmm5, %xmm6, %xmm5
        vaddsd  48(\ptr), %xmm5, %xmm5  # E
        vmulsd  %xmm1, %xmm0, %xmm6     # rho*u
        vmulsd  %xmm2, %xmm0, %xmm7     # rho*v
        vmulsd  %xmm3, %xmm0, %xmm8     # rho*w
        vmovsd  %xmm0, \uoff(%rsp)
        vmovsd  %xmm6, \uoff+8(%rsp)
        vmovsd  %xmm7, \uoff+16(%rsp)
        vmovsd  %xmm8, \uoff+24(%rsp)
        vmovsd  %xmm5, \uoff+32(%rsp)
        vmovsd  %xmm6, \uoff+40(%rsp)   # F0 = rho*u
        vmulsd  %xmm1, %xmm6, %xmm9     # rho*u*u
        vaddsd  %xmm4, %xmm9, %xmm9     # + p
        vmovsd  %xmm9, \uoff+48(%rsp)
        vmulsd  %xmm2, %xmm6, %xmm9     # rho*u*v
        vmovsd  %xmm9, \uoff+56(%rsp)
        vmulsd  %xmm3, %xmm6, %xmm9     # rho*u*w
        vmovsd  %xmm9, \uoff+64(%rsp)
        vaddsd  %xmm4, %xmm5, %xmm9     # E + p
        vmulsd  %xmm1, %xmm9, %xmm9     # *u
        vmovsd  %xmm9, \uoff+72(%rsp)
.endm

spark_riemann:
        subq    $168, %rsp
        movq    %rdx, %r11              # left state ptr: qp + 56*f
        leaq    56(%rsi), %rax          # right state ptr: qm + 56*(f+1)
        xorl    %r10d, %r10d            # f = 0
        vxorpd  %xmm14, %xmm14, %xmm14  # 0.0
        vmovapd %xmm0, %xmm15           # tiny

.Lloop:
        TCHK    %r11, 0
        TCHK    %r11, 32
        TCHK    %rax, 0
        TCHK    %rax, 32

        SIDE    %r11, 0, %xmm10, %xmm11
        SIDE    %rax, 80, %xmm12, %xmm13
        vminsd  %xmm12, %xmm10, %xmm10  # SL
        vmaxsd  %xmm13, %xmm11, %xmm11  # SR

        testq   %r8, %r8
        jz      .Lhllc
        movq    (%rcx), %rdx
        orq     8(%rcx), %rdx
        jz      .Lhllc

# ---------------- HLLE ----------------
        vucomisd %xmm14, %xmm10         # SL > 0 ?
        ja      .LcopyFL
        vucomisd %xmm11, %xmm14         # 0 > SR ?
        ja      .LcopyFR
        vsubsd  %xmm10, %xmm11, %xmm0   # SR - SL
        vmulsd  %xmm10, %xmm11, %xmm1   # SR*SL
        xorl    %edx, %edx
.Lhlle_k:
        vmulsd  40(%rsp,%rdx,8), %xmm11, %xmm2   # SR*FL
        vmulsd  120(%rsp,%rdx,8), %xmm10, %xmm3  # SL*FR
        vsubsd  %xmm3, %xmm2, %xmm2
        vmovsd  80(%rsp,%rdx,8), %xmm3
        vsubsd  0(%rsp,%rdx,8), %xmm3, %xmm3     # UR - UL
        vmulsd  %xmm3, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%rdx,8)
        incq    %rdx
        cmpq    $5, %rdx
        jne     .Lhlle_k
        jmp     .Lnext

# ---------------- HLLC ----------------
.Lhllc:
        vucomisd %xmm14, %xmm10         # SL >= 0 ?
        jae     .LcopyFL
        vsubsd  8(%r11), %xmm10, %xmm0  # SL - uL
        vsubsd  8(%rax), %xmm11, %xmm1  # SR - uR
        vmulsd  88(%rsp), %xmm1, %xmm2  # rhoR*uR*(SR-uR)
        vmulsd  8(%rsp), %xmm0, %xmm3   # rhoL*uL*(SL-uL)
        vsubsd  %xmm3, %xmm2, %xmm2
        vaddsd  32(%r11), %xmm2, %xmm2  # + pL
        vsubsd  32(%rax), %xmm2, %xmm2  # - pR
        vmulsd  0(%rax), %xmm1, %xmm4   # rhoR*(SR-uR)
        vmulsd  0(%r11), %xmm0, %xmm5   # rhoL*(SL-uL)
        vsubsd  %xmm5, %xmm4, %xmm4
        vdivsd  %xmm4, %xmm2, %xmm2     # qs
        vsubsd  8(%r11), %xmm2, %xmm3   # qs - uL
        vmulsd  %xmm3, %xmm5, %xmm3
        vaddsd  32(%r11), %xmm3, %xmm3  # ps

        vucomisd %xmm14, %xmm2          # qs >= 0 ?
        jae     .Lleftstar
        vucomisd %xmm14, %xmm11         # SR >= 0 ?
        jae     .Lrightstar
        jmp     .LcopyFR

.Lleftstar:
        vmovapd %xmm10, %xmm6           # S = SL
        movq    %r11, %rdx
        leaq    0(%rsp), %rsi
        jmp     .Lstar
.Lrightstar:
        vmovapd %xmm11, %xmm6           # S = SR
        movq    %rax, %rdx
        leaq    80(%rsp), %rsi
.Lstar:
        vsubsd  %xmm2, %xmm6, %xmm7     # S - qs
        vsubsd  8(%rdx), %xmm6, %xmm8   # S - u
        vdivsd  %xmm7, %xmm8, %xmm8     # r
        # component 0
        vmulsd  0(%rdx), %xmm8, %xmm0   # rho*r
        vsubsd  0(%rsi), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm6, %xmm1
        vaddsd  40(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, 0(%r9)
        # component 1
        vmulsd  %xmm2, %xmm0, %xmm0     # rho*r*qs
        vsubsd  8(%rsi), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm6, %xmm1
        vaddsd  48(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, 8(%r9)
        # component 2
        vmulsd  16(%rsi), %xmm8, %xmm0  # rho*v*r
        vsubsd  16(%rsi), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm6, %xmm1
        vaddsd  56(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, 16(%r9)
        # component 3
        vmulsd  24(%rsi), %xmm8, %xmm0  # rho*w*r
        vsubsd  24(%rsi), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm6, %xmm1
        vaddsd  64(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, 24(%r9)
        # component 4
        vmulsd  %xmm2, %xmm3, %xmm0     # ps*qs
        vmovsd  32(%rdx), %xmm1
        vmulsd  8(%rdx), %xmm1, %xmm1   # p*u
        vsubsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm7, %xmm0, %xmm0
        vmulsd  32(%rsi), %xmm8, %xmm1  # E*r
        vaddsd  %xmm0, %xmm1, %xmm0
        vsubsd  32(%rsi), %xmm0, %xmm1
        vmulsd  %xmm1, %xmm6, %xmm1
        vaddsd  72(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, 32(%r9)
        jmp     .Lnext

.LcopyFL:
        vmovupd 40(%rsp), %xmm0
        vmovupd %xmm0, 0(%r9)
        vmovupd 56(%rsp), %xmm0
        vmovupd %xmm0, 16(%r9)
        vmovsd  72(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r9)
        jmp     .Lnext

.LcopyFR:
        vmovupd 120(%rsp), %xmm0
        vmovupd %xmm0, 0(%r9)
        vmovupd 136(%rsp), %xmm0
        vmovupd %xmm0, 16(%r9)
        vmovsd  152(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r9)
        jmp     .Lnext

.Lzero:
        movq    $0, 0(%r9)
        movq    $0, 8(%r9)
        movq    $0, 16(%r9)
        movq    $0, 24(%r9)
        movq    $0, 32(%r9)

.Lnext:
        addq    $56, %r11
        addq    $56, %rax
        addq    $8, %rcx
        addq    $40, %r9
        incq    %r10
        cmpq    %rdi, %r10
        jle     .Lloop

        vzeroupper
        addq    $168, %rsp
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
