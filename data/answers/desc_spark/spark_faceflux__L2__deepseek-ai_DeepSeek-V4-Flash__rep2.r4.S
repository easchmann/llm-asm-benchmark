    .text
    .globl spark_faceflux

# void spark_faceflux(long n, const double *q, const long *shock,
#                     long hybrid, double tiny, double smalldens,
#                     double smallpres, double cvisc, double *flux)

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $4096, %rsp

    movq    %rdi, -8(%rbp)          # n
    movq    %rsi, -16(%rbp)         # q
    movq    %rdx, -24(%rbp)         # shock
    movq    %rcx, -32(%rbp)         # hybrid
    movq    %r8, -40(%rbp)          # flux
    movsd   %xmm0, -48(%rbp)        # tiny
    movsd   %xmm1, -56(%rbp)        # smalldens
    movsd   %xmm2, -64(%rbp)        # smallpres
    movsd   %xmm3, -72(%rbp)        # cvisc

    # Load constants
    movsd   .LC0(%rip), %xmm13      # 0.0
    movsd   .LC1(%rip), %xmm14      # 1.0
    movsd   .LC_eta(%rip), %xmm12   # 1e-99
    movsd   .LC085(%rip), %xmm11    # 0.85
    movsd   .LC075(%rip), %xmm10    # 0.75
    movsd   .LC050(%rip), %xmm9     # 0.50
    movsd   .LC025(%rip), %xmm8     # 0.25
    movsd   .LC010(%rip), %xmm7     # 0.10
    movsd   .LC030(%rip), %xmm6     # 0.30
    movsd   .LC060(%rip), %xmm5     # 0.60
    movsd   .LC_abs(%rip), %xmm4    # abs mask

    # ==================================================================
    # Compute flattening coefficients f_C for C = -1..n
    # Store at %rsp + 0..(n+1)*8
    # ==================================================================

    # First compute ftilde_j for j = -1..n, store at %rsp + 2048 + (j+1)*8
    movq    -8(%rbp), %r9           # n
    leaq    2048(%rsp), %rbx        # ftilde array base
    movq    $-1, %r10               # j

ftilde_loop:
    cmpq    %r9, %r10
    jg      ftilde_done

    # pointer to cell j: q + 7*(j+4)*8
    movq    %r10, %rax
    addq    $4, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -16(%rbp), %r11         # q
    leaq    (%r11,%rax), %rdx       # base for cell j

    # Delta = |p_{j+1} - p_{j-1}|, p offset = 32 bytes, cell stride = 56
    movsd   32(%rdx), %xmm0         # p_j
    movsd   88(%rdx), %xmm1         # p_{j+1}
    movsd   -24(%rdx), %xmm2        # p_{j-1}
    subsd   %xmm2, %xmm1
    andpd   %xmm4, %xmm1            # |p_{j+1}-p_{j-1}|
    movsd   %xmm1, -80(%rbp)        # Delta

    # b_j = Delta / max(eta, |p_{j+2} - p_{j-2}|)
    movsd   -88(%rdx), %xmm0        # p_{j-2}
    movsd   144(%rdx), %xmm1        # p_{j+2} (56*2+32=144)
    subsd   %xmm0, %xmm1
    andpd   %xmm4, %xmm1
    maxsd   %xmm12, %xmm1
    movsd   -80(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -88(%rbp)        # b_j

    # Z_j = Delta / (gamma_j * p_j)
    movsd   -80(%rbp), %xmm0
    movsd   32(%rdx), %xmm1         # p_j
    movsd   40(%rdx), %xmm2         # gamma
    mulsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -96(%rbp)        # Z_j

    # a_j = max(0, min(1, (0.85 - b_j)/0.10))
    movsd   %xmm11, %xmm0           # 0.85
    subsd   -88(%rbp), %xmm0
    divsd   %xmm7, %xmm0            # / 0.10
    minsd   %xmm14, %xmm0           # min with 1.0
    maxsd   %xmm13, %xmm0           # max with 0.0
    movsd   %xmm0, -104(%rbp)       # a_j

    # f~_j
    movsd   64(%rdx), %xmm0         # u_{j+1} (56+8=64)
    movsd   -48(%rdx), %xmm1        # u_{j-1} (8-56=-48)
    ucomisd %xmm1, %xmm0
    jae     ftilde_one

    # (0.75 - Z_j) / 0.50
    movsd   %xmm10, %xmm0
    subsd   -96(%rbp), %xmm0
    divsd   %xmm9, %xmm0
    minsd   %xmm14, %xmm0
    maxsd   %xmm13, %xmm0
    jmp     ftilde_store
ftilde_one:
    movsd   %xmm14, %xmm0
ftilde_store:
    # max(a_j, ftilde_val)
    movsd   -104(%rbp), %xmm1
    maxsd   %xmm1, %xmm0

    # store ftilde[j+1]
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $8, %rax
    movsd   %xmm0, (%rbx,%rax)

    incq    %r10
    jmp     ftilde_loop
ftilde_done:

    # Compute f_C = min(f~_{C-1}, f~_C, f~_{C+1}) for C = -1..n
    leaq    2048(%rsp), %rbx        # ftilde base
    movq    %rsp, %rcx              # fcoef base
    movq    $-1, %r10               # C

fcoef_loop:
    cmpq    %r9, %r10
    jg      fcoef_done

    # ftilde_{C-1}
    movq    %r10, %rax
    imulq   $8, %rax
    movsd   (%rbx,%rax), %xmm0      # ftilde[C-1] (index = j+1, so C-1+1=C)

    # ftilde_C
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $8, %rax
    movsd   (%rbx,%rax), %xmm1
    minsd   %xmm1, %xmm0

    # ftilde_{C+1}
    movq    %r10, %rax
    addq    $2, %rax
    imulq   $8, %rax
    movsd   (%rbx,%rax), %xmm1
    minsd   %xmm1, %xmm0

    # store fcoef[C+1]
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $8, %rax
    movsd   %xmm0, (%rcx,%rax)

    incq    %r10
    jmp     fcoef_loop
fcoef_done:

    # ==================================================================
    # Main face loop: f = 0..n
    # ==================================================================
    movq    $0, %r10                # f

face_loop:
    cmpq    %r9, %r10
    jg      face_done

    # Cell indices: A = f-1, B = f
    movq    %r10, %rax
    decq    %rax                    # A
    movq    %rax, -112(%rbp)
    movq    %r10, -120(%rbp)        # B

    # ==================================================================
    # Reconstruction phase for cell A: compute Q+_A and Q-_A
    # ==================================================================
    movq    -112(%rbp), %r11        # C = A

    # Load flattening coefficient for A
    movq    %r11, %r12
    addq    $1, %r12                # A+1
    imulq   $8, %r12
    movsd   (%rsp,%r12), %xmm15     # f_A

    # We'll compute Q+_A and Q-_A for all 7 variables and store in arrays
    leaq    256(%rsp), %rdi         # qplus_A array (7 doubles)
    movq    $0, %r13                # variable index

recon_A_loop:
    cmpq    $7, %r13
    jge     recon_A_done

    # Get q values from cells A-2..A+2 for variable r13
    movq    %r11, %rax              # A
    subq    $2, %rax                # A-2
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -16(%rbp), %rcx         # q
    leaq    (%rcx,%rax), %rdx       # base for cell A-2
    movq    %r13, %r15              # variable index
    imulq   $8, %r15
    movsd   (%rdx,%r15), %xmm0      # q_{-2}
    movsd   56(%rdx,%r15), %xmm1    # q_{-1}
    movsd   112(%rdx,%r15), %xmm2   # q_0
    movsd   168(%rdx,%r15), %xmm3   # q_1
    movsd   224(%rdx,%r15), %xmm4   # q_2

    # Store these for later use
    movsd   %xmm0, -136(%rbp)
    movsd   %xmm1, -144(%rbp)
    movsd   %xmm2, -152(%rbp)
    movsd   %xmm3, -160(%rbp)
    movsd   %xmm4, -168(%rbp)

    # Compute P1, P2, P3
    # P1 = (1/3)q_{-2} - (7/6)q_{-1} + (11/6)q_0
    movsd   .LC333(%rip), %xmm0
    mulsd   -136(%rbp), %xmm0
    movsd   .LC1166(%rip), %xmm1
    mulsd   -144(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC1833(%rip), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -176(%rbp)       # P1

    # P2 = -(1/6)q_{-1} + (5/6)q_0 + (1/3)q_1
    movsd   .LC166(%rip), %xmm0
    mulsd   -144(%rbp), %xmm0
    movsd   .LC833(%rip), %xmm1
    mulsd   -152(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC333(%rip), %xmm1
    mulsd   -160(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -184(%rbp)       # P2

    # P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2
    movsd   .LC333(%rip), %xmm0
    mulsd   -152(%rbp), %xmm0
    movsd   .LC833(%rip), %xmm1
    mulsd   -160(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC166(%rip), %xmm1
    mulsd   -168(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -192(%rbp)       # P3

    # Compute M1, M2, M3
    # M1 = -(1/6)q_{-2} + (5/6)q_{-1} + (1/3)q_0
    movsd   .LC166(%rip), %xmm0
    mulsd   -136(%rbp), %xmm0
    movsd   .LC833(%rip), %xmm1
    mulsd   -144(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC333(%rip), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -200(%rbp)       # M1

    # M2 = (1/3)q_{-1} + (5/6)q_0 - (1/6)q_1
    movsd   .LC333(%rip), %xmm0
    mulsd   -144(%rbp), %xmm0
    movsd   .LC833(%rip), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC166(%rip), %xmm1
    mulsd   -160(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -208(%rbp)       # M2

    # M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2
    movsd   .LC1833(%rip), %xmm0
    mulsd   -152(%rbp), %xmm0
    movsd   .LC1166(%rip), %xmm1
    mulsd   -160(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC333(%rip), %xmm1
    mulsd   -168(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)       # M3

    # Compute beta1, beta2, beta3
    # beta1 = 13/12(q_{-2}-2q_{-1}+q_0)^2 + 1/4(q_{-2}-4q_{-1}+3q_0)^2
    movsd   -136(%rbp), %xmm0
    movsd   -144(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -152(%rbp), %xmm0       # q_{-2}-2q_{-1}+q_0
    mulsd   %xmm0, %xmm0
    movsd   .LC10833(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   -136(%rbp), %xmm1
    movsd   -144(%rbp), %xmm2
    mulsd   .LC4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -152(%rbp), %xmm2
    mulsd   .LC3(%rip), %xmm2
    addsd   %xmm2, %xmm1           # q_{-2}-4q_{-1}+3q_0
    mulsd   %xmm1, %xmm1
    movsd   .LC025(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -224(%rbp)       # beta1

    # beta2 = 13/12(q_{-1}-2q_0+q_1)^2 + 1/4(q_{-1}-q_1)^2
    movsd   -144(%rbp), %xmm0
    movsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -160(%rbp), %xmm0       # q_{-1}-2q_0+q_1
    mulsd   %xmm0, %xmm0
    movsd   .LC10833(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   -144(%rbp), %xmm1
    subsd   -160(%rbp), %xmm1       # q_{-1}-q_1
    mulsd   %xmm1, %xmm1
    movsd   .LC025(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -232(%rbp)       # beta2

    # beta3 = 13/12(q_0-2q_1+q_2)^2 + 1/4(3q_0-4q_1+q_2)^2
    movsd   -152(%rbp), %xmm0
    movsd   -160(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -168(%rbp), %xmm0       # q_0-2q_1+q_2
    mulsd   %xmm0, %xmm0
    movsd   .LC10833(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   -152(%rbp), %xmm1
    mulsd   .LC3(%rip), %xmm1
    movsd   -160(%rbp), %xmm2
    mulsd   .LC4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   -168(%rbp), %xmm1       # 3q_0-4q_1+q_2
    mulsd   %xmm1, %xmm1
    movsd   .LC025(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -240(%rbp)       # beta3

    # tau5 = |beta1 - beta3|
    movsd   -224(%rbp), %xmm0
    subsd   -240(%rbp), %xmm0
    andpd   %xmm4, %xmm0
    movsd   %xmm0, -248(%rbp)       # tau5

    # Compute alpha_plus_k = g_plus_k * (1 + tau5/(beta_k + 1e-36))
    # g_plus = (0.1, 0.6, 0.3)
    movsd   -248(%rbp), %xmm0       # tau5
    movsd   -224(%rbp), %xmm1       # beta1
    addsd   .LC1e36(%rip), %xmm1    # beta1 + 1e-36
    divsd   %xmm1, %xmm0
    movsd   %xmm14, %xmm1           # 1.0
    addsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0            # * 0.1
    movsd   %xmm0, -256(%rbp)

    movsd   -248(%rbp), %xmm0
    movsd   -232(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm5, %xmm0            # * 0.6
    movsd   %xmm0, -264(%rbp)

    movsd   -248(%rbp), %xmm0
    movsd   -240(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm6, %xmm0            # * 0.3
    movsd   %xmm0, -272(%rbp)

    # alpha_minus_k = g_minus_k * (1 + tau5/(beta_k + 1e-36))
    # g_minus = (0.3, 0.6, 0.1)
    movsd   -248(%rbp), %xmm0
    movsd   -224(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm6, %xmm0            # * 0.3
    movsd   %xmm0, -280(%rbp)

    movsd   -248(%rbp), %xmm0
    movsd   -232(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm5, %xmm0            # * 0.6
    movsd   %xmm0, -288(%rbp)

    movsd   -248(%rbp), %xmm0
    movsd   -240(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm7, %xmm0            # * 0.1
    movsd   %xmm0, -296(%rbp)

    # sum_plus = alpha_plus_1 + alpha_plus_2 + alpha_plus_3
    movsd   -256(%rbp), %xmm0
    addsd   -264(%rbp), %xmm0
    addsd   -272(%rbp), %xmm0
    movsd   %xmm0, -304(%rbp)

    # sum_minus = alpha_minus_1 + alpha_minus_2 + alpha_minus_3
    movsd   -280(%rbp), %xmm0
    addsd   -288(%rbp), %xmm0
    addsd   -296(%rbp), %xmm0
    movsd   %xmm0, -312(%rbp)

    # omega_plus_k = alpha_plus_k / sum_plus
    movsd   -256(%rbp), %xmm0
    divsd   -304(%rbp), %xmm0
    movsd   %xmm0, -320(%rbp)       # omega_plus_1

    movsd   -264(%rbp), %xmm0
    divsd   -304(%rbp), %xmm0
    movsd   %xmm0, -328(%rbp)       # omega_plus_2

    movsd   -272(%rbp), %xmm0
    divsd   -304(%rbp), %xmm0
    movsd   %xmm0, -336(%rbp)       # omega_plus_3

    # omega_minus_k
    movsd   -280(%rbp), %xmm0
    divsd   -312(%rbp), %xmm0
    movsd   %xmm0, -344(%rbp)       # omega_minus_1

    movsd   -288(%rbp), %xmm0
    divsd   -312(%rbp), %xmm0
    movsd   %xmm0, -352(%rbp)       # omega_minus_2

    movsd   -296(%rbp), %xmm0
    divsd   -312(%rbp), %xmm0
    movsd   %xmm0, -360(%rbp)       # omega_minus_3

    # q_plus = f_C * (omega_plus_1*P1 + omega_plus_2*P2 + omega_plus_3*P3) + (1-f_C)*q_0
    movsd   -320(%rbp), %xmm0
    mulsd   -176(%rbp), %xmm0
    movsd   -328(%rbp), %xmm1
    mulsd   -184(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -336(%rbp), %xmm1
    mulsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0           # * f_C
    movsd   %xmm14, %xmm1
    subsd   %xmm15, %xmm1           # 1-f_C
    mulsd   -152(%rbp), %xmm1       # * q_0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -368(%rbp)       # q_plus

    # q_minus = f_C * (omega_minus_1*M1 + omega_minus_2*M2 + omega_minus_3*M3) + (1-f_C)*q_0
    movsd   -344(%rbp), %xmm0
    mulsd   -200(%rbp), %xmm0
    movsd   -352(%rbp), %xmm1
    mulsd   -208(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -360(%rbp), %xmm1
    mulsd   -216(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm1
    subsd   %xmm15, %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -376(%rbp)       # q_minus

    # Check (q_plus - q_0)*(q_0 - q_minus) <= 0
    movsd   -368(%rbp), %xmm0
    subsd   -152(%rbp), %xmm0
    movsd   -152(%rbp), %xmm1
    subsd   -376(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    ucomisd %xmm13, %xmm0
    jbe     no_clip_A

    # Clipping: q_plus = q_minus = q_0
    movsd   -152(%rbp), %xmm0
    movsd   %xmm0, -368(%rbp)
    movsd   %xmm0, -376(%rbp)

no_clip_A:
    # Store q_plus and q_minus for this variable
    movq    %r13, %rax
    imulq   $8, %rax
    movsd   -368(%rbp), %xmm0
    movsd   %xmm0, 256(%rsp,%rax)   # qplus_A[variable]
    movsd   -376(%rbp), %xmm0
    movsd   %xmm0, 312(%rsp,%rax)   # qminus_A[variable]

    incq    %r13
    jmp     recon_A_loop
recon_A_done:

    # ==================================================================
    # Reconstruction phase for cell B: compute Q+_B and Q-_B
    # ==================================================================
    movq    -120(%rbp), %r11        # C = B

    # Load flattening coefficient for B
    movq    %r11, %r12
    addq    $1, %r12
    imulq   $8, %r12
    movsd   (%rsp,%r12), %xmm15     # f_B

    movq    $0, %r13                # variable index

recon_B_loop:
    cmpq    $7, %r13
    jge     recon_B_done

    # Get q values from cells B-2..B+2 for variable r13
    movq    %r11, %rax
    subq    $2, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -16(%rbp), %rcx
    leaq    (%rcx,%rax), %rdx
    movq    %r13, %r15
    imulq   $8, %r15
    movsd   (%rdx,%r15), %xmm0      # q_{-2}
    movsd   56(%rdx,%r15), %xmm1    # q_{-1}
    movsd   112(%rdx,%r15), %xmm2   # q_0
    movsd   168(%rdx,%r15), %xmm3   # q_1
    movsd   224(%rdx,%r15), %xmm4   # q_2

    movsd   %xmm0, -136(%rbp)
    movsd   %xmm1, -144(%rbp)
    movsd   %xmm2, -152(%rbp)
    movsd   %xmm3, -160(%rbp)
    movsd   %xmm4, -168(%rbp)

    # Compute P1, P2, P3
    movsd   .LC333(%rip), %xmm0
    mulsd   -136(%rbp), %xmm0
    movsd   .LC1166(%rip), %xmm1
    mulsd   -144(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC1833(%rip), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -176(%rbp)       # P1

    movsd   .LC166(%rip), %xmm0
    mulsd   -144(%rbp), %xmm0
    movsd   .LC833(%rip), %xmm1
    mulsd   -152(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC333(%rip), %xmm1
    mulsd   -160(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -184(%rbp)       # P2

    movsd   .LC333(%rip), %xmm0
    mulsd   -152(%rbp), %xmm0
    movsd   .LC833(%rip), %xmm1
    mulsd   -160(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC166(%rip), %xmm1
    mulsd   -168(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -192(%rbp)       # P3

    # Compute M1, M2, M3
    movsd   .LC166(%rip), %xmm0
    mulsd   -136(%rbp), %xmm0
    movsd   .LC833(%rip), %xmm1
    mulsd   -144(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC333(%rip), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -200(%rbp)       # M1

    movsd   .LC333(%rip), %xmm0
    mulsd   -144(%rbp), %xmm0
    movsd   .LC833(%rip), %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC166(%rip), %xmm1
    mulsd   -160(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -208(%rbp)       # M2

    movsd   .LC1833(%rip), %xmm0
    mulsd   -152(%rbp), %xmm0
    movsd   .LC1166(%rip), %xmm1
    mulsd   -160(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC333(%rip), %xmm1
    mulsd   -168(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)       # M3

    # Compute beta1, beta2, beta3
    movsd   -136(%rbp), %xmm0
    movsd   -144(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -152(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .LC10833(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   -136(%rbp), %xmm1
    movsd   -144(%rbp), %xmm2
    mulsd   .LC4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -152(%rbp), %xmm2
    mulsd   .LC3(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .LC025(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -224(%rbp)       # beta1

    movsd   -144(%rbp), %xmm0
    movsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -160(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .LC10833(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   -144(%rbp), %xmm1
    subsd   -160(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .LC025(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -232(%rbp)       # beta2

    movsd   -152(%rbp), %xmm0
    movsd   -160(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -168(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .LC10833(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   -152(%rbp), %xmm1
    mulsd   .LC3(%rip), %xmm1
    movsd   -160(%rbp), %xmm2
    mulsd   .LC4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .LC025(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -240(%rbp)       # beta3

    # tau5 = |beta1 - beta3|
    movsd   -224(%rbp), %xmm0
    subsd   -240(%rbp), %xmm0
    andpd   %xmm4, %xmm0
    movsd   %xmm0, -248(%rbp)

    # alpha_plus
    movsd   -248(%rbp), %xmm0
    movsd   -224(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -256(%rbp)

    movsd   -248(%rbp), %xmm0
    movsd   -232(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -264(%rbp)

    movsd   -248(%rbp), %xmm0
    movsd   -240(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -272(%rbp)

    # alpha_minus
    movsd   -248(%rbp), %xmm0
    movsd   -224(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -280(%rbp)

    movsd   -248(%rbp), %xmm0
    movsd   -232(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -288(%rbp)

    movsd   -248(%rbp), %xmm0
    movsd   -240(%rbp), %xmm1
    addsd   .LC1e36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -296(%rbp)

    # sum_plus, sum_minus
    movsd   -256(%rbp), %xmm0
    addsd   -264(%rbp), %xmm0
    addsd   -272(%rbp), %xmm0
    movsd   %xmm0, -304(%rbp)

    movsd   -280(%rbp), %xmm0
    addsd   -288(%rbp), %xmm0
    addsd   -296(%rbp), %xmm0
    movsd   %xmm0, -312(%rbp)

    # omega
    movsd   -256(%rbp), %xmm0
    divsd   -304(%rbp), %xmm0
    movsd   %xmm0, -320(%rbp)
    movsd   -264(%rbp), %xmm0
    divsd   -304(%rbp), %xmm0
    movsd   %xmm0, -328(%rbp)
    movsd   -272(%rbp), %xmm0
    divsd   -304(%rbp), %xmm0
    movsd   %xmm0, -336(%rbp)

    movsd   -280(%rbp), %xmm0
    divsd   -312(%rbp), %xmm0
    movsd   %xmm0, -344(%rbp)
    movsd   -288(%rbp), %xmm0
    divsd   -312(%rbp), %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   -296(%rbp), %xmm0
    divsd   -312(%rbp), %xmm0
    movsd   %xmm0, -360(%rbp)

    # q_plus for B
    movsd   -320(%rbp), %xmm0
    mulsd   -176(%rbp), %xmm0
    movsd   -328(%rbp), %xmm1
    mulsd   -184(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -336(%rbp), %xmm1
    mulsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm1
    subsd   %xmm15, %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -368(%rbp)

    # q_minus for B
    movsd   -344(%rbp), %xmm0
    mulsd   -200(%rbp), %xmm0
    movsd   -352(%rbp), %xmm1
    mulsd   -208(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -360(%rbp), %xmm1
    mulsd   -216(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm1
    subsd   %xmm15, %xmm1
    mulsd   -152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -376(%rbp)

    # Check clipping
    movsd   -368(%rbp), %xmm0
    subsd   -152(%rbp), %xmm0
    movsd   -152(%rbp), %xmm1
    subsd   -376(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    ucomisd %xmm13, %xmm0
    jbe     no_clip_B

    movsd   -152(%rbp), %xmm0
    movsd   %xmm0, -368(%rbp)
    movsd   %xmm0, -376(%rbp)

no_clip_B:
    movq    %r13, %rax
    imulq   $8, %rax
    movsd   -368(%rbp), %xmm0
    movsd   %xmm0, 368(%rsp,%rax)   # qplus_B[variable]
    movsd   -376(%rbp), %xmm0
    movsd   %xmm0, 424(%rsp,%rax)   # qminus_B[variable]

    incq    %r13
    jmp     recon_B_loop
recon_B_done:

    # ==================================================================
    # Face state: V_L = Q+_A, V_R = Q-_B
    # ==================================================================
    # Store left state in 480(%rsp), right state in 536(%rsp)
    movq    $0, %r13
store_face_states:
    cmpq    $7, %r13
    jge     store_face_states_done

    movq    %r13, %rax
    imulq   $8, %rax
    movsd   256(%rsp,%rax), %xmm0
    movsd   %xmm0, 480(%rsp,%rax)   # VL[v]
    movsd   424(%rsp,%rax), %xmm0
    movsd   %xmm0, 536(%rsp,%rax)   # VR[v]

    incq    %r13
    jmp     store_face_states
store_face_states_done:

    # Apply density and pressure floors
    movsd   480(%rsp), %xmm0
    movsd   -56(%rbp), %xmm1        # smalldens
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 480(%rsp)

    movsd   512(%rsp), %xmm0
    movsd   -64(%rbp), %xmm1        # smallpres
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 512(%rsp)

    movsd   536(%rsp), %xmm0
    movsd   -56(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 536(%rsp)

    movsd   568(%rsp), %xmm0
    movsd   -64(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 568(%rsp)

    # H = (shock_A != 0) or (shock_B != 0)
    movq    -112(%rbp), %rax        # A
    addq    $1, %rax                # shock index = A+1
    movq    -24(%rbp), %rcx
    movq    (%rcx,%rax,8), %rax
    testq   %rax, %rax
    jne     set_H_true

    movq    -120(%rbp), %rax        # B
    addq    $1, %rax
    movq    -24(%rbp), %rcx
    movq    (%rcx,%rax,8), %rax
    testq   %rax, %rax
    jne     set_H_true

    movq    $0, -384(%rbp)          # H = false
    jmp     H_done
set_H_true:
    movq    $1, -384(%rbp)          # H = true
H_done:

    # ==================================================================
    # Riemann solve
    # ==================================================================
    # Check tiny threshold for rho and p on both sides
    movsd   -48(%rbp), %xmm0        # tiny
    movsd   480(%rsp), %xmm1        # VL rho
    ucomisd %xmm13, %xmm1
    jbe     check_L_bad
    ucomisd %xmm0, %xmm1
    jae     check_L_rho_ok
    jmp     check_L_bad
check_L_rho_ok:
    movsd   512(%rsp), %xmm1        # VL p
    ucomisd %xmm13, %xmm1
    jbe     check_L_bad
    ucomisd %xmm0, %xmm1
    jae     check_L_p_ok
    jmp     check_L_bad
check_L_p_ok:
    movsd   536(%rsp), %xmm1        # VR rho
    ucomisd %xmm13, %xmm1
    jbe     check_L_bad
    ucomisd %xmm0, %xmm1
    jae     check_L_rho2_ok
    jmp     check_L_bad
check_L_rho2_ok:
    movsd   568(%rsp), %xmm1        # VR p
    ucomisd %xmm13, %xmm1
    jbe     check_L_bad
    ucomisd %xmm0, %xmm1
    jae     riemann_normal
check_L_bad:
    # Zero flux
    movq    %r10, %rax
    imulq   $5, %rax
    shlq    $3, %rax
    movq    -40(%rbp), %rcx
    leaq    (%rcx,%rax), %rdi
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%rdi)
    movsd   %xmm0, 8(%rdi)
    movsd   %xmm0, 16(%rdi)
    movsd   %xmm0, 24(%rdi)
    movsd   %xmm0, 32(%rdi)
    jmp     viscosity_add

riemann_normal:
    # Compute sound speeds
    movsd   488(%rsp), %xmm0        # gamma_L
    mulsd   512(%rsp), %xmm0        # * p_L
    divsd   480(%rsp), %xmm0        # / rho_L
    sqrtsd  %xmm0, %xmm1            # c_L
    movsd   %xmm1, -392(%rbp)       # c_L

    movsd   544(%rsp), %xmm0        # gamma_R
    mulsd   568(%rsp), %xmm0        # * p_R
    divsd   536(%rsp), %xmm0        # / rho_R
    sqrtsd  %xmm0, %xmm1            # c_R
    movsd   %xmm1, -400(%rbp)       # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   488(%rsp), %xmm0        # u_L
    subsd   -392(%rbp), %xmm0
    movsd   544(%rsp), %xmm1        # u_R
    subsd   -400(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -408(%rbp)       # S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   488(%rsp), %xmm0
    addsd   -392(%rbp), %xmm0
    movsd   544(%rsp), %xmm1
    addsd   -400(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -416(%rbp)       # S_R

    # Compute E_L and E_R (note: eps is at offset 48 in primitive state)
    movsd   488(%rsp), %xmm0        # u_L
    mulsd   %xmm0, %xmm0
    movsd   496(%rsp), %xmm1        # v_L
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   504(%rsp), %xmm1        # w_L
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC05(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   480(%rsp), %xmm0        # * rho_L
    addsd   520(%rsp), %xmm0        # + eps_L (offset 6*8=48, so 480+48=528? no, eps=index 6, so offset 6*8=48, 480+48=528? wait: 480+48=528, but we need offset 48 from start of VL, so 480+48=528. Let me use correct offset)
    # Actually VL layout: rho(0), u(8), v(16), w(24), p(32), gamma(40), eps(48)
    # So eps_L = 480+48 = 528, not 520. Let me fix this.
    # I'll recalculate below.

    # Let's redo this properly with the correct offsets
    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L
    movsd   480(%rsp), %xmm0        # rho_L
    movsd   488(%rsp), %xmm1        # u_L
    mulsd   %xmm1, %xmm1
    movsd   496(%rsp), %xmm2        # v_L
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   504(%rsp), %xmm2        # w_L
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC05(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   528(%rsp), %xmm0        # + eps_L
    movsd   %xmm0, -424(%rbp)       # E_L

    movsd   536(%rsp), %xmm0        # rho_R
    movsd   544(%rsp), %xmm1        # u_R
    mulsd   %xmm1, %xmm1
    movsd   552(%rsp), %xmm2        # v_R
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   560(%rsp), %xmm2        # w_R
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC05(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   584(%rsp), %xmm0        # + eps_R (536+48=584)
    movsd   %xmm0, -432(%rbp)       # E_R

    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # Store at -440..-424 (5 doubles)
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, -440(%rbp)       # U_L[0]
    movsd   480(%rsp), %xmm0
    mulsd   488(%rsp), %xmm0
    movsd   %xmm0, -432(%rbp)       # U_L[1]
    movsd   480(%rsp), %xmm0
    mulsd   496(%rsp), %xmm0
    movsd   %xmm0, -424(%rbp)       # U_L[2]
    movsd   480(%rsp), %xmm0
    mulsd   504(%rsp), %xmm0
    movsd   %xmm0, -416(%rbp)       # U_L[3]
    movsd   -424(%rbp), %xmm0
    movsd   %xmm0, -408(%rbp)       # U_L[4] (this is wrong, we need E_L)

    # Let me be more careful with offsets
    # U_L[0] = rho_L
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, -440(%rbp)
    # U_L[1] = rho_L * u_L
    movsd   480(%rsp), %xmm0
    mulsd   488(%rsp), %xmm0
    movsd   %xmm0, -432(%rbp)
    # U_L[2] = rho_L * v_L
    movsd   480(%rsp), %xmm0
    mulsd   496(%rsp), %xmm0
    movsd   %xmm0, -424(%rbp)
    # U_L[3] = rho_L * w_L
    movsd   480(%rsp), %xmm0
    mulsd   504(%rsp), %xmm0
    movsd   %xmm0, -416(%rbp)
    # U_L[4] = E_L
    movsd   -424(%rbp), %xmm0       # E_L is at -424 (this was also used for U_L[2], so conflict!)
    
    # Let me allocate separate space for U_L, U_R, F_L, F_R
    # Use -600..-560 for U_L, -560..-520 for F_L, -520..-480 for U_R, -480..-440 for F_R
    
    # Let me start over for this section with clean offsets
    
    # Actually let me use stack positions more carefully
    # I'll recompute everything from scratch with a cleaner approach

    # This is getting too tangled. Let me use a simpler allocation.
    # Use -700 through -660 for U_L, -660 through -620 for F_L,
    # -620 through -580 for U_R, -580 through -540 for F_R,
    # -540 through -500 for working space.

    # U_L
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, -700(%rbp)       # U_L[0]
    movsd   480(%rsp), %xmm0
    mulsd   488(%rsp), %xmm0
    movsd   %xmm0, -692(%rbp)       # U_L[1]
    movsd   480(%rsp), %xmm0
    mulsd   496(%rsp), %xmm0
    movsd   %xmm0, -684(%rbp)       # U_L[2]
    movsd   480(%rsp), %xmm0
    mulsd   504(%rsp), %xmm0
    movsd   %xmm0, -676(%rbp)       # U_L[3]
    movsd   -424(%rbp), %xmm0       # E_L
    movsd   %xmm0, -668(%rbp)       # U_L[4]

    # F_L
    movsd   480(%rsp), %xmm0
    mulsd   488(%rsp), %xmm0
    movsd   %xmm0, -660(%rbp)       # F_L[0]
    movsd   480(%rsp), %xmm0
    mulsd   488(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   512(%rsp), %xmm0
    movsd   %xmm0, -652(%rbp)       # F_L[1]
    movsd   480(%rsp), %xmm0
    mulsd   488(%rsp), %xmm1
    mulsd   496(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -644(%rbp)       # F_L[2]
    movsd   480(%rsp), %xmm0
    mulsd   488(%rsp), %xmm1
    mulsd   504(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -636(%rbp)       # F_L[3]
    movsd   -424(%rbp), %xmm0       # E_L
    addsd   512(%rsp), %xmm0
    mulsd   488(%rsp), %xmm0
    movsd   %xmm0, -628(%rbp)       # F_L[4]

    # U_R
    movsd   536(%rsp), %xmm0
    movsd   %xmm0, -620(%rbp)       # U_R[0]
    movsd   536(%rsp), %xmm0
    mulsd   544(%rsp), %xmm0
    movsd   %xmm0, -612(%rbp)       # U_R[1]
    movsd   536(%rsp), %xmm0
    mulsd   552(%rsp), %xmm0
    movsd   %xmm0, -604(%rbp)       # U_R[2]
    movsd   536(%rsp), %xmm0
    mulsd   560(%rsp), %xmm0
    movsd   %xmm0, -596(%rbp)       # U_R[3]
    movsd   -432(%rbp), %xmm0       # E_R
    movsd   %xmm0, -588(%rbp)       # U_R[4]

    # F_R
    movsd   536(%rsp), %xmm0
    mulsd   544(%rsp), %xmm0
    movsd   %xmm0, -580(%rbp)       # F_R[0]
    movsd   536(%rsp), %xmm0
    mulsd   544(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   568(%rsp), %xmm0
    movsd   %xmm0, -572(%rbp)       # F_R[1]
    movsd   536(%rsp), %xmm0
    mulsd   544(%rsp), %xmm1
    mulsd   552(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -564(%rbp)       # F_R[2]
    movsd   536(%rsp), %xmm0
    mulsd   544(%rsp), %xmm1
    mulsd   560(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -556(%rbp)       # F_R[3]
    movsd   -432(%rbp), %xmm0       # E_R
    addsd   568(%rsp), %xmm0
    mulsd   544(%rsp), %xmm0
    movsd   %xmm0, -548(%rbp)       # F_R[4]

    # Compute q*
    movsd   -416(%rbp), %xmm0       # S_R
    subsd   544(%rsp), %xmm0        # S_R - u_R
    movsd   536(%rsp), %xmm1        # rho_R
    mulsd   %xmm1, %xmm0            # rho_R*(S_R-u_R)
    movsd   %xmm0, -500(%rbp)       # denom_R

    movsd   -408(%rbp), %xmm0       # S_L
    subsd   488(%rsp), %xmm0        # S_L - u_L
    movsd   480(%rsp), %xmm1        # rho_L
    mulsd   %xmm1, %xmm0            # rho_L*(S_L-u_L)
    movsd   %xmm0, -508(%rbp)       # denom_L

    movsd   -500(%rbp), %xmm0
    mulsd   544(%rsp), %xmm0        # * u_R
    movsd   -508(%rbp), %xmm1
    mulsd   488(%rsp), %xmm1        # * u_L
    subsd   %xmm1, %xmm0
    addsd   512(%rsp), %xmm0        # + p_L
    subsd   568(%rsp), %xmm0        # - p_R
    movsd   %xmm0, -492(%rbp)       # numerator

    movsd   -500(%rbp), %xmm0
    subsd   -508(%rbp), %xmm0
    movsd   %xmm0, -484(%rbp)       # denominator

    movsd   -492(%rbp), %xmm0
    divsd   -484(%rbp), %xmm0
    movsd   %xmm0, -476(%rbp)       # q*

    # Check hybrid case
    movq    -32(%rbp), %rax         # hybrid
    testq   %rax, %rax
    je      normal_riemann

    cmpq    $0, -384(%rbp)          # H
    je      normal_riemann

    # Hybrid Riemann
    movsd   -408(%rbp), %xmm0       # S_L
    ucomisd %xmm13, %xmm0
    jbe     hybrid_check_sr

    # S_L > 0: use F_L
    movq    %r10, %rax
    imulq   $5, %rax
    shlq    $3, %rax
    movq    -40(%rbp), %rcx
    leaq    (%rcx,%rax), %rdi
    movsd   -660(%rbp), %xmm0
    movsd   %xmm0, 0(%rdi)
    movsd   -652(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -644(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -636(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -628(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     viscosity_add

hybrid_check_sr:
    movsd   -416(%rbp), %xmm0       # S_R
    ucomisd %xmm13, %xmm0
    jae     hybrid_middle

    # S_R < 0: use F_R
    movq    %r10, %rax
    imulq   $5, %rax
    shlq    $3, %rax
    movq    -40(%rbp), %rcx
    leaq    (%rcx,%rax), %rdi
    movsd   -580(%rbp), %xmm0
    movsd   %xmm0, 0(%rdi)
    movsd   -572(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -564(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -556(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -548(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     viscosity_add

hybrid_middle:
    # F^R = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L)
    movq    %r10, %rax
    imulq   $5, %rax
    shlq    $3, %rax
    movq    -40(%rbp), %rcx
    leaq    (%rcx,%rax), %rdi

    movq    $0, %r13
hybrid_flux_loop:
    cmpq    $5, %r13
    jge     hybrid_flux_done
    movq    %r13, %rax
    imulq   $8, %rax

    movsd   -416(%rbp), %xmm0       # S_R
    movsd   -660(%rbp,%rax), %xmm1  # F_L[i]
    mulsd   %xmm1, %xmm0
    movsd   -408(%rbp), %xmm1       # S_L
    movsd   -580(%rbp,%rax), %xmm2  # F_R[i]
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0

    movsd   -416(%rbp), %xmm1
    mulsd   -408(%rbp), %xmm1       # S_R*S_L
    movsd   -620(%rbp,%rax), %xmm2  # U_R[i]
    subsd   -700(%rbp,%rax), %xmm2  # U_R[i]-U_L[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    movsd   -416(%rbp), %xmm1
    subsd   -408(%rbp), %xmm1       # S_R - S_L
    divsd   %xmm1, %xmm0

    movsd   %xmm0, (%rdi,%rax)
    incq    %r13
    jmp     hybrid_flux_loop
hybrid_flux_done:
    jmp     viscosity_add

normal_riemann:
    # Standard Riemann solver
    movsd   -408(%rbp), %xmm0       # S_L
    ucomisd %xmm13, %xmm0
    jb      try_case2

    # S_L >= 0: use F_L
    movq    %r10, %rax
    imulq   $5, %rax
    shlq    $3, %rax
    movq    -40(%rbp), %rcx
    leaq    (%rcx,%rax), %rdi
    movsd   -660(%rbp), %xmm0
    movsd   %xmm0, 0(%rdi)
    movsd   -652(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -644(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -636(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -628(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     viscosity_add

try_case2:
    movsd   -476(%rbp), %xmm0       # q*
    ucomisd %xmm13, %xmm0
    jb      try_case3

    # S_L < 0 and q* >= 0: F_L + S_L*(U*_L - U_L)
    # Compute U*_L
    movsd   -408(%rbp), %xmm0
    subsd   488(%rsp), %xmm0
    movsd   %xmm0, -516(%rbp)       # N_L

    movsd   -408(%rbp), %xmm0
    subsd   -476(%rbp), %xmm0
    movsd   %xmm0, -524(%rbp)       # D_L

    movsd   480(%rsp), %xmm0
    mulsd   -516(%rbp), %xmm0
    movsd   %xmm0, -532(%rbp)       # rho_L*N_L

    movsd   -532(%rbp), %xmm0
    mulsd   -476(%rbp), %xmm0
    movsd   488(%rsp), %xmm1
    mulsd   -532(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   512(%rsp), %xmm0
    movsd   %xmm0, -540(%rbp)       # p*

    # U*_L = (rho_L*N_L/D_L, ...)
    movsd   -532(%rbp), %xmm0
    divsd   -524(%rbp), %xmm0
    movsd   %xmm0, -548(%rbp)       # U*L[0]

    movsd   -548(%rbp), %xmm0
    mulsd   -476(%rbp), %xmm0
    movsd   %xmm0, -556(%rbp)       # U*L[1]

    movsd   -548(%rbp), %xmm0
    mulsd   496(%rsp), %xmm0
    movsd   %xmm0, -564(%rbp)       # U*L[2]

    movsd   -548(%rbp), %xmm0
    mulsd   504(%rsp), %xmm0
    movsd   %xmm0, -572(%rbp)       # U*L[3]

    movsd   -424(%rbp), %xmm0       # E_L
    mulsd   -516(%rbp), %xmm0
    movsd   -540(%rbp), %xmm1        # p*
    mulsd   -476(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   512(%rsp), %xmm1         # p_L
    mulsd   488(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   -524(%rbp), %xmm0
    movsd   %xmm0, -580(%rbp)       # U*L[4]

    # F^R = F_L + S_L*(U*_L - U_L)
    movq    %r10, %rax
    imulq   $5, %rax
    shlq    $3, %rax
    movq    -40(%rbp), %rcx
    leaq    (%rcx,%rax), %rdi
    movq    $0, %r13
case2_loop:
    cmpq    $5, %r13
    jge     case2_done
    movq    %r13, %rax
    imulq   $8, %rax
    movsd   -660(%rbp,%rax), %xmm0  # F_L[i]
    movsd   -548(%rbp,%rax), %xmm1  # U*L[i]
    subsd   -700(%rbp,%rax), %xmm1  # U*L[i]-U_L[i]
    mulsd   -408(%rbp), %xmm1       # S_L * diff
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rax)
    incq    %r13
    jmp     case2_loop
case2_done:
    jmp     viscosity_add

try_case3:
    movsd   -416(%rbp), %xmm0       # S_R
    ucomisd %xmm13, %xmm0
    jb      case4

    # S_L < 0, q* < 0, S_R >= 0: F_R + S_R*(U*_R - U_R)
    movsd   -416(%rbp), %xmm0
    subsd   544(%rsp), %xmm0
    movsd   %xmm0, -516(%rbp)       # N_R

    movsd   -416(%rbp), %xmm0
    subsd   -476(%rbp), %xmm0
    movsd   %xmm0, -524(%rbp)       # D_R

    movsd   536(%rsp), %xmm0
    mulsd   -516(%rbp), %xmm0
    movsd   %xmm0, -532(%rbp)       # rho_R*N_R

    movsd   -532(%rbp), %xmm0
    mulsd   -476(%rbp), %xmm0
    movsd   544(%rsp), %xmm1
    mulsd   -532(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   568(%rsp), %xmm0
    movsd   %xmm0, -540(%rbp)       # p*

    movsd   -532(%rbp), %xmm0
    divsd   -524(%rbp), %xmm0
    movsd   %xmm0, -548(%rbp)       # U*R[0]

    movsd   -548(%rbp), %xmm0
    mulsd   -476(%rbp), %xmm0
    movsd   %xmm0, -556(%rbp)       # U*R[1]

    movsd   -548(%rbp), %xmm0
    mulsd   552(%rsp), %xmm0
    movsd   %xmm0, -564(%rbp)       # U*R[2]

    movsd   -548(%rbp), %xmm0
    mulsd   560(%rsp), %xmm0
    movsd   %xmm0, -572(%rbp)       # U*R[3]

    movsd   -432(%rbp), %xmm0       # E_R
    mulsd   -516(%rbp), %xmm0
    movsd   -540(%rbp), %xmm1        # p*
    mulsd   -476(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   568(%rsp), %xmm1         # p_R
    mulsd   544(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   -524(%rbp), %xmm0
    movsd   %xmm0, -580(%rbp)       # U*R[4]

    movq    %r10, %rax
    imulq   $5, %rax
    shlq    $3, %rax
    movq    -40(%rbp), %rcx
    leaq    (%rcx,%rax), %rdi
    movq    $0, %r13
case3_loop:
    cmpq    $5, %r13
    jge     case3_done
    movq    %r13, %rax
    imulq   $8, %rax
    movsd   -580(%rbp,%rax), %xmm0  # F_R[i]
    movsd   -548(%rbp,%rax), %xmm1  # U*R[i]
    subsd   -620(%rbp,%rax), %xmm1  # U*R[i]-U_R[i]
    mulsd   -416(%rbp), %xmm1       # S_R*diff
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rax)
    incq    %r13
    jmp     case3_loop
case3_done:
    jmp     viscosity_add

case4:
    # F^R = F_R
    movq    %r10, %rax
    imulq   $5, %rax
    shlq    $3, %rax
    movq    -40(%rbp), %rcx
    leaq    (%rcx,%rax), %rdi
    movsd   -580(%rbp), %xmm0
    movsd   %xmm0, 0(%rdi)
    movsd   -572(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -564(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -556(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -548(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)

viscosity_add:
    # ==================================================================
    # Artificial viscosity
    # nu = C_v * max(u_A - u_B, 0)
    # ==================================================================
    movq    -112(%rbp), %rax        # A
    addq    $4, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -16(%rbp), %rcx
    leaq    (%rcx,%rax), %rdx
    movsd   8(%rdx), %xmm0          # u_A

    movq    -120(%rbp), %rax        # B
    addq    $4, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -16(%rbp), %rcx
    leaq    (%rcx,%rax), %rdx
    movsd   8(%rdx), %xmm1          # u_B

    subsd   %xmm1, %xmm0            # u_A - u_B
    maxsd   %xmm13, %xmm0           # max(...,0)
    mulsd   -72(%rbp), %xmm0        # * cvisc
    movsd   %xmm0, -468(%rbp)       # nu

    # Compute W_A from original cell A
    movq    -112(%rbp), %rax
    addq    $4, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -16(%rbp), %rcx
    leaq    (%rcx,%rax), %rdx

    movsd   (%rdx), %xmm0
    movsd   %xmm0, -920(%rbp)       # W_A[0]
    movsd   (%rdx), %xmm0
    mulsd   8(%rdx), %xmm0
    movsd   %xmm0, -912(%rbp)       # W_A[1]
    movsd   (%rdx), %xmm0
    mulsd   16(%rdx), %xmm0
    movsd   %xmm0, -904(%rbp)       # W_A[2]
    movsd   (%rdx), %xmm0
    mulsd   24(%rdx), %xmm0
    movsd   %xmm0, -896(%rbp)       # W_A[3]

    movsd   8(%rdx), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC05(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   (%rdx), %xmm0
    addsd   48(%rdx), %xmm0         # + eps_A
    movsd   %xmm0, -888(%rbp)       # W_A[4]

    # Compute W_B from original cell B
    movq    -120(%rbp), %rax
    addq    $4, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -16(%rbp), %rcx
    leaq    (%rcx,%rax), %rdx

    movsd   (%rdx), %xmm0
    movsd   %xmm0, -952(%rbp)       # W_B[0]
    movsd   (%rdx), %xmm0
    mulsd   8(%rdx), %xmm0
    movsd   %xmm0, -944(%rbp)       # W_B[1]
    movsd   (%rdx), %xmm0
    mulsd   16(%rdx), %xmm0
    movsd   %xmm0, -936(%rbp)       # W_B[2]
    movsd   (%rdx), %xmm0
    mulsd   24(%rdx), %xmm0
    movsd   %xmm0, -928(%rbp)       # W_B[3]

    movsd   8(%rdx), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC05(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   (%rdx), %xmm0
    addsd   48(%rdx), %xmm0
    movsd   %xmm0, -920(%rbp)       # W_B[4]

    # F^v = F^R + nu*(W_A - W_B)
    movq    %r10, %rax
    imulq   $5, %rax
    shlq    $3, %rax
    movq    -40(%rbp), %rcx
    leaq    (%rcx,%rax), %rdi

    movq    $0, %r13
visc_loop:
    cmpq    $5, %r13
    jge     visc_done
    movq    %r13, %rax
    imulq   $8, %rax
    movsd   (%rdi,%rax), %xmm0      # F^R[i]
    movsd   -920(%rbp,%rax), %xmm1  # W_A[i]
    subsd   -952(%rbp,%rax), %xmm1  # W_A[i]-W_B[i]
    mulsd   -468(%rbp), %xmm1       # nu * diff
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rax)
    incq    %r13
    jmp     visc_loop
visc_done:

    incq    %r10
    jmp     face_loop
face_done:

    # Epilogue
    addq    $4096, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.LC0:       .double 0.0
.LC1:       .double 1.0
.LC05:      .double 0.5
.LC010:     .double 0.10
.LC025:     .double 0.25
.LC030:     .double 0.30
.LC050:     .double 0.50
.LC060:     .double 0.60
.LC075:     .double 0.75
.LC085:     .double 0.85
.LC3:       .double 3.0
.LC4:       .double 4.0
.LC333:     .double 0.3333333333333333
.LC166:     .double 0.1666666666666667
.LC833:     .double 0.8333333333333333
.LC1166:    .double 1.1666666666666667
.LC1833:    .double 1.8333333333333333
.LC10833:   .double 1.0833333333333333
.LC_eta:    .double 1e-99
.LC1e36:    .double 1e-36
.LC_abs:    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
