    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $512, %rsp

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8  = flux

    movq    %rdi, %r15        # n
    movq    %rsi, %r12        # q
    movq    %rdx, %r13        # shock
    movl    %ecx, %r14d       # hybrid
    movq    %r8, %rbx         # flux

    # Save constants from vector regs
    vmovsd  %xmm0, -8(%rbp)   # tiny
    vmovsd  %xmm1, -16(%rbp)  # smalldens
    vmovsd  %xmm2, -24(%rbp)  # smallpres
    vmovsd  %xmm3, -32(%rbp)  # cvisc

    # Allocate flat array: n+2 doubles
    leaq    (,%r15,8), %rax
    addq    $16, %rax
    subq    %rax, %rsp
    movq    %rsp, %r9         # flat

    # Allocate left array: (n+2)*7 doubles
    movq    %r15, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    subq    %rax, %rsp
    movq    %rsp, %r10        # left

    # Allocate right array
    subq    %rax, %rsp
    movq    %rsp, %r11        # right

    # ----- Step 1: flattening -----
    movq    $0, %r8           # i = 0
.Lflat_loop:
    cmpq    %r15, %r8
    jg      .Lflat_done

    # c = i - 1
    movq    %r8, %rax
    decq    %rax               # c
    imulq   $7, %rax, %rax
    addq    %r12, %rax         # base for cell c

    # d1 = |p[c+1] - p[c-1]|
    vmovsd  11(%rax), %xmm0    # p[c+1]
    vmovsd  -3(%rax), %xmm1    # p[c-1]
    vsubsd  %xmm1, %xmm0, %xmm0
    vandpd  .Labsmask(%rip), %xmm0, %xmm0   # d1

    # d2 = |p[c+2] - p[c-2]|
    vmovsd  18(%rax), %xmm1    # p[c+2]
    vmovsd  -10(%rax), %xmm2   # p[c-2]
    vsubsd  %xmm2, %xmm1, %xmm1
    vandpd  .Labsmask(%rip), %xmm1, %xmm1   # d2

    # b = d1 / max(d2, 1e-99)
    vmovsd  .Ltiny1(%rip), %xmm3
    vmaxsd  %xmm3, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm0   # b

    # z = d1 / (gamma[c] * p[c])
    vmovsd  40(%rax), %xmm1    # gamma[c]
    vmovsd  32(%rax), %xmm2    # p[c]
    vmulsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm4   # z

    # a = max(0, min(1, (0.85 - b)/0.10))
    vmovsd  .Lc85(%rip), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  .Lc10(%rip), %xmm2
    vdivsd  %xmm2, %xmm1, %xmm1
    vxorps  %xmm2, %xmm2, %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1
    vmovsd  .Lc1(%rip), %xmm2
    vminsd  %xmm2, %xmm1, %xmm1   # a

    # g = 1
    vmovsd  .Lc1(%rip), %xmm3

    # if u[c+1] < u[c]
    vmovsd  24(%rax), %xmm5     # u[c]
    vmovsd  31(%rax), %xmm6     # u[c+1]
    vucomisd %xmm5, %xmm6
    jae     .Lno_ucond
    # g = max(a, min(1, (0.75 - z)/0.50))
    vmovsd  .Lc75(%rip), %xmm5
    vsubsd  %xmm4, %xmm5, %xmm5
    vmovsd  .Lc50(%rip), %xmm6
    vdivsd  %xmm6, %xmm5, %xmm5
    vminsd  %xmm2, %xmm5, %xmm5
    vmaxsd  %xmm1, %xmm5, %xmm3
.Lno_ucond:
    vmovsd  .Lc1(%rip), %xmm1
    vminsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r8,8)   # flat[i]

    incq    %r8
    jmp     .Lflat_loop
.Lflat_done:

    # ----- Step 2: face states for each cell c = -1..n -----
    movq    $0, %r8           # i
.Lstate_loop:
    cmpq    %r15, %r8
    jg      .Lstate_done

    movq    %r8, %rcx
    decq    %rcx               # c
    imulq   $7, %rcx, %rcx
    addq    %r12, %rcx         # base for cell c

    # for each variable k = 0..6
    movq    $0, %rsi           # k
.Lvar_loop:
    vmovsd  -14(%rcx,%rsi,8), %xmm0   # s0
    vmovsd  -7(%rcx,%rsi,8), %xmm1    # s1
    vmovsd  0(%rcx,%rsi,8), %xmm2     # s2
    vmovsd  7(%rcx,%rsi,8), %xmm3     # s3
    vmovsd  14(%rcx,%rsi,8), %xmm4    # s4

    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    vmovsd  .Lc2(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .Lc7(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  .Lc11(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .Lc6(%rip), %xmm6
    vdivsd  %xmm6, %xmm5, %xmm5   # R1

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    vmovsd  .Lneg1(%rip), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    vmovsd  .Lc5(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  .Lc2(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm6, %xmm7, %xmm7   # R2

    # R3 = (2*s2 + 5*s3 - s4)/6
    vmovsd  .Lc2(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  .Lc5(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  .Lneg1(%rip), %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vdivsd  %xmm6, %xmm8, %xmm8   # R3

    # L1 = (-s0 + 5*s1 + 2*s2)/6
    vmovsd  .Lneg1(%rip), %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmovsd  .Lc5(%rip), %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  .Lc2(%rip), %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vdivsd  %xmm6, %xmm9, %xmm9   # L1

    # L2 = (2*s1 + 5*s2 - s3)/6
    vmovsd  .Lc2(%rip), %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  .Lc5(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  .Lneg1(%rip), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vdivsd  %xmm6, %xmm10, %xmm10 # L2

    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    vmovsd  .Lc11(%rip), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vmovsd  .Lc7(%rip), %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12
    vsubsd  %xmm12, %xmm11, %xmm11
    vmovsd  .Lc2(%rip), %xmm12
    vmulsd  %xmm4, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vdivsd  %xmm6, %xmm11, %xmm11 # L3

    # b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2
    vmovsd  .Lc13_12(%rip), %xmm12
    vmovsd  .Lc2(%rip), %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vsubsd  %xmm13, %xmm0, %xmm14
    vaddsd  %xmm2, %xmm14, %xmm14
    vmulsd  %xmm14, %xmm14, %xmm14
    vmulsd  %xmm12, %xmm14, %xmm14
    vmovsd  .Lc4(%rip), %xmm15
    vmulsd  %xmm1, %xmm15, %xmm13
    vsubsd  %xmm13, %xmm0, %xmm13
    vmovsd  .Lc3(%rip), %xmm12
    vmulsd  %xmm2, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm13, %xmm13
    vmulsd  %xmm13, %xmm13, %xmm13
    vmulsd  .Lc25(%rip), %xmm13, %xmm13
    vaddsd  %xmm14, %xmm13, %xmm14   # b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2
    vmovsd  .Lc13_12(%rip), %xmm12
    vmovsd  .Lc2(%rip), %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vsubsd  %xmm13, %xmm1, %xmm15
    vaddsd  %xmm3, %xmm15, %xmm15
    vmulsd  %xmm15, %xmm15, %xmm15
    vmulsd  %xmm12, %xmm15, %xmm15
    vmovsd  %xmm1, %xmm13
    vsubsd  %xmm3, %xmm13, %xmm13
    vmulsd  %xmm13, %xmm13, %xmm13
    vmulsd  .Lc25(%rip), %xmm13, %xmm13
    vaddsd  %xmm15, %xmm13, %xmm15   # b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2
    vmovsd  .Lc13_12(%rip), %xmm12
    vmovsd  .Lc2(%rip), %xmm13
    vmulsd  %xmm3, %xmm13, %xmm13
    vsubsd  %xmm13, %xmm2, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  .Lc3(%rip), %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vmovsd  .Lc4(%rip), %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12
    vsubsd  %xmm12, %xmm13, %xmm13
    vaddsd  %xmm4, %xmm13, %xmm13
    vmulsd  %xmm13, %xmm13, %xmm13
    vmulsd  .Lc25(%rip), %xmm13, %xmm13
    vaddsd  %xmm0, %xmm13, %xmm13   # b3

    # tau = |b1 - b3|
    vmovsd  %xmm14, %xmm0
    vsubsd  %xmm13, %xmm0, %xmm0
    vandpd  .Labsmask(%rip), %xmm0, %xmm0

    # ck = 1 + tau/(bk + 1e-36)
    vmovsd  .Lc1(%rip), %xmm12
    vmovsd  .Leps36(%rip), %xmm11

    # c1
    vaddsd  %xmm11, %xmm14, %xmm14
    vdivsd  %xmm14, %xmm0, %xmm14
    vaddsd  %xmm12, %xmm14, %xmm14   # c1

    # c2
    vaddsd  %xmm11, %xmm15, %xmm15
    vdivsd  %xmm15, %xmm0, %xmm15
    vaddsd  %xmm12, %xmm15, %xmm15   # c2

    # c3
    vaddsd  %xmm11, %xmm13, %xmm13
    vdivsd  %xmm13, %xmm0, %xmm13
    vaddsd  %xmm12, %xmm13, %xmm13   # c3

    # Right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3, normalize
    vmovsd  .Lc01(%rip), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0    # w1
    vmovsd  .Lc06(%rip), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1    # w2
    vmovsd  .Lc03(%rip), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2    # w3

    vmovsd  %xmm0, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3     # wsum

    vdivsd  %xmm3, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm1, %xmm1
    vdivsd  %xmm3, %xmm2, %xmm2

    vmulpd  %xmm5, %xmm0, %xmm0
    vmulpd  %xmm7, %xmm1, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vmulpd  %xmm8, %xmm2, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0     # r

    # Left weights: 0.3*c1, 0.6*c2, 0.1*c3
    vmovsd  .Lc03(%rip), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmovsd  .Lc06(%rip), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  .Lc01(%rip), %xmm3
    vmulsd  %xmm13, %xmm3, %xmm3

    vmovsd  %xmm1, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4

    vdivsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm4, %xmm2, %xmm2
    vdivsd  %xmm4, %xmm3, %xmm3

    vmulpd  %xmm9, %xmm1, %xmm1
    vmulpd  %xmm10, %xmm2, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm1
    vmulpd  %xmm11, %xmm3, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm1     # l

    # flat factor
    vmovsd  (%r9,%r8,8), %xmm2      # flat[i]
    vmovsd  .Lc1(%rip), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3     # 1 - flat

    vmovsd  %xmm1, %xmm4
    vmovsd  %xmm0, %xmm5
    vmovsd  0(%rcx,%rsi,8), %xmm6   # s2

    # l = flat*l + (1-flat)*s2
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4     # l

    # r = flat*r + (1-flat)*s2
    vmulsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5     # r

    # if (r-s2)*(s2-l) <= 0: set l=r=s2
    vsubsd  %xmm6, %xmm5, %xmm7     # r-s2
    vsubsd  %xmm4, %xmm6, %xmm8     # s2-l
    vmulsd  %xmm8, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8
    vucomisd %xmm8, %xmm7
    ja      .Lno_clamp
    vmovsd  %xmm6, %xmm4
    vmovsd  %xmm6, %xmm5
.Lno_clamp:

    # store left[c][k] and right[c][k]
    movq    %r8, %rax               # i
    imulq   $7, %rax, %rax
    leaq    (%r10,%rax,8), %rdx
    leaq    (%r11,%rax,8), %rax
    vmovsd  %xmm4, (%rdx,%rsi,8)
    vmovsd  %xmm5, (%rax,%rsi,8)

    incq    %rsi
    cmpq    $7, %rsi
    jne     .Lvar_loop

    # apply rho >= smalldens, p >= smallpres to left/right
    movq    %r8, %rax
    imulq   $7, %rax, %rax
    leaq    (%r10,%rax,8), %rdx
    leaq    (%r11,%rax,8), %rax

    vmovsd  -16(%rbp), %xmm0   # smalldens
    vmovsd  (%rdx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    vmovsd  (%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    vmovsd  -24(%rbp), %xmm0   # smallpres
    vmovsd  32(%rdx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rdx)
    vmovsd  32(%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rax)

    incq    %r8
    jmp     .Lstate_loop
.Lstate_done:

    # ----- Step 3 & 4: face loop -----
    movq    $0, %r8           # f
.Lface_loop:
    cmpq    %r15, %r8
    jg      .Lface_done

    # L = right[f-1], R = left[f]
    movq    %r8, %rax
    decq    %rax               # f-1
    imulq   $7, %rax, %rax
    leaq    (%r11,%rax,8), %rcx   # right[f-1]
    movq    %r8, %rax
    imulq   $7, %rax, %rax
    leaq    (%r10,%rax,8), %rdx   # left[f]

    # load L state
    vmovsd  (%rcx), %xmm0      # rho_L
    vmovsd  8(%rcx), %xmm1     # u_L
    vmovsd  16(%rcx), %xmm2    # v_L
    vmovsd  24(%rcx), %xmm3    # w_L
    vmovsd  32(%rcx), %xmm4    # p_L
    vmovsd  40(%rcx), %xmm5    # gamma_L
    vmovsd  48(%rcx), %xmm6    # re_L

    # load R state
    vmovsd  (%rdx), %xmm7      # rho_R
    vmovsd  8(%rdx), %xmm8     # u_R
    vmovsd  16(%rdx), %xmm9    # v_R
    vmovsd  24(%rdx), %xmm10   # w_R
    vmovsd  32(%rdx), %xmm11   # p_R
    vmovsd  40(%rdx), %xmm12   # gamma_R
    vmovsd  48(%rdx), %xmm13   # re_R

    # check min < tiny
    vmovsd  -8(%rbp), %xmm14   # tiny
    vminpd  %xmm7, %xmm0, %xmm15
    vminpd  %xmm11, %xmm4, %xmm15
    vucomisd %xmm14, %xmm15
    jae     .Lnormal_face
    # all zero flux
    vmovsd  .Lc0(%rip), %xmm0
    movq    %r8, %rax
    imulq   $40, %rax, %rax
    addq    %rbx, %rax
    vmovsd  %xmm0, 0(%rax)
    vmovsd  %xmm0, 8(%rax)
    vmovsd  %xmm0, 16(%rax)
    vmovsd  %xmm0, 24(%rax)
    vmovsd  %xmm0, 32(%rax)
    jmp     .Lface_next

.Lnormal_face:
    # c_L = sqrt(gamma_L*p_L/rho_L)
    vmovsd  %xmm5, %xmm15
    vmulsd  %xmm4, %xmm15, %xmm15
    vdivsd  %xmm0, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15, %xmm15    # c_L

    # c_R
    vmovsd  %xmm12, %xmm14
    vmulsd  %xmm11, %xmm14, %xmm14
    vdivsd  %xmm7, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14, %xmm14    # c_R

    # SL = min(u_L - c_L, u_R - c_R)
    vmovsd  %xmm1, %xmm0
    vsubsd  %xmm15, %xmm0, %xmm0     # u_L - c_L
    vmovsd  %xmm8, %xmm1
    vsubsd  %xmm14, %xmm1, %xmm1     # u_R - c_R
    vminpd  %xmm1, %xmm0, %xmm0      # SL

    # SR = max(u_L + c_L, u_R + c_R)
    vmovsd  %xmm1, %xmm2
    vaddsd  %xmm15, %xmm2, %xmm2     # u_L + c_L
    vmovsd  %xmm8, %xmm3
    vaddsd  %xmm14, %xmm3, %xmm3     # u_R + c_R
    vmaxpd  %xmm3, %xmm2, %xmm1      # SR

    # Save SL, SR
    vmovsd  %xmm0, -40(%rbp)
    vmovsd  %xmm1, -48(%rbp)

    # Build U_L and F_L
    vmovsd  (%rcx), %xmm0      # rho_L
    vmovsd  8(%rcx), %xmm1     # u_L
    vmulsd  %xmm1, %xmm0, %xmm2   # rho*u
    vmovsd  16(%rcx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm3
    vmovsd  24(%rcx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm4
    vmovsd  8(%rcx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm5
    vmovsd  16(%rcx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm5
    vmovsd  24(%rcx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm5
    vmovsd  .Lc05(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  48(%rcx), %xmm5, %xmm5   # +re_L

    vmovsd  %xmm0, -96(%rbp)
    vmovsd  %xmm2, -88(%rbp)
    vmovsd  %xmm3, -80(%rbp)
    vmovsd  %xmm4, -72(%rbp)
    vmovsd  %xmm5, -64(%rbp)

    vmovsd  8(%rcx), %xmm1     # u_L
    vmovsd  -96(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -128(%rbp)
    vmovsd  -88(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%rcx), %xmm0, %xmm0
    vmovsd  %xmm0, -120(%rbp)
    vmovsd  -80(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -112(%rbp)
    vmovsd  -72(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -104(%rbp)
    vmovsd  -64(%rbp), %xmm0
    vaddsd  32(%rcx), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -96(%rbp)   # F_L[4]

    # Build U_R and F_R
    vmovsd  (%rdx), %xmm0      # rho_R
    vmovsd  8(%rdx), %xmm1     # u_R
    vmulsd  %xmm1, %xmm0, %xmm2
    vmovsd  16(%rdx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm3
    vmovsd  24(%rdx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm4
    vmovsd  8(%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm5
    vmovsd  16(%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm5
    vmovsd  24(%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm5
    vmovsd  .Lc05(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  48(%rdx), %xmm5, %xmm5   # +re_R

    vmovsd  %xmm0, -160(%rbp)
    vmovsd  %xmm2, -152(%rbp)
    vmovsd  %xmm3, -144(%rbp)
    vmovsd  %xmm4, -136(%rbp)
    vmovsd  %xmm5, -128(%rbp)

    vmovsd  8(%rdx), %xmm1     # u_R
    vmovsd  -160(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -192(%rbp)
    vmovsd  -152(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, -184(%rbp)
    vmovsd  -144(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -176(%rbp)
    vmovsd  -136(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -168(%rbp)
    vmovsd  -128(%rbp), %xmm0
    vaddsd  32(%rdx), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -160(%rbp)  # F_R[4]

    # SL from -40(%rbp), SR from -48(%rbp)
    vmovsd  -40(%rbp), %xmm0   # SL
    vmovsd  -48(%rbp), %xmm1   # SR

    # hybrid check
    cmpl    $0, %r14d
    je      .Lno_hybrid
    movq    %r8, %rax
    decq    %rax
    movq    (%r13,%rax,8), %rax
    testq   %rax, %rax
    jne     .Lhybrid_active
    movq    %r8, %rax
    movq    (%r13,%rax,8), %rax
    testq   %rax, %rax
    jne     .Lhybrid_active
    jmp     .Lno_hybrid
.Lhybrid_active:
    vmovsd  .Lc0(%rip), %xmm2
    vucomisd %xmm2, %xmm0
    ja      .Luse_FL
    vucomisd %xmm2, %xmm1
    jb      .Luse_FR
    vsubsd  %xmm0, %xmm1, %xmm2
    movq    $0, %rax
.Lhllc_k:
    movq    %rax, %rcx
    shlq    $3, %rcx
    vmovsd  -128(%rbp,%rcx), %xmm3
    vmovsd  -192(%rbp,%rcx), %xmm4
    vmovsd  -96(%rbp,%rcx), %xmm5
    vmovsd  -160(%rbp,%rcx), %xmm6
    vmovsd  %xmm1, %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vmovsd  %xmm0, %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmovsd  %xmm1, %xmm8
    vmulsd  %xmm0, %xmm8, %xmm8
    vsubsd  %xmm5, %xmm6, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm2, %xmm7, %xmm7
    vmovsd  %xmm7, -224(%rbp,%rcx)
    incq    %rax
    cmpq    $5, %rax
    jne     .Lhllc_k
    jmp     .Lstore_result
.Luse_FL:
    vmovsd  -128(%rbp), %xmm0
    vmovsd  -120(%rbp), %xmm1
    vmovsd  -112(%rbp), %xmm2
    vmovsd  -104(%rbp), %xmm3
    vmovsd  -96(%rbp), %xmm4
    vmovsd  %xmm0, -224(%rbp)
    vmovsd  %xmm1, -216(%rbp)
    vmovsd  %xmm2, -208(%rbp)
    vmovsd  %xmm3, -200(%rbp)
    vmovsd  %xmm4, -192(%rbp)
    jmp     .Lstore_result
.Luse_FR:
    vmovsd  -192(%rbp), %xmm0
    vmovsd  -184(%rbp), %xmm1
    vmovsd  -176(%rbp), %xmm2
    vmovsd  -168(%rbp), %xmm3
    vmovsd  -160(%rbp), %xmm4
    vmovsd  %xmm0, -224(%rbp)
    vmovsd  %xmm1, -216(%rbp)
    vmovsd  %xmm2, -208(%rbp)
    vmovsd  %xmm3, -200(%rbp)
    vmovsd  %xmm4, -192(%rbp)
    jmp     .Lstore_result

.Lno_hybrid:
    vmovsd  .Lc0(%rip), %xmm2
    vucomisd %xmm2, %xmm0
    jae     .Luse_FL_simple
    vucomisd %xmm2, %xmm1
    jb      .Luse_FR_simple
    # compute lm, rm, qs, ps
    vmovsd  (%rcx), %xmm2     # rho_L
    vmovsd  8(%rcx), %xmm3    # u_L
    vmovsd  %xmm0, %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4   # lm

    vmovsd  (%rdx), %xmm5     # rho_R
    vmovsd  8(%rdx), %xmm6    # u_R
    vmovsd  %xmm1, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7   # rm

    vmovsd  %xmm7, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vmovsd  %xmm4, %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  32(%rcx), %xmm8, %xmm8
    vsubsd  32(%rdx), %xmm8, %xmm8
    vmovsd  %xmm7, %xmm9
    vsubsd  %xmm4, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm8   # qs

    vmovsd  %xmm8, %xmm9
    vsubsd  %xmm3, %xmm9, %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9
    vaddsd  32(%rcx), %xmm9, %xmm9   # ps

    vmovsd  .Lc0(%rip), %xmm10
    vucomisd %xmm10, %xmm8
    jb      .Lchoose_R

    vmovsd  %xmm0, %xmm11    # S = SL
    vmovsd  (%rcx), %xmm2
    vmovsd  8(%rcx), %xmm3
    vmovsd  16(%rcx), %xmm4
    vmovsd  24(%rcx), %xmm5
    vmovsd  48(%rcx), %xmm6
    vmovsd  32(%rcx), %xmm7
    vmovsd  -96(%rbp), %xmm12
    vmovsd  -88(%rbp), %xmm13
    vmovsd  -80(%rbp), %xmm14
    vmovsd  -72(%rbp), %xmm15
    vmovsd  -64(%rbp), %xmm0
    jmp     .Lcompute_Us

.Lchoose_R:
    vmovsd  %xmm1, %xmm11    # S = SR
    vmovsd  (%rdx), %xmm2
    vmovsd  8(%rdx), %xmm3
    vmovsd  16(%rdx), %xmm4
    vmovsd  24(%rdx), %xmm5
    vmovsd  48(%rdx), %xmm6
    vmovsd  32(%rdx), %xmm7
    vmovsd  -160(%rbp), %xmm12
    vmovsd  -152(%rbp), %xmm13
    vmovsd  -144(%rbp), %xmm14
    vmovsd  -136(%rbp), %xmm15
    vmovsd  -128(%rbp), %xmm0

.Lcompute_Us:
    vmovsd  %xmm11, %xmm1
    vsubsd  %xmm3, %xmm1, %xmm1   # nk
    vmovsd  %xmm11, %xmm2
    vsubsd  %xmm8, %xmm2, %xmm2   # dk

    vmovsd  %xmm1, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, -256(%rbp)

    vmovsd  -256(%rbp), %xmm4
    vmulsd  %xmm8, %xmm4, %xmm4
    vmovsd  %xmm4, -248(%rbp)

    vmovsd  %xmm14, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, -240(%rbp)

    vmovsd  %xmm15, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, -232(%rbp)

    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm9, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm7, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, -224(%rbp)

    movq    $0, %rax
.Lhll_comp:
    movq    %rax, %rcx
    shlq    $3, %rcx
    vmovsd  -128(%rbp,%rcx), %xmm3
    vmovsd  -256(%rbp,%rcx), %xmm4
    vmovsd  -96(%rbp,%rcx), %xmm5
    vmovsd  %xmm11, %xmm6
    vmovsd  %xmm4, %xmm7
    vsubsd  %xmm5, %xmm7, %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vmovsd  %xmm7, -224(%rbp,%rcx)
    incq    %rax
    cmpq    $5, %rax
    jne     .Lhll_comp
    jmp     .Lstore_result

.Luse_FL_simple:
    vmovsd  -128(%rbp), %xmm0
    vmovsd  -120(%rbp), %xmm1
    vmovsd  -112(%rbp), %xmm2
    vmovsd  -104(%rbp), %xmm3
    vmovsd  -96(%rbp), %xmm4
    vmovsd  %xmm0, -224(%rbp)
    vmovsd  %xmm1, -216(%rbp)
    vmovsd  %xmm2, -208(%rbp)
    vmovsd  %xmm3, -200(%rbp)
    vmovsd  %xmm4, -192(%rbp)
    jmp     .Lstore_result

.Luse_FR_simple:
    vmovsd  -192(%rbp), %xmm0
    vmovsd  -184(%rbp), %xmm1
    vmovsd  -176(%rbp), %xmm2
    vmovsd  -168(%rbp), %xmm3
    vmovsd  -160(%rbp), %xmm4
    vmovsd  %xmm0, -224(%rbp)
    vmovsd  %xmm1, -216(%rbp)
    vmovsd  %xmm2, -208(%rbp)
    vmovsd  %xmm3, -200(%rbp)
    vmovsd  %xmm4, -192(%rbp)

.Lstore_result:
    vmovsd  -32(%rbp), %xmm0   # cvisc
    vmovsd  .Lc0(%rip), %xmm1
    vucomisd %xmm1, %xmm0
    je      .Lno_visc

    movq    %r8, %rax
    addq    $2, %rax
    imulq   $7, %rax, %rax
    leaq    (%r12,%rax,8), %rcx   # cell f-1 base
    vmovsd  24(%rcx), %xmm1     # u_A
    movq    %r8, %rax
    addq    $3, %rax
    imulq   $7, %rax, %rax
    leaq    (%r12,%rax,8), %rdx   # cell f base
    vmovsd  24(%rdx), %xmm2     # u_B
    vmovsd  %xmm1, %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  .Lc0(%rip), %xmm4
    vmaxsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3  # nu

    vmovsd  (%rcx), %xmm0
    vmovsd  24(%rcx), %xmm1
    vmovsd  32(%rcx), %xmm2
    vmovsd  40(%rcx), %xmm4
    vmovsd  48(%rcx), %xmm5

    vmovsd  %xmm0, -288(%rbp)
    vmulsd  %xmm1, %xmm0, %xmm6
    vmovsd  %xmm6, -280(%rbp)
    vmulsd  %xmm2, %xmm0, %xmm6
    vmovsd  %xmm6, -272(%rbp)
    vmulsd  %xmm4, %xmm0, %xmm6
    vmovsd  %xmm6, -264(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6
    vmulsd  %xmm4, %xmm4, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6
    vmovsd  .Lc05(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, -256(%rbp)

    vmovsd  (%rdx), %xmm0
    vmovsd  24(%rdx), %xmm1
    vmovsd  32(%rdx), %xmm2
    vmovsd  40(%rdx), %xmm4
    vmovsd  48(%rdx), %xmm5
    vmovsd  %xmm0, -320(%rbp)
    vmulsd  %xmm1, %xmm0, %xmm6
    vmovsd  %xmm6, -312(%rbp)
    vmulsd  %xmm2, %xmm0, %xmm6
    vmovsd  %xmm6, -304(%rbp)
    vmulsd  %xmm4, %xmm0, %xmm6
    vmovsd  %xmm6, -296(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6
    vmulsd  %xmm4, %xmm4, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6
    vmovsd  .Lc05(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, -288(%rbp)

    movq    $0, %rax
.Lvisc_comp:
    movq    %rax, %rcx
    shlq    $3, %rcx
    vmovsd  -224(%rbp,%rcx), %xmm0
    vmovsd  -288(%rbp,%rcx), %xmm1
    vmovsd  -320(%rbp,%rcx), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -224(%rbp,%rcx)
    incq    %rax
    cmpq    $5, %rax
    jne     .Lvisc_comp

.Lno_visc:
    movq    %r8, %rax
    imulq   $40, %rax, %rax
    addq    %rbx, %rax
    vmovsd  -224(%rbp), %xmm0
    vmovsd  -216(%rbp), %xmm1
    vmovsd  -208(%rbp), %xmm2
    vmovsd  -200(%rbp), %xmm3
    vmovsd  -192(%rbp), %xmm4
    vmovsd  %xmm0, 0(%rax)
    vmovsd  %xmm1, 8(%rax)
    vmovsd  %xmm2, 16(%rax)
    vmovsd  %xmm3, 24(%rax)
    vmovsd  %xmm4, 32(%rax)

.Lface_next:
    incq    %r8
    jmp     .Lface_loop
.Lface_done:

    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
.Lc0:      .double 0.0
.Lc01:     .double 0.1
.Lc03:     .double 0.3
.Lc06:     .double 0.6
.Lc1:      .double 1.0
.Lc2:      .double 2.0
.Lc3:      .double 3.0
.Lc4:      .double 4.0
.Lc5:      .double 5.0
.Lc6:      .double 6.0
.Lc7:      .double 7.0
.Lc11:     .double 11.0
.Lc10:     .double 0.10
.Lc50:     .double 0.50
.Lc75:     .double 0.75
.Lc85:     .double 0.85
.Lc13_12:  .double 1.0833333333333333
.Lc25:     .double 0.25
.Lc05:     .double 0.5
.Lneg1:    .double -1.0
.Leps36:   .double 1e-36
.Ltiny1:   .double 1e-99
.Labsmask: .quad 0x7FFFFFFFFFFFFFFF
