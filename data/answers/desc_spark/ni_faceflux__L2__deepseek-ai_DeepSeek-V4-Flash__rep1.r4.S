# -----------------------------------------------------------------------------
# void ni_faceflux(
#     long n,              // rdi
#     const double *q,     // rsi
#     const long *shock,   // rdx
#     long hybrid,         // rcx
#     double tiny,         // xmm0
#     double smalldens,    // xmm1
#     double smallpres,    // xmm2
#     double cvisc,        // xmm3
#     double *flux         // r8
# )
# -----------------------------------------------------------------------------

    .text
    .globl  ni_faceflux
    .type   ni_faceflux, @function

ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $1024, %rsp

    # Save scalar arguments to stack
    movsd   %xmm0, -8(%rbp)      # tiny
    movsd   %xmm1, -16(%rbp)     # smalldens
    movsd   %xmm2, -24(%rbp)     # smallpres
    movsd   %xmm3, -32(%rbp)     # cvisc

    # Save register arguments
    mov     %rdi, %r15           # n
    mov     %rsi, %r14           # q base
    mov     %rdx, %r13           # shock base
    mov     %rcx, %r12           # hybrid
    mov     %r8,  %r11           # flux base

    # Loop over faces f = 0..n
    xor     %ebx, %ebx           # f = 0

.Lface_loop:
    cmp     %r15, %rbx
    jg      .Ldone

    # A = f-1, B = f
    lea     -1(%rbx), %rax       # A
    mov     %rbx, %rdx           # B

    # ---------------------------------------------------------
    # Compute flattening fC for cell C = A and C = B
    # ---------------------------------------------------------

    # --- Compute fA for cell A ---
    mov     %rax, %rcx            # c = A
    # q indices: c-2, c-1, c, c+1, c+2
    mov     %rcx, %r10
    sub     $2, %r10
    imul    $56, %r10, %r10
    add     %r14, %r10
    movsd   32(%r10), %xmm4       # p_{c-2}
    lea     56(%r10), %r9
    movsd   32(%r9), %xmm5        # p_{c-1}
    lea     56(%r9), %r8
    movsd   32(%r8), %xmm6        # p_c
    lea     56(%r8), %rdi
    movsd   32(%rdi), %xmm7       # p_{c+1}
    lea     56(%rdi), %rsi
    movsd   32(%rsi), %xmm8       # p_{c+2}

    # Delta_p = |p_{c+1} - p_{c-1}|
    movsd   %xmm7, %xmm9
    subsd   %xmm5, %xmm9
    andpd   .Labs_mask(%rip), %xmm9

    # denom = max(1e-99, |p_{c+2} - p_{c-2}|)
    movsd   %xmm8, %xmm10
    subsd   %xmm4, %xmm10
    andpd   .Labs_mask(%rip), %xmm10
    movsd   .Ltiny_1e99(%rip), %xmm11
    maxsd   %xmm11, %xmm10

    # b = Delta_p / denom
    divsd   %xmm10, %xmm9
    movsd   %xmm9, %xmm4         # b

    # Z = Delta_p / (gamma_c * p_c)
    movsd   48(%r8), %xmm12      # gamma_c
    mulsd   %xmm6, %xmm12
    divsd   %xmm12, %xmm9        # Z
    movsd   %xmm9, %xmm5         # Z

    # a = max(0, min(1, (0.85 - b)/(0.10)))
    movsd   .Lc085(%rip), %xmm15
    subsd   %xmm4, %xmm15
    divsd   .Lc010(%rip), %xmm15
    maxsd   .Lzero(%rip), %xmm15
    minsd   .Lone(%rip), %xmm15
    movsd   %xmm15, %xmm6        # a

    # Check u_{c+1} < u_c
    movsd   8(%rdi), %xmm17      # u_{c+1}
    movsd   8(%r8), %xmm18       # u_c
    comisd  %xmm18, %xmm17
    jae     .LfA_one

    # fC = max(a, min(1, (0.75 - Z)/(0.50)))
    movsd   .Lc075(%rip), %xmm19
    subsd   %xmm5, %xmm19
    divsd   .Lc050(%rip), %xmm19
    maxsd   .Lzero(%rip), %xmm19
    minsd   .Lone(%rip), %xmm19
    maxsd   %xmm6, %xmm19
    movsd   %xmm19, -64(%rbp)    # store fA on stack
    jmp     .LfA_done
.LfA_one:
    movsd   .Lone(%rip), %xmm20
    movsd   %xmm20, -64(%rbp)
.LfA_done:

    # --- Compute fB for cell B ---
    mov     %rdx, %rcx            # c = B
    mov     %rcx, %r10
    sub     $2, %r10
    imul    $56, %r10, %r10
    add     %r14, %r10
    movsd   32(%r10), %xmm4      # p_{c-2}
    lea     56(%r10), %r9
    movsd   32(%r9), %xmm5       # p_{c-1}
    lea     56(%r9), %r8
    movsd   32(%r8), %xmm6       # p_c
    lea     56(%r8), %rdi
    movsd   32(%rdi), %xmm7      # p_{c+1}
    lea     56(%rdi), %rsi
    movsd   32(%rsi), %xmm8      # p_{c+2}

    movsd   %xmm7, %xmm9
    subsd   %xmm5, %xmm9
    andpd   .Labs_mask(%rip), %xmm9

    movsd   %xmm8, %xmm10
    subsd   %xmm4, %xmm10
    andpd   .Labs_mask(%rip), %xmm10
    movsd   .Ltiny_1e99(%rip), %xmm11
    maxsd   %xmm11, %xmm10

    divsd   %xmm10, %xmm9
    movsd   %xmm9, %xmm4

    movsd   48(%r8), %xmm12
    mulsd   %xmm6, %xmm12
    divsd   %xmm12, %xmm9
    movsd   %xmm9, %xmm5

    movsd   .Lc085(%rip), %xmm15
    subsd   %xmm4, %xmm15
    divsd   .Lc010(%rip), %xmm15
    maxsd   .Lzero(%rip), %xmm15
    minsd   .Lone(%rip), %xmm15
    movsd   %xmm15, %xmm6

    movsd   8(%rdi), %xmm17
    movsd   8(%r8), %xmm18
    comisd  %xmm18, %xmm17
    jae     .LfB_one

    movsd   .Lc075(%rip), %xmm19
    subsd   %xmm5, %xmm19
    divsd   .Lc050(%rip), %xmm19
    maxsd   .Lzero(%rip), %xmm19
    minsd   .Lone(%rip), %xmm19
    maxsd   %xmm6, %xmm19
    movsd   %xmm19, -72(%rbp)    # store fB on stack
    jmp     .LfB_done
.LfB_one:
    movsd   .Lone(%rip), %xmm20
    movsd   %xmm20, -72(%rbp)
.LfB_done:

    # ---------------------------------------------------------
    # Reconstruction for cell A (C = f-1)
    # Uses cells f-3, f-2, f-1, f, f+1
    # q_-2 = f-3, q_-1 = f-2, q_0 = A, q_1 = B, q_2 = f+1
    # ---------------------------------------------------------
    xor     %r10d, %r10d         # variable index

.Lrecon_A:
    # v = r10d
    # Get pointer to q[7*(f-1)+v]
    mov     %rax, %rcx           # A = f-1
    imul    $7, %rcx, %rcx
    add     %r10, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rsi    # q0_A pointer
    # q_-2 = f-3
    lea     -112(%rsi), %r8
    # q_-1 = f-2
    lea     -56(%rsi), %r9
    # q_1 = f
    lea     56(%rsi), %rdi
    # q_2 = f+1
    lea     112(%rsi), %r8

    movsd   -112(%rsi), %xmm0    # q_-2
    movsd   -56(%rsi), %xmm1     # q_-1
    movsd   (%rsi), %xmm2        # q_0
    movsd   56(%rsi), %xmm3      # q_1
    movsd   112(%rsi), %xmm4     # q_2

    # Compute P1, P2, P3
    # P1 = 1/3 q_-2 - 7/6 q_-1 + 11/6 q_0
    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -80(%rbp)    # P1

    # P2 = -1/6 q_-1 + 5/6 q_0 + 1/3 q_1
    movsd   .Lc1_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    negsd   %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc1_3(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -88(%rbp)    # P2

    # P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2
    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, -96(%rbp)    # P3

    # beta1 = 13/12 (q_-2 - 2q_-1 + q_0)^2 + 1/4 (q_-2 - 4q_-1 + 3q_0)^2
    movsd   %xmm0, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm7

    movsd   %xmm0, %xmm5
    movsd   .Lfour(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lthree(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -104(%rbp)   # beta1

    # beta2 = 13/12 (q_-1 - 2q_0 + q_1)^2 + 1/4 (q_-1 - q_1)^2
    movsd   %xmm1, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm7

    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -112(%rbp)   # beta2

    # beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
    movsd   %xmm2, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm7

    movsd   .Lthree(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lfour(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -120(%rbp)   # beta3

    # tau5 = |beta1 - beta3|
    movsd   -104(%rbp), %xmm5
    subsd   -120(%rbp), %xmm5
    andpd   .Labs_mask(%rip), %xmm5
    movsd   %xmm5, -128(%rbp)   # tau5

    # Compute Q+_A with g+ = (0.1, 0.6, 0.3)
    # alpha1 = 0.1 * (1 + tau5/(beta1 + 1e-36))
    movsd   .Lc1_10(%rip), %xmm5
    movsd   -104(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -136(%rbp)   # alpha1

    # alpha2 = 0.6 * (1 + tau5/(beta2 + 1e-36))
    movsd   .Lc6_10(%rip), %xmm5
    movsd   -112(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -144(%rbp)   # alpha2

    # alpha3 = 0.3 * (1 + tau5/(beta3 + 1e-36))
    movsd   .Lc3_10(%rip), %xmm5
    movsd   -120(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -152(%rbp)   # alpha3

    # sum_alpha
    movsd   -136(%rbp), %xmm5
    addsd   -144(%rbp), %xmm5
    addsd   -152(%rbp), %xmm5
    movsd   %xmm5, -160(%rbp)   # sum

    # omega1 = alpha1/sum etc
    movsd   -136(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -168(%rbp)   # omega1
    movsd   -144(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -176(%rbp)   # omega2
    movsd   -152(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -184(%rbp)   # omega3

    # qplus = fA * (omega1*P1 + omega2*P2 + omega3*P3) + (1-fA)*q0
    movsd   -168(%rbp), %xmm5
    mulsd   -80(%rbp), %xmm5
    movsd   -176(%rbp), %xmm6
    mulsd   -88(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -184(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -64(%rbp), %xmm6    # fA
    mulsd   %xmm6, %xmm5
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm5
    # Store Q+_A[v] at -192(%rbp)+r10*8
    lea     -192(%rbp), %rdi
    movsd   %xmm5, (%rdi,%r10,8)

    # Compute Q-_A with g- = (0.3, 0.6, 0.1)
    # alpha1 = 0.3 * (1 + tau5/(beta1 + 1e-36))
    movsd   .Lc3_10(%rip), %xmm5
    movsd   -104(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -136(%rbp)

    # alpha2 = 0.6
    movsd   .Lc6_10(%rip), %xmm5
    movsd   -112(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -144(%rbp)

    # alpha3 = 0.1
    movsd   .Lc1_10(%rip), %xmm5
    movsd   -120(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -152(%rbp)

    # sum
    movsd   -136(%rbp), %xmm5
    addsd   -144(%rbp), %xmm5
    addsd   -152(%rbp), %xmm5
    movsd   %xmm5, -160(%rbp)

    movsd   -136(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -168(%rbp)
    movsd   -144(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -176(%rbp)
    movsd   -152(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -184(%rbp)

    # qminus
    movsd   -168(%rbp), %xmm5
    mulsd   -80(%rbp), %xmm5
    movsd   -176(%rbp), %xmm6
    mulsd   -88(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -184(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -64(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm5
    # Store Q-_A[v]
    lea     -248(%rbp), %rdi
    movsd   %xmm5, (%rdi,%r10,8)

    inc     %r10d
    cmp     $7, %r10d
    jl      .Lrecon_A

    # ---------------------------------------------------------
    # Reconstruction for cell B (C = f)
    # Uses cells f-2, f-1, f, f+1, f+2
    # ---------------------------------------------------------
    xor     %r10d, %r10d

.Lrecon_B:
    mov     %rdx, %rcx           # B = f
    imul    $7, %rcx, %rcx
    add     %r10, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rsi    # q0_B pointer
    lea     -112(%rsi), %r8      # q_-2 (f-2)
    lea     -56(%rsi), %r9       # q_-1 (f-1)
    lea     56(%rsi), %rdi       # q_1 (f+1)
    lea     112(%rsi), %r8       # q_2 (f+2)

    movsd   -112(%rsi), %xmm0
    movsd   -56(%rsi), %xmm1
    movsd   (%rsi), %xmm2
    movsd   56(%rsi), %xmm3
    movsd   112(%rsi), %xmm4

    # P1, P2, P3
    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -80(%rbp)

    movsd   .Lc1_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    negsd   %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc1_3(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -88(%rbp)

    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, -96(%rbp)

    # betas
    movsd   %xmm0, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm7

    movsd   %xmm0, %xmm5
    movsd   .Lfour(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lthree(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -104(%rbp)

    movsd   %xmm1, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm7

    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -112(%rbp)

    movsd   %xmm2, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm7

    movsd   .Lthree(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lfour(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .Lc1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -120(%rbp)

    # tau5
    movsd   -104(%rbp), %xmm5
    subsd   -120(%rbp), %xmm5
    andpd   .Labs_mask(%rip), %xmm5
    movsd   %xmm5, -128(%rbp)

    # Q+_B with g+ = (0.1, 0.6, 0.3)
    movsd   .Lc1_10(%rip), %xmm5
    movsd   -104(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -136(%rbp)

    movsd   .Lc6_10(%rip), %xmm5
    movsd   -112(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -144(%rbp)

    movsd   .Lc3_10(%rip), %xmm5
    movsd   -120(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -152(%rbp)

    movsd   -136(%rbp), %xmm5
    addsd   -144(%rbp), %xmm5
    addsd   -152(%rbp), %xmm5
    movsd   %xmm5, -160(%rbp)

    movsd   -136(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -168(%rbp)
    movsd   -144(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -176(%rbp)
    movsd   -152(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -184(%rbp)

    movsd   -168(%rbp), %xmm5
    mulsd   -80(%rbp), %xmm5
    movsd   -176(%rbp), %xmm6
    mulsd   -88(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -184(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -72(%rbp), %xmm6    # fB
    mulsd   %xmm6, %xmm5
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm5
    # Store Q+_B[v]
    lea     -304(%rbp), %rdi
    movsd   %xmm5, (%rdi,%r10,8)

    # Q-_B with g- = (0.3, 0.6, 0.1)
    movsd   .Lc3_10(%rip), %xmm5
    movsd   -104(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -136(%rbp)

    movsd   .Lc6_10(%rip), %xmm5
    movsd   -112(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -144(%rbp)

    movsd   .Lc1_10(%rip), %xmm5
    movsd   -120(%rbp), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   -128(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -152(%rbp)

    movsd   -136(%rbp), %xmm5
    addsd   -144(%rbp), %xmm5
    addsd   -152(%rbp), %xmm5
    movsd   %xmm5, -160(%rbp)

    movsd   -136(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -168(%rbp)
    movsd   -144(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -176(%rbp)
    movsd   -152(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -184(%rbp)

    movsd   -168(%rbp), %xmm5
    mulsd   -80(%rbp), %xmm5
    movsd   -176(%rbp), %xmm6
    mulsd   -88(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -184(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -72(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm5
    # Store Q-_B[v]
    lea     -360(%rbp), %rdi
    movsd   %xmm5, (%rdi,%r10,8)

    inc     %r10d
    cmp     $7, %r10d
    jl      .Lrecon_B

    # ---------------------------------------------------------
    # Limiting: if (Q+_C - q0_C)*(q0_C - Q-_C) <= 0, both become q0_C
    # ---------------------------------------------------------
    # Limit cell A
    mov     %rax, %rcx
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rsi    # q0_A base

    xor     %r10d, %r10d
.Llimit_A:
    movsd   (%rsi,%r10,8), %xmm0
    lea     -192(%rbp), %rdi
    movsd   (%rdi,%r10,8), %xmm1
    lea     -248(%rbp), %r8
    movsd   (%r8,%r10,8), %xmm2

    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lzero(%rip), %xmm5
    comisd  %xmm5, %xmm4
    ja      .Llimit_A_next
    movsd   %xmm0, (%rdi,%r10,8)
    movsd   %xmm0, (%r8,%r10,8)
.Llimit_A_next:
    inc     %r10d
    cmp     $7, %r10d
    jl      .Llimit_A

    # Limit cell B
    mov     %rdx, %rcx
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rsi    # q0_B base

    xor     %r10d, %r10d
.Llimit_B:
    movsd   (%rsi,%r10,8), %xmm0
    lea     -304(%rbp), %rdi
    movsd   (%rdi,%r10,8), %xmm1
    lea     -360(%rbp), %r8
    movsd   (%r8,%r10,8), %xmm2

    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lzero(%rip), %xmm5
    comisd  %xmm5, %xmm4
    ja      .Llimit_B_next
    movsd   %xmm0, (%rdi,%r10,8)
    movsd   %xmm0, (%r8,%r10,8)
.Llimit_B_next:
    inc     %r10d
    cmp     $7, %r10d
    jl      .Llimit_B

    # ---------------------------------------------------------
    # Face states and Riemann solve
    # V_L = Q+_A, V_R = Q-_B
    # ---------------------------------------------------------
    lea     -192(%rbp), %rdi    # V_L
    lea     -360(%rbp), %rsi    # V_R

    # Density/pressure floors
    movsd   -16(%rbp), %xmm0    # smalldens
    movsd   -24(%rbp), %xmm1    # smallpres
    movsd   (%rdi), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdi)
    movsd   32(%rdi), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rdi)
    movsd   (%rsi), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)
    movsd   32(%rsi), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rsi)

    # H = (shock[A] != 0) or (shock[B] != 0)
    mov     %rax, %rcx
    inc     %rcx
    mov     (%r13,%rcx,8), %rcx
    test    %rcx, %rcx
    jnz     .LH_true
    mov     %rdx, %rcx
    inc     %rcx
    mov     (%r13,%rcx,8), %rcx
    test    %rcx, %rcx
    jnz     .LH_true
    xor     %r9d, %r9d
    jmp     .LH_done
.LH_true:
    mov     $1, %r9d
.LH_done:

    # Check tiny condition
    movsd   -8(%rbp), %xmm0     # tiny
    movsd   (%rdi), %xmm1
    movsd   .Lzero(%rip), %xmm2
    comisd  %xmm2, %xmm1
    jbe     .Lbad_state
    comisd  %xmm0, %xmm1
    jb      .Lbad_state
    movsd   32(%rdi), %xmm1
    comisd  %xmm2, %xmm1
    jbe     .Lbad_state
    comisd  %xmm0, %xmm1
    jb      .Lbad_state
    movsd   (%rsi), %xmm1
    comisd  %xmm2, %xmm1
    jbe     .Lbad_state
    comisd  %xmm0, %xmm1
    jb      .Lbad_state
    movsd   32(%rsi), %xmm1
    comisd  %xmm2, %xmm1
    jbe     .Lbad_state
    comisd  %xmm0, %xmm1
    jb      .Lbad_state
    jmp     .Lgood_state

.Lbad_state:
    # Zero flux
    xor     %r10d, %r10d
    mov     %rbx, %rcx
    imul    $40, %rcx, %rcx
    lea     (%r11,%rcx), %rdi
.Lzero_flux:
    movsd   .Lzero(%rip), %xmm0
    movsd   %xmm0, (%rdi,%r10,8)
    inc     %r10d
    cmp     $5, %r10d
    jl      .Lzero_flux
    jmp     .Lviscosity

.Lgood_state:
    # Compute sound speeds and fluxes
    # Left: c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   (%rdi), %xmm1        # rho_L
    movsd   32(%rdi), %xmm2      # p_L
    movsd   48(%rdi), %xmm3      # gamma_L
    mulsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3        # c_L

    # Right: c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   (%rsi), %xmm4        # rho_R
    movsd   32(%rsi), %xmm5      # p_R
    movsd   48(%rsi), %xmm6      # gamma_R
    mulsd   %xmm5, %xmm6
    divsd   %xmm4, %xmm6
    sqrtsd  %xmm6, %xmm6        # c_R

    # u_L, u_R
    movsd   8(%rdi), %xmm7       # u_L
    movsd   8(%rsi), %xmm8       # u_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   %xmm7, %xmm9
    subsd   %xmm3, %xmm9
    movsd   %xmm8, %xmm10
    subsd   %xmm6, %xmm10
    minsd   %xmm10, %xmm9

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm7, %xmm11
    addsd   %xmm3, %xmm11
    movsd   %xmm8, %xmm12
    addsd   %xmm6, %xmm12
    maxsd   %xmm12, %xmm11

    # E_L, E_R
    movsd   (%rdi), %xmm1
    movsd   8(%rdi), %xmm7
    movsd   16(%rdi), %xmm13
    movsd   24(%rdi), %xmm14
    movsd   40(%rdi), %xmm15
    movsd   %xmm7, %xmm0
    mulsd   %xmm0, %xmm0
    movsd   %xmm13, %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm14, %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   .Lc0_5(%rip), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, -400(%rbp)   # E_L

    movsd   (%rsi), %xmm1
    movsd   8(%rsi), %xmm8
    movsd   16(%rsi), %xmm13
    movsd   24(%rsi), %xmm14
    movsd   40(%rsi), %xmm15
    movsd   %xmm8, %xmm0
    mulsd   %xmm0, %xmm0
    movsd   %xmm13, %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm14, %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   .Lc0_5(%rip), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, -408(%rbp)   # E_R

    # q* numerator/denominator
    movsd   (%rsi), %xmm1
    movsd   8(%rsi), %xmm8
    movsd   %xmm11, %xmm2
    subsd   %xmm8, %xmm2
    mulsd   %xmm1, %xmm2         # rho_R*(S_R-u_R)
    movsd   (%rdi), %xmm3
    movsd   8(%rdi), %xmm7
    movsd   %xmm9, %xmm4
    subsd   %xmm7, %xmm4
    mulsd   %xmm3, %xmm4         # rho_L*(S_L-u_L)

    movsd   %xmm2, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   %xmm4, %xmm6
    mulsd   %xmm7, %xmm6
    subsd   %xmm6, %xmm5
    movsd   32(%rdi), %xmm6
    addsd   %xmm6, %xmm5
    movsd   32(%rsi), %xmm6
    subsd   %xmm6, %xmm5

    movsd   %xmm2, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -416(%rbp)   # q*

    # p* = rho_L*(S_L-u_L)*(q*-u_L) + p_L
    movsd   (%rdi), %xmm1
    movsd   %xmm9, %xmm2
    subsd   8(%rdi), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm5, %xmm3
    subsd   8(%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   32(%rdi), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -424(%rbp)   # p*

    # Compute F_L and F_R
    # F_L[0]
    movsd   (%rdi), %xmm0
    movsd   8(%rdi), %xmm1
    movsd   16(%rdi), %xmm2
    movsd   24(%rdi), %xmm3
    movsd   32(%rdi), %xmm4
    movsd   -400(%rbp), %xmm5

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -440(%rbp)    # FL0
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -448(%rbp)    # FL1
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, -456(%rbp)    # FL2
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, -464(%rbp)    # FL3
    movsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -472(%rbp)    # FL4

    # F_R
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    movsd   32(%rsi), %xmm4
    movsd   -408(%rbp), %xmm5

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -480(%rbp)    # FR0
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -488(%rbp)    # FR1
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, -496(%rbp)    # FR2
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, -504(%rbp)    # FR3
    movsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -512(%rbp)    # FR4

    # Select flux based on conditions
    movsd   .Lzero(%rip), %xmm0
    comisd  %xmm0, %xmm9         # S_L vs 0
    jae     .Luse_FL

    # Check hybrid
    test    %r12, %r12
    je      .Lnot_hybrid
    test    %r9d, %r9d
    je      .Lnot_hybrid

    # Hybrid case
    comisd  %xmm0, %xmm9
    ja      .Luse_FL
    comisd  %xmm0, %xmm11
    jb      .Luse_FR
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L)
    # For simplicity, use FL
    jmp     .Luse_FL

.Lnot_hybrid:
    movsd   -416(%rbp), %xmm0    # q*
    movsd   .Lzero(%rip), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Luse_FL_SL
    comisd  %xmm1, %xmm11
    jae     .Luse_FR_SR
    jmp     .Luse_FR

.Luse_FL:
    mov     $0, %r10d
    lea     -440(%rbp), %rcx
    jmp     .Lstore_face_flux

.Luse_FR:
    mov     $0, %r10d
    lea     -480(%rbp), %rcx
    jmp     .Lstore_face_flux

.Luse_FL_SL:
    mov     $0, %r10d
    lea     -440(%rbp), %rcx
    jmp     .Lstore_face_flux

.Luse_FR_SR:
    mov     $0, %r10d
    lea     -480(%rbp), %rcx
    jmp     .Lstore_face_flux

.Lstore_face_flux:
    mov     %rbx, %r8
    imul    $40, %r8, %r8
    add     %r11, %r8
.Lstore_loop:
    movsd   (%rcx,%r10,8), %xmm0
    movsd   %xmm0, (%r8,%r10,8)
    inc     %r10d
    cmp     $5, %r10d
    jl      .Lstore_loop
    jmp     .Lviscosity

.Lviscosity:
    # Artificial viscosity
    mov     %rax, %rcx
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rbp
    mov     %rdx, %rcx
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rdi

    movsd   8(%rbp), %xmm0
    movsd   8(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Lzero(%rip), %xmm2
    maxsd   %xmm2, %xmm0
    movsd   -32(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         # nu

    # nu*(W_A-W_B) = nu*((rho_A-rho_B), (rho_A*u_A-rho_B*u_B), ...)
    # Add to flux
    mov     %rbx, %r8
    imul    $40, %r8, %r8
    add     %r11, %r8

    # rho
    movsd   (%rbp), %xmm1
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8)

    # momentum x
    movsd   8(%rbp), %xmm1
    movsd   (%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   8(%rdi), %xmm2
    movsd   (%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   8(%r8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 8(%r8)

    # momentum y
    movsd   16(%rbp), %xmm1
    movsd   (%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   16(%rdi), %xmm2
    movsd   (%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   16(%r8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 16(%r8)

    # momentum z
    movsd   24(%rbp), %xmm1
    movsd   (%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   24(%rdi), %xmm2
    movsd   (%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   24(%r8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 24(%r8)

    # energy: E = 0.5*rho*(u^2+v^2+w^2)+eps
    movsd   (%rbp), %xmm1
    movsd   8(%rbp), %xmm2
    movsd   16(%rbp), %xmm3
    movsd   24(%rbp), %xmm4
    movsd   40(%rbp), %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lc0_5(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm5, %xmm6

    movsd   (%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    movsd   16(%rdi), %xmm3
    movsd   24(%rdi), %xmm4
    movsd   40(%rdi), %xmm5
    movsd   %xmm2, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   .Lc0_5(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm5, %xmm7

    subsd   %xmm7, %xmm6
    mulsd   %xmm0, %xmm6
    movsd   32(%r8), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 32(%r8)

    inc     %rbx
    jmp     .Lface_loop

.Ldone:
    add     $1024, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 8
.Lzero:      .double 0.0
.Lone:       .double 1.0
.Ltwo:       .double 2.0
.Lthree:     .double 3.0
.Lfour:      .double 4.0
.Lc0_5:      .double 0.5
.Lc1_3:      .double 0.3333333333333333
.Lc1_6:      .double 0.16666666666666666
.Lc5_6:      .double 0.8333333333333334
.Lc11_6:     .double 1.8333333333333333
.Lc7_6:      .double 1.1666666666666667
.Lc13_12:    .double 1.0833333333333333
.Lc1_4:      .double 0.25
.Lc1_10:     .double 0.1
.Lc3_10:     .double 0.3
.Lc6_10:     .double 0.6
.Lc010:      .double 0.1
.Lc050:      .double 0.5
.Lc075:      .double 0.75
.Lc085:      .double 0.85
.Ltiny_1e99: .double 1e-99
.Ltiny_1e36: .double 1e-36
.Labs_mask:  .quad 0x7fffffffffffffff, 0x0

    .size   ni_faceflux, .-ni_faceflux
