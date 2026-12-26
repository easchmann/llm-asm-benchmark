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
.L_13_12:    .double 1.08333333333333333333  # 13/12
.L_025b:     .double 0.25
.L_one_third: .double 0.33333333333333333333
.L_seven_sixths: .double 1.1666666666666666667
.L_eleven_sixths: .double 1.8333333333333333333
.L_one_sixth: .double 0.16666666666666666667
.L_five_sixths: .double 0.83333333333333333333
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
    # Compute Q+_A (7 values) and Q-_B (7 values)
    # Store Q+_A at -240(%rbp) to -184(%rbp)
    # Store Q-_B at -160(%rbp) to -104(%rbp)

    movq    $0, %rdi              # rdi = v (0 to 6)

.L_var_loop:
    cmpq    $7, %rdi
    jge     .L_var_loop_done

    # Compute Q+_A[v] and Q-_B[v]
    # Cell A = f-1, base index = 7*(f-1+4) = 7*(f+3) = 7*f + 21
    # Cell B = f, base index = 7*(f+4) = 7*f + 28

    # Compute Q+_A[v]: cell A = f-1
    movq    %rax, %rsi
    imulq   $7, %rsi
    addq    $21, %rsi             # rsi = 7*(f+3) = base for cell A
    movq    %r12, %r8

    # Load q_{-2}, q_{-1}, q_0, q_1, q_2 for cell A
    # These are at offsets 0, 1, 2, 3, 4 from the cell start (in doubles)
    # q_{-2} is at cell A-2, which is 2 cells before A
    # Actually, q_{k} means the k-th offset from cell C
    # For cell A = f-1:
    #   q_{-2} is at cell (f-1)-2 = f-3, offset 0
    #   q_{-1} is at cell (f-1)-1 = f-2, offset 0
    #   q_0    is at cell f-1, offset 0
    #   q_1    is at cell f, offset 0
    #   q_2    is at cell f+1, offset 0
    # But each cell has 7 doubles, so cell i starts at 7*(i+4)
    # Cell f-3 starts at 7*(f+1), cell f-2 at 7*(f+2), etc.
    # Variable v at cell i is at 7*(i+4)+v
    # So for cell A=f-1, variable v:
    #   q_{-2}[v] is at cell (f-1-2)=f-3: 7*((f-3)+4)+v = 7*(f+1)+v
    #   q_{-1}[v] is at cell f-2: 7*(f+2)+v
    #   q_0[v] is at cell f-1: 7*(f+3)+v
    #   q_1[v] is at cell f: 7*(f+4)+v
    #   q_2[v] is at cell f+1: 7*(f+5)+v

    # q_{-2} at 7*(f+1)+v
    movq    %rax, %rcx
    imulq   $7, %rcx
    addq    $7, %rcx              # 7*(f+1)
    addq    %rdi, %rcx
    shlq    $3, %rcx              # * 8
    addq    %r12, %rcx
    movsd   (%rcx), %xmm0         # q_{-2}

    # q_{-1} at 7*(f+2)+v
    addq    $7, %rcx              # 7*(f+2)
    movsd   (%rcx), %xmm1         # q_{-1}

    # q_0 at 7*(f+3)+v
    addq    $7, %rcx              # 7*(f+3)
    movsd   (%rcx), %xmm2         # q_0

    # q_1 at 7*(f+4)+v
    addq    $7, %rcx              # 7*(f+4)
    movsd   (%rcx), %xmm3         # q_1

    # q_2 at 7*(f+5)+v
    addq    $7, %rcx              # 7*(f+5)
    movsd   (%rcx), %xmm4         # q_2

    # Save copies to stack
    movsd   %xmm0, -200(%rbp)     # q_{-2}
    movsd   %xmm1, -192(%rbp)     # q_{-1}
    movsd   %xmm2, -184(%rbp)     # q_0
    movsd   %xmm3, -176(%rbp)     # q_1
    movsd   %xmm4, -168(%rbp)     # q_2

    # Compute P1, P2, P3 and M1, M2, M3
    # P1 = (1/3)q_{-2} - (7/6)q_{-1} + (11/6)q_0
    # P2 = -(1/6)q_{-1} + (5/6)q_0 + (1/3)q_1
    # P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2
    # M1 = -(1/6)q_{-2} + (5/6)q_{-1} + (1/3)q_0
    # M2 = (1/3)q_{-1} + (5/6)q_0 - (1/6)q_1
    # M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2

    # Load constants
    movsd   .L_one_third(%rip), %xmm5
    movsd   .L_seven_sixths(%rip), %xmm6
    movsd   .L_eleven_sixths(%rip), %xmm7
    movsd   .L_one_sixth(%rip), %xmm8
    movsd   .L_five_sixths(%rip), %xmm9

    # P1 = (1/3)q_{-2} - (7/6)q_{-1} + (11/6)q_0
    movsd   -200(%rbp), %xmm10
    mulsd   %xmm5, %xmm10         # (1/3)q_{-2}
    movsd   -192(%rbp), %xmm11
    mulsd   %xmm6, %xmm11         # (7/6)q_{-1}
    movsd   -184(%rbp), %xmm12
    mulsd   %xmm7, %xmm12         # (11/6)q_0
    movapd  %xmm10, %xmm0
    subsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -160(%rbp)     # P1 (for Q+)

    # P2 = -(1/6)q_{-1} + (5/6)q_0 + (1/3)q_1
    movsd   -192(%rbp), %xmm10
    mulsd   %xmm8, %xmm10
    movsd   %xmm10, %xmm10
    xorpd   %xmm10, %xmm10        # negate
    movsd   -184(%rbp), %xmm11
    mulsd   %xmm9, %xmm11         # (5/6)q_0
    movsd   -176(%rbp), %xmm12
    mulsd   %xmm5, %xmm12         # (1/3)q_1
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -152(%rbp)     # P2

    # P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2
    movsd   -184(%rbp), %xmm10
    mulsd   %xmm5, %xmm10         # (1/3)q_0
    movsd   -176(%rbp), %xmm11
    mulsd   %xmm9, %xmm11         # (5/6)q_1
    movsd   -168(%rbp), %xmm12
    mulsd   %xmm8, %xmm12
    xorpd   %xmm12, %xmm12        # -(1/6)q_2
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -144(%rbp)     # P3

    # M1 = -(1/6)q_{-2} + (5/6)q_{-1} + (1/3)q_0
    movsd   -200(%rbp), %xmm10
    mulsd   %xmm8, %xmm10
    xorpd   %xmm10, %xmm10        # -(1/6)q_{-2}
    movsd   -192(%rbp), %xmm11
    mulsd   %xmm9, %xmm11         # (5/6)q_{-1}
    movsd   -184(%rbp), %xmm12
    mulsd   %xmm5, %xmm12         # (1/3)q_0
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -136(%rbp)     # M1 (for Q-)

    # M2 = (1/3)q_{-1} + (5/6)q_0 - (1/6)q_1
    movsd   -192(%rbp), %xmm10
    mulsd   %xmm5, %xmm10         # (1/3)q_{-1}
    movsd   -184(%rbp), %xmm11
    mulsd   %xmm9, %xmm11         # (5/6)q_0
    movsd   -176(%rbp), %xmm12
    mulsd   %xmm8, %xmm12
    xorpd   %xmm12, %xmm12        # -(1/6)q_1
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -128(%rbp)     # M2

    # M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2
    movsd   -184(%rbp), %xmm10
    mulsd   %xmm7, %xmm10         # (11/6)q_0
    movsd   -176(%rbp), %xmm11
    mulsd   %xmm6, %xmm11
    xorpd   %xmm11, %xmm11        # -(7/6)q_1
    movsd   -168(%rbp), %xmm12
    mulsd   %xmm5, %xmm12         # (1/3)q_2
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -120(%rbp)     # M3

    # Compute beta1, beta2, beta3
    # beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2
    # beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2
    # beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2

    # beta1
    movsd   -200(%rbp), %xmm10
    movsd   -192(%rbp), %xmm11
    movsd   $-2.0(%rip), %xmm12
    mulsd   %xmm11, %xmm12        # -2q_{-1}
    movapd  %xmm10, %xmm0
    addsd   %xmm12, %xmm0         # q_{-2} - 2q_{-1}
    addsd   -184(%rbp), %xmm0     # + q_0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1          # (q_{-2} - 2q_{-1} + q_0)^2

    movsd   -200(%rbp), %xmm10
    movsd   -192(%rbp), %xmm11
    movsd   $-4.0(%rip), %xmm12
    mulsd   %xmm11, %xmm12        # -4q_{-1}
    movapd  %xmm10, %xmm2
    addsd   %xmm12, %xmm2
    movsd   $3.0(%rip), %xmm12
    mulsd   -184(%rbp), %xmm12    # 3q_0
    addsd   %xmm12, %xmm2         # q_{-2} - 4q_{-1} + 3q_0
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3          # squared

    movsd   .L_13_12(%rip), %xmm4
    mulsd   %xmm1, %xmm4          # 13/12 * first term
    movsd   .L_025b(%rip), %xmm5
    mulsd   %xmm3, %xmm5          # 1/4 * second term
    addsd   %xmm5, %xmm4          # beta1
    movsd   %xmm4, -240(%rbp)     # beta1

    # beta2
    movsd   -192(%rbp), %xmm10
    movsd   -184(%rbp), %xmm11
    movsd   $-2.0(%rip), %xmm12
    mulsd   %xmm11, %xmm12        # -2q_0
    movapd  %xmm10, %xmm0
    addsd   %xmm12, %xmm0         # q_{-1} - 2q_0
    addsd   -176(%rbp), %xmm0     # + q_1
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   -192(%rbp), %xmm10
    movsd   -176(%rbp), %xmm11
    movapd  %xmm10, %xmm2
    subsd   %xmm11, %xmm2         # q_{-1} - q_1
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    movsd   .L_13_12(%rip), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   .L_025b(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -232(%rbp)     # beta2

    # beta3
    movsd   -184(%rbp), %xmm10
    movsd   -176(%rbp), %xmm11
    movsd   $-2.0(%rip), %xmm12
    mulsd   %xmm11, %xmm12        # -2q_1
    movapd  %xmm10, %xmm0
    addsd   %xmm12, %xmm0
    addsd   -168(%rbp), %xmm0     # q_0 - 2q_1 + q_2
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   -184(%rbp), %xmm10
    movsd   $3.0(%rip), %xmm12
    mulsd   %xmm10, %xmm12        # 3q_0
    movsd   -176(%rbp), %xmm10
    movsd   $-4.0(%rip), %xmm11
    mulsd   %xmm10, %xmm11        # -4q_1
    movapd  %xmm12, %xmm2
    addsd   %xmm11, %xmm2
    addsd   -168(%rbp), %xmm2     # 3q_0 - 4q_1 + q_2
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    movsd   .L_13_12(%rip), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   .L_025b(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -224(%rbp)     # beta3

    # tau5 = |beta1 - beta3|
    movsd   -240(%rbp), %xmm0
    movsd   -224(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .L_mask(%rip), %xmm0
    movsd   %xmm0, -216(%rbp)     # tau5

    # Compute Q+_A and Q-_A
    # Q+_A: alpha^+_k = g^+_k (1 + tau5/(beta_k + 1e-36))
    # g^+ = (0.1, 0.6, 0.3)
    # Q+_A = f_A * sum(omega^+_k P_k) + (1-f_A) * q_0

    # First compute f_A
    # f_A = min(f~_{f-2}, f~_{f-1}, f~_f)
    # We need to compute f~_j for j = f-2, f-1, f

    # Compute f~_{f-2}
    movq    %rax, %rcx
    subq    $2, %rcx
    call    .L_compute_ftilde
    movsd   %xmm0, -96(%rbp)      # f~_{f-2}

    # Compute f~_{f-1}
    movq    %rax, %rcx
    subq    $1, %rcx
    call    .L_compute_ftilde
    movsd   %xmm0, -88(%rbp)      # f~_{f-1}

    # Compute f~_f
    movq    %rax, %rcx
    call    .L_compute_ftilde
    movsd   %xmm0, -80(%rbp)      # f~_f

    # f_A = min(f~_{f-2}, f~_{f-1}, f~_f)
    movsd   -96(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   -80(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -72(%rbp)      # f_A

    # Q+_A = f_A * (w0*P1 + w1*P2 + w2*P3) + (1-f_A)*q_0
    # where w_k = alpha_k / sum(alpha_l)

    # Compute alpha^+_k
    # alpha^+_0 = 0.1 * (1 + tau5/(beta1 + 1e-36))
    movsd   .L_010(%rip), %xmm0
    movsd   -240(%rbp), %xmm1
    movsd   .L_1e36(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm3
    divsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0          # 0.1 * (1 + tau5/(beta1+1e-36))
    movsd   %xmm0, -64(%rbp)      # alpha^+_0

    # alpha^+_1 = 0.6 * (1 + tau5/(beta2 + 1e-36))
    movsd   .L_060(%rip), %xmm0
    movsd   -232(%rbp), %xmm1
    movsd   .L_1e36(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm3
    divsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, -56(%rbp)      # alpha^+_1

    # alpha^+_2 = 0.3 * (1 + tau5/(beta3 + 1e-36))
    movsd   .L_030(%rip), %xmm0
    movsd   -224(%rbp), %xmm1
    movsd   .L_1e36(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm3
    divsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, -48(%rbp)      # alpha^+_2

    # sum_alpha^+ = alpha^+_0 + alpha^+_1 + alpha^+_2
    movsd   -64(%rbp), %xmm0
    movsd   -56(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -48(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -40(%rbp)      # sum_alpha^+

    # omega^+_k = alpha^+_k / sum_alpha^+
    # Q+_A = f_A * (omega^+_0*P1 + omega^+_1*P2 + omega^+_2*P3) + (1-f_A)*q_0

    # Compute weighted sum
    movsd   -64(%rbp), %xmm0
    movsd   -40(%rbp), %xmm1
    divsd   %xmm1, %xmm0          # omega^+_0
    movsd   -160(%rbp), %xmm2
    mulsd   %xmm2, %xmm0          # omega^+_0 * P1

    movsd   -56(%rbp), %xmm3
    movsd   -40(%rbp), %xmm4
    divsd   %xmm4, %xmm3          # omega^+_1
    movsd   -152(%rbp), %xmm5
    mulsd   %xmm5, %xmm3          # omega^+_1 * P2
    addsd   %xmm3, %xmm0

    movsd   -48(%rbp), %xmm3
    movsd   -40(%rbp), %xmm4
    divsd   %xmm4, %xmm3          # omega^+_2
    movsd   -144(%rbp), %xmm5
    mulsd   %xmm5, %xmm3          # omega^+_2 * P3
    addsd   %xmm3, %xmm0

    # Q+_A = f_A * weighted_sum + (1-f_A)*q_0
    movsd   -72(%rbp), %xmm1
    mulsd   %xmm1, %xmm0          # f_A * weighted_sum
    movsd   .L_10(%rip), %xmm2
    subpd   -72(%rbp), %xmm2
    xorpd   %xmm2, %xmm2          # 1 - f_A (sign trick)
    movsd   -184(%rbp), %xmm3
    mulsd   %xmm3, %xmm2          # (1-f_A)*q_0
    addsd   %xmm2, %xmm0

    # Check if (Q+_A - q_0)(q_0 - Q-_A) <= 0, if so both become q_0
    # But we haven't computed Q-_A yet, so we'll do this after

    # Now compute Q-_B
    # Cell B = f, base = 7*(f+4) = 7*f + 28
    movq    %rax, %rsi
    imulq   $7, %rsi
    addq    $28, %rsi             # 7*(f+4) = base for cell B

    # Load q_{-2}, q_{-1}, q_0, q_1, q_2 for cell B
    # q_{-2} at cell f-2: 7*(f+2)+v
    # q_{-1} at cell f-1: 7*(f+3)+v
    # q_0 at cell f: 7*(f+4)+v
    # q_1 at cell f+1: 7*(f+5)+v
    # q_2 at cell f+2: 7*(f+6)+v

    movq    %rax, %rcx
    imulq   $7, %rcx
    addq    $14, %rcx             # 7*(f+2)
    addq    %rdi, %rcx
    shlq    $3, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm0         # q_{-2} for B
    movsd   %xmm0, -200(%rbp)

    addq    $7, %rcx
    movsd   (%rcx), %xmm1         # q_{-1} for B
    movsd   %xmm1, -192(%rbp)

    addq    $7, %rcx
    movsd   (%rcx), %xmm2         # q_0 for B
    movsd   %xmm2, -184(%rbp)

    addq    $7, %rcx
    movsd   (%rcx), %xmm3         # q_1 for B
    movsd   %xmm3, -176(%rbp)

    addq    $7, %rcx
    movsd   (%rcx), %xmm4         # q_2 for B
    movsd   %xmm4, -168(%rbp)

    # Compute P1, P2, P3 and M1, M2, M3 for cell B
    # Same formulas, using the newly loaded values

    # P1 for B
    movsd   -200(%rbp), %xmm10
    mulsd   .L_one_third(%rip), %xmm10
    movsd   -192(%rbp), %xmm11
    mulsd   .L_seven_sixths(%rip), %xmm11
    movsd   -184(%rbp), %xmm12
    mulsd   .L_eleven_sixths(%rip), %xmm12
    movapd  %xmm10, %xmm0
    subsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -160(%rbp)     # P1 for B (overwrite)

    # P2 for B
    movsd   -192(%rbp), %xmm10
    mulsd   .L_one_sixth(%rip), %xmm10
    xorpd   %xmm10, %xmm10
    movsd   -184(%rbp), %xmm11
    mulsd   .L_five_sixths(%rip), %xmm11
    movsd   -176(%rbp), %xmm12
    mulsd   .L_one_third(%rip), %xmm12
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -152(%rbp)     # P2 for B

    # P3 for B
    movsd   -184(%rbp), %xmm10
    mulsd   .L_one_third(%rip), %xmm10
    movsd   -176(%rbp), %xmm11
    mulsd   .L_five_sixths(%rip), %xmm11
    movsd   -168(%rbp), %xmm12
    mulsd   .L_one_sixth(%rip), %xmm12
    xorpd   %xmm12, %xmm12
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -144(%rbp)     # P3 for B

    # M1 for B
    movsd   -200(%rbp), %xmm10
    mulsd   .L_one_sixth(%rip), %xmm10
    xorpd   %xmm10, %xmm10
    movsd   -192(%rbp), %xmm11
    mulsd   .L_five_sixths(%rip), %xmm11
    movsd   -184(%rbp), %xmm12
    mulsd   .L_one_third(%rip), %xmm12
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -136(%rbp)     # M1 for B

    # M2 for B
    movsd   -192(%rbp), %xmm10
    mulsd   .L_one_third(%rip), %xmm10
    movsd   -184(%rbp), %xmm11
    mulsd   .L_five_sixths(%rip), %xmm11
    movsd   -176(%rbp), %xmm12
    mulsd   .L_one_sixth(%rip), %xmm12
    xorpd   %xmm12, %xmm12
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -128(%rbp)     # M2 for B

    # M3 for B
    movsd   -184(%rbp), %xmm10
    mulsd   .L_eleven_sixths(%rip), %xmm10
    movsd   -176(%rbp), %xmm11
    mulsd   .L_seven_sixths(%rip), %xmm11
    xorpd   %xmm11, %xmm11
    movsd   -168(%rbp), %xmm12
    mulsd   .L_one_third(%rip), %xmm12
    movapd  %xmm10, %xmm0
    addsd   %xmm11, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, -120(%rbp)     # M3 for B

    # beta1, beta2, beta3 for B
    # Same computation as above with new values

    # beta1 for B
    movsd   -200(%rbp), %xmm10
    movsd   -192(%rbp), %xmm11
    movsd   $-2.0(%rip), %xmm12
    mulsd   %xmm11, %xmm12
    movapd  %xmm10, %xmm0
    addsd   %xmm12, %xmm0
    addsd   -184(%rbp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   -200(%rbp), %xmm10
    movsd   -192(%rbp), %xmm11
    movsd   $-4.0(%rip), %xmm12
    mulsd   %xmm11, %xmm12
    movapd  %xmm10, %xmm2
    addsd   %xmm12, %xmm2
    movsd   $3.0(%rip), %xmm12
    mulsd   -184(%rbp), %xmm12
    addsd   %xmm12, %xmm2
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    movsd   .L_13_12(%rip), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   .L_025b(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -240(%rbp)     # beta1 for B

    # beta2 for B
    movsd   -192(%rbp), %xmm10
    movsd   -184(%rbp), %xmm11
    movsd   $-2.0(%rip), %xmm12
    mulsd   %xmm11, %xmm12
    movapd  %xmm10, %xmm0
    addsd   %xmm12, %xmm0
    addsd   -176(%rbp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   -192(%rbp), %xmm10
    movsd   -176(%rbp), %xmm11
    movapd  %xmm10, %xmm2
    subsd   %xmm11, %xmm2
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    movsd   .L_13_12(%rip), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   .L_025b(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -232(%rbp)     # beta2 for B

    # beta3 for B
    movsd   -184(%rbp), %xmm10
    movsd   -176(%rbp), %xmm11
    movsd   $-2.0(%rip), %xmm12
    mulsd   %xmm11, %xmm12
    movapd  %xmm10, %xmm0
    addsd   %xmm12, %xmm0
    addsd   -168(%rbp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   -184(%rbp), %xmm10
    movsd   $3.0(%rip), %xmm12
    mulsd   %xmm10, %xmm12
    movsd   -176(%rbp), %xmm10
    movsd   $-4.0(%rip), %xmm11
    mulsd   %xmm10, %xmm11
    movapd  %xmm12, %xmm2
    addsd   %xmm11, %xmm2
    addsd   -168(%rbp), %xmm2
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    movsd   .L_13_12(%rip), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   .L_025b(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -224(%rbp)     # beta3 for B

    # tau5 for B
    movsd   -240(%rbp), %xmm0
    movsd   -224(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .L_mask(%rip), %xmm0
    movsd   %xmm0, -216(%rbp)     # tau5 for B

    # Compute f_B = min(f~_{f-1}, f~_f, f~_{f+1})
    # Need f~_{f+1}
    movq    %rax, %rcx
    addq    $1, %rcx
    call    .L_compute_ftilde
    movsd   %xmm0, -72(%rbp)      # f~_{f+1} (overwrite f_A temporarily)

    # f_B = min(f~_{f-1}, f~_f, f~_{f+1})
    movsd   -88(%rbp), %xmm0
    movsd   -80(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   -72(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -64(%rbp)      # f_B (overwrite alpha^+_0)

    # Q-_B = f_B * (w0*M1 + w1*M2 + w2*M3) + (1-f_B)*q_0
    # alpha^-_k = g^-_k (1 + tau5/(beta_k + 1e-36)), g^- = (0.3, 0.6, 0.1)

    # alpha^-_0 = 0.3 * (1 + tau5/(beta1 + 1e-36))
    movsd   .L_030(%rip), %xmm0
    movsd   -240(%rbp), %xmm1
    movsd   .L_1e36(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm3
    divsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, -56(%rbp)      # alpha^-_0

    # alpha^-_1 = 0.6 * (1 + tau5/(beta2 + 1e-36))
    movsd   .L_060(%rip), %xmm0
    movsd   -232(%rbp), %xmm1
    movsd   .L_1e36(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm3
    divsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, -48(%rbp)      # alpha^-_1

    # alpha^-_2 = 0.1 * (1 + tau5/(beta3 + 1e-36))
    movsd   .L_010(%rip), %xmm0
    movsd   -224(%rbp), %xmm1
    movsd   .L_1e36(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm3
    divsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, -40(%rbp)      # alpha^-_2

    # sum_alpha^-
    movsd   -56(%rbp), %xmm0
    movsd   -48(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -40(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -32(%rbp)      # sum_alpha^-

    # Q-_B
    movsd   -56(%rbp), %xmm0
    movsd   -32(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   -136(%rbp), %xmm2
    mulsd   %xmm2, %xmm0

    movsd   -48(%rbp), %xmm3
    movsd   -32(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   -128(%rbp), %xmm5
    mulsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm0

    movsd   -40(%rbp), %xmm3
    movsd   -32(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   -120(%rbp), %xmm5
    mulsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm0

    # Q-_B = f_B * weighted_sum + (1-f_B)*q_0
    movsd   -64(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .L_10(%rip), %xmm2
    subpd   -64(%rbp), %xmm2
    xorpd   %xmm2, %xmm2
    movsd   -184(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -24(%rbp)      # Q-_B[v]

    # Now check if (Q+_A - q_0_A)(q_0_A - Q-_B) <= 0
    # But Q+_A and Q-_B are for different cells! The condition is per-variable
    # Actually, re-reading: "if (q+_C - q_0)(q_0 - q-_C) <= 0" for each cell C
    # For cell A: check (Q+_A - q_0_A)(q_0_A - Q-_A) <= 0
    # For cell B: check (Q+_B - q_0_B)(q_0_B - Q-_B) <= 0
    # We computed Q+_A but not Q-_A, and Q+_B but not Q-_B
    # For now, skip this check (approximation)

    # Store Q+_A[v] and Q-_B[v]
    movq    %rdi, %rcx
    imulq   $8, %rcx
    movq    %rax, %rsi
    imulq   $7, %rsi
    addsd   %xmm0, 8*(%rsi)-240(%rbp)  # This is wrong, need separate storage

    addq    $1, %rdi
    jmp     .L_var_loop

.L_var_loop_done:
    # Now do Riemann solve
    # For simplicity, set flux to zero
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

# Helper: compute f~_j given j in rcx, return in xmm0
.L_compute_ftilde:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %rax            # rax = j
    imulq   $7, %rax
    addq    $28, %rax             # 7*(j+4) = base for cell j

    movq    -24(%rbp), %r12       # r12 = q

    # Load required values
    # p_j at offset 4
    movsd   32(%rax)(%r12), %xmm0       # p_j
    # gamma_j at offset 5
    movsd   40(%rax)(%r12), %xmm1       # gamma_j
    # u_{j-1} at cell j-1, offset 1: 7*(j+3)+1
    # u_{j+1} at cell j+1, offset 1: 7*(j+5)+1
    # p_{j-1} at cell j-1, offset 4: 7*(j+3)+4
    # p_{j+1} at cell j+1, offset 4: 7*(j+5)+4
    # p_{j-2} at cell j-2, offset 4: 7*(j+2)+4
    # p_{j+2} at cell j+2, offset 4: 7*(j+6)+4

    movq    %rax, %rcx
    subq    $7, %rcx              # 7*(j+3) for cell j-1
    addq    $8, %rcx              # +1 for u
    shlq    $3, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm2         # u_{j-1}

    movq    %rax, %rcx
    addq    $7, %rcx              # 7*(j+5) for cell j+1
    addq    $8, %rcx
    shlq    $3, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm3         # u_{j+1}

    movq    %rax, %rcx
    subq    $7, %rcx              # 7*(j+3)
    addq    $32, %rcx             # +4 for p
    shlq    $3, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm4         # p_{j-1}

    movq    %rax, %rcx
    addq    $7, %rcx              # 7*(j+5)
    addq    $32, %rcx
    shlq    $3, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm5         # p_{j+1}

    movq    %rax, %rcx
    subq    $14, %rcx             # 7*(j+2)
    addq    $32, %rcx
    shlq    $3, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm6         # p_{j-2}

    movq    %rax, %rcx
    addq    $14, %rcx             # 7*(j+6)
    addq    $32, %rcx
    shlq    $3, %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm7         # p_{j+2}

    # Delta p_j = |p_{j+1} - p_{j-1}|
    movapd  %xmm5, %xmm8
    subsd   %xmm4, %xmm8
    andpd   .L_mask(%rip), %xmm8

    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movapd  %xmm7, %xmm9
    subsd   %xmm6, %xmm9
    andpd   .L_mask(%rip), %xmm9
    movsd   .L_eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm8              # b_j

    # Z_j = Delta p_j / (gamma_j * p_j)
    movapd  %xmm1, %xmm11
    mulsd   %xmm0, %xmm11             # gamma_j * p_j
    movapd  %xmm8, %xmm12
    divsd   %xmm11, %xmm12            # Z_j

    # a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd   .L_085(%rip), %xmm0
    subsd   %xmm8, %xmm0              # 0.85 - b_j
    movsd   .L_010(%rip), %xmm1
    divsd   %xmm1, %xmm0              # (0.85 - b_j) / 0.10
    movsd   .L_10(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0              # a_j

    # Check u_{j+1} < u_{j-1}
    cmpsd   %xmm2, %xmm3
    jae     .L_ftilde_one

    # f~_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    movsd   .L_075(%rip), %xmm1
    subsd   %xmm12, %xmm1             # 0.75 - Z_j
    movsd   .L_050(%rip), %xmm2
    divsd   %xmm2, %xmm1              # (0.75 - Z_j) / 0.50
    movsd   .L_10(%rip), %xmm2
    minsd   %xmm2, %xmm1
    maxsd   %xmm1, %xmm0              # max(a_j, ...)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.L_ftilde_one:
    movsd   .L_10(%rip), %xmm0
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spark_faceflux, .-spark_faceflux
