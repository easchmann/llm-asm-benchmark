# spark_riemann -- HLLC/HLLE Riemann fluxes for all faces 0..n
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# System V AMD64:
#   n = %rdi, qm = %rsi, qp = %rdx, shock = %rcx, hybrid = %r8,
#   tiny = %xmm0, flux = %r9
#
# Frame layout (%rsp relative, 224 bytes):
#     0..39   U_L[0..4]   (rho, rho*u, rho*v, rho*w, E)
#    40..79   U_R[0..4]
#    80..119  F_L[0..4]
#   120..159  F_R[0..4]
#   160 SL, 168 SR, 176 qs, 184 ps, 192 S, 200 aL, 208 aR
#
# Live registers across the loop:
#   rbx = face index f
#   r10 = &qp[7f]        (left  state of face f)
#   r11 = &qm[7(f+1)]    (right state of face f)
#   r12 = &flux[5f]
#   r13 = &shock[f]
#   rdi = n, r8 = hybrid, xmm15 = tiny

        .text
        .p2align 4
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $224, %rsp

        movapd  %xmm0, %xmm15           # save tiny
        movq    %rdx, %r10              # left  state: qp + 7f
        leaq    56(%rsi), %r11          # right state: qm + 7(f+1)
        movq    %rcx, %r13              # &shock[f]
        movq    %r9,  %r12              # &flux[5f]
        xorl    %ebx, %ebx              # f = 0
        jmp     .Ltest

        .p2align 4
.Lloop:
        # -------------------- load states --------------------
        movsd   0(%r10),  %xmm0         # rhoL
        movsd   8(%r10),  %xmm1         # uL
        movsd   16(%r10), %xmm2         # vL
        movsd   24(%r10), %xmm3         # wL
        movsd   32(%r10), %xmm4         # pL
        movsd   40(%r10), %xmm5         # gammaL
        movsd   48(%r10), %xmm6         # eL
        movsd   0(%r11),  %xmm7         # rhoR
        movsd   8(%r11),  %xmm8         # uR
        movsd   16(%r11), %xmm9         # vR
        movsd   24(%r11), %xmm10        # wR
        movsd   32(%r11), %xmm11        # pR
        movsd   40(%r11), %xmm12        # gammaR
        movsd   48(%r11), %xmm13        # eR

        # -------------------- tiny guard --------------------
        movapd  %xmm0,  %xmm14
        minsd   %xmm7,  %xmm14
        minsd   %xmm4,  %xmm14
        minsd   %xmm11, %xmm14          # min(rhoL,rhoR,pL,pR)
        comisd  %xmm15, %xmm14
        jb      .Lzero                  # min < tiny -> zero flux

        # -------------------- sound speeds --------------------
        mulsd   %xmm4,  %xmm5
        divsd   %xmm0,  %xmm5
        sqrtsd  %xmm5,  %xmm5           # aL = sqrt(gL*pL/rhoL)
        movsd   %xmm5,  200(%rsp)
        mulsd   %xmm11, %xmm12
        divsd   %xmm7,  %xmm12
        sqrtsd  %xmm12, %xmm12          # aR
        movsd   %xmm12, 208(%rsp)

        # -------------------- left U and F --------------------
        movapd  %xmm1, %xmm5
        mulsd   %xmm5, %xmm5            # u^2
        movapd  %xmm2, %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm5           # + v^2
        movapd  %xmm3, %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm5           # + w^2
        movapd  %xmm0, %xmm12
        mulsd   .LC_half(%rip), %xmm12  # 0.5*rhoL
        mulsd   %xmm5, %xmm12
        addsd   %xmm6, %xmm12           # E_L
        movsd   %xmm12, 32(%rsp)        # U_L[4]
        addsd   %xmm4, %xmm12
        mulsd   %xmm1, %xmm12
        movsd   %xmm12, 112(%rsp)       # F_L[4] = (E_L+pL)*uL

        movsd   %xmm0, 0(%rsp)          # U_L[0] = rhoL
        movapd  %xmm0, %xmm5
        mulsd   %xmm1, %xmm5            # rho*u
        movsd   %xmm5, 8(%rsp)          # U_L[1]
        movsd   %xmm5, 80(%rsp)         # F_L[0]
        mulsd   %xmm1, %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 88(%rsp)         # F_L[1] = rho*u*u + p
        movapd  %xmm0, %xmm5
        mulsd   %xmm2, %xmm5            # rho*v
        movsd   %xmm5, 16(%rsp)         # U_L[2]
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 96(%rsp)         # F_L[2]
        movapd  %xmm0, %xmm5
        mulsd   %xmm3, %xmm5            # rho*w
        movsd   %xmm5, 24(%rsp)         # U_L[3]
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 104(%rsp)        # F_L[3]

        # -------------------- right U and F --------------------
        movapd  %xmm8, %xmm5
        mulsd   %xmm5, %xmm5
        movapd  %xmm9, %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm5
        movapd  %xmm10, %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm5
        movapd  %xmm7, %xmm12
        mulsd   .LC_half(%rip), %xmm12
        mulsd   %xmm5, %xmm12
        addsd   %xmm13, %xmm12          # E_R
        movsd   %xmm12, 72(%rsp)        # U_R[4]
        addsd   %xmm11, %xmm12
        mulsd   %xmm8, %xmm12
        movsd   %xmm12, 152(%rsp)       # F_R[4]

        movsd   %xmm7, 40(%rsp)         # U_R[0]
        movapd  %xmm7, %xmm5
        mulsd   %xmm8, %xmm5
        movsd   %xmm5, 48(%rsp)         # U_R[1]
        movsd   %xmm5, 120(%rsp)        # F_R[0]
        mulsd   %xmm8, %xmm5
        addsd   %xmm11, %xmm5
        movsd   %xmm5, 128(%rsp)        # F_R[1]
        movapd  %xmm7, %xmm5
        mulsd   %xmm9, %xmm5
        movsd   %xmm5, 56(%rsp)         # U_R[2]
        mulsd   %xmm8, %xmm5
        movsd   %xmm5, 136(%rsp)        # F_R[2]
        movapd  %xmm7, %xmm5
        mulsd   %xmm10, %xmm5
        movsd   %xmm5, 64(%rsp)         # U_R[3]
        mulsd   %xmm8, %xmm5
        movsd   %xmm5, 144(%rsp)        # F_R[3]

        # -------------------- Davis wave speeds --------------------
        movapd  %xmm1, %xmm5
        subsd   200(%rsp), %xmm5        # uL - aL
        movapd  %xmm8, %xmm12
        subsd   208(%rsp), %xmm12       # uR - aR
        minsd   %xmm12, %xmm5           # SL
        movsd   %xmm5, 160(%rsp)
        movapd  %xmm1, %xmm6
        addsd   200(%rsp), %xmm6        # uL + aL
        movapd  %xmm8, %xmm12
        addsd   208(%rsp), %xmm12       # uR + aR
        maxsd   %xmm12, %xmm6           # SR
        movsd   %xmm6, 168(%rsp)

        # -------------------- HLLE or HLLC ? --------------------
        testq   %r8, %r8
        je      .Lhllc
        movq    0(%r13), %rax
        orq     8(%r13), %rax           # shock[f] | shock[f+1]
        je      .Lhllc

        # ======================= HLLE =======================
        xorpd   %xmm14, %xmm14
        comisd  %xmm14, %xmm5
        ja      .Lcopy_FL               # SL > 0 -> left flux
        comisd  %xmm14, %xmm6
        jb      .Lcopy_FR               # SR < 0 -> right flux
        movapd  %xmm6, %xmm12
        subsd   %xmm5, %xmm12           # SR - SL
        movapd  %xmm6, %xmm13
        mulsd   %xmm5, %xmm13           # SR*SL
.irp off, 0, 8, 16, 24, 32
        movsd   80+\off(%rsp),  %xmm0   # F_L[v]
        mulsd   %xmm6, %xmm0            # SR*F_L
        movsd   120+\off(%rsp), %xmm1   # F_R[v]
        mulsd   %xmm5, %xmm1            # SL*F_R
        subsd   %xmm1, %xmm0            # SR*F_L - SL*F_R
        movsd   40+\off(%rsp),  %xmm2   # U_R[v]
        subsd   0+\off(%rsp),   %xmm2   # U_R - U_L
        mulsd   %xmm13, %xmm2           # SR*SL*(U_R-U_L)
        addsd   %xmm2, %xmm0
        divsd   %xmm12, %xmm0           # / (SR-SL)
        movsd   %xmm0, \off(%r12)
.endr
        jmp     .Lnext

        # ======================= HLLC =======================
.Lhllc:
        xorpd   %xmm14, %xmm14
        comisd  %xmm14, %xmm5
        jae     .Lcopy_FL               # SL >= 0 -> left flux

        # contact speed qs and contact pressure ps
        movsd   8(%r11), %xmm8          # uR
        movsd   8(%r10), %xmm1          # uL
        movsd   0(%r11), %xmm7          # rhoR
        movsd   0(%r10), %xmm0          # rhoL
        movapd  %xmm6, %xmm12
        subsd   %xmm8, %xmm12           # SR - uR
        movapd  %xmm5, %xmm13
        subsd   %xmm1, %xmm13           # SL - uL
        movapd  %xmm7, %xmm2
        mulsd   %xmm12, %xmm2           # rhoR*(SR-uR)
        movapd  %xmm0, %xmm3
        mulsd   %xmm13, %xmm3           # rhoL*(SL-uL)
        movapd  %xmm2, %xmm4
        subsd   %xmm3, %xmm4            # denominator
        movapd  %xmm7, %xmm9
        mulsd   %xmm8, %xmm9
        mulsd   %xmm12, %xmm9           # rhoR*uR*(SR-uR)
        movapd  %xmm0, %xmm10
        mulsd   %xmm1, %xmm10
        mulsd   %xmm13, %xmm10          # rhoL*uL*(SL-uL)
        subsd   %xmm10, %xmm9
        addsd   32(%r10), %xmm9         # + pL
        subsd   32(%r11), %xmm9         # - pR
        divsd   %xmm4, %xmm9            # qs
        movsd   %xmm9, 176(%rsp)
        movapd  %xmm9, %xmm10
        subsd   %xmm1, %xmm10           # qs - uL
        mulsd   %xmm3, %xmm10           # rhoL*(SL-uL)*(qs-uL)
        addsd   32(%r10), %xmm10
        movsd   %xmm10, 184(%rsp)       # ps

        comisd  %xmm14, %xmm9
        jae     .Lstar_left             # qs >= 0        -> left star
        comisd  %xmm14, %xmm6
        jae     .Lstar_right            # qs < 0, SR >= 0 -> right star
        jmp     .Lcopy_FR               # SR < 0          -> right flux

.Lstar_left:
        movsd   %xmm5, 192(%rsp)        # S = SL
        movq    %r10, %r14              # left primitives
        xorl    %r15d, %r15d            # U/F slot offset 0
        jmp     .Lstar
.Lstar_right:
        movsd   %xmm6, 192(%rsp)        # S = SR
        movq    %r11, %r14              # right primitives
        movl    $40, %r15d              # U/F slot offset 40
.Lstar:
        # flux[v] = F_side[v] + S*(star[v] - U_side[v])
        movsd   192(%rsp), %xmm13       # S
        movsd   8(%r14), %xmm1          # u
        movapd  %xmm13, %xmm2
        subsd   %xmm1, %xmm2            # S - u
        movapd  %xmm13, %xmm3
        subsd   176(%rsp), %xmm3        # S - qs
        movapd  %xmm2, %xmm4
        divsd   %xmm3, %xmm4            # r = (S-u)/(S-qs)
        movsd   0(%r14), %xmm0          # rho

        movapd  %xmm0, %xmm5            # star[0] = rho*r
        mulsd   %xmm4, %xmm5
        subsd   0(%rsp,%r15,1), %xmm5
        mulsd   %xmm13, %xmm5
        addsd   80(%rsp,%r15,1), %xmm5
        movsd   %xmm5, 0(%r12)

        movapd  %xmm0, %xmm5            # star[1] = rho*r*qs
        mulsd   %xmm4, %xmm5
        mulsd   176(%rsp), %xmm5
        subsd   8(%rsp,%r15,1), %xmm5
        mulsd   %xmm13, %xmm5
        addsd   88(%rsp,%r15,1), %xmm5
        movsd   %xmm5, 8(%r12)

        movsd   16(%r14), %xmm5         # star[2] = rho*v*r
        mulsd   %xmm0, %xmm5
        mulsd   %xmm4, %xmm5
        subsd   16(%rsp,%r15,1), %xmm5
        mulsd   %xmm13, %xmm5
        addsd   96(%rsp,%r15,1), %xmm5
        movsd   %xmm5, 16(%r12)

        movsd   24(%r14), %xmm5         # star[3] = rho*w*r
        mulsd   %xmm0, %xmm5
        mulsd   %xmm4, %xmm5
        subsd   24(%rsp,%r15,1), %xmm5
        mulsd   %xmm13, %xmm5
        addsd   104(%rsp,%r15,1), %xmm5
        movsd   %xmm5, 24(%r12)

        movsd   32(%rsp,%r15,1), %xmm5  # E
        mulsd   %xmm4, %xmm5            # E*r
        movsd   184(%rsp), %xmm6
        mulsd   176(%rsp), %xmm6        # ps*qs
        movsd   32(%r14), %xmm7
        mulsd   8(%r14), %xmm7          # p*u
        subsd   %xmm7, %xmm6            # ps*qs - p*u
        divsd   %xmm3, %xmm6            # /(S-qs)
        addsd   %xmm6, %xmm5            # star[4]
        subsd   32(%rsp,%r15,1), %xmm5
        mulsd   %xmm13, %xmm5
        addsd   112(%rsp,%r15,1), %xmm5
        movsd   %xmm5, 32(%r12)
        jmp     .Lnext

.Lcopy_FL:
.irp off, 0, 8, 16, 24, 32
        movsd   80+\off(%rsp), %xmm0
        movsd   %xmm0, \off(%r12)
.endr
        jmp     .Lnext

.Lcopy_FR:
.irp off, 0, 8, 16, 24, 32
        movsd   120+\off(%rsp), %xmm0
        movsd   %xmm0, \off(%r12)
.endr
        jmp     .Lnext

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r12)
        movsd   %xmm0, 8(%r12)
        movsd   %xmm0, 16(%r12)
        movsd   %xmm0, 24(%r12)
        movsd   %xmm0, 32(%r12)

.Lnext:
        addq    $1,  %rbx
        addq    $56, %r10
        addq    $56, %r11
        addq    $8,  %r13
        addq    $40, %r12
.Ltest:
        cmpq    %rdi, %rbx
        jle     .Lloop                  # f <= n

        addq    $224, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .p2align 3
.LC_half:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
