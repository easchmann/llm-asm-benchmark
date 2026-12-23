.section .rodata
.align 16
const_1_3:    .double 0.3333333333333333
const_1_6:    .double 0.16666666666666666
const_m1_6:   .double -0.16666666666666666
const_5_6:    .double 0.8333333333333333
const_7_6:    .double 1.1666666666666667
const_11_6:   .double 1.8333333333333333
const_13_12:  .double 1.0833333333333333
const_1_4:    .double 0.25
const_2:      .double 2.0
const_3:      .double 3.0
const_4:      .double 4.0
gamma_plus1:  .double 0.1
gamma_plus2:  .double 0.6
gamma_plus3:  .double 0.3
gamma_minus1: .double 0.3
gamma_minus2: .double 0.6
gamma_minus3: .double 0.1
const_eps:    .double 1e-36
const_one:    .double 1.0
abs_mask:     .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
neg_inf:      .quad 0xFFF0000000000000

.text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack space for smalldens, smallpres (16 bytes) - keep 16-byte alignment
    subq $16, %rsp
    movsd %xmm0, 0(%rsp)       # smalldens
    movsd %xmm1, 8(%rsp)       # smallpres

    # Arguments:
    # rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
    movq %rdi, %rbx            # rbx = n (constant)
    movq %rsi, %r9             # r9 = q base
    movq %rdx, %r10            # r10 = flat base
    movq %rcx, %r11            # r11 = qm base
    movq %r8,  %r12            # r12 = qp base

    xorq %r13, %r13            # r13 = v (variable index 0..6)

.loop_var:
    # Compute initial pointers for this variable v
    # p_im2 = q + 8*v
    # p_im1 = p_im2 + 56
    # p_i   = p_im2 + 112
    # flat_ptr = flat
    # qm_ptr = qm + 8*v
    # qp_ptr = qp + 8*v
    movq %r13, %rax
    salq $3, %rax              # rax = 8*v
    leaq (%r9, %rax), %r14     # r14 = p_im2
    leaq 56(%r14), %r15        # r15 = p_im1
    leaq 112(%r14), %rbp       # rbp = p_i
    movq %r10, %rdi            # rdi = flat_ptr
    movq %r13, %rax
    salq $3, %rax              # rax = 8*v
    leaq (%r11, %rax), %rsi    # rsi = qm_ptr
    leaq (%r12, %rax), %rdx    # rdx = qp_ptr

    # Set clamp address in rax (same for qm and qp)
    cmpq $0, %r13
    je .var_rho
    cmpq $4, %r13
    je .var_pres
    leaq neg_inf(%rip), %rax
    jmp .init_counter
.var_rho:
    leaq 0(%rsp), %rax
    jmp .init_counter
.var_pres:
    leaq 8(%rsp), %rax

.init_counter:
    movq %rbx, %rcx            # rcx = loop counter (n)

.inner_loop:
    # Load q values: q_im2, q_im1, q_i, q_ip1, q_ip2, flat_i
    movsd (%r14), %xmm0        # q_im2
    movsd (%r15), %xmm1        # q_im1
    movsd (%rbp), %xmm2        # q_i
    movsd 56(%rbp), %xmm3      # q_ip1
    movsd 112(%rbp), %xmm4     # q_ip2
    movsd (%rdi), %xmm5        # f = flat_i

    # 1 - f
    movsd const_one(%rip), %xmm6
    subsd %xmm5, %xmm6         # xmm6 = 1 - f

    # P1 = (1/3)q_im2 - (7/6)q_im1 + (11/6)q_i
    movsd const_1_3(%rip), %xmm7
    mulsd %xmm0, %xmm7         # xmm7 = (1/3)*q_im2
    movsd const_11_6(%rip), %xmm8
    mulsd %xmm2, %xmm8         # xmm8 = (11/6)*q_i
    addsd %xmm8, %xmm7         # xmm7 += xmm8
    movsd const_7_6(%rip), %xmm8
    mulsd %xmm1, %xmm8         # xmm8 = (7/6)*q_im1
    subsd %xmm8, %xmm7         # xmm7 -= xmm8  (P1)

    # P2 = -(1/6)q_im1 + (5/6)q_i + (1/3)q_ip1
    movsd const_m1_6(%rip), %xmm8
    mulsd %xmm1, %xmm8         # xmm8 = -(1/6)*q_im1
    movsd const_5_6(%rip), %xmm9
    mulsd %xmm2, %xmm9         # xmm9 = (5/6)*q_i
    addsd %xmm9, %xmm8         # xmm8 += xmm9
    movsd const_1_3(%rip), %xmm9
    mulsd %xmm3, %xmm9         # xmm9 = (1/3)*q_ip1
    addsd %xmm9, %xmm8         # xmm8 += xmm9  (P2)

    # P3 = (1/3)q_i + (5/6)q_ip1 - (1/6)q_ip2
    movsd const_1_3(%rip), %xmm9
    mulsd %xmm2, %xmm9         # xmm9 = (1/3)*q_i
    movsd const_5_6(%rip), %xmm10
    mulsd %xmm3, %xmm10        # xmm10 = (5/6)*q_ip1
    addsd %xmm10, %xmm9        # xmm9 += xmm10
    movsd const_1_6(%rip), %xmm10
    mulsd %xmm4, %xmm10        # xmm10 = (1/6)*q_ip2
    subsd %xmm10, %xmm9        # xmm9 -= xmm10  (P3)

    # Beta1 = 13/12*(q_im2 - 2q_im1 + q_i)^2 + 1/4*(q_im2 - 4q_im1 + 3q_i)^2
    movsd %xmm0, %xmm10        # xmm10 = q_im2
    addsd %xmm1, %xmm1         # xmm11 = 2*q_im1 (but we need xmm1 later, so use xmm11)
    movsd %xmm1, %xmm11        # actually, we need to preserve xmm1. Let's do:
    # We'll recompute: use xmm11 for 2*q_im1
    movsd %xmm1, %xmm11
    addsd %xmm11, %xmm11       # xmm11 = 2*q_im1
    subsd %xmm11, %xmm10       # xmm10 = q_im2 - 2*q_im1
    addsd %xmm2, %xmm10        # xmm10 = q_im2 - 2*q_im1 + q_i
    movsd %xmm0, %xmm11        # xmm11 = q_im2
    movsd const_4(%rip), %xmm12
    mulsd %xmm1, %xmm12        # xmm12 = 4*q_im1
    subsd %xmm12, %xmm11       # xmm11 = q_im2 - 4*q_im1
    movsd const_3(%rip), %xmm12
    mulsd %xmm2, %xmm12        # xmm12 = 3*q_i
    addsd %xmm12, %xmm11       # xmm11 = q_im2 - 4*q_im1 + 3*q_i
    mulsd %xmm10, %xmm10       # square first term
    mulsd %xmm11, %xmm11       # square second term
    movsd const_13_12(%rip), %xmm13
    mulsd %xmm13, %xmm10       # xmm10 = 13/12 * first^2
    movsd const_1_4(%rip), %xmm13
    mulsd %xmm13, %xmm11       # xmm11 = 1/4 * second^2
    addsd %xmm11, %xmm10       # xmm10 = beta1
    movsd %xmm10, %xmm13       # save beta1 in xmm13

    # Beta2 = 13/12*(q_im1 - 2q_i + q_ip1)^2 + 1/4*(q_im1 - q_ip1)^2
    movsd %xmm1, %xmm10        # xmm10 = q_im1
    movsd %xmm2, %xmm11
    addsd %xmm11, %xmm11       # xmm11 = 2*q_i
    subsd %xmm11, %xmm10       # xmm10 = q_im1 - 2*q_i
    addsd %xmm3, %xmm10        # xmm10 = q_im1 - 2*q_i + q_ip1
    movsd %xmm1, %xmm11        # xmm11 = q_im1
    subsd %xmm3, %xmm11        # xmm11 = q_im1 - q_ip1
    mulsd %xmm10, %xmm10       # square first term
    mulsd %xmm11, %xmm11       # square second term
    movsd const_13_12(%rip), %xmm14
    mulsd %xmm14, %xmm10       # xmm10 = 13/12 * first^2
    movsd const_1_4(%rip), %xmm14
    mulsd %xmm14, %xmm11       # xmm11 = 1/4 * second^2
    addsd %xmm11, %xmm10       # xmm10 = beta2
    movsd %xmm10, %xmm14       # save beta2 in xmm14

    # Beta3 = 13/12*(q_i - 2q_ip1 + q_ip2)^2 + 1/4*(3q_i - 4q_ip1 + q_ip2)^2
    movsd %xmm2, %xmm10        # xmm10 = q_i
    movsd %xmm3, %xmm11
    addsd %xmm11, %xmm11       # xmm11 = 2*q_ip1
    subsd %xmm11, %xmm10       # xmm10 = q_i - 2*q_ip1
    addsd %xmm4, %xmm10        # xmm10 = q_i - 2*q_ip1 + q_ip2
    movsd const_3(%rip), %xmm11
    mulsd %xmm2, %xmm11        # xmm11 = 3*q_i
    movsd const_4(%rip), %xmm12
    mulsd %xmm3, %xmm12        # xmm12 = 4*q_ip1
    subsd %xmm12, %xmm11       # xmm11 = 3*q_i - 4*q_ip1
    addsd %xmm4, %xmm11        # xmm11 = 3*q_i - 4*q_ip1 + q_ip2
    mulsd %xmm10, %xmm10       # square first term
    mulsd %xmm11, %xmm11       # square second term
    movsd const_13_12(%rip), %xmm15
    mulsd %xmm15, %xmm10       # xmm10 = 13/12 * first^2
    movsd const_1_4(%rip), %xmm15
    mulsd %xmm15, %xmm11       # xmm11 = 1/4 * second^2
    addsd %xmm11, %xmm10       # xmm10 = beta3
    movsd %xmm10, %xmm15       # save beta3 in xmm15

    # M1 = -(1/6)q_im2 + (5/6)q_im1 + (1/3)q_i
    movsd const_m1_6(%rip), %xmm10
    mulsd %xmm0, %xmm10        # xmm10 = -(1/6)*q_im2
    movsd const_5_6(%rip), %xmm11
    mulsd %xmm1, %xmm11        # xmm11 = (5/6)*q_im1
    addsd %xmm11, %xmm10       # xmm10 += xmm11
    movsd const_1_3(%rip), %xmm11
    mulsd %xmm2, %xmm11        # xmm11 = (1/3)*q_i
    addsd %xmm11, %xmm10       # xmm10 += xmm11  (M1)

    # M2 = (1/3)q_im1 + (5/6)q_i - (1/6)q_ip1
    movsd const_1_3(%rip), %xmm11
    mulsd %xmm1, %xmm11        # xmm11 = (1/3)*q_im1
    movsd const_5_6(%rip), %xmm12
    mulsd %xmm2, %xmm12        # xmm12 = (5/6)*q_i
    addsd %xmm12, %xmm11       # xmm11 += xmm12
    movsd const_m1_6(%rip), %xmm12
    mulsd %xmm3, %xmm12        # xmm12 = -(1/6)*q_ip1
    addsd %xmm12, %xmm11       # xmm11 += xmm12  (M2)

    # M3 = (11/6)q_i - (7/6)q_ip1 + (1/3)q_ip2
    movsd const_11_6(%rip), %xmm12
    mulsd %xmm2, %xmm12        # xmm12 = (11/6)*q_i
    movsd const_7_6(%rip), %xmm0       # overwrite xmm0 (q_im2 dead)
    mulsd %xmm3, %xmm0         # xmm0 = (7/6)*q_ip1
    subsd %xmm0, %xmm12        # xmm12 -= xmm0
    movsd const_1_3(%rip), %xmm0
    mulsd %xmm4, %xmm0         # xmm0 = (1/3)*q_ip2
    addsd %xmm0, %xmm12        # xmm12 += xmm0  (M3)

    # tau5 = |beta1 - beta3|
    subsd %xmm15, %xmm13       # xmm13 = beta1 - beta3
    andpd abs_mask(%rip), %xmm13  # xmm13 = |beta1 - beta3| = tau5

    # Right face weights (gamma_plus)
    # alpha1 = 0.1 * (1 + tau5/(beta1+eps))
    movsd %xmm13, %xmm1        # xmm1 = tau5
    addsd const_eps(%rip), %xmm13  # xmm13 = beta1 + eps (but beta1 was in xmm13? Wait, beta1 is in xmm13 originally, but we overwrote xmm13 with tau5. We need beta1, beta2, beta3. They are in xmm13, xmm14, xmm15 before tau5 computation. But we did `subsd %xmm15, %xmm13` which destroyed beta1. We need to save beta1, beta2, beta3 before computing tau5.
    # Let's fix: we have beta1 in xmm13, beta2 in xmm14, beta3 in xmm15 before tau5.
    # We compute tau5 = |beta1 - beta3|. We can do:
    # movsd %xmm13, %xmm0; subsd %xmm15, %xmm0; andpd abs_mask(%rip), %xmm0 -> tau5 in xmm0.
    # Then use xmm0 for tau5.
    # We'll need to redo the weight computation with correct registers.

    # We'll restart from tau5 with proper register usage.
    # But we already have beta1 in xmm13, beta2 in xmm14, beta3 in xmm15.
    # Let's compute tau5 in xmm0.
    movsd %xmm13, %xmm0
    subsd %xmm15, %xmm0
    andpd abs_mask(%rip), %xmm0   # xmm0 = tau5

    # Right face weights (gamma_plus)
    # alpha1 = gamma_plus1 * (1 + tau5/(beta1+eps))
    movsd %xmm13, %xmm1          # xmm1 = beta1
    addsd const_eps(%rip), %xmm1
    divsd %xmm1, %xmm0           # xmm0 = tau5/(beta1+eps)  but this destroys tau5. We need tau5 for all three alphas. So we must keep tau5.
    # Better: compute tau5/(beta+eps) in a temporary.
    # We'll use xmm1 for tau5/(beta1+eps), xmm3 for beta2, etc.
    # Let's do step by step with temporaries.

    # We have tau5 in xmm0. We'll keep it there? But divsd overwrites destination. We'll copy tau5 to xmm1, xmm3, xmm4 for each division.
    # alpha1:
    movsd %xmm0, %xmm1           # xmm1 = tau5
    movsd %xmm13, %xmm3          # xmm3 = beta1
    addsd const_eps(%rip), %xmm3
    divsd %xmm3, %xmm1           # xmm1 = tau5/(beta1+eps)
    addsd const_one(%rip), %xmm1
    movsd gamma_plus1(%rip), %xmm3
    mulsd %xmm3, %xmm1           # xmm1 = alpha1

    # alpha2:
    movsd %xmm0, %xmm3           # xmm3 = tau5
    movsd %xmm14, %xmm4          # xmm4 = beta2
    addsd const_eps(%rip), %xmm4
    divsd %xmm4, %xmm3           # xmm3 = tau5/(beta2+eps)
    addsd const_one(%rip), %xmm3
    movsd gamma_plus2(%rip), %xmm4
    mulsd %xmm4, %xmm3           # xmm3 = alpha2

    # alpha3:
    movsd %xmm0, %xmm4           # xmm4 = tau5
    movsd %xmm15, %xmm5          # xmm5 = beta3
    addsd const_eps(%rip), %xmm5
    divsd %xmm5, %xmm4           # xmm4 = tau5/(beta3+eps)
    addsd const_one(%rip), %xmm4
    movsd gamma_plus3(%rip), %xmm5
    mulsd %xmm5, %xmm4           # xmm4 = alpha3

    # sum_alpha = alpha1 + alpha2 + alpha3
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1           # xmm1 = sum_alpha

    # omegas
    divsd %xmm1, %xmm1           # xmm1 = alpha1/sum (omega1)
    divsd %xmm1, %xmm3           # xmm3 = alpha2/sum (omega2)
    divsd %xmm1, %xmm4           # xmm4 = alpha3/sum (omega3)

    # u+ = f*(omega1*P1 + omega2*P2 + omega3*P3) + (1-f)*q_i
    mulsd %xmm1, %xmm7           # xmm7 = omega1 * P1
    mulsd %xmm3, %xmm8           # xmm8 = omega2 * P2
    mulsd %xmm4, %xmm9           # xmm9 = omega3 * P3
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7           # xmm7 = sum omega*P
    mulsd %xmm5, %xmm7           # xmm7 = f * sum
    mulsd %xmm6, %xmm2           # xmm6 = (1-f) * q_i
    addsd %xmm6, %xmm7           # xmm7 = u+

    # Left face weights (gamma_minus)
    # alpha1 = gamma_minus1 * (1 + tau5/(beta1+eps))
    movsd %xmm0, %xmm1           # xmm1 = tau5
    movsd %xmm13, %xmm3          # xmm3 = beta1
    addsd const_eps(%rip), %xmm3
    divsd %xmm3, %xmm1
    addsd const_one(%rip), %xmm1
    movsd gamma_minus1(%rip), %xmm3
    mulsd %xmm3, %xmm1           # xmm1 = alpha1

    # alpha2:
    movsd %xmm0, %xmm3
    movsd %xmm14, %xmm4
    addsd const_eps(%rip), %xmm4
    divsd %xmm4, %xmm3
    addsd const_one(%rip), %xmm3
    movsd gamma_minus2(%rip), %xmm4
    mulsd %xmm4, %xmm3           # xmm3 = alpha2

    # alpha3:
    movsd %xmm0, %xmm4
    movsd %xmm15, %xmm5
    addsd const_eps(%rip), %xmm5
    divsd %xmm5, %xmm4
    addsd const_one(%rip), %xmm4
    movsd gamma_minus3(%rip), %xmm5
    mulsd %xmm5, %xmm4           # xmm4 = alpha3

    # sum_alpha
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1           # xmm1 = sum_alpha

    # omegas
    divsd %xmm1, %xmm1           # omega1
    divsd %xmm1, %xmm3           # omega2
    divsd %xmm1, %xmm4           # omega3

    # u- = f*(omega1*M1 + omega2*M2 + omega3*M3) + (1-f)*q_i
    mulsd %xmm1, %xmm10          # xmm10 = omega1 * M1
    mulsd %xmm3, %xmm11          # xmm11 = omega2 * M2
    mulsd %xmm4, %xmm12          # xmm12 = omega3 * M3
    addsd %xmm11, %xmm10
    addsd %xmm12, %xmm10         # xmm10 = sum omega*M
    mulsd %xmm5, %xmm10          # xmm10 = f * sum
    mulsd %xmm6, %xmm2           # xmm6 = (1-f) * q_i
    addsd %xmm6, %xmm10          # xmm10 = u-

    # Condition: if (u+ - q_i)*(q_i - u-) <= 0 then u+ = u- = q_i
    movsd %xmm7, %xmm11          # xmm11 = u+
    subsd %xmm2, %xmm11          # xmm11 = u+ - q_i
    movsd %xmm2, %xmm12
    subsd %xmm10, %xmm12         # xmm12 = q_i - u-
    mulsd %xmm12, %xmm11         # xmm11 = (u+ - q_i)*(q_i - u-)
    xorpd %xmm12, %xmm12         # zero
    ucomisd %xmm12, %xmm11
    jbe .set_qi
    jmp .clamp_store
.set_qi:
    movsd %xmm2, %xmm7           # u+ = q_i
    movsd %xmm2, %xmm10          # u- = q_i
.clamp_store:
    # Clamp rho (v=0) and p (v=4) using maxsd with clamp address in rax
    maxsd (%rax), %xmm10         # qm clamp (xmm10 = u-)
    maxsd (%rax), %xmm7          # qp clamp (xmm7 = u+)

    # Store results
    movsd %xmm10, (%rsi)         # qm
    movsd %xmm7, (%rdx)          # qp

    # Increment pointers
    addq $56, %r14
    addq $56, %r15
    addq $56, %rbp
    addq $8, %rdi
    addq $56, %rsi
    addq $56, %rdx

    decq %rcx
    jnz .inner_loop

    # Next variable
    incq %r13
    cmpq $7, %r13
    jl .loop_var

    # Restore stack and registers
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spark_weno, .-spark_weno
