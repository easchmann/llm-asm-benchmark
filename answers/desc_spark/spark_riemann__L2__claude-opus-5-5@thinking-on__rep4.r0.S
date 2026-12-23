# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
#
# Stack frame, one 112-byte block per side (L at 0, R at 112):
#   +0..+39  U = (rho, rho u, rho v, rho w, E)
#   +40..+79 F
#   +80 u    +88 p    +96 c

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

# Store U, F, u, p and c for one side, read from the state at \b.
        .macro SIDE b, o
        vmovsd  0(\b), %xmm1            # rho
        vmovsd  8(\b), %xmm2            # u
        vmovsd  16(\b), %xmm3           # v
        vmovsd  24(\b), %xmm4           # w
        vmovsd  32(\b), %xmm5           # p
        vmulsd  40(\b), %xmm5, %xmm8    # gamma*p
        vdivsd  %xmm1, %xmm8, %xmm8
        vsqrtsd %xmm8, %xmm8, %xmm8     # c
        vmulsd  %xmm1, %xmm2, %xmm9     # rho u
        vmulsd  %xmm1, %xmm3, %xmm10    # rho v
        vmulsd  %xmm1, %xmm4, %xmm11    # rho w
        vmulsd  %xmm2, %xmm2, %xmm6
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm4, %xmm4, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vmulsd  %xmm14, %xmm6, %xmm6
        vaddsd  48(\b), %xmm6, %xmm6    # E
        vmovsd  %xmm1, \o+0(%rsp)
        vmovsd  %xmm9, \o+8(%rsp)
        vmovsd  %xmm10, \o+16(%rsp)
        vmovsd  %xmm11, \o+24(%rsp)
        vmovsd  %xmm6, \o+32(%rsp)
        vmovsd  %xmm9, \o+40(%rsp)      # F0 = rho u
        vmulsd  %xmm2, %xmm9, %xmm7
        vaddsd  %xmm5, %xmm7, %xmm7
        vmovsd  %xmm7, \o+48(%rsp)      # F1 = rho u u + p
        vmulsd  %xmm3, %xmm9, %xmm7
        vmovsd  %xmm7, \o+56(%rsp)      # F2 = rho u v
        vmulsd  %xmm4, %xmm9, %xmm7
        vmovsd  %xmm7, \o+64(%rsp)      # F3 = rho u w
        vaddsd  %xmm5, %xmm6, %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7
        vmovsd  %xmm7, \o+72(%rsp)      # F4 = (E + p) u
        vmovsd  %xmm2, \o+80(%rsp)      # u
        vmovsd  %xmm5, \o+88(%rsp)      # p
        vmovsd  %xmm8, \o+96(%rsp)      # c
        .endm

# Jump to .Lzero if 0 < x < tiny.
        .macro CHK addr
        vmovsd  \addr, %xmm1
        vucomisd %xmm15, %xmm1
        jbe     .Lchk\@
        vucomisd %xmm0, %xmm1
        jb      .Lzero
.Lchk\@:
        .endm

# One HLLE component: (SR FL - SL FR + SR SL (UR - UL)) / (SR - SL).
        .macro HLLEV k
        vmulsd  40+8*\k(%rsp), %xmm13, %xmm3
        vmulsd  152+8*\k(%rsp), %xmm12, %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3
        vmovsd  112+8*\k(%rsp), %xmm4
        vsubsd  8*\k(%rsp), %xmm4, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, 8*\k(%rax)
        .endm

spark_riemann:
        pushq   %rbx
        pushq   %r12
        subq    $232, %rsp

        vxorpd  %xmm15, %xmm15, %xmm15          # 0.0
        movabsq $0x3FE0000000000000, %rax
        vmovq   %rax, %xmm14                    # 0.5
        xorl    %r12d, %r12d                    # f = 0

.Lloop:
        imulq   $56, %r12, %rax
        leaq    (%rdx,%rax), %r10               # L = qp cell f-1
        leaq    56(%rsi,%rax), %r11             # R = qm cell f
        imulq   $40, %r12, %rax
        addq    %r9, %rax                       # out = flux + 5*f

        CHK     0(%r10)
        CHK     32(%r10)
        CHK     0(%r11)
        CHK     32(%r11)

        SIDE    %r10, 0
        SIDE    %r11, 112

        vmovsd  80(%rsp), %xmm1                 # uL
        vmovsd  96(%rsp), %xmm2                 # cL
        vmovsd  192(%rsp), %xmm3                # uR
        vmovsd  208(%rsp), %xmm4                # cR
        vsubsd  %xmm2, %xmm1, %xmm5
        vsubsd  %xmm4, %xmm3, %xmm6
        vminsd  %xmm6, %xmm5, %xmm12            # SL
        vaddsd  %xmm2, %xmm1, %xmm5
        vaddsd  %xmm4, %xmm3, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm13            # SR
        vsubsd  %xmm1, %xmm12, %xmm7            # NL
        vsubsd  %xmm3, %xmm13, %xmm8            # NR

        vmulsd  120(%rsp), %xmm8, %xmm9         # rhoR uR NR
        vmulsd  8(%rsp), %xmm7, %xmm10          # rhoL uL NL
        vsubsd  %xmm10, %xmm9, %xmm9
        vaddsd  88(%rsp), %xmm9, %xmm9          # + pL
        vsubsd  200(%rsp), %xmm9, %xmm9         # - pR
        vmulsd  112(%rsp), %xmm8, %xmm10        # rhoR NR
        vmulsd  0(%rsp), %xmm7, %xmm11          # rhoL NL
        vsubsd  %xmm11, %xmm10, %xmm10
        vdivsd  %xmm10, %xmm9, %xmm9            # q*
        vsubsd  %xmm1, %xmm9, %xmm10            # q* - uL
        vmulsd  %xmm11, %xmm10, %xmm10
        vaddsd  88(%rsp), %xmm10, %xmm10        # p*

        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rcx,%r12,8)
        jne     .Lhlle
        cmpq    $0, 8(%rcx,%r12,8)
        jne     .Lhlle

.Lhllc:
        vucomisd %xmm15, %xmm12
        jae     .LcopyFL                        # SL >= 0
        vucomisd %xmm15, %xmm9
        jae     .LstarL                         # q* >= 0
        vucomisd %xmm15, %xmm13
        jae     .LstarR                         # SR >= 0
        jmp     .LcopyFR

.LstarL:
        leaq    0(%rsp), %rbx
        vmovapd %xmm12, %xmm1                   # S
        vmovapd %xmm7, %xmm2                    # N
        jmp     .Lstar
.LstarR:
        leaq    112(%rsp), %rbx
        vmovapd %xmm13, %xmm1
        vmovapd %xmm8, %xmm2
.Lstar:
        vsubsd  %xmm9, %xmm1, %xmm3             # D = S - q*
        vdivsd  %xmm3, %xmm2, %xmm4             # k = N / D
        # component 0
        vmulsd  0(%rbx), %xmm4, %xmm5           # rho k
        vsubsd  0(%rbx), %xmm5, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vaddsd  40(%rbx), %xmm6, %xmm6
        vmovsd  %xmm6, 0(%rax)
        # component 1
        vmulsd  %xmm9, %xmm5, %xmm6
        vsubsd  8(%rbx), %xmm6, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vaddsd  48(%rbx), %xmm6, %xmm6
        vmovsd  %xmm6, 8(%rax)
        # component 2
        vmulsd  16(%rbx), %xmm4, %xmm6
        vsubsd  16(%rbx), %xmm6, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vaddsd  56(%rbx), %xmm6, %xmm6
        vmovsd  %xmm6, 16(%rax)
        # component 3
        vmulsd  24(%rbx), %xmm4, %xmm6
        vsubsd  24(%rbx), %xmm6, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vaddsd  64(%rbx), %xmm6, %xmm6
        vmovsd  %xmm6, 24(%rax)
        # component 4
        vmulsd  32(%rbx), %xmm2, %xmm6          # E N
        vmulsd  %xmm9, %xmm10, %xmm5            # p* q*
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  88(%rbx), %xmm5
        vmulsd  80(%rbx), %xmm5, %xmm5          # p u
        vsubsd  %xmm5, %xmm6, %xmm6
        vdivsd  %xmm3, %xmm6, %xmm6
        vsubsd  32(%rbx), %xmm6, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vaddsd  72(%rbx), %xmm6, %xmm6
        vmovsd  %xmm6, 32(%rax)
        jmp     .Lnext

.Lhlle:
        vucomisd %xmm15, %xmm12
        ja      .LcopyFL                        # SL > 0
        vucomisd %xmm15, %xmm13
        jb      .LcopyFR                        # SR < 0
        vmulsd  %xmm12, %xmm13, %xmm1           # SR SL
        vsubsd  %xmm12, %xmm13, %xmm2           # SR - SL
        HLLEV   0
        HLLEV   1
        HLLEV   2
        HLLEV   3
        HLLEV   4
        jmp     .Lnext

.LcopyFL:
        leaq    40(%rsp), %rbx
        jmp     .Lcopy
.LcopyFR:
        leaq    152(%rsp), %rbx
.Lcopy:
        vmovupd 0(%rbx), %xmm1
        vmovupd %xmm1, 0(%rax)
        vmovupd 16(%rbx), %xmm1
        vmovupd %xmm1, 16(%rax)
        vmovsd  32(%rbx), %xmm1
        vmovsd  %xmm1, 32(%rax)
        jmp     .Lnext

.Lzero:
        vmovupd %xmm15, 0(%rax)
        vmovupd %xmm15, 16(%rax)
        vmovsd  %xmm15, 32(%rax)

.Lnext:
        incq    %r12
        cmpq    %rdi, %r12
        jle     .Lloop

        addq    $232, %rsp
        popq    %r12
        popq    %rbx
        ret

        .size   spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
