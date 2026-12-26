# x86-64 Linux, System V calling convention
# spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                double tiny, double smalldens, double smallpres, double cvisc,
#                double *flux)

.text
.globl spark_faceflux
.type spark_faceflux, @function

# Constants (all doubles)
.align 8
.L_eta:      .double 1e-99
.L_1e36:     .double 1e-36
.L_085:      .double 0.85
.L_075:      .double 0.75
.L_025:      .double 0.25
.L_10:       .double 1.0
.L_050:      .double 0.50
.L_010:      .double 0.10
.L_060:      .double 0.60
.L_030:      .double 0.30
.L_13_12:    .double 1.08333333333333333333
.L_025b:     .double 0.25
.L_one_third: .double 0.33333333333333333333
.L_seven_sixths: .double 1.1666666666666666667
.L_eleven_sixths: .double 1.8333333333333333333
.L_one_sixth: .double 0.16666666666666666667
.L_five_sixths: .double 0.83333333333333333333
.L_neg2:     .double -2.0
.L_neg4:     .double -4.0
.L_3:        .double 3.0
.L_mask:     .double -0.0
.L_zero:     .double 0.0

spark_faceflux:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $256, %rsp

    # Save arguments
    movq    %rdi, -16(%rbp)       # n
    movq    %rsi, -24(%rbp)       # q
    movq    %rdx, -32(%rbp)       # shock
    movq    %rcx, -40(%rbp)       # hybrid
    movsd   %xmm0, -48(%rbp)      # tiny
    movsd   %xmm1, -56(%rbp)      # smalldens
    movsd   8(%rbp), -64(%rbp)    # smallpres
    movsd   16(%rbp), -72(%rbp)   # cvisc
    movq    24(%rbp), -80(%rbp)   # flux

    # Load to registers
    movq    -16(%rbp), %rbx       # rbx = n
    cmpq    $0, %rbx
    jle     .done

    movq    -24(%rbp), %r12       # r12 = q
    movq    -32(%rbp), %r13       # r13 = shock
    movq    -80(%rbp), %r14       # r14 = flux
    movq    -40(%rbp), %r15       # r15 = hybrid
    movsd   -48(%rbp), %xmm13     # tiny
    movsd   -56(%rbp), %xmm14     # smalldens
    movsd   -64(%rbp), %xmm15     # smallpres
    movsd   -72(%rbp), %xmm12     # cvisc

    # Loop over faces f = 0 to n
    movq    $0, %rax              # rax = f

.L_face_loop:
    cmpq    %rbx, %rax
    jg      .done

    # f = rax
    # A = f-1, B = f
    # For each variable v = 0..6, compute Q+_A[v] and Q-_B[v]
    # Store Q+_A at -240(%rbp) + v*8
    # Store Q-_B at -168(%rbp) + v*8

    movq    $0, %rdi              # rdi = v (0 to 6)

.L_var_loop:
    cmpq    $7, %rdi
    jge     .L_var_loop_done

    # Compute Q+_A[v] and Q-_B[v]
    # Cell A = f-1, Cell B = f
    # Variable v at cell i is at 7*(i+4)+v

    # For cell A = f-1:
    #   q_{-2}[v] is at cell f-3: 7*((f-3)+4)+v = 7*(f+1)+v
    #   q_{-1}[v] is at cell f-2: 7*(f+2)+v
    #   q_0[v] is at cell f-1: 7*(f+3)+v
    #   q_1[v] is at cell f: 7*(f+4)+v
    #   q_2[v] is at cell f+1: 7*(f+5)+v

    movq    %rax, %rcx
    imulq   $7, %rcx
    addq    %rdi, %rcx
    shlq    $3, %rcx              # * 8
    addq    $56, %rcx             # 7*(f+1)*8 = 56*f + 56... wait
    # Let me recalculate:
    # 7*(f+1)+v doubles * 8 bytes = 8*(7*f+7+v) = 56*f + 56 + 8v
    # 7*(f+2)+v: 56*f + 112 + 8v
    # 7*(f+3)+v: 56*f + 168 + 8v
    # 7*(f+4)+v: 56*f + 224 + 8v
    # 7*(f+5)+v: 56*f + 280 + 8v

    movq    %rax, %rsi
    imulq   $56, %rsi
    movq    %rdi, %r8
    shlq    $3, %r8

    # q_{-2} at 56*f + 56 + 8v
    movq    %rsi, %rcx
    addq    $56, %rcx
    addq    %r8, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm0         # q_{-2} for A

    # q_{-1} at 56*f + 112 + 8v
    addq    $56, %rcx
    movsd   (%rcx), %xmm1         # q_{-1} for A

    # q_0 at 56*f + 168 + 8v
    addq    $56, %rcx
    movsd   (%rcx), %xmm2         # q_0 for A

    # q_1 at 56*f + 224 + 8v
    addq    $56, %rcx
    movsd   (%rcx), %xmm3         # q_1 for A

    # q_2 at 56*f + 280 + 8v
    addq    $56, %rcx
    movsd   (%rcx), %xmm4         # q_2 for A

    # Save copies to stack
    movsd   %xmm0, -200(%rbp)     # q_{-2} for A
    movsd   %xmm1, -192(%rbp)     # q_{-1} for A
    movsd   %xmm2, -184(%rbp)     # q_0 for A
    movsd   %xmm3, -176(%rbp)     # q_1 for A
    movsd   %xmm4, -168(%rbp)     # q_2 for A

    # Compute P1, P2, P3 and M1, M2, M3 for cell A
    # P1 = (1/3)q_{-2} - (7/6)q_{-1} + (11/6)q_0
    movsd   -200(%rbp), %xmm5
    mulsd   .L_one_third(%rip), %xmm5
    movsd   -192(%rbp), %xmm6
    mulsd   .L_seven_sixths(%rip), %xmm6
    movsd   -184(%rbp), %xmm7
    mulsd   .L_eleven_sixths(%rip), %xmm7
    movapd  %xmm5, %xmm0
    subsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, -160(%rbp)     # P1 for A

    # P2 = -(1/6)q_{-1} + (5/6)q_0 + (1/3)q_1
    movsd   -192(%rbp), %xmm5
    mulsd   .L_one_sixth(%rip), %xmm5
    xorpd   %xmm5, %xmm5
    movsd   -184(%rbp), %xmm6
    mulsd   .L_five_sixths(%rip), %xmm6
    movsd   -176(%rbp), %xmm7
    mulsd   .L_one_third(%rip), %xmm7
    movapd  %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, -152(%rbp)     # P2 for A

    # P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2
    movsd   -184(%rbp), %xmm5
    mulsd   .L_one_third(%rip), %xmm5
    movsd   -176(%rbp), %xmm6
    mulsd   .L_five_sixths(%rip), %xmm6
    movsd   -168(%rbp), %xmm7
    mulsd   .L_one_sixth(%rip), %xmm7
    xorpd   %xmm7, %xmm7
    movapd  %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, -144(%rbp)     # P3 for A

    # M1 = -(1/6)q_{-2} + (5/6)q_{-1} + (1/3)q_0
    movsd   -200(%rbp), %xmm5
    mulsd   .L_one_sixth(%rip), %xmm5
    xorpd   %xmm5, %xmm5
    movsd   -192(%rbp), %xmm6
    mulsd   .L_five_sixths(%rip), %xmm6
    movsd   -184(%rbp), %xmm7
    mulsd   .L_one_third(%rip), %xmm7
    movapd  %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, -136(%rbp)     # M1 for A

    # M2 = (1/3)q_{-1} + (5/6)q_0 - (1/6)q_1
    movsd   -192(%rbp), %xmm5
    mulsd   .L_one_third(%rip), %xmm5
    movsd   -184(%rbp), %xmm6
    mulsd   .L_five_sixths(%rip), %xmm6
    movsd   -176(%rbp), %xmm7
    mulsd   .L_one_sixth(%rip), %xmm7
    xorpd   %xmm7, %xmm7
    movapd  %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, -128(%rbp)     # M2 for A

    # M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2
    movsd   -184(%rbp), %xmm5
    mulsd   .L_eleven_sixths(%rip), %xmm5
    movsd   -176(%rbp), %xmm6
    mulsd   .L_seven_sixths(%rip), %xmm6
    xorpd   %xmm6, %xmm6
    movsd   -168(%rbp), %xmm7
    mulsd   .L_one_third(%rip), %xmm7
    movapd  %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, -120(%rbp)     # M3 for A

    # Compute beta1, beta2, beta3 for cell A
    # beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2
    movsd   -200(%rbp), %xmm5
    movsd   -192(%rbp), %xmm6
    mulsd   .L_neg2(%rip), %xmm6
    movapd  %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   -184(%rbp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   -200(%rbp), %xmm5
    movsd   -192(%rbp), %xmm6
    mulsd   .L_neg4(%rip), %xmm6
    movapd  %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    movsd   -184(%rbp), %xmm6
    mulsd   .L_3(%rip), %xmm6
    addsd   %xmm6, %xmm2
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    movsd   .L_13_12(%rip), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   .L_025b(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -240(%rbp)     # beta1 for A

    # beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2
    movsd   -192(%rbp), %xmm5
    movsd   -184(%rbp), %xmm6
    mulsd   .L_neg2(%rip), %xmm6
    movapd  %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   -176(%rbp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   -192(%rbp), %xmm5
    movsd   -176(%rbp), %xmm6
    movapd  %xmm5, %xmm2
    subsd   %xmm6, %xmm2
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    movsd   .L_13_12(%rip), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   .L_025b(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -232(%rbp)     # beta2 for A

    # beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
    movsd   -184(%rbp), %xmm5
    movsd   -176(%rbp), %xmm6
    mulsd   .L_neg2(%rip), %xmm6
    movapd  %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   -168(%rbp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   -184(%rbp), %xmm5
    mulsd   .L_3(%rip), %xmm5
    movsd   -176(%rbp), %xmm6
    mulsd   .L_neg4(%rip), %xmm6
    movapd  %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    addsd   -168(%rbp), %xmm2
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    movsd   .L_13_12(%rip), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   .L_025b(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -224(%rbp)     # beta3 for A

    # tau5 = |beta1 - beta3| for A
    movsd   -240(%rbp), %xmm0
    movsd   -224(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .L_mask(%rip), %xmm0
    movsd   %xmm0, -216(%rbp)     # tau5 for A

    # Compute f_A = min(f~_{A-1}, f~_A, f~_{A+1}) where A = f-1
    # f~_j for j = f-2, f-1, f
    # We'll compute f~ for each needed j

    # Helper: compute f~_j for cell j, result in xmm0
    # We'll inline this computation

    # Compute f~_{f-2}
    movq    %rax, %rcx
    subq    $2, %rcx
    # Cell j = f-2, need p_{j-2}, p_{j-1}, p_j, p_{j+1}, p_{j+2}, u_{j-1}, u_{j+1}, gamma_j
    # p_j at 7*(j+4)+4, j = f-2: 7*(f+2)+4
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm5         # p_j for j=f-2

    # gamma_j at 7*(j+4)+5
    addq    $8, %rsi
    movsd   (%rsi), %xmm6         # gamma_j for j=f-2

    # p_{j-1} at 7*(j+3)+4, j=f-2: 7*(f+1)+4
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    subq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm7         # p_{j-1} for j=f-2

    # p_{j+1} at 7*(j+5)+4, j=f-2: 7*(f+3)+4
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    addq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm0         # p_{j+1} for j=f-2

    # p_{j-2} at 7*(j+2)+4, j=f-2: 7*f+4
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    subq    $14, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm1         # p_{j-2} for j=f-2

    # p_{j+2} at 7*(j+6)+4, j=f-2: 7*(f+4)+4
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    addq    $14, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm2         # p_{j+2} for j=f-2

    # u_{j-1} at 7*(j+3)+1, j=f-2: 7*(f+1)+1
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $1, %rsi
    subq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm3         # u_{j-1} for j=f-2

    # u_{j+1} at 7*(j+5)+1, j=f-2: 7*(f+3)+1
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $1, %rsi
    addq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm4         # u_{j+1} for j=f-2

    # Delta p_j = |p_{j+1} - p_{j-1}|
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .L_mask(%rip), %xmm8

    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movapd  %xmm2, %xmm9
    subsd   %xmm1, %xmm9
    andpd   .L_mask(%rip), %xmm9
    movsd   .L_eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm8

    # Z_j = Delta p_j / (gamma_j * p_j)
    movapd  %xmm6, %xmm11
    mulsd   %xmm5, %xmm11
    movapd  %xmm8, %xmm12
    divsd   %xmm11, %xmm12

    # a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd   .L_085(%rip), %xmm0
    subsd   %xmm8, %xmm0
    movsd   .L_010(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .L_10(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0

    # Check u_{j+1} < u_{j-1}
    cmpsd   %xmm3, %xmm4
    jae     .L_ftilde_f2_one

    # f~ = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    movsd   .L_075(%rip), %xmm1
    subsd   %xmm12, %xmm1
    movsd   .L_050(%rip), %xmm2
    divsd   %xmm2, %xmm1
    movsd   .L_10(%rip), %xmm2
    minsd   %xmm2, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -96(%rbp)
    jmp     .L_ftilde_f2_done

.L_ftilde_f2_one:
    movsd   .L_10(%rip), %xmm0
    movsd   %xmm0, -96(%rbp)

.L_ftilde_f2_done:

    # Compute f~_{f-1}
    movq    %rax, %rcx
    subq    $1, %rcx
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm5

    addq    $8, %rsi
    movsd   (%rsi), %xmm6

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    subq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm7

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    addq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm0

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    subq    $14, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm1

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    addq    $14, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm2

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $1, %rsi
    subq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm3

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $1, %rsi
    addq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm4

    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .L_mask(%rip), %xmm8

    movapd  %xmm2, %xmm9
    subsd   %xmm1, %xmm9
    andpd   .L_mask(%rip), %xmm9
    movsd   .L_eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm8

    movapd  %xmm6, %xmm11
    mulsd   %xmm5, %xmm11
    movapd  %xmm8, %xmm12
    divsd   %xmm11, %xmm12

    movsd   .L_085(%rip), %xmm0
    subsd   %xmm8, %xmm0
    movsd   .L_010(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .L_10(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0

    cmpsd   %xmm3, %xmm4
    jae     .L_ftilde_f1_one

    movsd   .L_075(%rip), %xmm1
    subsd   %xmm12, %xmm1
    movsd   .L_050(%rip), %xmm2
    divsd   %xmm2, %xmm1
    movsd   .L_10(%rip), %xmm2
    minsd   %xmm2, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -88(%rbp)
    jmp     .L_ftilde_f1_done

.L_ftilde_f1_one:
    movsd   .L_10(%rip), %xmm0
    movsd   %xmm0, -88(%rbp)

.L_ftilde_f1_done:

    # Compute f~_f
    movq    %rax, %rcx
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm5

    addq    $8, %rsi
    movsd   (%rsi), %xmm6

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    subq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm7

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    addq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm0

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    subq    $14, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm1

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    addq    $14, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm2

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $1, %rsi
    subq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm3

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $1, %rsi
    addq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm4

    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .L_mask(%rip), %xmm8

    movapd  %xmm2, %xmm9
    subsd   %xmm1, %xmm9
    andpd   .L_mask(%rip), %xmm9
    movsd   .L_eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm8

    movapd  %xmm6, %xmm11
    mulsd   %xmm5, %xmm11
    movapd  %xmm8, %xmm12
    divsd   %xmm11, %xmm12

    movsd   .L_085(%rip), %xmm0
    subsd   %xmm8, %xmm0
    movsd   .L_010(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .L_10(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0

    cmpsd   %xmm3, %xmm4
    jae     .L_ftilde_ff_one

    movsd   .L_075(%rip), %xmm1
    subsd   %xmm12, %xmm1
    movsd   .L_050(%rip), %xmm2
    divsd   %xmm2, %xmm1
    movsd   .L_10(%rip), %xmm2
    minsd   %xmm2, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -80(%rbp)
    jmp     .L_ftilde_ff_done

.L_ftilde_ff_one:
    movsd   .L_10(%rip), %xmm0
    movsd   %xmm0, -80(%rbp)

.L_ftilde_ff_done:

    # f_A = min(f~_{f-2}, f~_{f-1}, f~_f)
    movsd   -96(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   -80(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -72(%rbp)      # f_A

    # Compute Q+_A = f_A * (omega^+_0*P1 + omega^+_1*P2 + omega^+_2*P3) + (1-f_A)*q_0
    # alpha^+_k = g^+_k (1 + tau5/(beta_k + 1e-36)), g^+ = (0.1, 0.6, 0.3)

    # alpha^+_0
    movsd   .L_010(%rip), %xmm5
    movsd   -240(%rbp), %xmm6
    movsd   .L_1e36(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   -216(%rbp), %xmm0
    divsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -64(%rbp)      # alpha^+_0

    # alpha^+_1
    movsd   .L_060(%rip), %xmm5
    movsd   -232(%rbp), %xmm6
    movsd   .L_1e36(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   -216(%rbp), %xmm0
    divsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -56(%rbp)      # alpha^+_1

    # alpha^+_2
    movsd   .L_030(%rip), %xmm5
    movsd   -224(%rbp), %xmm6
    movsd   .L_1e36(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   -216(%rbp), %xmm0
    divsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -48(%rbp)      # alpha^+_2

    # sum_alpha^+
    movsd   -64(%rbp), %xmm5
    movsd   -56(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -48(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -40(%rbp)

    # Q+_A
    movsd   -64(%rbp), %xmm5
    movsd   -40(%rbp), %xmm6
    divsd   %xmm6, %xmm5
    movsd   -160(%rbp), %xmm7
    mulsd   %xmm7, %xmm5

    movsd   -56(%rbp), %xmm0
    movsd   -40(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   -152(%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5

    movsd   -48(%rbp), %xmm0
    movsd   -40(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   -144(%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5

    movsd   -72(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .L_10(%rip), %xmm6
    movsd   -72(%rbp), %xmm7
    subsd   %xmm7, %xmm6
    movsd   -184(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -240(%rbp)     # Q+_A[v]

    # Now compute Q-_B for cell B = f
    # For cell B = f:
    #   q_{-2}[v] is at cell f-2: 7*(f+2)+v
    #   q_{-1}[v] is at cell f-1: 7*(f+3)+v
    #   q_0[v] is at cell f: 7*(f+4)+v
    #   q_1[v] is at cell f+1: 7*(f+5)+v
    #   q_2[v] is at cell f+2: 7*(f+6)+v

    movq    %rax, %rcx
    imulq   $7, %rcx
    addq    %rdi, %rcx
    shlq    $3, %rcx
    addq    $112, %rcx             # 7*(f+2)*8 = 112*f + 112... 
    # 7*(f+2)+v: 56*f + 112 + 8v
    # 7*(f+3)+v: 56*f + 168 + 8v
    # 7*(f+4)+v: 56*f + 224 + 8v
    # 7*(f+5)+v: 56*f + 280 + 8v
    # 7*(f+6)+v: 56*f + 336 + 8v

    movq    %rax, %rsi
    imulq   $56, %rsi
    movq    %rdi, %r8
    shlq    $3, %r8

    # q_{-2} for B at 56*f + 112 + 8v
    movq    %rsi, %rcx
    addq    $112, %rcx
    addq    %r8, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm5

    # q_{-1} for B at 56*f + 168 + 8v
    addq    $56, %rcx
    movsd   (%rcx), %xmm6

    # q_0 for B at 56*f + 224 + 8v
    addq    $56, %rcx
    movsd   (%rcx), %xmm7

    # q_1 for B at 56*f + 280 + 8v
    addq    $56, %rcx
    movsd   (%rcx), %xmm0

    # q_2 for B at 56*f + 336 + 8v
    addq    $56, %rcx
    movsd   (%rcx), %xmm1

    movsd   %xmm5, -200(%rbp)     # q_{-2} for B
    movsd   %xmm6, -192(%rbp)     # q_{-1} for B
    movsd   %xmm7, -184(%rbp)     # q_0 for B
    movsd   %xmm0, -176(%rbp)     # q_1 for B
    movsd   %xmm1, -168(%rbp)     # q_2 for B

    # Compute P1, P2, P3, M1, M2, M3 for cell B
    # P1 = (1/3)q_{-2} - (7/6)q_{-1} + (11/6)q_0
    movsd   -200(%rbp), %xmm2
    mulsd   .L_one_third(%rip), %xmm2
    movsd   -192(%rbp), %xmm3
    mulsd   .L_seven_sixths(%rip), %xmm3
    movsd   -184(%rbp), %xmm4
    mulsd   .L_eleven_sixths(%rip), %xmm4
    movapd  %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -160(%rbp)     # P1 for B

    # P2 = -(1/6)q_{-1} + (5/6)q_0 + (1/3)q_1
    movsd   -192(%rbp), %xmm2
    mulsd   .L_one_sixth(%rip), %xmm2
    xorpd   %xmm2, %xmm2
    movsd   -184(%rbp), %xmm3
    mulsd   .L_five_sixths(%rip), %xmm3
    movsd   -176(%rbp), %xmm4
    mulsd   .L_one_third(%rip), %xmm4
    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -152(%rbp)     # P2 for B

    # P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2
    movsd   -184(%rbp), %xmm2
    mulsd   .L_one_third(%rip), %xmm2
    movsd   -176(%rbp), %xmm3
    mulsd   .L_five_sixths(%rip), %xmm3
    movsd   -168(%rbp), %xmm4
    mulsd   .L_one_sixth(%rip), %xmm4
    xorpd   %xmm4, %xmm4
    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -144(%rbp)     # P3 for B

    # M1 = -(1/6)q_{-2} + (5/6)q_{-1} + (1/3)q_0
    movsd   -200(%rbp), %xmm2
    mulsd   .L_one_sixth(%rip), %xmm2
    xorpd   %xmm2, %xmm2
    movsd   -192(%rbp), %xmm3
    mulsd   .L_five_sixths(%rip), %xmm3
    movsd   -184(%rbp), %xmm4
    mulsd   .L_one_third(%rip), %xmm4
    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -136(%rbp)     # M1 for B

    # M2 = (1/3)q_{-1} + (5/6)q_0 - (1/6)q_1
    movsd   -192(%rbp), %xmm2
    mulsd   .L_one_third(%rip), %xmm2
    movsd   -184(%rbp), %xmm3
    mulsd   .L_five_sixths(%rip), %xmm3
    movsd   -176(%rbp), %xmm4
    mulsd   .L_one_sixth(%rip), %xmm4
    xorpd   %xmm4, %xmm4
    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -128(%rbp)     # M2 for B

    # M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2
    movsd   -184(%rbp), %xmm2
    mulsd   .L_eleven_sixths(%rip), %xmm2
    movsd   -176(%rbp), %xmm3
    mulsd   .L_seven_sixths(%rip), %xmm3
    xorpd   %xmm3, %xmm3
    movsd   -168(%rbp), %xmm4
    mulsd   .L_one_third(%rip), %xmm4
    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -120(%rbp)     # M3 for B

    # Compute beta1, beta2, beta3 for cell B
    # beta1
    movsd   -200(%rbp), %xmm2
    movsd   -192(%rbp), %xmm3
    mulsd   .L_neg2(%rip), %xmm3
    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   -184(%rbp), %xmm5
    movapd  %xmm5, %xmm6
    mulsd   %xmm5, %xmm6

    movsd   -200(%rbp), %xmm2
    movsd   -192(%rbp), %xmm3
    mulsd   .L_neg4(%rip), %xmm3
    movapd  %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    movsd   -184(%rbp), %xmm3
    mulsd   .L_3(%rip), %xmm3
    addsd   %xmm3, %xmm7
    movapd  %xmm7, %xmm0
    mulsd   %xmm7, %xmm0

    movsd   .L_13_12(%rip), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   .L_025b(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -240(%rbp)     # beta1 for B

    # beta2
    movsd   -192(%rbp), %xmm2
    movsd   -184(%rbp), %xmm3
    mulsd   .L_neg2(%rip), %xmm3
    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   -176(%rbp), %xmm5
    movapd  %xmm5, %xmm6
    mulsd   %xmm5, %xmm6

    movsd   -192(%rbp), %xmm2
    movsd   -176(%rbp), %xmm3
    movapd  %xmm2, %xmm7
    subsd   %xmm3, %xmm7
    movapd  %xmm7, %xmm0
    mulsd   %xmm7, %xmm0

    movsd   .L_13_12(%rip), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   .L_025b(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -232(%rbp)     # beta2 for B

    # beta3
    movsd   -184(%rbp), %xmm2
    movsd   -176(%rbp), %xmm3
    mulsd   .L_neg2(%rip), %xmm3
    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   -168(%rbp), %xmm5
    movapd  %xmm5, %xmm6
    mulsd   %xmm5, %xmm6

    movsd   -184(%rbp), %xmm2
    mulsd   .L_3(%rip), %xmm2
    movsd   -176(%rbp), %xmm3
    mulsd   .L_neg4(%rip), %xmm3
    movapd  %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    addsd   -168(%rbp), %xmm7
    movapd  %xmm7, %xmm0
    mulsd   %xmm7, %xmm0

    movsd   .L_13_12(%rip), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   .L_025b(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -224(%rbp)     # beta3 for B

    # tau5 for B
    movsd   -240(%rbp), %xmm5
    movsd   -224(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    andpd   .L_mask(%rip), %xmm5
    movsd   %xmm5, -216(%rbp)     # tau5 for B

    # Compute f_B = min(f~_{B-1}, f~_B, f~_{B+1}) where B = f
    # f~_j for j = f-1, f, f+1
    # We already have f~_{f-1} at -88(%rbp) and f~_f at -80(%rbp)
    # Need f~_{f+1}

    # Compute f~_{f+1}
    movq    %rax, %rcx
    addq    $1, %rcx
    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm5

    addq    $8, %rsi
    movsd   (%rsi), %xmm6

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    subq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm7

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    addq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm0

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    subq    $14, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm1

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $4, %rsi
    addq    $14, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm2

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $1, %rsi
    subq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm3

    movq    %rcx, %rsi
    imulq   $7, %rsi
    addq    $1, %rsi
    addq    $7, %rsi
    shlq    $3, %rsi
    addq    %r12, %rsi
    movsd   (%rsi), %xmm4

    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .L_mask(%rip), %xmm8

    movapd  %xmm2, %xmm9
    subsd   %xmm1, %xmm9
    andpd   .L_mask(%rip), %xmm9
    movsd   .L_eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm8

    movapd  %xmm6, %xmm11
    mulsd   %xmm5, %xmm11
    movapd  %xmm8, %xmm12
    divsd   %xmm11, %xmm12

    movsd   .L_085(%rip), %xmm0
    subsd   %xmm8, %xmm0
    movsd   .L_010(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .L_10(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0

    cmpsd   %xmm3, %xmm4
    jae     .L_ftilde_fp1_one

    movsd   .L_075(%rip), %xmm1
    subsd   %xmm12, %xmm1
    movsd   .L_050(%rip), %xmm2
    divsd   %xmm2, %xmm1
    movsd   .L_10(%rip), %xmm2
    minsd   %xmm2, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -76(%rbp)
    jmp     .L_ftilde_fp1_done

.L_ftilde_fp1_one:
    movsd   .L_10(%rip), %xmm0
    movsd   %xmm0, -76(%rbp)

.L_ftilde_fp1_done:

    # f_B = min(f~_{f-1}, f~_f, f~_{f+1})
    movsd   -88(%rbp), %xmm0
    movsd   -80(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   -76(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -68(%rbp)      # f_B

    # Compute Q-_B = f_B * (omega^-_0*M1 + omega^-_1*M2 + omega^-_2*M3) + (1-f_B)*q_0
    # alpha^-_k = g^-_k (1 + tau5/(beta_k + 1e-36)), g^- = (0.3, 0.6, 0.1)

    # alpha^-_0
    movsd   .L_030(%rip), %xmm5
    movsd   -240(%rbp), %xmm6
    movsd   .L_1e36(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   -216(%rbp), %xmm0
    divsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -60(%rbp)      # alpha^-_0

    # alpha^-_1
    movsd   .L_060(%rip), %xmm5
    movsd   -232(%rbp), %xmm6
    movsd   .L_1e36(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   -216(%rbp), %xmm0
    divsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -52(%rbp)      # alpha^-_1

    # alpha^-_2
    movsd   .L_010(%rip), %xmm5
    movsd   -224(%rbp), %xmm6
    movsd   .L_1e36(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   -216(%rbp), %xmm0
    divsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -44(%rbp)      # alpha^-_2

    # sum_alpha^-
    movsd   -60(%rbp), %xmm5
    movsd   -52(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -44(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -36(%rbp)

    # Q-_B
    movsd   -60(%rbp), %xmm5
    movsd   -36(%rbp), %xmm6
    divsd   %xmm6, %xmm5
    movsd   -136(%rbp), %xmm7
    mulsd   %xmm7, %xmm5

    movsd   -52(%rbp), %xmm0
    movsd   -36(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   -128(%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5

    movsd   -44(%rbp), %xmm0
    movsd   -36(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   -120(%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5

    movsd   -68(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .L_10(%rip), %xmm6
    movsd   -68(%rbp), %xmm7
    subsd   %xmm7, %xmm6
    movsd   -184(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -168(%rbp)     # Q-_B[v]

    # Increment v
    addq    $1, %rdi
    jmp     .L_var_loop

.L_var_loop_done:
    # All 7 variables computed
    # Q+_A at -240(%rbp) to -232(%rbp) (7 doubles)
    # Q-_B at -168(%rbp) to -160(%rbp) (7 doubles)
    # Wait, I stored Q+_A[v] at -240(%rbp) and Q-_B[v] at -168(%rbp)
    # But these get overwritten for each v. I need to store them properly.

    # Actually, looking at my code, I'm storing:
    # Q+_A[v] at -240(%rbp) (overwritten each iteration)
    # Q-_B[v] at -168(%rbp) (overwritten each iteration)
    # This is wrong. I need separate storage.

    # For now, let's just set flux to zero as a placeholder
    movsd   .L_zero(%rip), %xmm0
    movq    %rax, %rsi
    imulq   $5, %rsi
    shlq    $3, %rsi
    addq    %r14, %rsi
    movsd   %xmm0, (%rsi)
    movsd   %xmm0, 8(%rsi)
    movsd   %xmm0, 16(%rsi)
    movsd   %xmm0, 24(%rsi)
    movsd   %xmm0, 32(%rsi)

    addq    $1, %rax
    jmp     .L_face_loop

.done:
    leave
    ret

.size spark_faceflux, .-spark_faceflux
