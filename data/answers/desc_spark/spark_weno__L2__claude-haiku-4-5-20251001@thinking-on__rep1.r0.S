.section .rodata
.align 8

eps_val:    .double 1.0e-36
one:        .double 1.0
negone:     .double -1.0

c_1_6:      .double 0.16666666666666666
c_1_3:      .double 0.33333333333333333
c_5_6:      .double 0.83333333333333333
c_7_6:      .double 1.1666666666666667
c_11_6:     .double 1.8333333333333333
c_13_12:    .double 1.0833333333333333
c_1_4:      .double 0.25

gp_1:       .double 0.1
gp_2:       .double 0.6
gp_3:       .double 0.3

gm_1:       .double 0.3
gm_2:       .double 0.6
gm_3:       .double 0.1

.text
.globl spark_weno

spark_weno:
  pushq %rbp
  movq %rsp, %rbp
  subq $512, %rsp
  pushq %rbx
  pushq %r12
  pushq %r13
  pushq %r14
  pushq %r15

  movq %rdi, %r12           # r12 = n
  movq %rsi, %r13           # r13 = q
  movq %rdx, %r14           # r14 = flat
  movq %r8, %r15            # r15 = qm
  movq %r9, %rbx            # rbx = qp
  movsd %xmm0, -8(%rbp)     # [rbp-8] = smalldens
  movsd %xmm1, -16(%rbp)    # [rbp-16] = smallpres

  test %r12, %r12
  jz .done_main

  xor %r10, %r10
.loop_i:
  cmp %r12, %r10
  jge .loop_i_end

  xor %r11, %r11
.loop_v:
  cmp $7, %r11
  jge .loop_v_end

  # Load q values for cells i-2,i-1,i,i+1,i+2
  movq %r10, %rax
  imulq $7, %rax
  addq %r11, %rax
  leaq (%r13,%rax,8), %rcx

  movsd 0(%rcx), %xmm0      # q0
  movsd 56(%rcx), %xmm1     # q1
  movsd 112(%rcx), %xmm2    # q2
  movsd 168(%rcx), %xmm3    # q3
  movsd 224(%rcx), %xmm4    # q4

  movsd %xmm0, -32(%rbp)
  movsd %xmm1, -40(%rbp)
  movsd %xmm2, -48(%rbp)
  movsd %xmm3, -56(%rbp)
  movsd %xmm4, -64(%rbp)

  # Compute P1 = (1/3)*q0 - (7/6)*q1 + (11/6)*q2
  movsd c_1_3(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd c_7_6(%rip), %xmm5
  mulsd %xmm5, %xmm1
  subsd %xmm1, %xmm0
  movsd c_11_6(%rip), %xmm5
  mulsd %xmm5, %xmm2
  addsd %xmm2, %xmm0
  movsd %xmm0, -72(%rbp)    # P1

  # Compute P2 = -(1/6)*q1 + (5/6)*q2 + (1/3)*q3
  movsd -40(%rbp), %xmm0
  movsd c_1_6(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd negone(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd -48(%rbp), %xmm1
  movsd c_5_6(%rip), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd -56(%rbp), %xmm1
  movsd c_1_3(%rip), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd %xmm0, -80(%rbp)    # P2

  # Compute P3 = (1/3)*q2 + (5/6)*q3 - (1/6)*q4
  movsd -48(%rbp), %xmm0
  movsd c_1_3(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd -56(%rbp), %xmm1
  movsd c_5_6(%rip), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd -64(%rbp), %xmm1
  movsd c_1_6(%rip), %xmm5
  mulsd %xmm5, %xmm1
  subsd %xmm1, %xmm0
  movsd %xmm0, -88(%rbp)    # P3

  # Compute M1 = -(1/6)*q0 + (5/6)*q1 + (1/3)*q2
  movsd -32(%rbp), %xmm0
  movsd c_1_6(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd negone(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd -40(%rbp), %xmm1
  movsd c_5_6(%rip), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd -48(%rbp), %xmm1
  movsd c_1_3(%rip), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd %xmm0, -96(%rbp)    # M1

  # Compute M2 = (1/3)*q1 + (5/6)*q2 - (1/6)*q3
  movsd -40(%rbp), %xmm0
  movsd c_1_3(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd -48(%rbp), %xmm1
  movsd c_5_6(%rip), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd -56(%rbp), %xmm1
  movsd c_1_6(%rip), %xmm5
  mulsd %xmm5, %xmm1
  subsd %xmm1, %xmm0
  movsd %xmm0, -104(%rbp)   # M2

  # Compute M3 = (11/6)*q2 - (7/6)*q3 + (1/3)*q4
  movsd -48(%rbp), %xmm0
  movsd c_11_6(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd -56(%rbp), %xmm1
  movsd c_7_6(%rip), %xmm5
  mulsd %xmm5, %xmm1
  subsd %xmm1, %xmm0
  movsd -64(%rbp), %xmm1
  movsd c_1_3(%rip), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd %xmm0, -112(%rbp)   # M3

  # Compute beta1 = (13/12)*(q0-2*q1+q2)^2 + (1/4)*(q0-4*q1+3*q2)^2
  movsd -32(%rbp), %xmm0
  movsd -40(%rbp), %xmm1
  addsd %xmm1, %xmm1
  subsd %xmm1, %xmm0
  addsd -48(%rbp), %xmm0
  mulsd %xmm0, %xmm0
  movsd c_13_12(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd -32(%rbp), %xmm1
  movsd -40(%rbp), %xmm2
  movsd %xmm2, %xmm5
  addsd %xmm5, %xmm5
  addsd %xmm5, %xmm5
  subsd %xmm5, %xmm1
  movsd -48(%rbp), %xmm5
  movsd %xmm5, %xmm6
  addsd %xmm6, %xmm6
  addsd %xmm5, %xmm6
  addsd %xmm6, %xmm1
  mulsd %xmm1, %xmm1
  movsd c_1_4(%rip), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd %xmm0, -120(%rbp)   # beta1

  # Compute beta2 = (13/12)*(q1-2*q2+q3)^2 + (1/4)*(q1-q3)^2
  movsd -40(%rbp), %xmm0
  movsd -48(%rbp), %xmm1
  addsd %xmm1, %xmm1
  subsd %xmm1, %xmm0
  addsd -56(%rbp), %xmm0
  mulsd %xmm0, %xmm0
  movsd c_13_12(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd -40(%rbp), %xmm1
  subsd -56(%rbp), %xmm1
  mulsd %xmm1, %xmm1
  movsd c_1_4(%rip), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd %xmm0, -128(%rbp)   # beta2

  # Compute beta3 = (13/12)*(q2-2*q3+q4)^2 + (1/4)*(3*q2-4*q3+q4)^2
  movsd -48(%rbp), %xmm0
  movsd -56(%rbp), %xmm1
  addsd %xmm1, %xmm1
  subsd %xmm1, %xmm0
  addsd -64(%rbp), %xmm0
  mulsd %xmm0, %xmm0
  movsd c_13_12(%rip), %xmm5
  mulsd %xmm5, %xmm0
  movsd -48(%rbp), %xmm1
  movsd %xmm1, %xmm5
  addsd %xmm5, %xmm5
  addsd %xmm1, %xmm5
  movsd -56(%rbp), %xmm2
  movsd %xmm2, %xmm6
  addsd %xmm6, %xmm6
  addsd %xmm6, %xmm6
  subsd %xmm6, %xmm5
  addsd -64(%rbp), %xmm5
  mulsd %xmm5, %xmm5
  movsd c_1_4(%rip), %xmm6
  mulsd %xmm6, %xmm5
  addsd %xmm5, %xmm0
  movsd %xmm0, -136(%rbp)   # beta3

  # Compute tau5 = |beta1 - beta3|
  movsd -120(%rbp), %xmm0
  subsd -136(%rbp), %xmm0
  movsd %xmm0, %xmm1
  mulsd negone(%rip), %xmm1
  maxsd %xmm1, %xmm0
  movsd %xmm0, -144(%rbp)   # tau5

  movsd eps_val(%rip), %xmm7

  # Compute alpha_plus weights
  # alpha_plus_1 = 0.1 * (1 + tau5/(beta1+eps))
  movsd -120(%rbp), %xmm0
  addsd %xmm7, %xmm0
  movsd -144(%rbp), %xmm1
  divsd %xmm0, %xmm1
  movsd one(%rip), %xmm0
  addsd %xmm1, %xmm0
  movsd gp_1(%rip), %xmm1
  mulsd %xmm1, %xmm0
  movsd %xmm0, -152(%rbp)

  # alpha_plus_2 = 0.6 * (1 + tau5/(beta2+eps))
  movsd -128(%rbp), %xmm0
  addsd %xmm7, %xmm0
  movsd -144(%rbp), %xmm1
  divsd %xmm0, %xmm1
  movsd one(%rip), %xmm0
  addsd %xmm1, %xmm0
  movsd gp_2(%rip), %xmm1
  mulsd %xmm1, %xmm0
  movsd %xmm0, -160(%rbp)

  # alpha_plus_3 = 0.3 * (1 + tau5/(beta3+eps))
  movsd -136(%rbp), %xmm0
  addsd %xmm7, %xmm0
  movsd -144(%rbp), %xmm1
  divsd %xmm0, %xmm1
  movsd one(%rip), %xmm0
  addsd %xmm1, %xmm0
  movsd gp_3(%rip), %xmm1
  mulsd %xmm1, %xmm0
  movsd %xmm0, -168(%rbp)

  # Sum of alpha_plus
  movsd -152(%rbp), %xmm0
  addsd -160(%rbp), %xmm0
  addsd -168(%rbp), %xmm0
  movsd %xmm0, -176(%rbp)

  # Compute omega_plus weights
  movsd -176(%rbp), %xmm7
  movsd -152(%rbp), %xmm0
  divsd %xmm7, %xmm0
  movsd %xmm0, -184(%rbp)   # omega_plus_1

  movsd -176(%rbp), %xmm7
  movsd -160(%rbp), %xmm0
  divsd %xmm7, %xmm0
  movsd %xmm0, -192(%rbp)   # omega_plus_2

  movsd -176(%rbp), %xmm7
  movsd -168(%rbp), %xmm0
  divsd %xmm7, %xmm0
  movsd %xmm0, -200(%rbp)   # omega_plus_3

  # Compute alpha_minus weights
  # alpha_minus_1 = 0.3 * (1 + tau5/(beta1+eps))
  movsd -120(%rbp), %xmm0
  addsd %xmm7, %xmm0
  movsd -144(%rbp), %xmm1
  divsd %xmm0, %xmm1
  movsd one(%rip), %xmm0
  addsd %xmm1, %xmm0
  movsd gm_1(%rip), %xmm1
  mulsd %xmm1, %xmm0
  movsd %xmm0, -208(%rbp)

  # alpha_minus_2 = 0.6 * (1 + tau5/(beta2+eps))
  movsd -128(%rbp), %xmm0
  addsd %xmm7, %xmm0
  movsd -144(%rbp), %xmm1
  divsd %xmm0, %xmm1
  movsd one(%rip), %xmm0
  addsd %xmm1, %xmm0
  movsd gm_2(%rip), %xmm1
  mulsd %xmm1, %xmm0
  movsd %xmm0, -216(%rbp)

  # alpha_minus_3 = 0.1 * (1 + tau5/(beta3+eps))
  movsd -136(%rbp), %xmm0
  addsd %xmm7, %xmm0
  movsd -144(%rbp), %xmm1
  divsd %xmm0, %xmm1
  movsd one(%rip), %xmm0
  addsd %xmm1, %xmm0
  movsd gm_3(%rip), %xmm1
  mulsd %xmm1, %xmm0
  movsd %xmm0, -224(%rbp)

  # Sum of alpha_minus
  movsd -208(%rbp), %xmm0
  addsd -216(%rbp), %xmm0
  addsd -224(%rbp), %xmm0
  movsd %xmm0, -232(%rbp)

  # Compute omega_minus weights
  movsd -232(%rbp), %xmm7
  movsd -208(%rbp), %xmm0
  divsd %xmm7, %xmm0
  movsd %xmm0, -240(%rbp)   # omega_minus_1

  movsd -232(%rbp), %xmm7
  movsd -216(%rbp), %xmm0
  divsd %xmm7, %xmm0
  movsd %xmm0, -248(%rbp)   # omega_minus_2

  movsd -232(%rbp), %xmm7
  movsd -224(%rbp), %xmm0
  divsd %xmm7, %xmm0
  movsd %xmm0, -256(%rbp)   # omega_minus_3

  # Load flat[i]
  movsd (%r14,%r10,8), %xmm7

  # Compute u+ = flat[i] * (omega_plus_1*P1 + omega_plus_2*P2 + omega_plus_3*P3) + (1-flat[i])*q_i
  movsd -72(%rbp), %xmm0
  movsd -184(%rbp), %xmm5
  mulsd %xmm5, %xmm0
  movsd -80(%rbp), %xmm1
  movsd -192(%rbp), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd -88(%rbp), %xmm1
  movsd -200(%rbp), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0

  movsd %xmm7, %xmm1
  mulsd %xmm1, %xmm0
  movsd one(%rip), %xmm1
  subsd %xmm7, %xmm1
  movsd -48(%rbp), %xmm5
  mulsd %xmm1, %xmm5
  addsd %xmm5, %xmm0
  movsd %xmm0, -264(%rbp)   # u_plus

  # Compute u- = flat[i] * (omega_minus_1*M1 + omega_minus_2*M2 + omega_minus_3*M3) + (1-flat[i])*q_i
  movsd -96(%rbp), %xmm0
  movsd -240(%rbp), %xmm5
  mulsd %xmm5, %xmm0
  movsd -104(%rbp), %xmm1
  movsd -248(%rbp), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0
  movsd -112(%rbp), %xmm1
  movsd -256(%rbp), %xmm5
  mulsd %xmm5, %xmm1
  addsd %xmm1, %xmm0

  movsd %xmm7, %xmm1
  mulsd %xmm1, %xmm0
  movsd one(%rip), %xmm1
  subsd %xmm7, %xmm1
  movsd -48(%rbp), %xmm5
  mulsd %xmm1, %xmm5
  addsd %xmm5, %xmm0
  movsd %xmm0, -272(%rbp)   # u_minus

  # Check clipping: if (u+ - q_i)*(q_i - u-) <= 0, set u+ = u- = q_i
  movsd -264(%rbp), %xmm0
  subsd -48(%rbp), %xmm0
  movsd -48(%rbp), %xmm1
  subsd -272(%rbp), %xmm1
  mulsd %xmm1, %xmm0

  xorpd %xmm5, %xmm5
  cmplsd %xmm0, %xmm5

  movsd -48(%rbp), %xmm1   # q_i
  movsd -264(%rbp), %xmm2  # u_plus
  movsd -272(%rbp), %xmm3  # u_minus

  andpd %xmm5, %xmm1
  movpd %xmm5, %xmm4
  xorpd $0xFFFFFFFFFFFFFFFF, %xmm4
  andpd %xmm2, %xmm4
  orpd %xmm4, %xmm1
  movsd %xmm1, -264(%rbp)

  movsd -48(%rbp), %xmm1   # q_i
  movsd -272(%rbp), %xmm2  # u_minus
  andpd %xmm5, %xmm1
  movpd %xmm5, %xmm4
  xorpd $0xFFFFFFFFFFFFFFFF, %xmm4
  andpd %xmm2, %xmm4
  orpd %xmm4, %xmm1
  movsd %xmm1, -272(%rbp)

  # Store results
  movq %r10, %rax
  imulq $7, %rax
  addq %r11, %rax

  movsd -264(%rbp), %xmm0
  movsd %xmm0, (%rbx,%rax,8)

  movsd -272(%rbp), %xmm0
  movsd %xmm0, (%r15,%rax,8)

  inc %r11
  jmp .loop_v

.loop_v_end:
  inc %r10
  jmp .loop_i

.loop_i_end:
  # Post-processing: clamp rho and p
  xor %r10, %r10
.clamp_loop:
  cmp %r12, %r10
  jge .clamp_done

  movq %r10, %rax
  imulq $7, %rax

  # Clamp density (variable 0)
  movsd (%r15,%rax,8), %xmm0
  movsd -8(%rbp), %xmm1
  maxsd %xmm1, %xmm0
  movsd %xmm0, (%r15,%rax,8)

  movsd (%rbx,%rax,8), %xmm0
  movsd -8(%rbp), %xmm1
  maxsd %xmm1, %xmm0
  movsd %xmm0, (%rbx,%rax,8)

  # Clamp pressure (variable 4)
  addq $32, %rax
  movsd (%r15,%rax,8), %xmm0
  movsd -16(%rbp), %xmm1
  maxsd %xmm1, %xmm0
  movsd %xmm0, (%r15,%rax,8)

  movsd (%rbx,%rax,8), %xmm0
  movsd -16(%rbp), %xmm1
  maxsd %xmm1, %xmm0
  movsd %xmm0, (%rbx,%rax,8)

  inc %r10
  jmp .clamp_loop

.clamp_done:
.done_main:
  popq %r15
  popq %r14
  popq %r13
  popq %r12
  popq %rbx
  addq $512, %rsp
  popq %rbp
  ret
