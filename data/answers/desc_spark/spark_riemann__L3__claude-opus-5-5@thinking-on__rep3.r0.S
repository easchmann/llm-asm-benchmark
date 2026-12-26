# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# System V arguments:
#   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
#   xmm0 = tiny, r9 = flux
#
# Register use inside the loop:
#   rdx  -> left state of the current face  (qp + 56*f)
#   rsi  -> right state of the current face (qm + 56*(f+1))
#   rcx  -> shock + f
#   r9   -> flux + 5*f
#   rdi  =  number of faces still to do
#   xmm15 = tiny, xmm14 = 0.0
#
# Stack frame (doubles):
#     0.. 32  UL (rho, rho*u, rho*v, rho*w, E)  left conserved vector
#    40.. 72  FL                                left physical flux
#    80..112  UR                                right conserved vector
#   120..152  FR                                right physical flux

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

# Load one side's state, store its conserved vector and physical flux
# on the stack, and leave rho, u, p and the sound speed in registers.
.macro SIDE b, uo, fo, rho, u, p, c
        vmovsd  (\b), \rho
        vmovsd  8(\b), \u
        vmovsd  32(\b), \p
        vmovsd  16(\b), %xmm8                   # v
        vmovsd  24(\b), %xmm9                   # w
        vmulsd  \u, \u, %xmm10
        vmulsd  %xmm8, %xmm8, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm9, %xmm9, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  \rho, %xmm10, %xmm10
        vmulsd  .Lhalf(%rip), %xmm10, %xmm10
        vaddsd  48(\b), %xmm10, %xmm10          # E
        vmovsd  \rho, \uo(%rsp)
        vmulsd  \rho, \u, %xmm11                # rho*u
        vmovsd  %xmm11, \uo+8(%rsp)
        vmovsd  %xmm11, \fo(%rsp)
        vmulsd  \rho, %xmm8, %xmm12
        vmovsd  %xmm12, \uo+16(%rsp)
        vmulsd  \rho, %xmm9, %xmm13
        vmovsd  %xmm13, \uo+24(%rsp)
        vmovsd  %xmm10, \uo+32(%rsp)
        vmulsd  \u, %xmm11, %xmm12
        vaddsd  \p, %xmm12, %xmm12
        vmovsd  %xmm12, \fo+8(%rsp)
        vmulsd  %xmm8, %xmm11, %xmm12
        vmovsd  %xmm12, \fo+16(%rsp)
        vmulsd  %xmm9, %xmm11, %xmm12
        vmovsd  %xmm12, \fo+24(%rsp)
        vaddsd  \p, %xmm10, %xmm12
        vmulsd  \u, %xmm12, %xmm12
        vmovsd  %xmm12, \fo+32(%rsp)
        vmulsd  40(\b), \p, %xmm12
        vdivsd  \rho, %xmm12, %xmm12
        vsqrtsd %xmm12, %xmm12, \c
.endm

# Jump to the zero-flux path if 0 < value < tiny.
.macro TINYCHK addr
        vmovsd  \addr, %xmm1
        vucomisd %xmm14, %xmm1
        jbe     1f
        vucomisd %xmm1, %xmm15
        ja      .Lzero
1:
.endm

spark_riemann:
        subq    $168, %rsp
        vmovapd %xmm0, %xmm15                   # tiny
        vxorpd  %xmm14, %xmm14, %xmm14          # 0.0
        addq    $56, %rsi                       # qm + 56 -> cell 0
        incq    %rdi                            # n+1 faces

.Lloop:
        TINYCHK (%rdx)
        TINYCHK 32(%rdx)
        TINYCHK (%rsi)
        TINYCHK 32(%rsi)

        SIDE    %rdx, 0, 40, %xmm0, %xmm1, %xmm2, %xmm6
        SIDE    %rsi, 80, 120, %xmm3, %xmm4, %xmm5, %xmm7

        # Davis wave speeds
        vsubsd  %xmm6, %xmm1, %xmm8             # uL - cL
        vaddsd  %xmm6, %xmm1, %xmm9             # uL + cL
        vsubsd  %xmm7, %xmm4, %xmm10            # uR - cR
        vaddsd  %xmm7, %xmm4, %xmm11            # uR + cR
        vminsd  %xmm10, %xmm8, %xmm6            # SL
        vmaxsd  %xmm11, %xmm9, %xmm7            # SR

        # HLLE or HLLC?
        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rcx)
        jne     .Lhlle
        cmpq    $0, 8(%rcx)
        jne     .Lhlle

.Lhllc:
        vucomisd %xmm14, %xmm6
        jae     .LcopyL                         # SL >= 0
        vsubsd  %xmm1, %xmm6, %xmm8
        vmulsd  %xmm0, %xmm8, %xmm8             # aL = rhoL (SL - uL)
        vsubsd  %xmm4, %xmm7, %xmm9
        vmulsd  %xmm3, %xmm9, %xmm9             # aR = rhoR (SR - uR)
        vmulsd  %xmm4, %xmm9, %xmm10
        vmulsd  %xmm1, %xmm8, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vaddsd  %xmm2, %xmm10, %xmm10
        vsubsd  %xmm5, %xmm10, %xmm10
        vsubsd  %xmm8, %xmm9, %xmm11
        vdivsd  %xmm11, %xmm10, %xmm13          # qs
        vsubsd  %xmm1, %xmm13, %xmm10
        vmulsd  %xmm8, %xmm10, %xmm10
        vaddsd  %xmm2, %xmm10, %xmm11           # ps

        vucomisd %xmm14, %xmm13
        jb      .Lqsneg
        vmovapd %xmm6, %xmm8                    # S = SL
        vmovapd %xmm1, %xmm9                    # u
        vmovapd %xmm2, %xmm10                   # p
        xorl    %r10d, %r10d                    # U offset
        movl    $40, %r11d                      # F offset
        jmp     .Lstar
.Lqsneg:
        vucomisd %xmm14, %xmm7
        jb      .LcopyR                         # SR < 0
        vmovapd %xmm7, %xmm8                    # S = SR
        vmovapd %xmm4, %xmm9
        vmovapd %xmm5, %xmm10
        movl    $80, %r10d
        movl    $120, %r11d

.Lstar:
        vsubsd  %xmm13, %xmm8, %xmm12           # S - qs
        vsubsd  %xmm9, %xmm8, %xmm0
        vdivsd  %xmm12, %xmm0, %xmm0            # r

        # component 0
        vmulsd  (%rsp,%r10), %xmm0, %xmm1       # rho*r
        vsubsd  (%rsp,%r10), %xmm1, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  (%rsp,%r11), %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)
        # component 1
        vmulsd  %xmm13, %xmm1, %xmm1            # rho*r*qs
        vsubsd  8(%rsp,%r10), %xmm1, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  8(%rsp,%r11), %xmm2, %xmm2
        vmovsd  %xmm2, 8(%r9)
        # component 2
        vmulsd  16(%rsp,%r10), %xmm0, %xmm1
        vsubsd  16(%rsp,%r10), %xmm1, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  16(%rsp,%r11), %xmm2, %xmm2
        vmovsd  %xmm2, 16(%r9)
        # component 3
        vmulsd  24(%rsp,%r10), %xmm0, %xmm1
        vsubsd  24(%rsp,%r10), %xmm1, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  24(%rsp,%r11), %xmm2, %xmm2
        vmovsd  %xmm2, 24(%r9)
        # component 4
        vmulsd  %xmm13, %xmm11, %xmm2           # ps*qs
        vmulsd  %xmm9, %xmm10, %xmm3            # p*u
        vsubsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm12, %xmm2, %xmm2
        vmulsd  32(%rsp,%r10), %xmm0, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vsubsd  32(%rsp,%r10), %xmm1, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  32(%rsp,%r11), %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r9)
        jmp     .Lnext

.Lhlle:
        vucomisd %xmm14, %xmm6
        ja      .LcopyL                         # SL > 0
        vucomisd %xmm14, %xmm7
        jb      .LcopyR                         # SR < 0
        vmulsd  %xmm6, %xmm7, %xmm8             # SR*SL
        vsubsd  %xmm6, %xmm7, %xmm9             # SR-SL
        xorl    %eax, %eax
.Lhlleloop:
        vmulsd  40(%rsp,%rax,8), %xmm7, %xmm10
        vmulsd  120(%rsp,%rax,8), %xmm6, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vmovsd  80(%rsp,%rax,8), %xmm11
        vsubsd  (%rsp,%rax,8), %xmm11, %xmm11
        vmulsd  %xmm8, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vdivsd  %xmm9, %xmm10, %xmm10
        vmovsd  %xmm10, (%r9,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jne     .Lhlleloop
        jmp     .Lnext

.LcopyL:
        vmovsd  40(%rsp), %xmm0
        vmovsd  %xmm0, (%r9)
        vmovsd  48(%rsp), %xmm0
        vmovsd  %xmm0, 8(%r9)
        vmovsd  56(%rsp), %xmm0
        vmovsd  %xmm0, 16(%r9)
        vmovsd  64(%rsp), %xmm0
        vmovsd  %xmm0, 24(%r9)
        vmovsd  72(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r9)
        jmp     .Lnext

.LcopyR:
        vmovsd  120(%rsp), %xmm0
        vmovsd  %xmm0, (%r9)
        vmovsd  128(%rsp), %xmm0
        vmovsd  %xmm0, 8(%r9)
        vmovsd  136(%rsp), %xmm0
        vmovsd  %xmm0, 16(%r9)
        vmovsd  144(%rsp), %xmm0
        vmovsd  %xmm0, 24(%r9)
        vmovsd  152(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r9)
        jmp     .Lnext

.Lzero:
        vmovsd  %xmm14, (%r9)
        vmovsd  %xmm14, 8(%r9)
        vmovsd  %xmm14, 16(%r9)
        vmovsd  %xmm14, 24(%r9)
        vmovsd  %xmm14, 32(%r9)

.Lnext:
        addq    $56, %rdx
        addq    $56, %rsi
        addq    $8, %rcx
        addq    $40, %r9
        decq    %rdi
        jnz     .Lloop

        addq    $168, %rsp
        vzeroupper
        ret

        .size   spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
