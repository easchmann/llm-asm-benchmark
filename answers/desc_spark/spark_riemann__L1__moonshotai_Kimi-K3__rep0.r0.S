    .text
    .globl  spark_riemann
    .type   spark_riemann, @function
    .p2align 4

spark_riemann:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    subq    $328, %rsp

    movq    %rdx, %rbx              # qp(cell f-1)
    leaq    56(%rsi), %rbp          # qm(cell f)
    leaq    1(%rdi), %r13           # number of faces
    xorl    %r12d, %r12d            # face number
    vmovapd %xmm0, %xmm15           # tiny

.Lface_loop:
    # rho_L, rho_R, p_L, p_R
    vmovsd  0(%rbx), %xmm8
    vmovsd  0(%rbp), %xmm9
    vmovsd  32(%rbx), %xmm10
    vmovsd  32(%rbp), %xmm11

    # Bypass if any is greater than zero and less than tiny.
    vxorpd  %xmm7, %xmm7, %xmm7

    vcomisd %xmm7, %xmm8
    jbe     .Lcheck_rho_r
    vcomisd %xmm15, %xmm8
    jb      .Lzero_flux
.Lcheck_rho_r:
    vcomisd %xmm7, %xmm9
    jbe     .Lcheck_p_l
    vcomisd %xmm15, %xmm9
    jb      .Lzero_flux
.Lcheck_p_l:
    vcomisd %xmm7, %xmm10
    jbe     .Lcheck_p_r
    vcomisd %xmm15, %xmm10
    jb      .Lzero_flux
.Lcheck_p_r:
    vcomisd %xmm7, %xmm11
    jbe     .Lstates_accepted
    vcomisd %xmm15, %xmm11
    jb      .Lzero_flux

.Lstates_accepted:
    # u_L and u_R
    vmovsd  8(%rbx), %xmm0
    vmovsd  8(%rbp), %xmm1

    # c_L = sqrt(gamma_L * p_L / rho_L)
    vmovsd  40(%rbx), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2
    vdivsd  %xmm8, %xmm2, %xmm2
    vsqrtsd %xmm2, %xmm2, %xmm2

    # c_R
    vmovsd  40(%rbp), %xmm3
    vmulsd  %xmm11, %xmm3, %xmm3
    vdivsd  %xmm9, %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3

    # SL = min(u_L - c_L, u_R - c_R)
    vmovapd %xmm0, %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vmovapd %xmm1, %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vminsd  %xmm5, %xmm4, %xmm12

    # SR = max(u_L + c_L, u_R + c_R)
    vmovapd %xmm0, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovapd %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm13

    vmovsd  %xmm12, 160(%rsp)
    vmovsd  %xmm13, 168(%rsp)

    #
    # Construct U_L and F_L.
    #
    vmovsd  %xmm8, 176(%rsp)       # rho_L
    vmovsd  %xmm0, 184(%rsp)       # u_L
    vmovsd  16(%rbx), %xmm1
    vmovsd  %xmm1, 192(%rsp)       # v_L
    vmovsd  24(%rbx), %xmm2
    vmovsd  %xmm2, 200(%rsp)       # w_L
    vmovsd  %xmm10, 208(%rsp)      # p_L

    # E_L = 0.5*rho_L*(u^2+v^2+w^2)+re_L
    vmulsd  %xmm0, %xmm0, %xmm4
    vmulsd  %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  .LC_half(%rip), %xmm6
    vmulsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  48(%rbx), %xmm6, %xmm6
    vmovsd  %xmm6, 216(%rsp)       # E_L

    vmovsd  %xmm8, 0(%rsp)
    vmulsd  %xmm0, %xmm8, %xmm4    # rho*u
    vmovsd  %xmm4, 8(%rsp)
    vmulsd  %xmm1, %xmm8, %xmm5
    vmovsd  %xmm5, 16(%rsp)
    vmulsd  %xmm2, %xmm8, %xmm5
    vmovsd  %xmm5, 24(%rsp)
    vmovsd  %xmm6, 32(%rsp)

    vmovsd  %xmm4, 80(%rsp)
    vmulsd  %xmm0, %xmm4, %xmm7
    vaddsd  %xmm10, %xmm7, %xmm7
    vmovsd  %xmm7, 88(%rsp)
    vmulsd  %xmm1, %xmm4, %xmm7
    vmovsd  %xmm7, 96(%rsp)
    vmulsd  %xmm2, %xmm4, %xmm7
    vmovsd  %xmm7, 104(%rsp)
    vmovapd %xmm6, %xmm7
    vaddsd  %xmm10, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, 112(%rsp)

    #
    # Construct U_R and F_R.
    #
    vmovsd  %xmm9, 224(%rsp)       # rho_R
    vmovsd  8(%rbp), %xmm0
    vmovsd  %xmm0, 232(%rsp)       # u_R
    vmovsd  16(%rbp), %xmm1
    vmovsd  %xmm1, 240(%rsp)       # v_R
    vmovsd  24(%rbp), %xmm2
    vmovsd  %xmm2, 248(%rsp)       # w_R
    vmovsd  %xmm11, 256(%rsp)      # p_R

    vmulsd  %xmm0, %xmm0, %xmm4
    vmulsd  %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  .LC_half(%rip), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  48(%rbp), %xmm6, %xmm6
    vmovsd  %xmm6, 264(%rsp)       # E_R

    vmovsd  %xmm9, 40(%rsp)
    vmulsd  %xmm0, %xmm9, %xmm4    # rho*u
    vmovsd  %xmm4, 48(%rsp)
    vmulsd  %xmm1, %xmm9, %xmm5
    vmovsd  %xmm5, 56(%rsp)
    vmulsd  %xmm2, %xmm9, %xmm5
    vmovsd  %xmm5, 64(%rsp)
    vmovsd  %xmm6, 72(%rsp)

    vmovsd  %xmm4, 120(%rsp)
    vmulsd  %xmm0, %xmm4, %xmm7
    vaddsd  %xmm11, %xmm7, %xmm7
    vmovsd  %xmm7, 128(%rsp)
    vmulsd  %xmm1, %xmm4, %xmm7
    vmovsd  %xmm7, 136(%rsp)
    vmulsd  %xmm2, %xmm4, %xmm7
    vmovsd  %xmm7, 144(%rsp)
    vmovapd %xmm6, %xmm7
    vaddsd  %xmm11, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, 152(%rsp)

    # Select HLLE only when hybrid is nonzero and either adjacent cell is shocked.
    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rcx), %rax
    orq     8(%rcx), %rax
    jz      .Lhllc

    #
    # HLLE.
    #
    vxorpd  %xmm14, %xmm14, %xmm14

    vcomisd %xmm14, %xmm12
    ja      .Lcopy_fl

    vcomisd %xmm14, %xmm13
    jb      .Lcopy_fr

    vmovapd %xmm12, %xmm5          # SR*SL
    vmulsd  %xmm13, %xmm5, %xmm5
    vmovapd %xmm13, %xmm4
    vsubsd  %xmm12, %xmm4, %xmm4   # SR-SL

    xorl    %eax, %eax
.Lhlle_component:
    vmovsd  80(%rsp,%rax,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0   # SR*F_L
    vmovsd  120(%rsp,%rax,8), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1   # SL*F_R
    vsubsd  %xmm1, %xmm0, %xmm0

    vmovsd  40(%rsp,%rax,8), %xmm2
    vsubsd  0(%rsp,%rax,8), %xmm2, %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

    incq    %rax
    cmpq    $5, %rax
    jb      .Lhlle_component
    jmp     .Lnext_face

    #
    # HLLC.
    #
.Lhllc:
    vxorpd  %xmm14, %xmm14, %xmm14

    vcomisd %xmm14, %xmm12
    jae     .Lcopy_fl

    # a_R = rho_R*(SR-u_R)
    vmovsd  168(%rsp), %xmm0
    vsubsd  232(%rsp), %xmm0, %xmm0
    vmulsd  224(%rsp), %xmm0, %xmm0

    # a_L = rho_L*(SL-u_L)
    vmovsd  160(%rsp), %xmm1
    vsubsd  184(%rsp), %xmm1, %xmm1
    vmulsd  176(%rsp), %xmm1, %xmm1

    # Numerator of q_s.
    vmovsd  120(%rsp), %xmm2       # rho_R*u_R
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  80(%rsp), %xmm3        # rho_L*u_L
    vmulsd  %xmm1, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2
    vaddsd  208(%rsp), %xmm2, %xmm2
    vsubsd  256(%rsp), %xmm2, %xmm2

    # Denominator of q_s.
    vmovapd %xmm0, %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vdivsd  %xmm3, %xmm2, %xmm4    # q_s

    # p_s = rho_L*(SL-u_L)*(q_s-u_L)+p_L
    vmovapd %xmm4, %xmm5
    vsubsd  184(%rsp), %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  208(%rsp), %xmm5, %xmm5

    vcomisd %xmm14, %xmm4
    jae     .Lhllc_left

    vcomisd %xmm14, %xmm13
    jae     .Lhllc_right
    jmp     .Lcopy_fr

.Lhllc_left:
    leaq    176(%rsp), %r10        # state L
    leaq    0(%rsp), %r11          # U_L; F_L at +80
    vmovapd %xmm12, %xmm10         # S = SL
    jmp     .Lhllc_selected

.Lhllc_right:
    leaq    224(%rsp), %r10        # state R
    leaq    40(%rsp), %r11         # U_R; F_R at +80
    vmovapd %xmm13, %xmm10         # S = SR

.Lhllc_selected:
    # d = S-q_s, b = S-u_K, A = rho_K*b/d
    vmovapd %xmm10, %xmm6
    vsubsd  %xmm4, %xmm6, %xmm6
    vmovapd %xmm10, %xmm7
    vsubsd  8(%r10), %xmm7, %xmm7
    vmovsd  0(%r10), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm6, %xmm8, %xmm8

    # Component 0: F_K + S*(A-U_K0)
    vmovapd %xmm8, %xmm0
    vsubsd  0(%r10), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vaddsd  80(%r11), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r9)

    # Component 1: U_s = A*q_s
    vmulsd  %xmm4, %xmm8, %xmm0
    vsubsd  8(%r11), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vaddsd  88(%r11), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r9)

    # Component 2: rho_K*v_K*b/d
    vmovsd  0(%r10), %xmm0
    vmulsd  16(%r10), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vdivsd  %xmm6, %xmm0, %xmm0
    vsubsd  16(%r11), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vaddsd  96(%r11), %xmm0, %xmm0
    vmovsd  %xmm0, 16(%r9)

    # Component 3: rho_K*w_K*b/d
    vmovsd  0(%r10), %xmm0
    vmulsd  24(%r10), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vdivsd  %xmm6, %xmm0, %xmm0
    vsubsd  24(%r11), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vaddsd  104(%r11), %xmm0, %xmm0
    vmovsd  %xmm0, 24(%r9)

    # Component 4:
    # E_K*b/d + (p_s*q_s-p_K*u_K)/d
    vmovsd  40(%r10), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vdivsd  %xmm6, %xmm0, %xmm0

    vmovapd %xmm5, %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  32(%r10), %xmm2
    vmulsd  8(%r10), %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vsubsd  32(%r11), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vaddsd  112(%r11), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lcopy_fl:
    vmovupd 80(%rsp), %xmm0
    vmovupd %xmm0, 0(%r9)
    vmovupd 96(%rsp), %xmm0
    vmovupd %xmm0, 16(%r9)
    vmovsd  112(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lcopy_fr:
    vmovupd 120(%rsp), %xmm0
    vmovupd %xmm0, 0(%r9)
    vmovupd 136(%rsp), %xmm0
    vmovupd %xmm0, 16(%r9)
    vmovsd  152(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lzero_flux:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovupd %xmm0, 0(%r9)
    vmovupd %xmm0, 16(%r9)
    vmovsd  %xmm0, 32(%r9)

.Lnext_face:
    incq    %r12
    addq    $56, %rbx
    addq    $56, %rbp
    addq    $8, %rcx
    addq    $20, %r9
    cmpq    %r13, %r12
    jb      .Lface_loop

    addq    $328, %rsp
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   spark_riemann, .-spark_riemann

    .section .rodata.cst8, "aM", @progbits, 8
    .p2align 3
.LC_half:
    .double 0.5
