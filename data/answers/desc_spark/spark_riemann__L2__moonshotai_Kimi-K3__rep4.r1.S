    .text
    .globl  spark_riemann
    .type   spark_riemann, @function
    .p2align 4
spark_riemann:
    # Arguments:
    #   rdi = n, rsi = qm, rdx = qp, rcx = shock,
    #   r8  = hybrid, xmm0 = tiny, r9 = flux
    sub     $256, %rsp
    vmovsd  %xmm0, 224(%rsp)        # save tiny
    lea     1(%rdi), %r10           # number of faces = n + 1
    add     $56, %rsi               # right state of face 0 = qm of cell 0

    # Stack layout (offsets from rsp):
    #   0..39   U_L[5]      40..79  U_R[5]
    #   80..119 F_L[5]      120..159 F_R[5]
    #   160 S_L   168 S_R   176 q*   184 p*
    #   192 u_L   200 p_L   208 u_R  216 p_R   224 tiny

    .p2align 4
.Lloop:
    vxorpd  %xmm15, %xmm15, %xmm15  # 0.0

    # Load left state L = qp of cell f-1
    vmovsd  (%rdx),   %xmm8         # rho_L
    vmovsd  8(%rdx),  %xmm9         # u_L
    vmovsd  16(%rdx), %xmm10        # v_L
    vmovsd  24(%rdx), %xmm11        # w_L
    vmovsd  32(%rdx), %xmm12        # p_L
    vmovsd  40(%rdx), %xmm13        # gamma_L
    vmovsd  48(%rdx), %xmm14        # eps_L

    # Load right state R = qm of cell f
    vmovsd  (%rsi),   %xmm0         # rho_R
    vmovsd  8(%rsi),  %xmm1         # u_R
    vmovsd  16(%rsi), %xmm2         # v_R
    vmovsd  24(%rsi), %xmm3         # w_R
    vmovsd  32(%rsi), %xmm4         # p_R
    vmovsd  40(%rsi), %xmm5         # gamma_R
    vmovsd  48(%rsi), %xmm6         # eps_R

    # Vacuum switch: if (0 < x < tiny) for rho_L, p_L, rho_R or p_R -> zero flux
    vcomisd %xmm15, %xmm8
    jbe     .Lck1
    vcomisd 224(%rsp), %xmm8
    jb      .Lzero
.Lck1:
    vcomisd %xmm15, %xmm12
    jbe     .Lck2
    vcomisd 224(%rsp), %xmm12
    jb      .Lzero
.Lck2:
    vcomisd %xmm15, %xmm0
    jbe     .Lck3
    vcomisd 224(%rsp), %xmm0
    jb      .Lzero
.Lck3:
    vcomisd %xmm15, %xmm4
    jbe     .Lck4
    vcomisd 224(%rsp), %xmm4
    jb      .Lzero
.Lck4:

    # Sound speeds c = sqrt(gamma*p/rho)
    vmulsd  %xmm12, %xmm13, %xmm13
    vdivsd  %xmm8,  %xmm13, %xmm13
    vsqrtsd %xmm13, %xmm13, %xmm13  # c_L
    vmulsd  %xmm4,  %xmm5,  %xmm5
    vdivsd  %xmm0,  %xmm5,  %xmm5
    vsqrtsd %xmm5,  %xmm5,  %xmm5   # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    vsubsd  %xmm13, %xmm9,  %xmm7
    vsubsd  %xmm5,  %xmm1,  %xmm15
    vminsd  %xmm15, %xmm7,  %xmm7   # S_L
    # S_R = max(u_L + c_L, u_R + c_R)
    vaddsd  %xmm5,  %xmm1,  %xmm5
    vaddsd  %xmm13, %xmm9,  %xmm13
    vmaxsd  %xmm5,  %xmm13, %xmm13  # S_R

    vmovsd  %xmm7,  160(%rsp)       # S_L
    vmovsd  %xmm13, 168(%rsp)       # S_R
    vmovsd  %xmm9,  192(%rsp)       # u_L
    vmovsd  %xmm12, 200(%rsp)       # p_L
    vmovsd  %xmm1,  208(%rsp)       # u_R
    vmovsd  %xmm4,  216(%rsp)       # p_R

    # E_L = 0.5*rho_L*(u^2+v^2+w^2) + eps_L
    vmulsd  %xmm9,  %xmm9,  %xmm15
    vmulsd  %xmm10, %xmm10, %xmm5
    vaddsd  %xmm5,  %xmm15, %xmm15
    vmulsd  %xmm11, %xmm11, %xmm5
    vaddsd  %xmm5,  %xmm15, %xmm15
    vmulsd  %xmm8,  %xmm15, %xmm15
    vmulsd  .LC0(%rip), %xmm15, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15  # E_L

    # U_L and F_L
    vmovsd  %xmm8,  0(%rsp)         # U_L0 = rho
    vmulsd  %xmm9,  %xmm8,  %xmm5   # rho*u
    vmovsd  %xmm5,  8(%rsp)         # U_L1
    vmovsd  %xmm5,  80(%rsp)        # F_L0
    vmulsd  %xmm9,  %xmm5,  %xmm14
    vaddsd  %xmm12, %xmm14, %xmm14  # rho*u*u + p
    vmovsd  %xmm14, 88(%rsp)        # F_L1
    vmulsd  %xmm10, %xmm8,  %xmm5   # rho*v
    vmovsd  %xmm5,  16(%rsp)        # U_L2
    vmulsd  %xmm9,  %xmm5,  %xmm14
    vmovsd  %xmm14, 96(%rsp)        # F_L2 = rho*u*v
    vmulsd  %xmm11, %xmm8,  %xmm5   # rho*w
    vmovsd  %xmm5,  24(%rsp)        # U_L3
    vmulsd  %xmm9,  %xmm5,  %xmm14
    vmovsd  %xmm14, 104(%rsp)       # F_L3 = rho*u*w
    vmovsd  %xmm15, 32(%rsp)        # U_L4 = E_L
    vaddsd  %xmm12, %xmm15, %xmm14
    vmulsd  %xmm9,  %xmm14, %xmm14
    vmovsd  %xmm14, 112(%rsp)       # F_L4 = (E+p)*u

    # E_R = 0.5*rho_R*(u^2+v^2+w^2) + eps_R
    vmulsd  %xmm1,  %xmm1,  %xmm15
    vmulsd  %xmm2,  %xmm2,  %xmm5
    vaddsd  %xmm5,  %xmm15, %xmm15
    vmulsd  %xmm3,  %xmm3,  %xmm5
    vaddsd  %xmm5,  %xmm15, %xmm15
    vmulsd  %xmm0,  %xmm15, %xmm15
    vmulsd  .LC0(%rip), %xmm15, %xmm15
    vaddsd  %xmm6,  %xmm15, %xmm15  # E_R

    # U_R and F_R
    vmovsd  %xmm0,  40(%rsp)
    vmulsd  %xmm1,  %xmm0,  %xmm5
    vmovsd  %xmm5,  48(%rsp)
    vmovsd  %xmm5,  120(%rsp)
    vmulsd  %xmm1,  %xmm5,  %xmm6
    vaddsd  %xmm4,  %xmm6,  %xmm6
    vmovsd  %xmm6,  128(%rsp)
    vmulsd  %xmm2,  %xmm0,  %xmm5
    vmovsd  %xmm5,  56(%rsp)
    vmulsd  %xmm1,  %xmm5,  %xmm6
    vmovsd  %xmm6,  136(%rsp)
    vmulsd  %xmm3,  %xmm0,  %xmm5
    vmovsd  %xmm5,  64(%rsp)
    vmulsd  %xmm1,  %xmm5,  %xmm6
    vmovsd  %xmm6,  144(%rsp)
    vmovsd  %xmm15, 72(%rsp)        # U_R4 = E_R
    vaddsd  %xmm4,  %xmm15, %xmm6
    vmulsd  %xmm1,  %xmm6,  %xmm6
    vmovsd  %xmm6,  152(%rsp)

    # q* and p*
    vsubsd  %xmm1,  %xmm13, %xmm5   # N_R = S_R - u_R
    vsubsd  %xmm9,  %xmm7,  %xmm6   # N_L = S_L - u_L
    vmulsd  %xmm1,  %xmm0,  %xmm15  # rho_R*u_R
    vmulsd  %xmm5,  %xmm15, %xmm15
    vmulsd  %xmm9,  %xmm8,  %xmm14  # rho_L*u_L
    vmulsd  %xmm6,  %xmm14, %xmm14
    vsubsd  %xmm14, %xmm15, %xmm15
    vaddsd  %xmm12, %xmm15, %xmm15
    vsubsd  %xmm4,  %xmm15, %xmm15  # numerator
    vmulsd  %xmm5,  %xmm0,  %xmm5   # rho_R*N_R
    vmulsd  %xmm6,  %xmm8,  %xmm6   # rho_L*N_L
    vsubsd  %xmm6,  %xmm5,  %xmm5   # denominator
    vdivsd  %xmm5,  %xmm15, %xmm15  # q*
    vmovsd  %xmm15, 176(%rsp)

    vsubsd  %xmm9,  %xmm15, %xmm14  # q* - u_L
    vmulsd  %xmm14, %xmm6,  %xmm6
    vaddsd  %xmm12, %xmm6,  %xmm6   # p* = rho_L N_L (q*-u_L) + p_L
    vmovsd  %xmm6,  184(%rsp)

    # Choose HLLE if hybrid != 0 and (shock[f] or shock[f+1])
    test    %r8, %r8
    jz      .Lhllc_sel
    mov     (%rcx), %rax
    or      8(%rcx), %rax
    jnz     .Lhlle_sel

.Lhllc_sel:
    vxorpd  %xmm14, %xmm14, %xmm14
    vcomisd %xmm14, %xmm7
    jae     .Lcopy_F_L              # S_L >= 0
    vcomisd %xmm14, %xmm15
    jae     .Lstar_L                # q* >= 0
    vcomisd %xmm14, %xmm13
    jae     .Lstar_R                # S_R >= 0
    jmp     .Lcopy_F_R

.Lhlle_sel:
    vxorpd  %xmm14, %xmm14, %xmm14
    vcomisd %xmm14, %xmm7
    ja      .Lcopy_F_L              # S_L > 0
    vcomisd %xmm14, %xmm13
    jb      .Lcopy_F_R              # S_R < 0

    # HLLE middle state: (S_R F_L - S_L F_R + S_R S_L (U_R-U_L))/(S_R-S_L)
    vbroadcastsd 168(%rsp), %ymm4   # S_R
    vbroadcastsd 160(%rsp), %ymm5   # S_L
    vmovupd 80(%rsp),  %ymm0        # F_L[0..3]
    vmovupd 120(%rsp), %ymm1        # F_R[0..3]
    vmovupd 0(%rsp),   %ymm2        # U_L[0..3]
    vmovupd 40(%rsp),  %ymm3        # U_R[0..3]
    vsubpd  %ymm2, %ymm3, %ymm3     # U_R - U_L
    vmulpd  %ymm0, %ymm4, %ymm8     # S_R F_L
    vmulpd  %ymm1, %ymm5, %ymm9     # S_L F_R
    vmulpd  %ymm4, %ymm5, %ymm6     # S_R S_L
    vmulpd  %ymm3, %ymm6, %ymm6
    vsubpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm6, %ymm8, %ymm8
    vsubpd  %ymm5, %ymm4, %ymm11    # S_R - S_L
    vdivpd  %ymm11, %ymm8, %ymm8
    vmovupd %ymm8, (%r9)

    vmovsd  168(%rsp), %xmm4        # S_R
    vmovsd  160(%rsp), %xmm5        # S_L
    vmulsd  112(%rsp), %xmm4, %xmm0 # S_R F_L4
    vmulsd  152(%rsp), %xmm5, %xmm1 # S_L F_R4
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  72(%rsp), %xmm2
    vsubsd  32(%rsp), %xmm2, %xmm2  # U_R4 - U_L4
    vmulsd  %xmm4, %xmm5, %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vsubsd  %xmm5, %xmm4, %xmm4     # S_R - S_L
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext

.Lcopy_F_L:
    vmovupd 80(%rsp), %ymm0
    vmovupd %ymm0, (%r9)
    vmovsd  112(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext

.Lcopy_F_R:
    vmovupd 120(%rsp), %ymm0
    vmovupd %ymm0, (%r9)
    vmovsd  152(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext

    # Flux = F_L + S_L (U*_L - U_L)
.Lstar_L:
    vmovsd  160(%rsp), %xmm7        # S_L
    vmovsd  176(%rsp), %xmm15       # q*
    vmovsd  184(%rsp), %xmm6        # p*
    vmovsd  192(%rsp), %xmm5
    vsubsd  %xmm5,  %xmm7,  %xmm5   # N_L = S_L - u_L
    vsubsd  %xmm15, %xmm7,  %xmm14  # D_L = S_L - q*
    vdivsd  %xmm14, %xmm5,  %xmm4   # r = N_L/D_L
    vmovsd  0(%rsp), %xmm3
    vmulsd  %xmm4,  %xmm3,  %xmm3   # Us0 = rho_L * r
    vmulsd  %xmm15, %xmm3,  %xmm2   # Us1 = Us0 * q*
    vmovsd  32(%rsp), %xmm1         # E_L
    vmulsd  %xmm5,  %xmm1,  %xmm1   # E_L * N_L
    vmulsd  %xmm15, %xmm6,  %xmm0   # p* q*
    vmovsd  200(%rsp), %xmm8
    vmulsd  192(%rsp), %xmm8, %xmm8 # p_L u_L
    vaddsd  %xmm0,  %xmm1,  %xmm1
    vsubsd  %xmm8,  %xmm1,  %xmm1
    vdivsd  %xmm14, %xmm1,  %xmm1   # Us4

    vmovsd  80(%rsp), %xmm0
    vsubsd  0(%rsp), %xmm3, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    vmovsd  88(%rsp), %xmm0
    vsubsd  8(%rsp), %xmm2, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r9)

    vmovsd  16(%rsp), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8     # Us2 = U_L2 * r
    vmovsd  96(%rsp), %xmm0
    vsubsd  16(%rsp), %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%r9)

    vmovsd  24(%rsp), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8     # Us3 = U_L3 * r
    vmovsd  104(%rsp), %xmm0
    vsubsd  24(%rsp), %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%r9)

    vmovsd  112(%rsp), %xmm0
    vsubsd  32(%rsp), %xmm1, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext

    # Flux = F_R + S_R (U*_R - U_R)
.Lstar_R:
    vmovsd  168(%rsp), %xmm7        # S_R
    vmovsd  176(%rsp), %xmm15       # q*
    vmovsd  184(%rsp), %xmm6        # p*
    vmovsd  208(%rsp), %xmm5
    vsubsd  %xmm5,  %xmm7,  %xmm5   # N_R = S_R - u_R
    vsubsd  %xmm15, %xmm7,  %xmm14  # D_R = S_R - q*
    vdivsd  %xmm14, %xmm5,  %xmm4   # r = N_R/D_R
    vmovsd  40(%rsp), %xmm3
    vmulsd  %xmm4,  %xmm3,  %xmm3   # Us0 = rho_R * r
    vmulsd  %xmm15, %xmm3,  %xmm2   # Us1 = Us0 * q*
    vmovsd  72(%rsp), %xmm1         # E_R
    vmulsd  %xmm5,  %xmm1,  %xmm1   # E_R * N_R
    vmulsd  %xmm15, %xmm6,  %xmm0   # p* q*
    vmovsd  216(%rsp), %xmm8
    vmulsd  208(%rsp), %xmm8, %xmm8 # p_R u_R
    vaddsd  %xmm0,  %xmm1,  %xmm1
    vsubsd  %xmm8,  %xmm1,  %xmm1
    vdivsd  %xmm14, %xmm1,  %xmm1   # Us4

    vmovsd  120(%rsp), %xmm0
    vsubsd  40(%rsp), %xmm3, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    vmovsd  128(%rsp), %xmm0
    vsubsd  48(%rsp), %xmm2, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r9)

    vmovsd  56(%rsp), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vmovsd  136(%rsp), %xmm0
    vsubsd  56(%rsp), %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%r9)

    vmovsd  64(%rsp), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vmovsd  144(%rsp), %xmm0
    vsubsd  64(%rsp), %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%r9)

    vmovsd  152(%rsp), %xmm0
    vsubsd  72(%rsp), %xmm1, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext

.Lzero:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    vmovsd  %xmm0, 32(%r9)

.Lnext:
    add     $56, %rdx               # qp  -> next cell
    add     $56, %rsi               # qm  -> next cell
    add     $8,  %rcx               # shock -> next cell
    add     $40, %r9                # flux -> next face
    dec     %r10
    jnz     .Lloop

    vzeroupper
    add     $256, %rsp
    ret
    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .p2align 3
.LC0:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
