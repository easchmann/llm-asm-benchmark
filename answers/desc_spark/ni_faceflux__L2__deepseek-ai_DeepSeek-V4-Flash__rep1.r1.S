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
    sub     $256, %rsp

    # Save scalar arguments
    movsd   %xmm0, -8(%rbp)      # tiny
    movsd   %xmm1, -16(%rbp)     # smalldens
    movsd   %xmm2, -24(%rbp)     # smallpres
    movsd   %xmm3, -32(%rbp)     # cvisc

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
    # Helper: compute flattening fC for cell C = -1..n
    # We'll compute for A and B separately
    # ---------------------------------------------------------

    # --- Compute fA for cell A ---
    mov     %rax, %rcx            # c = A
    # q indices: c-2, c-1, c, c+1, c+2
    mov     %rcx, %r10
    sub     $2, %r10
    imul    $56, %r10, %r10
    add     %r14, %r10           # q + 7*(c-2)
    movsd   32(%r10), %xmm4      # p_{c-2}
    lea     56(%r10), %r9
    movsd   32(%r9), %xmm5       # p_{c-1}
    lea     56(%r9), %r8
    movsd   32(%r8), %xmm6       # p_c
    lea     56(%r8), %rdi
    movsd   32(%rdi), %xmm7      # p_{c+1}
    lea     56(%rdi), %rsi
    movsd   32(%rsi), %xmm8      # p_{c+2}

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
    movsd   %xmm19, .LfA_local(%rip)
    jmp     .LfA_done
.LfA_one:
    movsd   .Lone(%rip), %xmm20
    movsd   %xmm20, .LfA_local(%rip)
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
    movsd   %xmm19, .LfB_local(%rip)
    jmp     .LfB_done
.LfB_one:
    movsd   .Lone(%rip), %xmm20
    movsd   %xmm20, .LfB_local(%rip)
.LfB_done:

    # ---------------------------------------------------------
    # Reconstruction: We need Q+_A, Q-_B (face states)
    # Also need Q-_A, Q+_B for limiting
    # We'll compute all four: QplusA, QminusA, QplusB, QminusB
    # Store in local arrays
    # ---------------------------------------------------------

    # Reconstruct for cell A (C = f-1)
    # Uses cells f-3, f-2, f-1, f, f+1
    # Cell A = f-1, so q_-2=f-3, q_-1=f-2, q_0=A=f-1, q_1=B=f, q_2=f+1
    
    # For Q+_A: use g+ = (0.1, 0.6, 0.3)
    # For Q-_A: use g- = (0.3, 0.6, 0.1)
    
    # We'll loop over 7 variables
    xor     %r10d, %r10d         # variable index

.Lrecon_A:
    # v = r10d
    # For cell A = f-1:
    # cell indices: c-2=f-3, c-1=f-2, c=A=f-1, c+1=B=f, c+2=f+1
    # q index = 7*i + v
    # Get pointer to q[7*(f-1)+v]
    mov     %rax, %rcx           # A = f-1
    imul    $7, %rcx, %rcx
    add     %r10, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rbp    # q0_A pointer
    # q_-2 = f-3
    lea     -112(%rbp), %r8
    # q_-1 = f-2
    lea     -56(%rbp), %r9
    # q_0 = A
    # q_1 = f
    lea     56(%rbp), %rdi
    # q_2 = f+1
    lea     112(%rbp), %rsi

    movsd   (%r8), %xmm0         # q_-2
    movsd   (%r9), %xmm1         # q_-1
    movsd   (%rbp), %xmm2        # q_0
    movsd   (%rdi), %xmm3        # q_1
    movsd   (%rsi), %xmm4        # q_2

    # Compute P1, P2, P3 (same for both + and -)
    # P1 = 1/3 q_-2 - 7/6 q_-1 + 11/6 q_0
    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, .LP1(%rip)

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
    movsd   %xmm5, .LP2(%rip)

    # P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2
    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, .LP3(%rip)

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
    movsd   %xmm7, .Lbeta1(%rip)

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
    movsd   %xmm7, .Lbeta2(%rip)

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
    movsd   %xmm7, .Lbeta3(%rip)

    # tau5 = |beta1 - beta3|
    movsd   .Lbeta1(%rip), %xmm5
    subsd   .Lbeta3(%rip), %xmm5
    andpd   .Labs_mask(%rip), %xmm5
    movsd   %xmm5, .Ltau5(%rip)

    # Compute Q+_A with g+ = (0.1, 0.6, 0.3)
    # alpha_k = g_k * (1 + tau5/(beta_k + 1e-36))
    # omega_k = alpha_k / sum(alpha)
    movsd   .Lc1_10(%rip), %xmm5
    movsd   .Lbeta1(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha1(%rip)

    movsd   .Lc6_10(%rip), %xmm5
    movsd   .Lbeta2(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha2(%rip)

    movsd   .Lc3_10(%rip), %xmm5
    movsd   .Lbeta3(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha3(%rip)

    # sum = alpha1+alpha2+alpha3
    movsd   .Lalpha1(%rip), %xmm5
    addsd   .Lalpha2(%rip), %xmm5
    addsd   .Lalpha3(%rip), %xmm5
    movsd   %xmm5, .Lsum_alpha(%rip)

    # omega = alpha / sum
    movsd   .Lalpha1(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega1(%rip)
    movsd   .Lalpha2(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega2(%rip)
    movsd   .Lalpha3(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega3(%rip)

    # qplus = fA * (omega1*P1 + omega2*P2 + omega3*P3) + (1-fA)*q0
    movsd   .Lomega1(%rip), %xmm5
    mulsd   .LP1(%rip), %xmm5
    movsd   .Lomega2(%rip), %xmm6
    mulsd   .LP2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lomega3(%rip), %xmm6
    mulsd   .LP3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LfA_local(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm5
    # Store Q+_A[v]
    lea     .LQplusA(%rip), %rdi
    movsd   %xmm5, (%rdi,%r10,8)

    # Compute Q-_A with g- = (0.3, 0.6, 0.1)
    # For Q-, we use M1,M2,M3 but the formulas are the same as P1,P2,P3
    # (the spec uses M_k which are the same polynomials, just different weights)
    # So reuse P1,P2,P3
    movsd   .Lc3_10(%rip), %xmm5
    movsd   .Lbeta1(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha1(%rip)

    movsd   .Lc6_10(%rip), %xmm5
    movsd   .Lbeta2(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha2(%rip)

    movsd   .Lc1_10(%rip), %xmm5
    movsd   .Lbeta3(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha3(%rip)

    movsd   .Lalpha1(%rip), %xmm5
    addsd   .Lalpha2(%rip), %xmm5
    addsd   .Lalpha3(%rip), %xmm5
    movsd   %xmm5, .Lsum_alpha(%rip)

    movsd   .Lalpha1(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega1(%rip)
    movsd   .Lalpha2(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega2(%rip)
    movsd   .Lalpha3(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega3(%rip)

    # qminus = fA * (omega1*P1 + omega2*P2 + omega3*P3) + (1-fA)*q0
    movsd   .Lomega1(%rip), %xmm5
    mulsd   .LP1(%rip), %xmm5
    movsd   .Lomega2(%rip), %xmm6
    mulsd   .LP2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lomega3(%rip), %xmm6
    mulsd   .LP3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LfA_local(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm5
    # Store Q-_A[v]
    lea     .LQminusA(%rip), %rdi
    movsd   %xmm5, (%rdi,%r10,8)

    inc     %r10d
    cmp     $7, %r10d
    jl      .Lrecon_A

    # ---------------------------------------------------------
    # Reconstruct for cell B (C = f)
    # Uses cells f-2, f-1, f, f+1, f+2
    # ---------------------------------------------------------
    xor     %r10d, %r10d

.Lrecon_B:
    mov     %rdx, %rcx           # B = f
    imul    $7, %rcx, %rcx
    add     %r10, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rbp    # q0_B pointer
    # q_-2 = f-2
    lea     -112(%rbp), %r8
    # q_-1 = f-1
    lea     -56(%rbp), %r9
    # q_1 = f+1
    lea     56(%rbp), %rdi
    # q_2 = f+2
    lea     112(%rbp), %rsi

    movsd   (%r8), %xmm0         # q_-2
    movsd   (%r9), %xmm1         # q_-1
    movsd   (%rbp), %xmm2        # q_0 = B
    movsd   (%rdi), %xmm3        # q_1
    movsd   (%rsi), %xmm4        # q_2

    # Compute P1, P2, P3
    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, .LP1(%rip)

    movsd   .Lc1_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    negsd   %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc1_3(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, .LP2(%rip)

    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, .LP3(%rip)

    # Compute betas (same formulas)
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
    movsd   %xmm7, .Lbeta1(%rip)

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
    movsd   %xmm7, .Lbeta2(%rip)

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
    movsd   %xmm7, .Lbeta3(%rip)

    movsd   .Lbeta1(%rip), %xmm5
    subsd   .Lbeta3(%rip), %xmm5
    andpd   .Labs_mask(%rip), %xmm5
    movsd   %xmm5, .Ltau5(%rip)

    # Q+_B with g+ = (0.1, 0.6, 0.3)
    movsd   .Lc1_10(%rip), %xmm5
    movsd   .Lbeta1(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha1(%rip)

    movsd   .Lc6_10(%rip), %xmm5
    movsd   .Lbeta2(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha2(%rip)

    movsd   .Lc3_10(%rip), %xmm5
    movsd   .Lbeta3(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha3(%rip)

    movsd   .Lalpha1(%rip), %xmm5
    addsd   .Lalpha2(%rip), %xmm5
    addsd   .Lalpha3(%rip), %xmm5
    movsd   %xmm5, .Lsum_alpha(%rip)

    movsd   .Lalpha1(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega1(%rip)
    movsd   .Lalpha2(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega2(%rip)
    movsd   .Lalpha3(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega3(%rip)

    # qplus = fB * ... + (1-fB)*q0
    movsd   .Lomega1(%rip), %xmm5
    mulsd   .LP1(%rip), %xmm5
    movsd   .Lomega2(%rip), %xmm6
    mulsd   .LP2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lomega3(%rip), %xmm6
    mulsd   .LP3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LfB_local(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm5
    # Store Q+_B[v]
    lea     .LQplusB(%rip), %rdi
    movsd   %xmm5, (%rdi,%r10,8)

    # Q-_B with g- = (0.3, 0.6, 0.1)
    movsd   .Lc3_10(%rip), %xmm5
    movsd   .Lbeta1(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha1(%rip)

    movsd   .Lc6_10(%rip), %xmm5
    movsd   .Lbeta2(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha2(%rip)

    movsd   .Lc1_10(%rip), %xmm5
    movsd   .Lbeta3(%rip), %xmm6
    addsd   .Ltiny_1e36(%rip), %xmm6
    movsd   .Ltau5(%rip), %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lone(%rip), %xmm6
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, .Lalpha3(%rip)

    movsd   .Lalpha1(%rip), %xmm5
    addsd   .Lalpha2(%rip), %xmm5
    addsd   .Lalpha3(%rip), %xmm5
    movsd   %xmm5, .Lsum_alpha(%rip)

    movsd   .Lalpha1(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega1(%rip)
    movsd   .Lalpha2(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega2(%rip)
    movsd   .Lalpha3(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, .Lomega3(%rip)

    movsd   .Lomega1(%rip), %xmm5
    mulsd   .LP1(%rip), %xmm5
    movsd   .Lomega2(%rip), %xmm6
    mulsd   .LP2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lomega3(%rip), %xmm6
    mulsd   .LP3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LfB_local(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm5
    # Store Q-_B[v]
    lea     .LQminusB(%rip), %rdi
    movsd   %xmm5, (%rdi,%r10,8)

    inc     %r10d
    cmp     $7, %r10d
    jl      .Lrecon_B

    # ---------------------------------------------------------
    # Limiting: for cells A and B
    # if (Q+_C - q0_C)*(q0_C - Q-_C) <= 0, both become q0_C
    # ---------------------------------------------------------
    # Limit cell A
    mov     %rax, %rcx           # A
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rbp    # q0_A base

    xor     %r10d, %r10d
.Llimit_A:
    movsd   (%rbp,%r10,8), %xmm0   # q0_A[v]
    lea     .LQplusA(%rip), %rdi
    movsd   (%rdi,%r10,8), %xmm1   # Q+_A[v]
    lea     .LQminusA(%rip), %rsi
    movsd   (%rsi,%r10,8), %xmm2   # Q-_A[v]

    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3           # (Q+ - q0)
    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4           # (q0 - Q-)
    mulsd   %xmm3, %xmm4
    movsd   .Lzero(%rip), %xmm5
    comisd  %xmm5, %xmm4
    ja      .Llimit_A_next
    # Set both to q0
    movsd   %xmm0, (%rdi,%r10,8)
    movsd   %xmm0, (%rsi,%r10,8)
.Llimit_A_next:
    inc     %r10d
    cmp     $7, %r10d
    jl      .Llimit_A

    # Limit cell B
    mov     %rdx, %rcx           # B
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rbp    # q0_B base

    xor     %r10d, %r10d
.Llimit_B:
    movsd   (%rbp,%r10,8), %xmm0   # q0_B[v]
    lea     .LQplusB(%rip), %rdi
    movsd   (%rdi,%r10,8), %xmm1   # Q+_B[v]
    lea     .LQminusB(%rip), %rsi
    movsd   (%rsi,%r10,8), %xmm2   # Q-_B[v]

    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lzero(%rip), %xmm5
    comisd  %xmm5, %xmm4
    ja      .Llimit_B_next
    movsd   %xmm0, (%rdi,%r10,8)
    movsd   %xmm0, (%rsi,%r10,8)
.Llimit_B_next:
    inc     %r10d
    cmp     $7, %r10d
    jl      .Llimit_B

    # ---------------------------------------------------------
    # Face states: V_L = Q+_A, V_R = Q-_B
    # Apply density/pressure floor
    # ---------------------------------------------------------
    lea     .LQplusA(%rip), %rdi
    lea     .LQminusB(%rip), %rsi
    movsd   -16(%rbp), %xmm0    # smalldens
    movsd   -24(%rbp), %xmm1    # smallpres

    # Density floor for V_L
    movsd   (%rdi), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdi)
    # Pressure floor for V_L (index 4)
    movsd   32(%rdi), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rdi)

    # Density floor for V_R
    movsd   (%rsi), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)
    # Pressure floor for V_R
    movsd   32(%rsi), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rsi)

    # ---------------------------------------------------------
    # H = (shock[A] != 0) or (shock[B] != 0)
    # shock index: shock[i+1] for cell i
    # ---------------------------------------------------------
    mov     %rax, %rcx           # A = f-1, shock index = A+1 = f
    inc     %rcx
    mov     (%r13,%rcx,8), %rcx
    test    %rcx, %rcx
    jnz     .LH_true
    mov     %rdx, %rcx           # B = f, shock index = B+1 = f+1
    inc     %rcx
    mov     (%r13,%rcx,8), %rcx
    test    %rcx, %rcx
    jnz     .LH_true
    xor     %r9d, %r9d           # H = false
    jmp     .LH_done
.LH_true:
    mov     $1, %r9d            # H = true
.LH_done:

    # ---------------------------------------------------------
    # Riemann solve for face f
    # ---------------------------------------------------------
    # Check if (0 < rho_s < tau) or (0 < p_s < tau) for either side
    movsd   -8(%rbp), %xmm0     # tiny (tau)
    lea     .LQplusA(%rip), %rdi
    lea     .LQminusB(%rip), %rsi

    # Check left density
    movsd   (%rdi), %xmm1
    movsd   .Lzero(%rip), %xmm2
    comisd  %xmm2, %xmm1
    jbe     .Lbad_state
    comisd  %xmm0, %xmm1
    jb      .Lbad_state
    # Check left pressure
    movsd   32(%rdi), %xmm1
    comisd  %xmm2, %xmm1
    jbe     .Lbad_state
    comisd  %xmm0, %xmm1
    jb      .Lbad_state
    # Check right density
    movsd   (%rsi), %xmm1
    comisd  %xmm2, %xmm1
    jbe     .Lbad_state
    comisd  %xmm0, %xmm1
    jb      .Lbad_state
    # Check right pressure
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
    # Compute speeds of sound
    # Left: gamma_L * p_L / rho_L
    movsd   (%rdi), %xmm1        # rho_L
    movsd   32(%rdi), %xmm2      # p_L
    movsd   48(%rdi), %xmm3      # gamma_L
    mulsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3        # c_L

    # Right
    movsd   (%rsi), %xmm4        # rho_R
    movsd   32(%rsi), %xmm5      # p_R
    movsd   48(%rsi), %xmm6      # gamma_R
    mulsd   %xmm5, %xmm6
    divsd   %xmm4, %xmm6
    sqrtsd  %xmm6, %xmm6        # c_R

    # u_L = Q+_A[1], u_R = Q-_B[1]
    movsd   8(%rdi), %xmm7       # u_L
    movsd   8(%rsi), %xmm8       # u_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   %xmm7, %xmm9
    subsd   %xmm3, %xmm9         # u_L - c_L
    movsd   %xmm8, %xmm10
    subsd   %xmm6, %xmm10        # u_R - c_R
    minsd   %xmm10, %xmm9        # S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm7, %xmm11
    addsd   %xmm3, %xmm11        # u_L + c_L
    movsd   %xmm8, %xmm12
    addsd   %xmm6, %xmm12        # u_R + c_R
    maxsd   %xmm12, %xmm11       # S_R

    # Compute E_s = 0.5*rho*|u|^2 + eps
    # Left
    movsd   (%rdi), %xmm1        # rho_L
    movsd   8(%rdi), %xmm7       # u_L
    movsd   16(%rdi), %xmm13     # v_L
    movsd   24(%rdi), %xmm14     # w_L
    movsd   40(%rdi), %xmm15     # eps_L
    # |u|^2 = u^2+v^2+w^2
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
    addsd   %xmm15, %xmm0        # E_L
    movsd   %xmm0, .LE_L(%rip)

    # Right
    movsd   (%rsi), %xmm1        # rho_R
    movsd   8(%rsi), %xmm8       # u_R
    movsd   16(%rsi), %xmm13     # v_R
    movsd   24(%rsi), %xmm14     # w_R
    movsd   40(%rsi), %xmm15     # eps_R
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
    addsd   %xmm15, %xmm0        # E_R
    movsd   %xmm0, .LE_R(%rip)

    # Compute q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R)
    #        / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    movsd   (%rsi), %xmm1        # rho_R
    movsd   8(%rsi), %xmm8       # u_R
    movsd   %xmm11, %xmm2
    subsd   %xmm8, %xmm2         # S_R - u_R
    mulsd   %xmm1, %xmm2         # rho_R*(S_R-u_R)
    movsd   (%rdi), %xmm3        # rho_L
    movsd   8(%rdi), %xmm7       # u_L
    movsd   %xmm9, %xmm4
    subsd   %xmm7, %xmm4         # S_L - u_L
    mulsd   %xmm3, %xmm4         # rho_L*(S_L-u_L)
    # numerator = rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R
    movsd   %xmm2, %xmm5
    mulsd   %xmm8, %xmm5         # rho_R*u_R*(S_R-u_R)
    movsd   %xmm4, %xmm6
    mulsd   %xmm7, %xmm6         # rho_L*u_L*(S_L-u_L)
    subsd   %xmm6, %xmm5
    movsd   32(%rdi), %xmm6      # p_L
    addsd   %xmm6, %xmm5
    movsd   32(%rsi), %xmm6      # p_R
    subsd   %xmm6, %xmm5         # numerator
    # denominator = rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
    movsd   %xmm2, %xmm4
    subsd   %xmm4, %xmm4
    movaps  %xmm2, %xmm6
    subsd   %xmm4, %xmm6         # (use: rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    divsd   %xmm6, %xmm5         # q*
    movsd   %xmm5, .Lqstar(%rip)

    # Compute p* = rho_L * (S_L - u_L) * (q* - u_L) + p_L
    movsd   (%rdi), %xmm1        # rho_L
    movsd   %xmm9, %xmm2
    subsd   8(%rdi), %xmm2       # S_L-u_L
    mulsd   %xmm1, %xmm2
    movsd   %xmm5, %xmm3
    subsd   8(%rdi), %xmm3       # q* - u_L
    mulsd   %xmm3, %xmm2
    movsd   32(%rdi), %xmm3      
    addsd   %xmm3, %xmm2         # p*
    movsd   %xmm2, .Lpstar(%rip)

    # Compute N_s = S_s - u_s, D_s = S_s - q*
    # Left
    movsd   %xmm9, %xmm1
    subsd   8(%rdi), %xmm1       # N_L = S_L - u_L
    movsd   %xmm9, %xmm2
    subsd   %xmm5, %xmm2         # D_L = S_L - q*
    # Right
    movsd   %xmm11, %xmm3
    subsd   8(%rsi), %xmm3       # N_R = S_R - u_R
    movsd   %xmm11, %xmm4
    subsd   %xmm5, %xmm4         # D_R = S_R - q*

    # Compute U*_L and U*_R
    # U*_L = (rho_L*N_L/D_L, (rho_L*N_L/D_L)*q*, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L,
    #         (E_L*N_L + p*q* - p_L*u_L)/D_L)
    movsd   (%rdi), %xmm6        # rho_L
    mulsd   %xmm1, %xmm6         # rho_L*N_L
    divsd   %xmm2, %xmm6         # /D_L = rho_star_L
    movsd   %xmm6, .LrhoStarL(%rip)
    # momentum_x = rho_star * q*
    movsd   %xmm6, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   %xmm7, .LmutL(%rip)
    # momentum_y = rho_star * v_L
    movsd   %xmm6, %xmm7
    mulsd   16(%rdi), %xmm7
    movsd   %xmm7, .LmvtL(%rip)
    # momentum_z = rho_star * w_L
    movsd   %xmm6, %xmm7
    mulsd   24(%rdi), %xmm7
    movsd   %xmm7, .LmwtL(%rip)
    # energy = (E_L*N_L + p*q* - p_L*u_L)/D_L
    movsd   .LE_L(%rip), %xmm7
    mulsd   %xmm1, %xmm7         # E_L*N_L
    movsd   .Lpstar(%rip), %xmm8
    mulsd   %xmm5, %xmm8         # p*q*
    addsd   %xmm8, %xmm7
    movsd   32(%rdi), %xmm8
    mulsd   8(%rdi), %xmm8       # p_L*u_L
    subsd   %xmm8, %xmm7
    divsd   %xmm2, %xmm7
    movsd   %xmm7, .LEtL(%rip)

    # U*_R
    movsd   (%rsi), %xmm6
    mulsd   %xmm3, %xmm6
    divsd   %xmm4, %xmm6
    movsd   %xmm6, .LrhoStarR(%rip)
    movsd   %xmm6, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   %xmm7, .LmutR(%rip)
    movsd   %xmm6, %xmm7
    mulsd   16(%rsi), %xmm7
    movsd   %xmm7, .LmvtR(%rip)
    movsd   %xmm6, %xmm7
    mulsd   24(%rsi), %xmm7
    movsd   %xmm7, .LmwtR(%rip)
    movsd   .LE_R(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    movsd   .Lpstar(%rip), %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm7
    movsd   32(%rsi), %xmm8
    mulsd   8(%rsi), %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm4, %xmm7
    movsd   %xmm7, .LEtR(%rip)

    # Compute F_L and F_R
    # F_s = (rho_s*u_s, rho_s*u_s^2+p_s, rho_s*u_s*v_s, rho_s*u_s*w_s, (E_s+p_s)*u_s)
    # Left flux
    movsd   (%rdi), %xmm1        # rho_L
    movsd   8(%rdi), %xmm2       # u_L
    movsd   16(%rdi), %xmm13     # v_L
    movsd   24(%rdi), %xmm14     # w_L
    movsd   32(%rdi), %xmm6      # p_L
    movsd   40(%rdi), %xmm15     # eps_L
    # flux[0] = rho*u
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0         # rho*u
    movsd   %xmm0, .LfL0(%rip)
    # flux[1] = rho*u*u + p
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0         # rho*u
    mulsd   %xmm2, %xmm0         # rho*u*u
    addsd   %xmm6, %xmm0         # + p
    movsd   %xmm0, .LfL1(%rip)
    # flux[2] = rho*u*v
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm13, %xmm0
    movsd   %xmm0, .LfL2(%rip)
    # flux[3] = rho*u*w
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, .LfL3(%rip)
    # flux[4] = (E_L + p_L)*u_L
    movsd   .LE_L(%rip), %xmm0
    addsd   %xmm6, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, .LfL4(%rip)

    # Right flux
    movsd   (%rsi), %xmm1        # rho_R
    movsd   8(%rsi), %xmm2       # u_R
    movsd   16(%rsi), %xmm13     # v_R
    movsd   24(%rsi), %xmm14     # w_R
    movsd   32(%rsi), %xmm6      # p_R
    movsd   40(%rsi), %xmm15     # eps_R
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, .LfR0(%rip)
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm6, %xmm0
    movsd   %xmm0, .LfR1(%rip)
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm13, %xmm0
    movsd   %xmm0, .LfR2(%rip)
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, .LfR3(%rip)
    movsd   .LE_R(%rip), %xmm0
    addsd   %xmm6, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, .LfR4(%rip)

    # Determine flux based on wave speeds
    # Check S_L >= 0
    movsd   .Lzero(%rip), %xmm0
    comisd  %xmm0, %xmm9
    jae     .Luse_F_L

    # Check hybrid != 0 and H
    test    %r12, %r12
    je      .Lnot_hybrid
    test    %r9d, %r9d
    je      .Lnot_hybrid

    # Hybrid case
    # Check S_L > 0
    comisd  %xmm0, %xmm9
    ja      .Luse_F_L
    # Check S_R < 0
    comisd  %xmm0, %xmm11
    jb      .Luse_F_R
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L)
    # We'll compute component-wise
    mov     $0, %r10d
.Lhybrid_loop:
    lea     .LfL0(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm0  # F_L
    lea     .LfR0(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm1  # F_R
    lea     .LU_L(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm2  # U_L
    lea     .LU_R(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm3  # U_R
    # numerator = S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)
    movsd   %xmm11, %xmm4
    mulsd   %xmm0, %xmm4          # S_R*F_L
    movsd   %xmm9, %xmm5
    mulsd   %xmm1, %xmm5          # S_L*F_R
    subsd   %xmm5, %xmm4
    movsd   %xmm3, %xmm5
    subsd   %xmm2, %xmm5          # U_R-U_L
    movsd   %xmm9, %xmm6
    mulsd   %xmm11, %xmm6         # S_L*S_R
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4          # numerator
    # denominator = S_R - S_L
    movsd   %xmm11, %xmm5
    subsd   %xmm9, %xmm5
    divsd   %xmm5, %xmm4
    # Store flux component (later as temporary)
    movsd   %xmm4, .Lface_flux(%rip)
    inc     %r10d
    cmp     $5, %r10d
    jl      .Lhybrid_loop
    jmp     .Lstore_face_flux

.Lnot_hybrid:
    # Check q* >= 0
    movsd   .Lqstar(%rip), %xmm0
    movsd   .Lzero(%rip), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Luse_F_L_SL
    # Check S_R >= 0
    comisd  %xmm1, %xmm11
    jae     .Luse_F_R_SR
    jmp     .Luse_F_R

.Luse_F_L:
    # Use F_L
    mov     $0, %r10d
.Lcopy_FL:
    lea     .LfL0(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm0
    lea     .Lface_flux(%rip), %rcx
    movsd   %xmm0, (%rcx,%r10,8)
    inc     %r10d
    cmp     $5, %r10d
    jl      .Lcopy_FL
    jmp     .Lstore_face_flux

.Luse_F_L_SL:
    # F_L + S_L*(U*_L - U_L)
    mov     $0, %r10d
.Lcopy_FLSL:
    lea     .LfL0(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm0  # F_L
    lea     .LUstarL(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm1  # U*_L
    lea     .LU_L(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm2  # U_L
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3          # U*_L - U_L
    movsd   %xmm9, %xmm4
    mulsd   %xmm3, %xmm4          # S_L*(U*_L-U_L)
    addsd   %xmm4, %xmm0
    lea     .Lface_flux(%rip), %rcx
    movsd   %xmm0, (%rcx,%r10,8)
    inc     %r10d
    cmp     $5, %r10d
    jl      .Lcopy_FLSL
    jmp     .Lstore_face_flux

.Luse_F_R_SR:
    # F_R + S_R*(U*_R - U_R)
    mov     $0, %r10d
.Lcopy_FRSR:
    lea     .LfR0(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm0  # F_R
    lea     .LUstarR(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm1  # U*_R
    lea     .LU_R(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm2  # U_R
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3          # U*_R - U_R
    movsd   %xmm11, %xmm4
    mulsd   %xmm3, %xmm4          # S_R*(U*_R-U_R)
    addsd   %xmm4, %xmm0
    lea     .Lface_flux(%rip), %rcx
    movsd   %xmm0, (%rcx,%r10,8)
    inc     %r10d
    cmp     $5, %r10d
    jl      .Lcopy_FRSR
    jmp     .Lstore_face_flux

.Luse_F_R:
    # Use F_R
    mov     $0, %r10d
.Lcopy_FR:
    lea     .LfR0(%rip), %rcx
    movsd   (%rcx,%r10,8), %xmm0
    lea     .Lface_flux(%rip), %rcx
    movsd   %xmm0, (%rcx,%r10,8)
    inc     %r10d
    cmp     $5, %r10d
    jl      .Lcopy_FR

.Lstore_face_flux:
    # Store computed flux to flux[5*f+v]
    mov     %rbx, %rcx
    imul    $40, %rcx, %rcx
    lea     (%r11,%rcx), %rdi
    mov     $0, %r10d
.Lstore_loop:
    lea     .Lface_flux(%rip), %rsi
    movsd   (%rsi,%r10,8), %xmm0
    movsd   %xmm0, (%rdi,%r10,8)
    inc     %r10d
    cmp     $5, %r10d
    jl      .Lstore_loop

.Lviscosity:
    # Artificial viscosity
    # nu = cvisc * max(u_A - u_B, 0)
    # A = f-1, B = f
    mov     %rax, %rcx
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rbp    # q_A
    mov     %rdx, %rcx
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rdi    # q_B

    movsd   8(%rbp), %xmm0       # u_A
    movsd   8(%rdi), %xmm1       # u_B
    subsd   %xmm1, %xmm0
    movsd   .Lzero(%rip), %xmm2
    maxsd   %xmm2, %xmm0         # max(u_A-u_B, 0)
    movsd   -32(%rbp), %xmm1     # cvisc
    mulsd   %xmm1, %xmm0         # nu

    # Add nu*(W_A - W_B) to face flux
    # W_C = (rho_C, rho_C*u_C, rho_C*v_C, rho_C*w_C, E^v_C)
    # E^v = 0.5*rho*|u|^2 + eps
    # Compute W_A
    movsd   (%rbp), %xmm1        # rho_A
    movsd   8(%rbp), %xmm2       # u_A
    movsd   16(%rbp), %xmm3      # v_A
    movsd   24(%rbp), %xmm4      # w_A
    movsd   40(%rbp), %xmm5      # eps_A
    # W_A[0] = rho_A
    movsd   %xmm1, .LW_A0(%rip)
    # W_A[1] = rho_A*u_A
    movsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, .LW_A1(%rip)
    # W_A[2] = rho_A*v_A
    movsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, .LW_A2(%rip)
    # W_A[3] = rho_A*w_A
    movsd   %xmm1, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, .LW_A3(%rip)
    # W_A[4] = 0.5*rho*|u|^2 + eps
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
    movsd   %xmm6, .LW_A4(%rip)

    # Compute W_B
    movsd   (%rdi), %xmm1        # rho_B
    movsd   8(%rdi), %xmm2       # u_B
    movsd   16(%rdi), %xmm3      # v_B
    movsd   24(%rdi), %xmm4      # w_B
    movsd   40(%rdi), %xmm5      # eps_B
    movsd   %xmm1, .LW_B0(%rip)
    movsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, .LW_B1(%rip)
    movsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, .LW_B2(%rip)
    movsd   %xmm1, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, .LW_B3(%rip)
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
    movsd   %xmm6, .LW_B4(%rip)

    # Add nu*(W_A - W_B) to flux
    mov     %rbx, %rcx
    imul    $40, %rcx, %rcx
    lea     (%r11,%rcx), %rdi
    mov     $0, %r10d
.Lvisc_loop:
    lea     .LW_A0(%rip), %rsi
    movsd   (%rsi,%r10,8), %xmm0  # W_A
    lea     .LW_B0(%rip), %rsi
    movsd   (%rsi,%r10,8), %xmm1  # W_B
    subsd   %xmm1, %xmm0          # W_A - W_B
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0          # nu * (W_A-W_B) [temporary, we need nu]
    # We stored nu in xmm0, but it's been modified. Save nu in memory
    movsd   %xmm0, .Lnu_local(%rip)
    # Reload nu
    movsd   .Lnu_local(%rip), %xmm2
    # Actually we need to store nu separately. Let's recompute:
    mov     %rax, %rcx
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rbp
    mov     %rdx, %rcx
    imul    $7, %rcx, %rcx
    shl     $3, %rcx
    lea     (%r14,%rcx), %rsi2
    movsd   8(%rbp), %xmm3
    movsd   8(%rsi2), %xmm4
    subsd   %xmm4, %xmm3
    movsd   .Lzero(%rip), %xmm4
    maxsd   %xmm4, %xmm3
    movsd   -32(%rbp), %xmm4     # cvisc
    mulsd   %xmm4, %xmm3         # nu
    # Now add nu*(W_A-W_B) to flux component
    movsd   (%rdi,%r10,8), %xmm5  # existing flux
    lea     .LW_A0(%rip), %rsi
    movsd   (%rsi,%r10,8), %xmm6  # W_A
    lea     .LW_B0(%rip), %rsi
    movsd   (%rsi,%r10,8), %xmm7  # W_B
    movsd   %xmm6, %xmm0
    subsd   %xmm7, %xmm0          # W_A - W_B
    mulsd   %xmm3, %xmm0          # nu*(W_A-W_B)
    addsd   %xmm0, %xmm5          # flux + correction
    movsd   %xmm5, (%rdi,%r10,8)
    inc     %r10d
    cmp     $5, %r10d
    jl      .Lvisc_loop

    # Next face
    inc     %rbx
    jmp     .Lface_loop

.Ldone:
    add     $256, %rsp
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

    .bss
    .align 8
.LfA_local:    .skip 8
.LfB_local:    .skip 8
.LP1:          .skip 8
.LP2:          .skip 8
.LP3:          .skip 8
.Lbeta1:       .skip 8
.Lbeta2:       .skip 8
.Lbeta3:       .skip 8
.Ltau5:        .skip 8
.Lalpha1:      .skip 8
.Lalpha2:      .skip 8
.Lalpha3:      .skip 8
.Lsum_alpha:   .skip 8
.Lomega1:      .skip 8
.Lomega2:      .skip 8
.Lomega3:      .skip 8
.LQplusA:      .skip 56
.LQminusA:     .skip 56
.LQplusB:      .skip 56
.LQminusB:     .skip 56
.LE_L:         .skip 8
.LE_R:         .skip 8
.Lqstar:       .skip 8
.Lpstar:       .skip 8
.LrhoStarL:    .skip 8
.LmutL:        .skip 8
.LmvtL:        .skip 8
.LmwtL:        .skip 8
.LEtL:         .skip 8
.LrhoStarR:    .skip 8
.LmutR:        .skip 8
.LmvtR:        .skip 8
.LmwtR:        .skip 8
.LEtR:         .skip 8
.LfL0:         .skip 8
.LfL1:         .skip 8
.LfL2:         .skip 8
.LfL3:         .skip 8
.LfL4:         .skip 8
.LfR0:         .skip 8
.LfR1:         .skip 8
.LfR2:         .skip 8
.LfR3:         .skip 8
.LfR4:         .skip 8
.Lface_flux:   .skip 40
.LU_L:         .skip 40
.LU_R:         .skip 40
.LUstarL:      .skip 40
.LUstarR:      .skip 40
.LW_A0:        .skip 8
.LW_A1:        .skip 8
.LW_A2:        .skip 8
.LW_A3:        .skip 8
.LW_A4:        .skip 8
.LW_B0:        .skip 8
.LW_B1:        .skip 8
.LW_B2:        .skip 8
.LW_B3:        .skip 8
.LW_B4:        .skip 8
.Lnu_local:    .skip 8

    .size   ni_faceflux, .-ni_faceflux
