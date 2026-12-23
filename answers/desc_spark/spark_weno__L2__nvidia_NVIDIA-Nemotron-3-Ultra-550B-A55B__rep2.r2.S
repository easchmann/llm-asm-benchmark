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
    vmovsd %xmm0, 0(%rsp)      # smalldens
    vmovsd %xmm1, 8(%rsp)      # smallpres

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
    vmovsd (%r14), %xmm0       # q_im2
    vmovsd (%r15), %xmm1       # q_im1
    vmovsd (%rbp), %xmm2       # q_i
    vmovsd 56(%rbp), %xmm3     # q_ip1
    vmovsd 112(%rbp), %xmm4    # q_ip2
    vmovsd (%rdi), %xmm5       # f = flat_i

    # 1 - f
    vmovsd const_one(%rip), %xmm6
    vsubsd %xmm5, %xmm6, %xmm6

    # P1 = (1/3)q_im2 - (7/6)q_im1 + (11/6)q_i
    vmulsd const_1_3(%rip), %xmm0, %xmm7
    vmulsd const_11_6(%rip), %xmm2, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vmulsd const_7_6(%rip), %xmm1, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7

    # P2 = -(1/6)q_im1 + (5/6)q_i + (1/3)q_ip1
    vmulsd const_m1_6(%rip), %xmm1, %xmm8
    vmulsd const_5_6(%rip), %xmm2, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd const_1_3(%rip), %xmm3, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8

    # P3 = (1/3)q_i + (5/6)q_ip1 - (1/6)q_ip2
    vmulsd const_1_3(%rip), %xmm2, %xmm9
    vmulsd const_5_6(%rip), %xmm3, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd const_1_6(%rip), %xmm4, %xmm10
    vsubsd %xmm10, %xmm9, %xmm9

    # Beta1 = 13/12*(q_im2 - 2q_im1 + q_i)^2 + 1/4*(q_im2 - 4q_im1 + 3q_i)^2
    vmovsd %xmm0, %xmm10
    vaddsd %xmm1, %xmm1, %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vmovsd %xmm0, %xmm11
    vmulsd const_4(%rip), %xmm1, %xmm12
    vsubsd %xmm12, %xmm11, %xmm11
    vmulsd const_3(%rip), %xmm2, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm10, %xmm10, %xmm10
    vmulsd %xmm11, %xmm11, %xmm11
    vmulsd const_13_12(%rip), %xmm10, %xmm13
    vmulsd const_1_4(%rip), %xmm11, %xmm10
    vaddsd %xmm10, %xmm13, %xmm13

    # Beta2 = 13/12*(q_im1 - 2q_i + q_ip1)^2 + 1/4*(q_im1 - q_ip1)^2
    vmovsd %xmm1, %xmm10
    vaddsd %xmm2, %xmm2, %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vaddsd %xmm3, %xmm10, %xmm10
    vmovsd %xmm1, %xmm11
    vsubsd %xmm3, %xmm11, %xmm11
    vmulsd %xmm10, %xmm10, %xmm10
    vmulsd %xmm11, %xmm11, %xmm11
    vmulsd const_13_12(%rip), %xmm10, %xmm14
    vmulsd const_1_4(%rip), %xmm11, %xmm10
    vaddsd %xmm10, %xmm14, %xmm14

    # Beta3 = 13/12*(q_i - 2q_ip1 + q_ip2)^2 + 1/4*(3q_i - 4q_ip1 + q_ip2)^2
    vmovsd %xmm2, %xmm10
    vaddsd %xmm3, %xmm3, %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vaddsd %xmm4, %xmm10, %xmm10
    vmulsd const_3(%rip), %xmm2, %xmm11
    vmulsd const_4(%rip), %xmm3, %xmm12
    vsubsd %xmm12, %xmm11, %xmm11
    vaddsd %xmm4, %xmm11, %xmm11
    vmulsd %xmm10, %xmm10, %xmm10
    vmulsd %xmm11, %xmm11, %xmm11
    vmulsd const_13_12(%rip), %xmm10, %xmm15
    vmulsd const_1_4(%rip), %xmm11, %xmm10
    vaddsd %xmm10, %xmm15, %xmm15

    # M1 = -(1/6)q_im2 + (5/6)q_im1 + (1/3)q_i
    vmulsd const_m1_6(%rip), %xmm0, %xmm10
    vmulsd const_5_6(%rip), %xmm1, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vmulsd const_1_3(%rip), %xmm2, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10

    # M2 = (1/3)q_im1 + (5/6)q_i - (1/6)q_ip1
    vmulsd const_1_3(%rip), %xmm1, %xmm11
    vmulsd const_5_6(%rip), %xmm2, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmulsd const_m1_6(%rip), %xmm3, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11

    # M3 = (11/6)q_i - (7/6)q_ip1 + (1/3)q_ip2
    vmulsd const_11_6(%rip), %xmm2, %xmm12
    vmulsd const_7_6(%rip), %xmm3, %xmm0      # overwrite xmm0 (q_im2 dead)
    vsubsd %xmm0, %xmm12, %xmm12
    vmulsd const_1_3(%rip), %xmm4, %xmm0
    vaddsd %xmm0, %xmm12, %xmm12

    # tau5 = |beta1 - beta3|
    vsubsd %xmm15, %xmm13, %xmm0
    vandpd abs_mask(%rip), %xmm0, %xmm0

    # Right face weights (gamma_plus)
    # alpha1 = 0.1 * (1 + tau5/(beta1+eps))
    vaddsd const_eps(%rip), %xmm13, %xmm1
    vdivsd %xmm1, %xmm0, %xmm1
    vaddsd const_one(%rip), %xmm1, %xmm1
    vmulsd gamma_plus1(%rip), %xmm1, %xmm1
    # alpha2 = 0.6 * (1 + tau5/(beta2+eps))
    vaddsd const_eps(%rip), %xmm14, %xmm3
    vdivsd %xmm3, %xmm0, %xmm3
    vaddsd const_one(%rip), %xmm3, %xmm3
    vmulsd gamma_plus2(%rip), %xmm3, %xmm3
    # alpha3 = 0.3 * (1 + tau5/(beta3+eps))
    vaddsd const_eps(%rip), %xmm15, %xmm4
    vdivsd %xmm4, %xmm0, %xmm4
    vaddsd const_one(%rip), %xmm4, %xmm4
    vmulsd gamma_plus3(%rip), %xmm4, %xmm4

    # sum_alpha
    vaddsd %xmm3, %xmm1, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0

    # omegas
    vdivsd %xmm0, %xmm1, %xmm1
    vdivsd %xmm0, %xmm3, %xmm3
    vdivsd %xmm0, %xmm4, %xmm4

    # u+ = f*(omega1*P1 + omega2*P2 + omega3*P3) + (1-f)*q_i
    vmulsd %xmm7, %xmm1, %xmm1
    vmulsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm9, %xmm4, %xmm4
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vmulsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm6, %xmm2, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1          # u+ in xmm1

    # Left face weights (gamma_minus)
    # alpha1 = 0.3 * (1 + tau5/(beta1+eps))
    vaddsd const_eps(%rip), %xmm13, %xmm3
    vdivsd %xmm3, %xmm0, %xmm3
    vaddsd const_one(%rip), %xmm3, %xmm3
    vmulsd gamma_minus1(%rip), %xmm3, %xmm3
    # alpha2 = 0.6 * (1 + tau5/(beta2+eps))
    vaddsd const_eps(%rip), %xmm14, %xmm4
    vdivsd %xmm4, %xmm0, %xmm4
    vaddsd const_one(%rip), %xmm4, %xmm4
    vmulsd gamma_minus2(%rip), %xmm4, %xmm4
    # alpha3 = 0.1 * (1 + tau5/(beta3+eps))
    vaddsd const_eps(%rip), %xmm15, %xmm7
    vdivsd %xmm7, %xmm0, %xmm7
    vaddsd const_one(%rip), %xmm7, %xmm7
    vmulsd gamma_minus3(%rip), %xmm7, %xmm7

    # sum_alpha
    vaddsd %xmm4, %xmm3, %xmm0
    vaddsd %xmm7, %xmm0, %xmm0

    # omegas
    vdivsd %xmm0, %xmm3, %xmm3
    vdivsd %xmm0, %xmm4, %xmm4
    vdivsd %xmm0, %xmm7, %xmm7

    # u- = f*(omega1*M1 + omega2*M2 + omega3*M3) + (1-f)*q_i
    vmulsd %xmm10, %xmm3, %xmm3
    vmulsd %xmm11, %xmm4, %xmm4
    vmulsd %xmm12, %xmm7, %xmm7
    vaddsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm7, %xmm3, %xmm3
    vmulsd %xmm5, %xmm3, %xmm3
    vmulsd %xmm6, %xmm2, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3          # u- in xmm3

    # Condition: if (u+ - q_i)*(q_i - u-) <= 0 then u+ = u- = q_i
    vsubsd %xmm2, %xmm1, %xmm4          # u+ - q_i
    vsubsd %xmm3, %xmm2, %xmm5          # q_i - u- (overwrite f)
    vmulsd %xmm5, %xmm4, %xmm4
    vxorpd %xmm5, %xmm5, %xmm5          # zero
    vucomisd %xmm5, %xmm4
    jbe .set_qi
    jmp .clamp_store
.set_qi:
    vmovsd %xmm2, %xmm1
    vmovsd %xmm2, %xmm3
.clamp_store:
    # Clamp rho (v=0) and p (v=4) using vmaxsd with clamp address in rax
    # vmaxsd mem, xmm, xmm  ->  dest = max(src1=xmm, src2=mem)
    vmaxsd (%rax), %xmm3, %xmm3         # qm clamp
    vmaxsd (%rax), %xmm1, %xmm1         # qp clamp

    # Store results
    vmovsd %xmm3, (%rsi)                # qm
    vmovsd %xmm1, (%rdx)                # qp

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
