/* spark_faceflux.S */
.text
.globl spark_faceflux

# void spark_faceflux(long n, const double *q, const long *shock,
#                     long hybrid, double tiny, double smalldens,
#                     double smallpres, double cvisc, double *flux)

.p2align 4
spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp

    movsd   %xmm0, -16(%rbp)   # tiny
    movsd   %xmm1, -24(%rbp)   # smalldens
    movsd   %xmm2, -32(%rbp)   # smallpres
    movsd   %xmm3, -40(%rbp)   # cvisc

    movq    %rdi, %r9          # n
    movq    %rsi, %r10         # q
    movq    %rdx, %r11         # shock
    movq    %rcx, %r12         # hybrid
    movq    %r8, %r13          # flux

    # allocate (n+2)*15 doubles for flat/right/left
    leaq    1(%r9), %rax
    leaq    1(%rax), %rbx      # n+2
    imulq   $120, %rbx, %rcx   # (n+2)*15*8 bytes
    subq    %rcx, %rsp
    movq    %rsp, %r14         # flat base
    leaq    (%r14,%rbx,8), %r15 # right base
    leaq    (%r15,%rbx,56), %r8 # left base

    # ---- Step 1: flattening ----
    movq    $-1, %rsi
.Lflat_c_loop:
    movsd   .Lone(%rip), %xmm4
    movq    %rsi, %rax
    subq    $1, %rax
    movq    %rax, %rdi
    addq    $3, %rdi

.Lflat_j_loop_outer:
    movq    %rdi, %rbx
    movq    %rax, %rcx

    # d1 = |p[j+1] - p[j-1]|
    movq    %rcx, %rdx
    addq    $3, %rdx
    imulq   $56, %rdx, %rdx
    movsd   32(%r10,%rdx), %xmm5
    movq    %rcx, %rdx
    addq    $5, %rdx
    imulq   $56, %rdx, %rdx
    movsd   32(%r10,%rdx), %xmm6
    subsd   %xmm5, %xmm6
    andpd   .Labs_mask(%rip), %xmm6
    movsd   %xmm6, %xmm7

    # d2 = |p[j+2] - p[j-2]|
    movq    %rcx, %rdx
    addq    $6, %rdx
    imulq   $56, %rdx, %rdx
    movsd   32(%r10,%rdx), %xmm5
    movq    %rcx, %rdx
    addq    $2, %rdx
    imulq   $56, %rdx, %rdx
    movsd   32(%r10,%rdx), %xmm6
    subsd   %xmm5, %xmm6
    andpd   .Labs_mask(%rip), %xmm6
    movsd   .L1e_99(%rip), %xmm5
    maxsd   %xmm5, %xmm6
    divsd   %xmm6, %xmm7       # beta

    # z = d1/(gamma*p)
    movq    %rcx, %rdx
    addq    $4, %rdx
    imulq   $56, %rdx, %rdx
    movsd   40(%r10,%rdx), %xmm5
    mulsd   32(%r10,%rdx), %xmm5
    movsd   .L1e_99(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm7, %xmm6
    divsd   %xmm5, %xmm6       # z

    movsd   %xmm6, -48(%rbp)   # save z

    # g = max(0, min(1, (0.85-beta)/0.10))
    movsd   .L0_85(%rip), %xmm5
    subsd   %xmm7, %xmm5
    divsd   .L0_10(%rip), %xmm5
    minsd   .Lone(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5

    # check u[j+1] < u[j-1]
    movq    %rcx, %rdx
    imulq   $56, %rdx, %rdx
    movsd   8(%r10,%rdx), %xmm7   # u[j]
    movq    %rcx, %rdx
    addq    $1, %rdx
    imulq   $56, %rdx, %rdx
    movsd   8(%r10,%rdx), %xmm8   # u[j+1]
    movq    %rcx, %rdx
    subq    $1, %rdx
    imulq   $56, %rdx, %rdx
    movsd   8(%r10,%rdx), %xmm9   # u[j-1]

    comisd  %xmm9, %xmm8
    jae     .Lflat_else_branch
    # u[j+1] < u[j-1]
    movsd   -48(%rbp), %xmm6   # z
    movsd   .L0_75(%rip), %xmm7
    subsd   %xmm6, %xmm7
    divsd   .L0_50(%rip), %xmm7
    minsd   .Lone(%rip), %xmm7
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm7
    maxsd   %xmm7, %xmm5
    jmp     .Lflat_after_branch
.Lflat_else_branch:
    movsd   .Lone(%rip), %xmm5
.Lflat_after_branch:

    minsd   %xmm5, %xmm4
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lflat_j_loop_outer

    leaq    1(%rsi), %rax
    movsd   %xmm4, (%r14,%rax,8)
    incq    %rsi
    cmpq    %r9, %rsi
    jle     .Lflat_c_loop

    # ---- Step 2: face states (full WENO) ----
    movq    $-1, %rsi
.Lface_c_loop:
    movq    %rsi, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    leaq    (%r10,%rax), %rdi   # pointer to cell c-2

    # For each variable k = 0..6
    movq    $0, %rbx
.Lface_k_loop:
    # load s0..s4 from q at offsets 0,7,14,21,28 doubles per cell
    movupd  (%rdi,%rbx,8), %xmm0
    movupd  56(%rdi,%rbx,8), %xmm1
    movupd  112(%rdi,%rbx,8), %xmm2
    movupd  168(%rdi,%rbx,8), %xmm3
    movupd  224(%rdi,%rbx,8), %xmm4

    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lfour(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lthree(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -56(%rbp)    # b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -64(%rbp)    # b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lthree(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lfour(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -72(%rbp)    # b3

    # ck = 1 + |b1-b3|/(bk+1e-36) — actually compute per c1,c2,c3
    movsd   -56(%rbp), %xmm5
    subsd   -72(%rbp), %xmm5
    andpd   .Labs_mask(%rip), %xmm5   # |b1-b3|
    # c1
    movsd   -56(%rbp), %xmm6
    addsd   .L1e_36(%rip), %xmm6
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   .Lone(%rip), %xmm7
    movsd   %xmm7, -80(%rbp)   # c1
    # c2
    movsd   -64(%rbp), %xmm6
    addsd   .L1e_36(%rip), %xmm6
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   .Lone(%rip), %xmm7
    movsd   %xmm7, -88(%rbp)   # c2
    # c3
    movsd   -72(%rbp), %xmm6
    addsd   .L1e_36(%rip), %xmm6
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   .Lone(%rip), %xmm7
    movsd   %xmm7, -96(%rbp)   # c3

    # right weights: d=(0.1,0.6,0.3), a_k = d_k*c_k
    movsd   .L0_1(%rip), %xmm6
    mulsd   -80(%rbp), %xmm6    # a1
    movsd   .L0_6(%rip), %xmm7
    mulsd   -88(%rbp), %xmm7    # a2
    movsd   .L0_3(%rip), %xmm8
    mulsd   -96(%rbp), %xmm8    # a3
    movsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9
    addsd   %xmm8, %xmm9        # sum
    movsd   %xmm9, -104(%rbp)
    divsd   %xmm9, %xmm6        # w1
    divsd   %xmm9, %xmm7        # w2
    divsd   %xmm9, %xmm8        # w3

    # r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
    # term1
    movsd   %xmm0, %xmm10
    addsd   %xmm0, %xmm10
    movsd   %xmm1, %xmm11
    mulsd   .Lseven(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm2, %xmm11
    mulsd   .Leleven(%rip), %xmm11
    addsd   %xmm11, %xmm10
    divsd   .Lsix(%rip), %xmm10
    mulsd   %xmm6, %xmm10
    # term2
    movsd   %xmm1, %xmm11
    xorps   .Lsign_mask(%rip), %xmm11   # negate
    movsd   %xmm2, %xmm12
    mulsd   .Lfive(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm11
    addsd   %xmm3, %xmm11
    divsd   .Lsix(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm10
    # term3
    movsd   %xmm2, %xmm11
    addsd   %xmm2, %xmm11
    movsd   %xmm3, %xmm12
    mulsd   .Lfive(%rip), %xmm12
    addsd   %xmm12, %xmm11
    subsd   %xmm4, %xmm11
    divsd   .Lsix(%rip), %xmm11
    mulsd   %xmm8, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, -112(%rbp)   # r_unflat

    # left weights: d=(0.3,0.6,0.1)
    movsd   .L0_3(%rip), %xmm6
    mulsd   -80(%rbp), %xmm6
    movsd   .L0_6(%rip), %xmm7
    mulsd   -88(%rbp), %xmm7
    movsd   .L0_1(%rip), %xmm8
    mulsd   -96(%rbp), %xmm8
    movsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9
    addsd   %xmm8, %xmm9
    movsd   %xmm9, -104(%rbp)
    divsd   %xmm9, %xmm6
    divsd   %xmm9, %xmm7
    divsd   %xmm9, %xmm8

    # l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
    movsd   %xmm0, %xmm10
    xorps   .Lsign_mask(%rip), %xmm10
    movsd   %xmm1, %xmm11
    mulsd   .Lfive(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm2, %xmm11
    addsd   %xmm11, %xmm10
    addsd   %xmm2, %xmm10
    divsd   .Lsix(%rip), %xmm10
    mulsd   %xmm6, %xmm10
    movsd   %xmm1, %xmm11
    addsd   %xmm1, %xmm11
    movsd   %xmm2, %xmm12
    mulsd   .Lfive(%rip), %xmm12
    addsd   %xmm12, %xmm11
    subsd   %xmm3, %xmm11
    divsd   .Lsix(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm2, %xmm11
    mulsd   .Leleven(%rip), %xmm11
    movsd   %xmm3, %xmm12
    mulsd   .Lseven(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm11
    addsd   %xmm4, %xmm11
    divsd   .Lsix(%rip), %xmm11
    mulsd   %xmm8, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, -120(%rbp)   # l_unflat

    # apply flattening
    movq    %rsi, %rax
    addq    $1, %rax
    movsd   (%r14,%rax,8), %xmm5    # flat[c]
    movsd   -112(%rbp), %xmm6       # r_unflat
    movsd   %xmm5, %xmm7
    mulsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -112(%rbp)       # r

    movsd   -120(%rbp), %xmm6       # l_unflat
    movsd   %xmm5, %xmm7
    mulsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -120(%rbp)       # l

    # monotonicity: if (r-s2)*(s2-l) <= 0 -> r=s2, l=s2
    movsd   -112(%rbp), %xmm5
    subsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm6
    subsd   -120(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    ja      .Lmono_ok
    movsd   %xmm2, -112(%rbp)
    movsd   %xmm2, -120(%rbp)
.Lmono_ok:

    # store: right[c-1][k] and left[c][k]
    movq    %rsi, %rax
    leaq    1(%rax), %rax   # c+1 for storage offset
    imulq   $56, %rax, %rax
    leaq    -56(%r15), %rcx
    movsd   -112(%rbp), %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    leaq    -56(%r8), %rcx
    movsd   -120(%rbp), %xmm0
    movsd   %xmm0, (%rcx,%rax,8)

    incq    %rbx
    cmpq    $7, %rbx
    jl      .Lface_k_loop

    # enforce rho>=smalldens, p>=smallpres for both states
    movq    %rsi, %rax
    leaq    1(%rax), %rax
    imulq   $56, %rax, %rax
    leaq    -56(%r15), %rcx
    movsd   (%rcx,%rax,1), %xmm0
    movsd   -24(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%rax,1)
    movsd   32(%rcx,%rax,1), %xmm0
    movsd   -32(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rcx,%rax,1)

    leaq    -56(%r8), %rcx
    movsd   (%rcx,%rax,1), %xmm0
    movsd   -24(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%rax,1)
    movsd   32(%rcx,%rax,1), %xmm0
    movsd   -32(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rcx,%rax,1)

    incq    %rsi
    cmpq    %r9, %rsi
    jle     .Lface_c_loop

    # ---- Step 3: Riemann flux ----
    movq    $0, %rsi
.Lflux_face_loop:
    # L = right[f-1], R = left[f]
    leaq    -56(%r15,%rsi,8), %rdi   # right[f-1] (since storage offset = f)
    leaq    -56(%r8,%rsi,8), %rdx    # left[f]

    # check tiny
    movsd   (%rdi), %xmm0
    movsd   (%rdx), %xmm1
    movsd   -16(%rbp), %xmm2
    cmpltsd %xmm2, %xmm0
    cmpltsd %xmm2, %xmm1
    orpd    %xmm1, %xmm0
    movsd   32(%rdi), %xmm1
    cmpltsd %xmm2, %xmm1
    orpd    %xmm1, %xmm0
    movsd   32(%rdx), %xmm1
    cmpltsd %xmm2, %xmm1
    orpd    %xmm1, %xmm0
    movq    %xmm0, %rax
    testq   %rax, %rax
    jne     .Lzero_flux

    # compute SL, SR
    movsd   (%rdi), %xmm0       # rho_L
    movsd   32(%rdi), %xmm1     # p_L
    movsd   40(%rdi), %xmm2     # gamma_L
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm2        # c_L
    movsd   8(%rdi), %xmm3      # u_L
    subsd   %xmm2, %xmm3        # u_L - c_L

    movsd   (%rdx), %xmm0       # rho_R
    movsd   32(%rdx), %xmm1     # p_R
    movsd   40(%rdx), %xmm2     # gamma_R
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm2        # c_R
    movsd   8(%rdx), %xmm4      # u_R
    subsd   %xmm2, %xmm4        # u_R - c_R
    minsd   %xmm4, %xmm3        # SL
    movsd   %xmm3, -136(%rbp)

    movsd   8(%rdi), %xmm3      # u_L
    movsd   8(%rdx), %xmm4      # u_R
    movsd   40(%rdi), %xmm2
    mulsd   32(%rdi), %xmm2
    divsd   (%rdi), %xmm2
    sqrtsd  %xmm2, %xmm2        # c_L
    addsd   %xmm2, %xmm3        # u_L+c_L
    movsd   40(%rdx), %xmm2
    mulsd   32(%rdx), %xmm2
    divsd   (%rdx), %xmm2
    sqrtsd  %xmm2, %xmm2        # c_R
    addsd   %xmm2, %xmm4        # u_R+c_R
    maxsd   %xmm4, %xmm3        # SR
    movsd   %xmm3, -144(%rbp)

    # compute E and F for L and R
    movsd   (%rdi), %xmm0       # rho_L
    movsd   8(%rdi), %xmm1      # u_L
    mulsd   %xmm1, %xmm1
    movsd   16(%rdi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rdi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%rdi), %xmm1    # E_L
    movsd   %xmm1, -152(%rbp)

    movsd   (%rdx), %xmm0       # rho_R
    movsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%rdx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rdx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%rdx), %xmm1    # E_R
    movsd   %xmm1, -160(%rbp)

    # U_L = (rho, rho*u, rho*v, rho*w, E)
    movsd   (%rdi), %xmm0
    movsd   (%rdi), %xmm1
    mulsd   8(%rdi), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   16(%rdi), %xmm2
    movsd   (%rdi), %xmm3
    mulsd   24(%rdi), %xmm3
    movsd   -152(%rbp), %xmm4

    # F_L = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd   %xmm1, %xmm5
    movsd   %xmm5, %xmm7
    mulsd   8(%rdi), %xmm7
    addsd   32(%rdi), %xmm7    # rho*u*u+p
    movsd   %xmm5, %xmm8
    mulsd   16(%rdi), %xmm8    # rho*u*v
    movsd   %xmm5, %xmm9
    mulsd   24(%rdi), %xmm9    # rho*u*w
    movsd   -152(%rbp), %xmm10
    addsd   32(%rdi), %xmm10
    mulsd   8(%rdi), %xmm10   # (E+p)*u

    # store U_L and F_L
    movsd   %xmm0, -168(%rbp)
    movsd   %xmm1, -176(%rbp)
    movsd   %xmm2, -184(%rbp)
    movsd   %xmm3, -192(%rbp)
    movsd   %xmm4, -200(%rbp)
    movsd   %xmm5, -208(%rbp)   # F_L[0]
    movsd   %xmm7, -216(%rbp)
    movsd   %xmm8, -224(%rbp)
    movsd   %xmm9, -232(%rbp)
    movsd   %xmm10, -240(%rbp)

    # same for R
    movsd   (%rdx), %xmm0
    movsd   (%rdx), %xmm1
    mulsd   8(%rdx), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   16(%rdx), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   24(%rdx), %xmm3
    movsd   -160(%rbp), %xmm4

    movsd   %xmm1, %xmm5
    movsd   %xmm5, %xmm7
    mulsd   8(%rdx), %xmm7
    addsd   32(%rdx), %xmm7
    movsd   %xmm5, %xmm8
    mulsd   16(%rdx), %xmm8
    movsd   %xmm5, %xmm9
    mulsd   24(%rdx), %xmm9
    movsd   -160(%rbp), %xmm10
    addsd   32(%rdx), %xmm10
    mulsd   8(%rdx), %xmm10

    movsd   %xmm0, -248(%rbp)
    movsd   %xmm1, -256(%rbp)
    movsd   %xmm2, -264(%rbp)
    movsd   %xmm3, -272(%rbp)
    movsd   %xmm4, -280(%rbp)
    movsd   %xmm5, -288(%rbp)   # F_R[0]
    movsd   %xmm7, -296(%rbp)
    movsd   %xmm8, -304(%rbp)
    movsd   %xmm9, -312(%rbp)
    movsd   %xmm10, -320(%rbp)

    # check hybrid
    cmpq    $0, %r12
    je      .Lnot_hybrid
    movq    %rsi, %rax
    movq    (%r11,%rax,8), %rcx   # shock[f-1]
    movq    8(%r11,%rax,8), %rdx  # shock[f]
    orq     %rdx, %rcx
    jz      .Lnot_hybrid

    # hybrid: F = FL if SL>0, FR if SR<0, else (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    movsd   -136(%rbp), %xmm0   # SL
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lhybrid_check_SR
    # SL > 0 -> use FL
    movsd   -208(%rbp), %xmm0
    movsd   %xmm0, -328(%rbp)
    movsd   -216(%rbp), %xmm0
    movsd   %xmm0, -336(%rbp)
    movsd   -224(%rbp), %xmm0
    movsd   %xmm0, -344(%rbp)
    movsd   -232(%rbp), %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   -240(%rbp), %xmm0
    movsd   %xmm0, -360(%rbp)
    jmp     .Lstore_flux
.Lhybrid_check_SR:
    movsd   -144(%rbp), %xmm0   # SR
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lhybrid_middle
    # SR < 0 -> use FR
    movsd   -288(%rbp), %xmm0
    movsd   %xmm0, -328(%rbp)
    movsd   -296(%rbp), %xmm0
    movsd   %xmm0, -336(%rbp)
    movsd   -304(%rbp), %xmm0
    movsd   %xmm0, -344(%rbp)
    movsd   -312(%rbp), %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   -320(%rbp), %xmm0
    movsd   %xmm0, -360(%rbp)
    jmp     .Lstore_flux
.Lhybrid_middle:
    # compute HLL flux component-wise
    movsd   -144(%rbp), %xmm0   # SR
    movsd   -136(%rbp), %xmm1   # SL
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2        # SR-SL

    # component 0
    movsd   -144(%rbp), %xmm3
    mulsd   -208(%rbp), %xmm3   # SR*FL0
    movsd   -136(%rbp), %xmm4
    mulsd   -288(%rbp), %xmm4   # SL*FR0
    subsd   %xmm4, %xmm3
    movsd   -144(%rbp), %xmm4
    mulsd   -136(%rbp), %xmm4   # SR*SL
    movsd   -248(%rbp), %xmm5
    subsd   -168(%rbp), %xmm5   # UR0-UL0
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, -328(%rbp)

    # component 1
    movsd   -144(%rbp), %xmm3
    mulsd   -216(%rbp), %xmm3
    movsd   -136(%rbp), %xmm4
    mulsd   -296(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   -144(%rbp), %xmm4
    mulsd   -136(%rbp), %xmm4
    movsd   -256(%rbp), %xmm5
    subsd   -176(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, -336(%rbp)

    # component 2
    movsd   -144(%rbp), %xmm3
    mulsd   -224(%rbp), %xmm3
    movsd   -136(%rbp), %xmm4
    mulsd   -304(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   -144(%rbp), %xmm4
    mulsd   -136(%rbp), %xmm4
    movsd   -264(%rbp), %xmm5
    subsd   -184(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, -344(%rbp)

    # component 3
    movsd   -144(%rbp), %xmm3
    mulsd   -232(%rbp), %xmm3
    movsd   -136(%rbp), %xmm4
    mulsd   -312(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   -144(%rbp), %xmm4
    mulsd   -136(%rbp), %xmm4
    movsd   -272(%rbp), %xmm5
    subsd   -192(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, -352(%rbp)

    # component 4
    movsd   -144(%rbp), %xmm3
    mulsd   -240(%rbp), %xmm3
    movsd   -136(%rbp), %xmm4
    mulsd   -320(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   -144(%rbp), %xmm4
    mulsd   -136(%rbp), %xmm4
    movsd   -280(%rbp), %xmm5
    subsd   -200(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, -360(%rbp)
    jmp     .Lstore_flux

.Lnot_hybrid:
    # non-hybrid
    movsd   -136(%rbp), %xmm0   # SL
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lnonhybrid_solver
    # SL >= 0 -> use FL
    movsd   -208(%rbp), %xmm0
    movsd   %xmm0, -328(%rbp)
    movsd   -216(%rbp), %xmm0
    movsd   %xmm0, -336(%rbp)
    movsd   -224(%rbp), %xmm0
    movsd   %xmm0, -344(%rbp)
    movsd   -232(%rbp), %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   -240(%rbp), %xmm0
    movsd   %xmm0, -360(%rbp)
    jmp     .Lstore_flux
.Lnonhybrid_solver:
    # HLLC solver
    movsd   (%rdx), %xmm0       # rho_R
    movsd   8(%rdx), %xmm1      # u_R
    movsd   -144(%rbp), %xmm2   # SR
    subsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2        # rho_R*(SR-u_R)
    movsd   (%rdi), %xmm3       # rho_L
    movsd   8(%rdi), %xmm4      # u_L
    movsd   -136(%rbp), %xmm5   # SL
    subsd   %xmm4, %xmm5
    mulsd   %xmm3, %xmm5        # rho_L*(SL-u_L)
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6        # denominator
    movsd   32(%rdi), %xmm7     # p_L
    movsd   32(%rdx), %xmm8     # p_R
    movsd   %xmm0, %xmm9
    mulsd   %xmm1, %xmm9        # rho_R*u_R
    mulsd   -144(%rbp), %xmm9   # rho_R*u_R*SR
    movsd   %xmm1, %xmm10
    mulsd   -144(%rbp), %xmm10
    mulsd   %xmm0, %xmm10       # rho_R*u_R^2? wait, we need rho_R*u_R*(SR-u_R)
    # recompute properly: numerator = rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R
    movsd   %xmm0, %xmm9
    mulsd   8(%rdx), %xmm9      # rho_R*u_R
    movsd   -144(%rbp), %xmm10
    subsd   8(%rdx), %xmm10     # SR-u_R
    mulsd   %xmm10, %xmm9       # rho_R*u_R*(SR-u_R)
    movsd   %xmm3, %xmm10
    mulsd   8(%rdi), %xmm10     # rho_L*u_L
    movsd   -136(%rbp), %xmm11
    subsd   8(%rdi), %xmm11     # SL-u_L
    mulsd   %xmm11, %xmm10      # rho_L*u_L*(SL-u_L)
    subsd   %xmm10, %xmm9
    addsd   32(%rdi), %xmm9
    subsd   32(%rdx), %xmm9
    divsd   %xmm6, %xmm9        # qs
    movsd   %xmm9, -368(%rbp)

    # ps = rho_L*(SL-u_L)*(qs-u_L)+p_L
    movsd   %xmm3, %xmm10
    movsd   -136(%rbp), %xmm11
    subsd   8(%rdi), %xmm11
    mulsd   %xmm11, %xmm10
    movsd   %xmm9, %xmm11
    subsd   8(%rdi), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   32(%rdi), %xmm10
    movsd   %xmm10, -376(%rbp)

    # determine K and S
    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm9
    jb      .Lcheck_SR
    # qs >= 0 -> K=L, S=SL
    movq    %rdi, %rax          # L state pointer
    movsd   -136(%rbp), %xmm10  # S = SL
    jmp     .Lcompute_Us
.Lcheck_SR:
    movsd   -144(%rbp), %xmm11
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm11
    jl      .Luse_FR
    # SR >= 0 -> K=R, S=SR
    movq    %rdx, %rax
    movsd   -144(%rbp), %xmm10  # S = SR
    jmp     .Lcompute_Us
.Luse_FR:
    movsd   -288(%rbp), %xmm0
    movsd   %xmm0, -328(%rbp)
    movsd   -296(%rbp), %xmm0
    movsd   %xmm0, -336(%rbp)
    movsd   -304(%rbp), %xmm0
    movsd   %xmm0, -344(%rbp)
    movsd   -312(%rbp), %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   -320(%rbp), %xmm0
    movsd   %xmm0, -360(%rbp)
    jmp     .Lstore_flux
.Lcompute_Us:
    # Us[0] = rho_K*(S-u_K)/d, where d = S - qs
    movsd   (%rax), %xmm0       # rho_K
    movsd   8(%rax), %xmm1      # u_K
    movsd   %xmm10, %xmm2       # S
    subsd   %xmm1, %xmm2        # S-u_K
    mulsd   %xmm0, %xmm2        # rho_K*(S-u_K)
    movsd   %xmm10, %xmm3
    subsd   -368(%rbp), %xmm3   # d = S - qs
    movsd   %xmm2, %xmm4
    divsd   %xmm3, %xmm4        # Us[0]
    movsd   %xmm4, -384(%rbp)

    # Us[1] = rho_K*(S-u_K)/d * qs
    movsd   %xmm4, %xmm5
    mulsd   -368(%rbp), %xmm5
    movsd   %xmm5, -392(%rbp)

    # Us[2] = rho_K*v_K*(S-u_K)/d
    movsd   16(%rax), %xmm6     # v_K
    mulsd   %xmm2, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, -400(%rbp)

    # Us[3] = rho_K*w_K*(S-u_K)/d
    movsd   24(%rax), %xmm7
    mulsd   %xmm2, %xmm7
    divsd   %xmm3, %xmm7
    movsd   %xmm7, -408(%rbp)

    # Us[4] = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d
    # E_K already in -152 or -160 depending on K
    cmpq    %rdi, %rax
    jne     .Luse_E_R
    movsd   -152(%rbp), %xmm8   # E_L
    movsd   32(%rdi), %xmm9     # p_L
    movsd   8(%rdi), %xmm10     # u_L
    jmp     .Lcalc_E
.Luse_E_R:
    movsd   -160(%rbp), %xmm8
    movsd   32(%rdx), %xmm9
    movsd   8(%rdx), %xmm10
.Lcalc_E:
    movsd   %xmm8, %xmm11
    mulsd   %xmm2, %xmm11       # E_K*(S-u_K)
    movsd   -376(%rbp), %xmm12  # ps
    mulsd   -368(%rbp), %xmm12  # ps*qs
    movsd   %xmm9, %xmm13
    mulsd   %xmm10, %xmm13      # p_K*u_K
    subsd   %xmm13, %xmm12
    addsd   %xmm12, %xmm11
    divsd   %xmm3, %xmm11
    movsd   %xmm11, -416(%rbp)

    # F_K + S*(Us - U_K) for each component
    # F_K components already stored for L or R
    cmpq    %rdi, %rax
    jne     .Luse_F_R2
    # L
    movsd   -208(%rbp), %xmm0   # F_L[0]
    movsd   -384(%rbp), %xmm1
    subsd   -168(%rbp), %xmm1   # Us0 - UL0
    mulsd   %xmm10, %xmm1       # S * diff
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -328(%rbp)
    movsd   -216(%rbp), %xmm0
    movsd   -392(%rbp), %xmm1
    subsd   -176(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -336(%rbp)
    movsd   -224(%rbp), %xmm0
    movsd   -400(%rbp), %xmm1
    subsd   -184(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -344(%rbp)
    movsd   -232(%rbp), %xmm0
    movsd   -408(%rbp), %xmm1
    subsd   -192(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   -240(%rbp), %xmm0
    movsd   -416(%rbp), %xmm1
    subsd   -200(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -360(%rbp)
    jmp     .Lstore_flux
.Luse_F_R2:
    movsd   -288(%rbp), %xmm0
    movsd   -384(%rbp), %xmm1
    subsd   -248(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -328(%rbp)
    movsd   -296(%rbp), %xmm0
    movsd   -392(%rbp), %xmm1
    subsd   -256(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -336(%rbp)
    movsd   -304(%rbp), %xmm0
    movsd   -400(%rbp), %xmm1
    subsd   -264(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -344(%rbp)
    movsd   -312(%rbp), %xmm0
    movsd   -408(%rbp), %xmm1
    subsd   -272(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   -320(%rbp), %xmm0
    movsd   -416(%rbp), %xmm1
    subsd   -280(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -360(%rbp)
    jmp     .Lstore_flux

.Lstore_flux:
    # store F to flux[5*f+v]
    movq    %rsi, %rax
    imulq   $5, %rax, %rax
    leaq    (%r13,%rax,8), %rcx
    movsd   -328(%rbp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   -336(%rbp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   -344(%rbp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   -352(%rbp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   -360(%rbp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lviscosity_done

.Lzero_flux:
    movq    %rsi, %rax
    imulq   $5, %rax, %rax
    leaq    (%r13,%rax,8), %rcx
    movsd   .Lzero(%rip), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   %xmm0, 8(%rcx)
    movsd   %xmm0, 16(%rcx)
    movsd   %xmm0, 24(%rcx)
    movsd   %xmm0, 32(%rcx)

.Lviscosity_done:
    # Step 4: artificial viscosity
    # A = cell f-1, B = cell f
    movq    %rsi, %rax
    subq    $1, %rax
    addq    $4, %rax
    imulq   $56, %rax, %rax
    leaq    (%r10,%rax), %rdi   # q_A

    movq    %rsi, %rax
    addq    $4, %rax
    imulq   $56, %rax, %rax
    leaq    (%r10,%rax), %rdx   # q_B

    # nu = cvisc * max(-(u_B - u_A), 0)
    movsd   8(%rdx), %xmm0
    subsd   8(%rdi), %xmm0
    xorpd   .Lsign_mask(%rip), %xmm0   # negate
    movsd   .Lzero(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   -40(%rbp), %xmm0    # cvisc
    movsd   %xmm0, -424(%rbp)

    # compute C_A
    movsd   (%rdi), %xmm0       # rho_A
    movsd   (%rdi), %xmm1
    mulsd   8(%rdi), %xmm1      # rho*u
    movsd   (%rdi), %xmm2
    mulsd   16(%rdi), %xmm2     # rho*v
    movsd   (%rdi), %xmm3
    mulsd   24(%rdi), %xmm3     # rho*w
    movsd   (%rdi), %xmm4
    movsd   8(%rdi), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   16(%rdi), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   24(%rdi), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lhalf(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   48(%rdi), %xmm5    # C_A[4]

    # compute C_B
    movsd   (%rdx), %xmm6       # rho_B
    movsd   (%rdx), %xmm7
    mulsd   8(%rdx), %xmm7
    movsd   (%rdx), %xmm8
    mulsd   16(%rdx), %xmm8
    movsd   (%rdx), %xmm9
    mulsd   24(%rdx), %xmm9
    movsd   (%rdx), %xmm10
    movsd   8(%rdx), %xmm11
    mulsd   %xmm11, %xmm11
    movsd   16(%rdx), %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    movsd   24(%rdx), %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    mulsd   .Lhalf(%rip), %xmm11
    mulsd   %xmm6, %xmm11
    addsd   48(%rdx), %xmm11   # C_B[4]

    movsd   -424(%rbp), %xmm12
    # add nu*(C_A - C_B) to flux
    movq    %rsi, %rax
    imulq   $5, %rax, %rax
    leaq    (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm13
    movsd   %xmm0, %xmm14
    subsd   %xmm6, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, (%rcx)

    movsd   8(%rcx), %xmm13
    movsd   %xmm1, %xmm14
    subsd   %xmm7, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, 8(%rcx)

    movsd   16(%rcx), %xmm13
    movsd   %xmm2, %xmm14
    subsd   %xmm8, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, 16(%rcx)

    movsd   24(%rcx), %xmm13
    movsd   %xmm3, %xmm14
    subsd   %xmm9, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, 24(%rcx)

    movsd   32(%rcx), %xmm13
    movsd   %xmm5, %xmm14
    subsd   %xmm11, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, 32(%rcx)

    incq    %rsi
    cmpq    %r9, %rsi
    jle     .Lflux_face_loop

    # epilogue
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lone:      .double 1.0
.Lzero:     .double 0.0
.Lhalf:     .double 0.5
.Lquarter:  .double 0.25
.L0_85:     .double 0.85
.L0_75:     .double 0.75
.L0_10:     .double 0.10
.L0_25:     .double 0.25
.L0_50:     .double 0.50
.L0_1:      .double 0.1
.L0_3:      .double 0.3
.L0_6:      .double 0.6
.L13_12:    .double 1.0833333333333333
.L1e_99:    .double 1e-99
.L1e_36:    .double 1e-36
.Labs_mask: .octa 0x7fffffffffffffff
.Lsign_mask: .octa 0x8000000000000000
.Ltwo:      .double 2.0
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.Lfive:     .double 5.0
.Lsix:      .double 6.0
.Lseven:    .double 7.0
.Leleven:   .double 11.0
