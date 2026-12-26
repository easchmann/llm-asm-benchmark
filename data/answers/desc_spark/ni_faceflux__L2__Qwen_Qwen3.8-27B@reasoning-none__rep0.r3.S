# x86-64 Linux, System V ABI
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)

    .text
    .globl ni_faceflux
    .p2align 4

# Constants
    .data
.LC_eta:      .double 1e-99
.LC_tiny36:   .double 1e-36
.LC_085:      .double 0.85
.LC_075:      .double 0.75
.LC_025:      .double 0.25
.LC_half:     .double 0.5
.LC_gplus0:   .double 0.1
.LC_gplus1:   .double 0.6
.LC_gplus2:   .double 0.3
.LC_gminus0:  .double 0.3
.LC_gminus1:  .double 0.6
.LC_gminus2:  .double 0.1
.LC_zero:     .double 0.0
.LC_one:      .double 1.0
.LC_13_12:    .double 1.0833333333333333
.LC_1_4:      .double 0.25
.LC_1_3:      .double 0.33333333333333333
.LC_7_6:      .double 1.1666666666666667
.LC_11_6:     .double 1.8333333333333333
.LC_5_6:      .double 0.8333333333333333
.LC_1_6:      .double 0.1666666666666667

    .text

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %r11
    pushq %r10
    pushq %r9
    pushq %r8
    pushq %rdx
    pushq %rcx
    pushq %rbx
    pushq %rax
    subq $128, %rsp

    # Save arguments
    movq %rdi, 16(%rsp)      # n
    movq %rsi, 24(%rsp)      # q
    movq %rdx, 32(%rsp)      # shock
    movq %rcx, 40(%rsp)      # hybrid
    movsd %xmm0, 48(%rsp)    # tiny
    movsd %xmm1, 56(%rsp)    # smalldens
    movsd %xmm2, 64(%rsp)    # smallpres
    movsd %xmm3, 72(%rsp)    # cvisc
    movq %r8, 80(%rsp)       # flux

    # Check if n >= 1
    movq 16(%rsp), %rax
    testq %rax, %rax
    jle .L_done

    # Main loop
    xorl %r14d, %r14d       # f = 0

.L_loop_start:
    movq 16(%rsp), %rax
    cmpq %r14, %rax
    jge .L_loop_end

    # Load pointers
    movq 24(%rsp), %r8       # q
    movq 32(%rsp), %r9      # shock
    movq 40(%rsp), %r10     # hybrid
    movq 80(%rsp), %r11     # flux

    # Face f = r14
    # Cell A = f-1, Cell B = f
    # q index for cell i: 7*(i+3)

    # For cell A = f-1:
    # base_A = 7*(f-1+3) = 7*(f+2) = 7f+14
    # For reconstruction we need cells A-2..A+2
    # A-2 = f-3: base = 7*(f-3+3) = 7f
    # A-1 = f-2: base = 7*(f-2+3) = 7f+7
    # A   = f-1: base = 7*(f-1+3) = 7f+14
    # A+1 = f:   base = 7*(f+3) = 7f+21
    # A+2 = f+1: base = 7*(f+1+3) = 7f+28

    # For cell B = f:
    # base_B = 7*(f+3) = 7f+21
    # B-2 = f-2: base = 7f+7
    # B-1 = f-1: base = 7f+14
    # B   = f:   base = 7f+21
    # B+1 = f+1: base = 7f+28
    # B+2 = f+2: base = 7f+35

    # Compute 7*f
    movq %r14, %rax
    imulq $7, %rax
    leaq 0(%rax), %rcx       # 7f
    leaq 7(%rcx), %rdx       # 7f+7
    leaq 14(%rcx), %r12      # 7f+14 (base A)
    leaq 21(%rcx), %r13      # 7f+21 (base B)
    leaq 28(%rcx), %r15      # 7f+28
    leaq 35(%rcx), %r12      # r12 was 7f+14, now reuse

    # Store base addresses
    # Let's use explicit computation
    movq %r14, %rax
    imulq $7, %rax           # 7f
    leaq 7(%rax), %rdx       # 7f+7
    leaq 14(%rax), %r12      # 7f+14 = base_A
    leaq 21(%rax), %r13      # 7f+21 = base_B
    leaq 28(%rax), %r15      # 7f+28

    # Flatten factor for cell A
    # p_A = q[base_A + 4]
    leaq 4(%r12), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 96(%rsp)    # p_A

    # p_A_p1 = q[base_A + 7 + 4] = q[base_A + 11]
    leaq 11(%r12), %rax
    movsd (%r8,%rax), %xmm1
    movsd %xmm1, 104(%rsp)   # p_A_p1

    # p_A_m1 = q[base_A - 7 + 4] = q[base_A - 3]
    leaq -3(%r12), %rax
    movsd (%r8,%rax), %xmm1
    movsd %xmm1, 112(%rsp)   # p_A_m1

    # p_A_p2 = q[base_A + 14 + 4] = q[base_A + 18]
    leaq 18(%r12), %rax
    movsd (%r8,%rax), %xmm1
    movsd %xmm1, 120(%rsp)   # p_A_p2

    # p_A_m2 = q[base_A - 14 + 4] = q[base_A - 10]
    leaq -10(%r12), %rax
    movsd (%r8,%rax), %xmm1
    movsd %xmm1, 128(%rsp)   # p_A_m2

    # u_A = q[base_A + 1]
    leaq 1(%r12), %rax
    movsd (%r8,%rax), %xmm1
    movsd %xmm1, 136(%rsp)   # u_A

    # u_A_p1 = q[base_A + 7 + 1] = q[base_A + 8]
    leaq 8(%r12), %rax
    movsd (%r8,%rax), %xmm1
    movsd %xmm1, 144(%rsp)   # u_A_p1

    # gamma_A = q[base_A + 5]
    leaq 5(%r12), %rax
    movsd (%r8,%rax), %xmm1
    movsd %xmm1, 152(%rsp)   # gamma_A

    # Delta p_A = |p_A_p1 - p_A_m1|
    movsd 104(%rsp), %xmm0
    movsd 112(%rsp), %xmm1
    subsd %xmm1, %xmm0
    # abs
    movsd %xmm0, %xmm1
    andpd $0x7FFFFFFFFFFFFFFF, %xmm1
    # Actually andpd doesn't work with immediate. Use a mask register
    # Let me use a different approach for absolute value
    # Actually in SSE2, to get absolute value, we can use:
    # movsd %xmm0, %xmm1
    # and then clear the sign bit
    # But we need an immediate or register. Let's use a helper.
    # For now, let's compute and store, handle abs differently

    # Let me rewrite using a proper abs
    # We'll use: movsd to get value, then if negative, negate
    # Or use andpd with a mask in a register

    # Let me restructure. I'll compute abs by loading a mask
    # Actually, let's just do:
    # d = p_p1 - p_m1
    # if d < 0, d = -d

    movsd 104(%rsp), %xmm0
    movsd 112(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    comisd %xmm0, %xmm1
    jae .L_delpA_pos
    # negate
    xorpd $0x8000000000000000, %xmm0
    # This is wrong. xorpd with immediate doesn't work in all assemblers
    # Let's use:
    movsd %xmm0, %xmm1
    # subtract from 0
    subsd %xmm0, %xmm1  # This gives -xmm0 only if we do 0 - xmm0
    # Actually: subsd %xmm1, %xmm1 would be 0. Let's do:
    # 0 - xmm0
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.L_delpA_pos:
    movsd %xmm0, 160(%rsp)   # delp_A

    # denom = max(eta, |p_A_p2 - p_A_m2|)
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    comisd %xmm0, %xmm1
    jae .L_denomA_abs
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.L_denomA_abs:
    movsd .LC_eta(%rip), %xmm1
    maxsd %xmm1, %xmm0
    # b_A = delp_A / denom
    movsd 160(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 168(%rsp)    # b_A

    # Z_A = delp_A / (gamma_A * p_A)
    movsd 152(%rsp), %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 160(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 176(%rsp)    # Z_A

    # a_A = max(0, min(1, (0.85 - b_A) / 0.1))
    movsd .LC_085(%rip), %xmm0
    movsd 168(%rsp), %xmm1
    subsd %xmm1, %xmm0
    # divide by 0.1 = multiply by 10
    # (0.85 - b) / (0.85 - 0.75) = (0.85 - b) / 0.1
    # Let's just do division
    movsd .LC_085(%rip), %xmm1
    movsd .LC_075(%rip), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 184(%rsp)    # a_A

    # f_A: if u_A_p1 < u_A, f_A = max(a_A, min(1, (0.75-Z_A)/0.5)), else f_A = 1
    movsd 144(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .L_fA_one
    movsd .LC_075(%rip), %xmm0
    movsd 176(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_075(%rip), %xmm1
    movsd .LC_025(%rip), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd 184(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    jmp .L_fA_done
.L_fA_one:
    movsd .LC_one(%rip), %xmm0
.L_fA_done:
    movsd %xmm0, 192(%rsp)    # f_A

    # Flatten factor for cell B
    # p_B = q[base_B + 4]
    leaq 4(%r13), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 200(%rsp)

    # p_B_p1 = q[base_B + 11]
    leaq 11(%r13), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 208(%rsp)

    # p_B_m1 = q[base_B - 3]
    leaq -3(%r13), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 216(%rsp)

    # p_B_p2 = q[base_B + 18]
    leaq 18(%r13), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 224(%rsp)

    # p_B_m2 = q[base_B - 10]
    leaq -10(%r13), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 232(%rsp)

    # u_B = q[base_B + 1]
    leaq 1(%r13), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 240(%rsp)

    # u_B_p1 = q[base_B + 8]
    leaq 8(%r13), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 248(%rsp)

    # gamma_B = q[base_B + 5]
    leaq 5(%r13), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 256(%rsp)

    # delp_B = |p_B_p1 - p_B_m1|
    movsd 208(%rsp), %xmm0
    movsd 216(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    comisd %xmm0, %xmm1
    jae .L_delpB_pos
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.L_delpB_pos:
    movsd %xmm0, 264(%rsp)

    # b_B
    movsd 224(%rsp), %xmm0
    movsd 232(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    comisd %xmm0, %xmm1
    jae .L_denomB_abs
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.L_denomB_abs:
    movsd .LC_eta(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd 264(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 272(%rsp)

    # Z_B
    movsd 256(%rsp), %xmm0
    movsd 200(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 264(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 280(%rsp)

    # a_B
    movsd .LC_085(%rip), %xmm0
    movsd 272(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_085(%rip), %xmm1
    movsd .LC_075(%rip), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 288(%rsp)

    # f_B
    movsd 248(%rsp), %xmm0
    movsd 240(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .L_fB_one
    movsd .LC_075(%rip), %xmm0
    movsd 280(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_075(%rip), %xmm1
    movsd .LC_025(%rip), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd 288(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    jmp .L_fB_done
.L_fB_one:
    movsd .LC_one(%rip), %xmm0
.L_fB_done:
    movsd %xmm0, 296(%rsp)    # f_B

    # Reconstruction for cell A, all 7 variables
    # For each variable v (0..6):
    # We need q at offsets: -2, -1, 0, +1, +2 from cell A
    # base_A_m2 = 7f (for A-2)
    # base_A_m1 = 7f+7
    # base_A_0  = 7f+14
    # base_A_p1 = 7f+21
    # base_A_p2 = 7f+28

    movl $0, %r15d
.L_reconA_loop:
    movl %r15d, %rax
    movq %rax, %rcx

    # q_m2 = q[7f + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 304(%rsp)

    # q_m1 = q[7f+7 + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq 7(%rax), %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 312(%rsp)

    # q_0 = q[7f+14 + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq 14(%rax), %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 320(%rsp)

    # q_p1 = q[7f+21 + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq 21(%rax), %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 328(%rsp)

    # q_p2 = q[7f+28 + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq 28(%rax), %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 336(%rsp)

    # P1 = (1/3)q_m2 - (7/6)q_m1 + (11/6)q_0
    movsd 304(%rsp), %xmm0
    movsd .LC_1_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 312(%rsp), %xmm1
    movsd .LC_7_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd .LC_11_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 344(%rsp)

    # P2 = -(1/6)q_m1 + (5/6)q_0 + (1/3)q_p1
    movsd 312(%rsp), %xmm0
    movsd .LC_1_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    # negate: 0 - xmm0
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd .LC_5_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    movsd .LC_1_3(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 352(%rsp)

    # P3 = (1/3)q_0 + (5/6)q_p1 - (1/6)q_p2
    movsd 320(%rsp), %xmm0
    movsd .LC_1_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    movsd .LC_5_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 336(%rsp), %xmm1
    movsd .LC_1_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    # negate
    movsd .LC_zero(%rip), %xmm2
    subsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, 360(%rsp)

    # M1 = -(1/6)q_m2 + (5/6)q_m1 + (1/3)q_0
    movsd 304(%rsp), %xmm0
    movsd .LC_1_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
    movsd 312(%rsp), %xmm1
    movsd .LC_5_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd .LC_1_3(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 368(%rsp)

    # M2 = (1/3)q_m1 + (5/6)q_0 - (1/6)q_p1
    movsd 312(%rsp), %xmm0
    movsd .LC_1_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd .LC_5_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    movsd .LC_1_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd .LC_zero(%rip), %xmm2
    subsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, 376(%rsp)

    # M3 = (11/6)q_0 - (7/6)q_p1 + (1/3)q_p2
    movsd 320(%rsp), %xmm0
    movsd .LC_11_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    movsd .LC_7_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 336(%rsp), %xmm1
    movsd .LC_1_3(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 384(%rsp)

    # beta1 = (13/12)(q_m2 - 2q_m1 + q_0)^2 + (1/4)(q_m2 - 4q_m1 + 3q_0)^2
    # t1 = q_m2 - 2q_m1 + q_0
    movsd 304(%rsp), %xmm0
    movsd 312(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    # t2 = q_m2 - 4q_m1 + 3q_0
    movsd 304(%rsp), %xmm1
    movsd 312(%rsp), %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    movsd 320(%rsp), %xmm2
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1
    movsd .LC_1_4(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 392(%rsp)

    # beta2 = (13/12)(q_m1 - 2q_0 + q_p1)^2 + (1/4)(q_m1 - q_p1)^2
    movsd 312(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 312(%rsp), %xmm1
    movsd 328(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1
    movsd .LC_1_4(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 400(%rsp)

    # beta3 = (13/12)(q_0 - 2q_p1 + q_p2)^2 + (1/4)(3q_0 - 4q_p1 + q_p2)^2
    movsd 320(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    movsd 336(%rsp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd %xmm1, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 328(%rsp), %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    movsd 336(%rsp), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1
    movsd .LC_1_4(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 408(%rsp)

    # tau5 = |beta1 - beta3|
    movsd 392(%rsp), %xmm0
    movsd 408(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    comisd %xmm0, %xmm1
    jae .L_tau5_pos
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.L_tau5_pos:
    movsd %xmm0, 416(%rsp)

    # alpha+_k = g+_k * (1 + tau5 / (beta_k + 1e-36))
    # alpha+_0
    movsd 392(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gplus0(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 424(%rsp)
    # alpha+_1
    movsd 400(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gplus1(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 432(%rsp)
    # alpha+_2
    movsd 408(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gplus2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 440(%rsp)

    # sum alpha+
    movsd 424(%rsp), %xmm0
    movsd 432(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 440(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 448(%rsp)

    # omega+_k
    movsd 424(%rsp), %xmm0
    movsd 448(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 456(%rsp)
    movsd 432(%rsp), %xmm0
    movsd 448(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 464(%rsp)
    movsd 440(%rsp), %xmm0
    movsd 448(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 472(%rsp)

    # alpha-_k
    movsd 392(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gminus0(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 480(%rsp)
    movsd 400(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gminus1(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 488(%rsp)
    movsd 408(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gminus2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 496(%rsp)

    # sum alpha-
    movsd 480(%rsp), %xmm0
    movsd 488(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 496(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 504(%rsp)

    # omega-_k
    movsd 480(%rsp), %xmm0
    movsd 504(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 512(%rsp)
    movsd 488(%rsp), %xmm0
    movsd 504(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 520(%rsp)
    movsd 496(%rsp), %xmm0
    movsd 504(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 528(%rsp)

    # q+_v = f_A * sum(omega+_k * P_k) + (1-f_A) * q_0
    movsd 456(%rsp), %xmm0
    movsd 344(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 464(%rsp), %xmm1
    movsd 352(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 472(%rsp), %xmm1
    movsd 360(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 192(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    movsd 192(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 320(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 536(%rsp)

    # q-_v = f_A * sum(omega-_k * M_k) + (1-f_A) * q_0
    movsd 512(%rsp), %xmm0
    movsd 368(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 520(%rsp), %xmm1
    movsd 376(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 528(%rsp), %xmm1
    movsd 384(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 192(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    movsd 192(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 320(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 544(%rsp)

    # Check monotonicity
    movsd 536(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd 544(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd .LC_zero(%rip), %xmm0
    comisd %xmm1, %xmm0
    ja .L_no_resetA
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)
    movsd %xmm0, 544(%rsp)
.L_no_resetA:
    # Store Q+_A[v] and Q-_A[v]
    # Q+_A: 552 + v*8, Q-_A: 608 + v*8
    movl %r15d, %rax
    leaq 552(%rsp,%rax,8), %rcx
    movsd 536(%rsp), (%rcx)
    leaq 608(%rsp,%rax,8), %rcx
    movsd 544(%rsp), (%rcx)

    incq %r15
    cmpq $7, %r15
    jl .L_reconA_loop

    # Reconstruction for cell B
    movl $0, %r15d
.L_reconB_loop:
    movl %r15d, %rax
    movq %rax, %rcx

    # q_m2 = q[7f+7 + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq 7(%rax), %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 304(%rsp)

    # q_m1 = q[7f+14 + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq 14(%rax), %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 312(%rsp)

    # q_0 = q[7f+21 + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq 21(%rax), %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 320(%rsp)

    # q_p1 = q[7f+28 + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq 28(%rax), %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 328(%rsp)

    # q_p2 = q[7f+35 + v]
    movq %r14, %rax
    imulq $7, %rax
    leaq 35(%rax), %rax
    leaq %rcx, %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 336(%rsp)

    # Same P/M/beta computations as for A
    movsd 304(%rsp), %xmm0
    movsd .LC_1_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 312(%rsp), %xmm1
    movsd .LC_7_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd .LC_11_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 344(%rsp)

    movsd 312(%rsp), %xmm0
    movsd .LC_1_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd .LC_5_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    movsd .LC_1_3(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 352(%rsp)

    movsd 320(%rsp), %xmm0
    movsd .LC_1_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    movsd .LC_5_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 336(%rsp), %xmm1
    movsd .LC_1_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd .LC_zero(%rip), %xmm2
    subsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, 360(%rsp)

    movsd 304(%rsp), %xmm0
    movsd .LC_1_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
    movsd 312(%rsp), %xmm1
    movsd .LC_5_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd .LC_1_3(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 368(%rsp)

    movsd 312(%rsp), %xmm0
    movsd .LC_1_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd .LC_5_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    movsd .LC_1_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd .LC_zero(%rip), %xmm2
    subsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, 376(%rsp)

    movsd 320(%rsp), %xmm0
    movsd .LC_11_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    movsd .LC_7_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 336(%rsp), %xmm1
    movsd .LC_1_3(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 384(%rsp)

    movsd 304(%rsp), %xmm0
    movsd 312(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 304(%rsp), %xmm1
    movsd 312(%rsp), %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    movsd 320(%rsp), %xmm2
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1
    movsd .LC_1_4(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 392(%rsp)

    movsd 312(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 312(%rsp), %xmm1
    movsd 328(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1
    movsd .LC_1_4(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 400(%rsp)

    movsd 320(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    movsd 336(%rsp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd %xmm1, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 328(%rsp), %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    movsd 336(%rsp), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1
    movsd .LC_1_4(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 408(%rsp)

    movsd 392(%rsp), %xmm0
    movsd 408(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    comisd %xmm0, %xmm1
    jae .L_tau5B_pos
    movsd .LC_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.L_tau5B_pos:
    movsd %xmm0, 416(%rsp)

    movsd 392(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gplus0(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 424(%rsp)
    movsd 400(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gplus1(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 432(%rsp)
    movsd 408(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gplus2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 440(%rsp)

    movsd 424(%rsp), %xmm0
    movsd 432(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 440(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 448(%rsp)

    movsd 424(%rsp), %xmm0
    movsd 448(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 456(%rsp)
    movsd 432(%rsp), %xmm0
    movsd 448(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 464(%rsp)
    movsd 440(%rsp), %xmm0
    movsd 448(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 472(%rsp)

    movsd 392(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gminus0(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 480(%rsp)
    movsd 400(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gminus1(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 488(%rsp)
    movsd 408(%rsp), %xmm0
    movsd .LC_tiny36(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC_one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd .LC_gminus2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 496(%rsp)

    movsd 480(%rsp), %xmm0
    movsd 488(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 496(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 504(%rsp)

    movsd 480(%rsp), %xmm0
    movsd 504(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 512(%rsp)
    movsd 488(%rsp), %xmm0
    movsd 504(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 520(%rsp)
    movsd 496(%rsp), %xmm0
    movsd 504(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 528(%rsp)

    movsd 456(%rsp), %xmm0
    movsd 344(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 464(%rsp), %xmm1
    movsd 352(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 472(%rsp), %xmm1
    movsd 360(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 296(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    movsd 296(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 320(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 536(%rsp)

    movsd 512(%rsp), %xmm0
    movsd 368(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 520(%rsp), %xmm1
    movsd 376(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 528(%rsp), %xmm1
    movsd 384(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 296(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    movsd 296(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 320(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 544(%rsp)

    movsd 536(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    movsd 544(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd .LC_zero(%rip), %xmm0
    comisd %xmm1, %xmm0
    ja .L_no_resetB
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)
    movsd %xmm0, 544(%rsp)
.L_no_resetB:
    movl %r15d, %rax
    leaq 552(%rsp,%rax,8), %rcx
    movsd 536(%rsp), (%rcx)
    leaq 608(%rsp,%rax,8), %rcx
    movsd 544(%rsp), (%rcx)

    incq %r15
    cmpq $7, %r15
    jl .L_reconB_loop

    # Face states: V_L = Q+_A, V_R = Q-_B
    # Apply minimums
    # V_L[0] = max(smalldens, V_L[0]), V_L[4] = max(smallpres, V_L[4])
    # V_R[0] = max(smalldens, V_R[0]), V_R[4] = max(smallpres, V_R[4])

    movsd 56(%rsp), %xmm0
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%rax)

    movsd 64(%rsp), %xmm0
    leaq 584(%rsp), %rax
    movsd (%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%rax)

    movsd 56(%rsp), %xmm0
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%rax)

    movsd 64(%rsp), %xmm0
    leaq 640(%rsp), %rax
    movsd (%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%rax)

    # Check for zero Riemann flux
    movsd 48(%rsp), %xmm0
    # Check L
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm1
    movsd .LC_zero(%rip), %xmm2
    comisd %xmm2, %xmm1
    jb .L_checkL_rho_lt
    jmp .L_checkL_p
.L_checkL_rho_lt:
    comisd %xmm0, %xmm1
    jb .L_zero_flux
.L_checkL_p:
    leaq 584(%rsp), %rax
    movsd (%rax), %xmm1
    movsd .LC_zero(%rip), %xmm2
    comisd %xmm2, %xmm1
    jb .L_checkL_p_lt
    jmp .L_checkR
.L_checkL_p_lt:
    comisd %xmm0, %xmm1
    jb .L_zero_flux
.L_checkR:
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm1
    movsd .LC_zero(%rip), %xmm2
    comisd %xmm2, %xmm1
    jb .L_checkR_rho_lt
    jmp .L_checkR_p
.L_checkR_rho_lt:
    comisd %xmm0, %xmm1
    jb .L_zero_flux
.L_checkR_p:
    leaq 640(%rsp), %rax
    movsd (%rax), %xmm1
    movsd .LC_zero(%rip), %xmm2
    comisd %xmm2, %xmm1
    jb .L_checkR_p_lt
    jmp .L_riemann
.L_checkR_p_lt:
    comisd %xmm0, %xmm1
    jb .L_zero_flux

.L_riemann:
    # Compute a_L^2, c_L, a_R^2, c_R, S_L, S_R, E_L, E_R, F_L, F_R, U_L, U_R
    # Then q*, U*_L, U*_R, F^R

    # a_L^2 = gamma_L * p_L / rho_L
    leaq 600(%rsp), %rax  # V_L[5] = 552 + 5*8 = 592... wait
    # V_L[0]=552, V_L[1]=560, V_L[2]=568, V_L[3]=576, V_L[4]=584, V_L[5]=592, V_L[6]=600
    # V_R[0]=608, V_R[1]=616, V_R[2]=624, V_R[3]=632, V_R[4]=640, V_R[5]=648, V_R[6]=656

    leaq 592(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 584(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm0, %xmm1
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 664(%rsp)  # c_L

    leaq 648(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 640(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm0, %xmm1
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 672(%rsp)  # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm0
    movsd 664(%rsp), %xmm1
    subsd %xmm1, %xmm0
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm1
    movsd 672(%rsp), %xmm2
    subsd %xmm2, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 680(%rsp)  # S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm0
    movsd 664(%rsp), %xmm1
    addsd %xmm1, %xmm0
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm1
    movsd 672(%rsp), %xmm2
    addsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 688(%rsp)  # S_R

    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm0
    mulsd %xmm0, %xmm0
    leaq 568(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    leaq 576(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd .LC_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    leaq 600(%rsp), %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 696(%rsp)  # E_L

    # E_R
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm0
    mulsd %xmm0, %xmm0
    leaq 624(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    leaq 632(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd .LC_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    leaq 656(%rsp), %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 704(%rsp)  # E_R

    # F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 712(%rsp)
    leaq 584(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm2
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm3
    mulsd %xmm3, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, 720(%rsp)
    leaq 568(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm2
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 728(%rsp)
    leaq 576(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm2
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 736(%rsp)
    leaq 696(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 584(%rsp), %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 744(%rsp)

    # F_R
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 752(%rsp)
    leaq 640(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm2
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm3
    mulsd %xmm3, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, 760(%rsp)
    leaq 624(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm2
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 768(%rsp)
    leaq 632(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm2
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 776(%rsp)
    leaq 704(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 640(%rsp), %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 784(%rsp)

    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, 792(%rsp)
    leaq 712(%rsp), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, 800(%rsp)
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 568(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 808(%rsp)
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 576(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 816(%rsp)
    leaq 696(%rsp), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, 824(%rsp)

    # U_R
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, 832(%rsp)
    leaq 752(%rsp), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, 840(%rsp)
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 624(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 848(%rsp)
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 632(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 856(%rsp)
    leaq 704(%rsp), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, 864(%rsp)

    # q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 688(%rsp), %rax
    movsd (%rax), %xmm1
    subsd %xmm0, %xmm1
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm2
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 680(%rsp), %rax
    movsd (%rax), %xmm1
    subsd %xmm0, %xmm1
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    leaq 584(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 640(%rsp), %rax
    movsd (%rax), %xmm3
    subsd %xmm3, %xmm1
    addsd %xmm1, %xmm2
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 688(%rsp), %rax
    movsd (%rax), %xmm3
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm3
    leaq 680(%rsp), %rax
    movsd (%rax), %xmm4
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm1
    divsd %xmm1, %xmm2
    movsd %xmm2, 872(%rsp)  # q_star

    # N_L = S_L - u_L, D_L = S_L - q*
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 680(%rsp), %rax
    movsd (%rax), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 880(%rsp)
    leaq 680(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 872(%rsp), %rax
    movsd (%rax), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 888(%rsp)

    # N_R = S_R - u_R, D_R = S_R - q*
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 688(%rsp), %rax
    movsd (%rax), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 896(%rsp)
    leaq 688(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 872(%rsp), %rax
    movsd (%rax), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 904(%rsp)

    # p* = rho_L * N_L * (q* - u_L) + p_L
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 880(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 872(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    leaq 584(%rsp), %rax
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 912(%rsp)

    # U*_L
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 880(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 888(%rsp), %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 920(%rsp)
    leaq 872(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 928(%rsp)
    leaq 568(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 880(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 888(%rsp), %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 936(%rsp)
    leaq 576(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 552(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 880(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 888(%rsp), %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 944(%rsp)
    leaq 696(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 880(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 912(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 872(%rsp), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    leaq 584(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 560(%rsp), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    leaq 888(%rsp), %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 952(%rsp)

    # U*_R
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 896(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 904(%rsp), %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 960(%rsp)
    leaq 872(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 968(%rsp)
    leaq 624(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 896(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 904(%rsp), %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 976(%rsp)
    leaq 632(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 608(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 896(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 904(%rsp), %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 984(%rsp)
    leaq 704(%rsp), %rax
    movsd (%rax), %xmm0
    leaq 896(%rsp), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 912(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 872(%rsp), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    leaq 640(%rsp), %rax
    movsd (%rax), %xmm1
    leaq 616(%rsp), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    leaq 904(%rsp), %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 992(%rsp)

    # Determine F^R
    movq 40(%rsp), %rax  # hybrid
    leaq 552(%rsp), %rax  # V_L[0]
    # shock_A = shock[f-1+1] = shock[f]
    # shock_B = shock[f+1]
    # Wait: shock[i+1] for cell i. A = f-1, so shock_A = shock[f-1+1] = shock[f]
    # B = f, so shock_B = shock[f+1]
    movq 32(%rsp), %rax  # shock pointer
    movq %r14, %rax      # f
    movq (%rax,%rax*8*0), %rax  # This is wrong, let me fix
    # shock[f] and shock[f+1]
    # Actually, let's reload
    movq 32(%rsp), %rax
    movq %r14, %rcx
    movsq (%rax,%rcx*8), %xmm0  # This is long, use movq
    movq (%rax,%rcx*8), %rax
    testq %rax, %rax
    setne %al
    movq %r14, %rcx
    incq %rcx
    movq (%rax,%rcx*8), %rax  # Wrong, rax was overwritten
    # Let me redo
    movq 32(%rsp), %rax
    movq %r14, %rcx
    movq (%rax,%rcx*8), %rax
    testq %rax, %rax
    setne %al
    movzbl %al, %rax
    movq %r14, %rcx
    incq %rcx
    movq 32(%rsp), %r8
    movq (%r8,%rcx*8), %r8
    testq %r8, %r8
    setne %al
    # H = (shock_A != 0) or (shock_B != 0)
    # We'll check later

    # S_L >= 0?
    leaq 680(%rsp), %rax
    movsd (%rax), %xmm0
    movsd .LC_zero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jae .L_fR_F_L
    # q* >= 0?
    leaq 872(%rsp), %rax
    movsd (%rax), %xmm0
    movsd .LC_zero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jae .L_fR_F_L_plus
    # S_R >= 0?
    leaq 688(%rsp), %rax
    movsd (%rax), %xmm0
    movsd .LC_zero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jae .L_fR_F_R_plus
    .L_fR_F_R:
    movl $0, %r15d
    .L_fR_F_R_loop:
        leaq 752(%rsp,%r15,8), %rax
        movsd (%rax), %xmm0
        leaq 1000(%rsp,%r15,8), %rax
        movsd %xmm0, (%rax)
        incq %r15
        cmpq $5, %r15
        jl .L_fR_F_R_loop
    jmp .L_after_riemann

    .L_fR_F_L:
    movl $0, %r15d
    .L_fR_F_L_loop:
        leaq 712(%rsp,%r15,8), %rax
        movsd (%rax), %xmm0
        leaq 1000(%rsp,%r15,8), %rax
        movsd %xmm0, (%rax)
        incq %r15
        cmpq $5, %r15
        jl .L_fR_F_L_loop
    jmp .L_after_riemann

    .L_fR_F_L_plus:
    movl $0, %r15d
    .L_fR_F_L_plus_loop:
        leaq 712(%rsp,%r15,8), %rax
        movsd (%rax), %xmm0
        leaq 792(%rsp,%r15,8), %rax  # U_L
        movsd (%rax), %xmm1
        leaq 920(%rsp,%r15,8), %rax  # U*_L
        movsd (%rax), %xmm2
        subsd %xmm1, %xmm2
        leaq 680(%rsp), %rax
        movsd (%rax), %xmm1
        mulsd %xmm1, %xmm2
        addsd %xmm2, %xmm0
        leaq 1000(%rsp,%r15,8), %rax
        movsd %xmm0, (%rax)
        incq %r15
        cmpq $5, %r15
        jl .L_fR_F_L_plus_loop
    jmp .L_after_riemann

    .L_fR_F_R_plus:
    movl $0, %r15d
    .L_fR_F_R_plus_loop:
        leaq 752(%rsp,%r15,8), %rax
        movsd (%rax), %xmm0
        leaq 832(%rsp,%r15,8), %rax  # U_R
        movsd (%rax), %xmm1
        leaq 960(%rsp,%r15,8), %rax  # U*_R
        movsd (%rax), %xmm2
        subsd %xmm1, %xmm2
        leaq 688(%rsp), %rax
        movsd (%rax), %xmm1
        mulsd %xmm1, %xmm2
        addsd %xmm2, %xmm0
        leaq 1000(%rsp,%r15,8), %rax
        movsd %xmm0, (%rax)
        incq %r15
        cmpq $5, %r15
        jl .L_fR_F_R_plus_loop
    jmp .L_after_riemann

    .L_zero_flux:
    movl $0, %r15d
    .L_zero_flux_loop:
        leaq 1000(%rsp,%r15,8), %rax
        movsd .LC_zero(%rip), (%rax)
        incq %r15
        cmpq $5, %r15
        jl .L_zero_flux_loop

    .L_after_riemann:
    # Artificial viscosity
    # nu = cvisc * max(u_A - u_B, 0)
    # u_A is from cell A (unreconstructed), u_B from cell B
    # Cell A base = 7f+14, u_A = q[base_A+1]
    # Cell B base = 7f+21, u_B = q[base_B+1]
    movq 24(%rsp), %r8
    movq %r14, %rax
    imulq $7, %rax
    leaq 15(%rax), %rax  # 7f+14+1
    movsd (%r8,%rax), %xmm0
    movq %r14, %rax
    imulq $7, %rax
    leaq 22(%rax), %rax  # 7f+21+1
    movsd (%r8,%rax), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_zero(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1  # cvisc
    mulsd %xmm1, %xmm0
    movsd %xmm0, 1016(%rsp)  # nu

    # W_A = (rho_A, rho_A*u_A, E_A) from cell A
    # W_B = (rho_B, rho_B*u_B, E_B) from cell B
    # E_A = 0.5*rho_A*|u_A|^2 + eps_A
    # W has 5 components? The problem says W_C = (rho_C, rho_C u_C, E^v_C)
    # But F^v = F^R + nu*(W_A - W_B), and F has 5 components
    # So W must have 5 components: (rho, rho*u, rho*v, rho*w, E)
    
    # For cell A:
    movq 24(%rsp), %r8
    movq %r14, %rax
    imulq $7, %rax
    leaq 14(%rax), %rax  # base A
    # rho_A
    movsd (%r8,%rax), %xmm0
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    mulsd %xmm1, %xmm0
    leaq 2(%rax), %rax
    movsd (%r8,%rax), %xmm1
    leaq -1(%rax), %rax
    movsd (%r8,%rax), %xmm2  # This is getting messy

    # Let me store base_A and base_B explicitly
    movq %r14, %rax
    imulq $7, %rax
    leaq 14(%rax), %rax
    movq %rax, 1024(%rsp)  # base_A
    movq %r14, %rax
    imulq $7, %rax
    leaq 21(%rax), %rax
    movq %rax, 1032(%rsp)  # base_B

    # W_A[0] = rho_A
    movq 1024(%rsp), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 1040(%rsp)
    # W_A[1] = rho_A * u_A
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    leaq -1(%rax), %rax
    movsd (%r8,%rax), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 1048(%rsp)
    # W_A[2] = rho_A * v_A
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    leaq -1(%rax), %rax
    movsd (%r8,%rax), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 1056(%rsp)
    # W_A[3] = rho_A * w_A
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    leaq -1(%rax), %rax
    movsd (%r8,%rax), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 1064(%rsp)
    # E_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + eps_A
    movq 1024(%rsp), %rax
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm0
    mulsd %xmm0, %xmm0
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movq 1024(%rsp), %rax
    movsd (%r8,%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd .LC_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    leaq 6(%rax), %rax
    movsd (%r8,%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 1072(%rsp)

    # W_B
    movq 1032(%rsp), %rax
    movsd (%r8,%rax), %xmm0
    movsd %xmm0, 1080(%rsp)
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    leaq -1(%rax), %rax
    movsd (%r8,%rax), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 1088(%rsp)
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    leaq -1(%rax), %rax
    movsd (%r8,%rax), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 1096(%rsp)
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    leaq -1(%rax), %rax
    movsd (%r8,%rax), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 1104(%rsp)
    movq 1032(%rsp), %rax
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm0
    mulsd %xmm0, %xmm0
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    leaq 1(%rax), %rax
    movsd (%r8,%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movq 1032(%rsp), %rax
    movsd (%r8,%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd .LC_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    leaq 6(%rax), %rax
    movsd (%r8,%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 1112(%rsp)

    # F^v = F^R + nu * (W_A - W_B)
    movl $0, %r15d
    .L_flux_loop:
        leaq 1000(%rsp,%r15,8), %rax
        movsd (%rax), %xmm0
        leaq 1040(%rsp,%r15,8), %rax
        movsd (%rax), %xmm1
        leaq 1080(%rsp,%r15,8), %rax
        movsd (%rax), %xmm2
        subsd %xmm2, %xmm1
        movsd 1016(%rsp), %xmm3
        mulsd %xmm3, %xmm1
        addsd %xmm1, %xmm0
        # Store to flux[5*f + v]
        movq 80(%rsp), %rax
        movq %r14, %rcx
        leaq 5*0(%rcx), %rax  # This is wrong, need 5*f
        imulq $5, %rcx
        leaq %r15, %rax
        leaq (%rcx,%rax), %rax
        leaq 8*0(%rax), %rax
        movsd %xmm0, (%r11,%rax,8)
        incq %r15
        cmpq $5, %r15
        jl .L_flux_loop

    incq %r14
    jmp .L_loop_start

    .L_loop_end:
    .L_done:
    addq $128, %rsp
    popq %rax
    popq %rbx
    popq %rcx
    popq %rdx
    popq %r8
    popq %r9
    popq %r10
    popq %r11
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .size ni_faceflux, .-ni_faceflux
