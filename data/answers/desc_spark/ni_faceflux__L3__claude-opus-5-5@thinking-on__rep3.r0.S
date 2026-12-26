# x86-64 System V, GNU as, AT&T syntax
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# Stack frame layout (offsets from %rsp):
#   0   tiny          8  smalldens     16 smallpres     24 cvisc
#   32  coef          40 1-coef
#   64..112   prevR[7]  (right-face state of cell c-1)  -> left state of face
#   128..176  curL[7]   (left-face state of cell c)     -> right state of face
#   192..240  curR[7]   (right-face state of cell c)
#   256 UL[5]   296 FL[5]   336 UR[5]   376 FR[5]

        .text

.macro SIDE st, uo, fo
        vmovsd  \st(%rsp), %xmm0
        vmovsd  \st+8(%rsp), %xmm1
        vmovsd  \st+16(%rsp), %xmm2
        vmovsd  \st+24(%rsp), %xmm3
        vmovsd  %xmm0, \uo(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm6
        vmovsd  %xmm6, \uo+8(%rsp)
        vmulsd  %xmm2, %xmm0, %xmm7
        vmovsd  %xmm7, \uo+16(%rsp)
        vmulsd  %xmm3, %xmm0, %xmm8
        vmovsd  %xmm8, \uo+24(%rsp)
        vmulsd  %xmm1, %xmm1, %xmm9
        vmulsd  %xmm2, %xmm2, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm3, %xmm3, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  HALF(%rip), %xmm0, %xmm10
        vmulsd  %xmm9, %xmm10, %xmm9
        vaddsd  \st+48(%rsp), %xmm9, %xmm9
        vmovsd  %xmm9, \uo+32(%rsp)
        vmovsd  %xmm6, \fo(%rsp)
        vmulsd  %xmm1, %xmm6, %xmm10
        vaddsd  \st+32(%rsp), %xmm10, %xmm10
        vmovsd  %xmm10, \fo+8(%rsp)
        vmulsd  %xmm1, %xmm7, %xmm10
        vmovsd  %xmm10, \fo+16(%rsp)
        vmulsd  %xmm1, %xmm8, %xmm10
        vmovsd  %xmm10, \fo+24(%rsp)
        vaddsd  \st+32(%rsp), %xmm9, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vmovsd  %xmm10, \fo+32(%rsp)
.endm

.macro CONS off, r0, r1, r2, r3, r4, t
        vmovsd  \off(%r12), \r0
        vmulsd  \off+8(%r12), \r0, \r1
        vmulsd  \off+16(%r12), \r0, \r2
        vmulsd  \off+24(%r12), \r0, \r3
        vmovsd  \off+8(%r12), \t
        vmulsd  \t, \t, \r4
        vmovsd  \off+16(%r12), \t
        vmulsd  \t, \t, \t
        vaddsd  \t, \r4, \r4
        vmovsd  \off+24(%r12), \t
        vmulsd  \t, \t, \t
        vaddsd  \t, \r4, \r4
        vmulsd  \r0, \r4, \r4
        vmulsd  HALF(%rip), \r4, \r4
        vaddsd  \off+48(%r12), \r4, \r4
.endm

        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $520, %rsp

        vmovsd  %xmm0, 0(%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vmovsd  %xmm2, 16(%rsp)
        vmovsd  %xmm3, 24(%rsp)
        movq    %rdi, %rbx              # n
        leaq    112(%rsi), %r12         # cell c=-1
        movq    %rdx, %r13              # shock
        movq    %rcx, %rbp              # hybrid
        movq    %r8, %r14               # flux
        movq    $-1, %r15               # c

.Lcell:
        # ---------------- flattening ----------------
        vmovsd  88(%r12), %xmm0
        vsubsd  -24(%r12), %xmm0, %xmm0
        vandpd  ABSM(%rip), %xmm0, %xmm0        # d
        vmovsd  144(%r12), %xmm1
        vsubsd  -80(%r12), %xmm1, %xmm1
        vandpd  ABSM(%rip), %xmm1, %xmm1
        vmaxsd  TINY99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm1             # b
        vmovsd  40(%r12), %xmm2
        vmulsd  32(%r12), %xmm2, %xmm2
        vdivsd  %xmm2, %xmm0, %xmm2             # z
        vmovsd  ONE(%rip), %xmm3                # coef = 1
        vmovsd  8(%r12), %xmm4                  # u_c
        vucomisd 64(%r12), %xmm4                # u_c > u_{c+1} ?
        jbe     .Lcoefdone
        vmovsd  C085(%rip), %xmm5
        vsubsd  %xmm1, %xmm5, %xmm5
        vdivsd  C010(%rip), %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5
        vminsd  %xmm3, %xmm5, %xmm5
        vmovsd  C075(%rip), %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6
        vdivsd  C050(%rip), %xmm6, %xmm6
        vminsd  %xmm3, %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5
        vminsd  %xmm3, %xmm5, %xmm3
.Lcoefdone:
        vmovsd  %xmm3, 32(%rsp)
        vmovsd  ONE(%rip), %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, 40(%rsp)

        # ---------------- reconstruction ----------------
        xorl    %ecx, %ecx
.Lvar:
        leaq    (%r12,%rcx,8), %rax
        vmovsd  -112(%rax), %xmm0
        vmovsd  -56(%rax), %xmm1
        vmovsd  (%rax), %xmm2
        vmovsd  56(%rax), %xmm3
        vmovsd  112(%rax), %xmm4

        # b1
        vmulsd  C2(%rip), %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  C1312(%rip), %xmm5, %xmm5
        vmulsd  C4(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmulsd  C3(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  QTR(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm8
        # b2
        vmulsd  C2(%rip), %xmm2, %xmm5
        vsubsd  %xmm5, %xmm1, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  C1312(%rip), %xmm5, %xmm5
        vsubsd  %xmm3, %xmm1, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  QTR(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm9
        # b3
        vmulsd  C2(%rip), %xmm3, %xmm5
        vsubsd  %xmm5, %xmm2, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  C1312(%rip), %xmm5, %xmm5
        vmulsd  C3(%rip), %xmm2, %xmm6
        vmulsd  C4(%rip), %xmm3, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  QTR(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm10
        # tau, c_k
        vsubsd  %xmm10, %xmm8, %xmm11
        vandpd  ABSM(%rip), %xmm11, %xmm11
        vaddsd  EPS36(%rip), %xmm8, %xmm8
        vdivsd  %xmm8, %xmm11, %xmm8
        vaddsd  ONE(%rip), %xmm8, %xmm8
        vaddsd  EPS36(%rip), %xmm9, %xmm9
        vdivsd  %xmm9, %xmm11, %xmm9
        vaddsd  ONE(%rip), %xmm9, %xmm9
        vaddsd  EPS36(%rip), %xmm10, %xmm10
        vdivsd  %xmm10, %xmm11, %xmm10
        vaddsd  ONE(%rip), %xmm10, %xmm10

        # right polynomials
        vmulsd  C2(%rip), %xmm0, %xmm11
        vmulsd  C7(%rip), %xmm1, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  C11(%rip), %xmm2, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vdivsd  C6(%rip), %xmm11, %xmm11
        vmulsd  C5(%rip), %xmm2, %xmm12
        vsubsd  %xmm1, %xmm12, %xmm12
        vmulsd  C2(%rip), %xmm3, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vdivsd  C6(%rip), %xmm12, %xmm12
        vmulsd  C2(%rip), %xmm2, %xmm13
        vmulsd  C5(%rip), %xmm3, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vsubsd  %xmm4, %xmm13, %xmm13
        vdivsd  C6(%rip), %xmm13, %xmm13
        # right weights
        vmulsd  P1(%rip), %xmm8, %xmm14
        vmulsd  P6(%rip), %xmm9, %xmm15
        vmulsd  P3(%rip), %xmm10, %xmm5
        vaddsd  %xmm15, %xmm14, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vdivsd  %xmm6, %xmm14, %xmm14
        vdivsd  %xmm6, %xmm15, %xmm15
        vdivsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm14, %xmm11, %xmm11
        vmulsd  %xmm15, %xmm12, %xmm12
        vmulsd  %xmm5, %xmm13, %xmm13
        vaddsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm13, %xmm11, %xmm7          # R

        # left polynomials
        vmulsd  C5(%rip), %xmm1, %xmm11
        vsubsd  %xmm0, %xmm11, %xmm11
        vmulsd  C2(%rip), %xmm2, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vdivsd  C6(%rip), %xmm11, %xmm11
        vmulsd  C2(%rip), %xmm1, %xmm12
        vmulsd  C5(%rip), %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vsubsd  %xmm3, %xmm12, %xmm12
        vdivsd  C6(%rip), %xmm12, %xmm12
        vmulsd  C11(%rip), %xmm2, %xmm13
        vmulsd  C7(%rip), %xmm3, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  C2(%rip), %xmm4, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vdivsd  C6(%rip), %xmm13, %xmm13
        # left weights
        vmulsd  P3(%rip), %xmm8, %xmm14
        vmulsd  P6(%rip), %xmm9, %xmm15
        vmulsd  P1(%rip), %xmm10, %xmm5
        vaddsd  %xmm15, %xmm14, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vdivsd  %xmm6, %xmm14, %xmm14
        vdivsd  %xmm6, %xmm15, %xmm15
        vdivsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm14, %xmm11, %xmm11
        vmulsd  %xmm15, %xmm12, %xmm12
        vmulsd  %xmm5, %xmm13, %xmm13
        vaddsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm13, %xmm11, %xmm11         # L

        # flattening mix
        vmulsd  32(%rsp), %xmm7, %xmm7
        vmulsd  40(%rsp), %xmm2, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7
        vmulsd  32(%rsp), %xmm11, %xmm11
        vaddsd  %xmm5, %xmm11, %xmm11
        # monotonicity
        vsubsd  %xmm2, %xmm7, %xmm5
        vsubsd  %xmm11, %xmm2, %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vucomisd %xmm5, %xmm6
        jb      .Lkeep
        vmovapd %xmm2, %xmm7
        vmovapd %xmm2, %xmm11
.Lkeep:
        vmovsd  %xmm7, 192(%rsp,%rcx,8)
        vmovsd  %xmm11, 128(%rsp,%rcx,8)
        incq    %rcx
        cmpq    $7, %rcx
        jb      .Lvar

        # floors
        vmovsd  192(%rsp), %xmm0
        vmaxsd  8(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 192(%rsp)
        vmovsd  128(%rsp), %xmm0
        vmaxsd  8(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 128(%rsp)
        vmovsd  224(%rsp), %xmm0
        vmaxsd  16(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 224(%rsp)
        vmovsd  160(%rsp), %xmm0
        vmaxsd  16(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 160(%rsp)

        testq   %r15, %r15
        js      .Lnoface

        # ---------------- Riemann solver for face f = c ----------------
        vmovsd  64(%rsp), %xmm0
        vminsd  128(%rsp), %xmm0, %xmm0
        vminsd  96(%rsp), %xmm0, %xmm0
        vminsd  160(%rsp), %xmm0, %xmm0
        vucomisd 0(%rsp), %xmm0
        jb      .Lzero

        SIDE    64, 256, 296
        SIDE    128, 336, 376

        vmovsd  104(%rsp), %xmm0
        vmulsd  96(%rsp), %xmm0, %xmm0
        vdivsd  64(%rsp), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0             # cL
        vmovsd  168(%rsp), %xmm1
        vmulsd  160(%rsp), %xmm1, %xmm1
        vdivsd  128(%rsp), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1             # cR
        vmovsd  72(%rsp), %xmm2                 # uL
        vmovsd  136(%rsp), %xmm3                # uR
        vsubsd  %xmm0, %xmm2, %xmm4
        vsubsd  %xmm1, %xmm3, %xmm5
        vminsd  %xmm5, %xmm4, %xmm4             # SL
        vaddsd  %xmm0, %xmm2, %xmm5
        vaddsd  %xmm1, %xmm3, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5             # SR

        testq   %rbp, %rbp
        jz      .Lhllc
        movq    (%r13,%r15,8), %rax
        orq     8(%r13,%r15,8), %rax
        jz      .Lhllc

        # ---- HLLE ----
        vxorpd  %xmm7, %xmm7, %xmm7
        vucomisd %xmm7, %xmm4
        ja      .LuseFL
        vucomisd %xmm5, %xmm7
        ja      .LuseFR
        vsubsd  %xmm4, %xmm5, %xmm6             # SR-SL
        vmulsd  %xmm4, %xmm5, %xmm7             # SR*SL
        xorl    %eax, %eax
.Lhlleloop:
        vmulsd  296(%rsp,%rax,8), %xmm5, %xmm8
        vmulsd  376(%rsp,%rax,8), %xmm4, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vmovsd  336(%rsp,%rax,8), %xmm9
        vsubsd  256(%rsp,%rax,8), %xmm9, %xmm9
        vmulsd  %xmm9, %xmm7, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vdivsd  %xmm6, %xmm8, %xmm8
        vmovsd  %xmm8, (%r14,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      .Lhlleloop
        jmp     .Lvisc

        # ---- HLLC ----
.Lhllc:
        vxorpd  %xmm7, %xmm7, %xmm7
        vucomisd %xmm7, %xmm4
        jae     .LuseFL
        vucomisd %xmm5, %xmm7
        ja      .LuseFR
        vsubsd  %xmm2, %xmm4, %xmm8
        vmulsd  64(%rsp), %xmm8, %xmm8          # mL
        vsubsd  %xmm3, %xmm5, %xmm9
        vmulsd  128(%rsp), %xmm9, %xmm9         # mR
        vmulsd  %xmm3, %xmm9, %xmm10
        vmulsd  %xmm2, %xmm8, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vaddsd  96(%rsp), %xmm10, %xmm10
        vsubsd  160(%rsp), %xmm10, %xmm10
        vsubsd  %xmm8, %xmm9, %xmm11
        vdivsd  %xmm11, %xmm10, %xmm10          # qs
        vsubsd  %xmm2, %xmm10, %xmm11
        vmulsd  %xmm11, %xmm8, %xmm11
        vaddsd  96(%rsp), %xmm11, %xmm11        # ps
        vucomisd %xmm7, %xmm10
        jae     .LhllcL
        leaq    128(%rsp), %rax
        leaq    336(%rsp), %rdx
        leaq    376(%rsp), %rcx
        vmovapd %xmm5, %xmm12
        jmp     .Lhllcstar
.LhllcL:
        leaq    64(%rsp), %rax
        leaq    256(%rsp), %rdx
        leaq    296(%rsp), %rcx
        vmovapd %xmm4, %xmm12
.Lhllcstar:
        vmovsd  8(%rax), %xmm13                 # u
        vsubsd  %xmm13, %xmm12, %xmm14          # k
        vsubsd  %xmm10, %xmm12, %xmm15          # d
        vmulsd  (%rax), %xmm14, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0            # rho k / d
        vmulsd  %xmm10, %xmm0, %xmm1            # * qs
        vmulsd  16(%rdx), %xmm14, %xmm2
        vdivsd  %xmm15, %xmm2, %xmm2
        vmulsd  24(%rdx), %xmm14, %xmm3
        vdivsd  %xmm15, %xmm3, %xmm3
        vmulsd  32(%rdx), %xmm14, %xmm6
        vmulsd  %xmm10, %xmm11, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  32(%rax), %xmm13, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vdivsd  %xmm15, %xmm6, %xmm6

        vsubsd  (%rdx), %xmm0, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vaddsd  (%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        vsubsd  8(%rdx), %xmm1, %xmm1
        vmulsd  %xmm12, %xmm1, %xmm1
        vaddsd  8(%rcx), %xmm1, %xmm1
        vmovsd  %xmm1, 8(%r14)
        vsubsd  16(%rdx), %xmm2, %xmm2
        vmulsd  %xmm12, %xmm2, %xmm2
        vaddsd  16(%rcx), %xmm2, %xmm2
        vmovsd  %xmm2, 16(%r14)
        vsubsd  24(%rdx), %xmm3, %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vaddsd  24(%rcx), %xmm3, %xmm3
        vmovsd  %xmm3, 24(%r14)
        vsubsd  32(%rdx), %xmm6, %xmm6
        vmulsd  %xmm12, %xmm6, %xmm6
        vaddsd  32(%rcx), %xmm6, %xmm6
        vmovsd  %xmm6, 32(%r14)
        jmp     .Lvisc

.LuseFL:
        vmovsd  296(%rsp), %xmm0
        vmovsd  %xmm0, (%r14)
        vmovsd  304(%rsp), %xmm0
        vmovsd  %xmm0, 8(%r14)
        vmovsd  312(%rsp), %xmm0
        vmovsd  %xmm0, 16(%r14)
        vmovsd  320(%rsp), %xmm0
        vmovsd  %xmm0, 24(%r14)
        vmovsd  328(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r14)
        jmp     .Lvisc
.LuseFR:
        vmovsd  376(%rsp), %xmm0
        vmovsd  %xmm0, (%r14)
        vmovsd  384(%rsp), %xmm0
        vmovsd  %xmm0, 8(%r14)
        vmovsd  392(%rsp), %xmm0
        vmovsd  %xmm0, 16(%r14)
        vmovsd  400(%rsp), %xmm0
        vmovsd  %xmm0, 24(%r14)
        vmovsd  408(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r14)
        jmp     .Lvisc
.Lzero:
        movq    $0, (%r14)
        movq    $0, 8(%r14)
        movq    $0, 16(%r14)
        movq    $0, 24(%r14)
        movq    $0, 32(%r14)

        # ---------------- viscosity ----------------
.Lvisc:
        vmovsd  24(%rsp), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        je      .Lfacedone
        vmovsd  -48(%r12), %xmm2
        vsubsd  8(%r12), %xmm2, %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmulsd  %xmm2, %xmm0, %xmm0             # nu
        CONS    -56, %xmm3, %xmm4, %xmm5, %xmm6, %xmm7, %xmm13
        CONS    0, %xmm8, %xmm9, %xmm10, %xmm11, %xmm12, %xmm13
        vsubsd  %xmm8, %xmm3, %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  (%r14), %xmm3, %xmm3
        vmovsd  %xmm3, (%r14)
        vsubsd  %xmm9, %xmm4, %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vaddsd  8(%r14), %xmm4, %xmm4
        vmovsd  %xmm4, 8(%r14)
        vsubsd  %xmm10, %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  16(%r14), %xmm5, %xmm5
        vmovsd  %xmm5, 16(%r14)
        vsubsd  %xmm11, %xmm6, %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vaddsd  24(%r14), %xmm6, %xmm6
        vmovsd  %xmm6, 24(%r14)
        vsubsd  %xmm12, %xmm7, %xmm7
        vmulsd  %xmm0, %xmm7, %xmm7
        vaddsd  32(%r14), %xmm7, %xmm7
        vmovsd  %xmm7, 32(%r14)
.Lfacedone:
        addq    $40, %r14

.Lnoface:
        # prevR <- curR
        vmovsd  192(%rsp), %xmm0
        vmovsd  %xmm0, 64(%rsp)
        vmovsd  200(%rsp), %xmm0
        vmovsd  %xmm0, 72(%rsp)
        vmovsd  208(%rsp), %xmm0
        vmovsd  %xmm0, 80(%rsp)
        vmovsd  216(%rsp), %xmm0
        vmovsd  %xmm0, 88(%rsp)
        vmovsd  224(%rsp), %xmm0
        vmovsd  %xmm0, 96(%rsp)
        vmovsd  232(%rsp), %xmm0
        vmovsd  %xmm0, 104(%rsp)
        vmovsd  240(%rsp), %xmm0
        vmovsd  %xmm0, 112(%rsp)

        addq    $56, %r12
        incq    %r15
        cmpq    %rbx, %r15
        jle     .Lcell

        vzeroupper
        addq    $520, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align  16
ABSM:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff
ONE:    .double 1.0
HALF:   .double 0.5
QTR:    .double 0.25
C2:     .double 2.0
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
C1312:  .quad   0x3FF1555555555555
EPS36:  .double 1e-36
TINY99: .double 1e-99
P1:     .double 0.1
P3:     .double 0.3
P6:     .double 0.6
C085:   .double 0.85
C075:   .double 0.75
C010:   .double 0.10
C050:   .double 0.50

        .section .note.GNU-stack,"",@progbits
