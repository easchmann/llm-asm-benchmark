	.text
	.globl spark_weno
	.type spark_weno, @function
	.align 16

spark_weno:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r8

	mov %rdi, -8(%rbp)
	mov %rsi, -16(%rbp)
	mov %rdx, -24(%rbp)
	movsd %xmm0, -32(%rbp)
	movsd %xmm1, -40(%rbp)
	mov %rcx, -48(%rbp)
	mov %r8, -56(%rbp)

	mov $64, %rax
	sub %rax, %rsp
	and $-32, %rsp

	mov -8(%rbp), %r13
	mov -16(%rbp), %r14
	mov -24(%rbp), %r15
	mov -48(%rbp), %r12
	mov -56(%rbp), %r8
	movsd -32(%rbp), %xmm13
	movsd -40(%rbp), %xmm14

	test %r13, %r13
	jle .Ldone

	mov $0, %ecx

.Lcell_loop:
	# Compute base pointers
	# q_cell = r14 + 8*7*(i+2) = r14 + 56*(i+2)
	mov %ecx, %eax
	lea (,%rax,7), %r10       # r10 = 7*i
	mov $2, %edx
	lea (%r10,%edx), %r10     # r10 = 7*(i+2)
	imul $8, %r10, %r10       # r10 = 56*(i+2)
	add %r14, %r10             # r10 = q + 56*(i+2)  (cell i, variable 0)
	
	# s0 = cell i-2 => offset 56*(i)
	mov %ecx, %eax
	lea (,%rax,7), %r11
	imul $8, %r11, %r11
	add %r14, %r11             # r11 = q + 56*i
	
	# s1 = cell i-1 => offset 56*(i+1)
	mov %ecx, %eax
	lea (,%rax,7), %r12
	lea 7(%r12), %r12
	imul $8, %r12, %r12
	add %r14, %r12             # r12 = q + 56*(i+1)
	
	# s2 = cell i => offset 56*(i+2) = r10
	# s3 = cell i+1 => offset 56*(i+3)
	mov %ecx, %eax
	lea (,%rax,7), %r15
	lea 21(%r15), %r15
	imul $8, %r15, %r15
	add %r14, %r15             # r15 = q + 56*(i+3)
	
	# s4 = cell i+2 => offset 56*(i+4)
	mov %ecx, %eax
	lea (,%rax,7), %r10
	lea 28(%r10), %r10
	imul $8, %r10, %r10
	add %r14, %r10             # r10 = q + 56*(i+4)
	
	mov $0, %esi

.Lvar_loop:
	mov %esi, %eax
	lea (,%rax,8), %r10

	# Load s0[s0] ... s4
	movsd (%r11,%r10), %xmm0    # s0
	movsd (%r12,%r10), %xmm1    # s1
	movsd (%r15,%r10), %xmm2    # s2
	movsd (%r15,%r10), %xmm2
	# Wait, s2 is cell i, which is r14 + 56*(i+2)
	# Let me recompute properly.
	
	# Let me just compute all 5 pointers cleanly.
	
	# s0: cell i-2, var esi => r14 + 56*(i) + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r11
	imul $8, %r11, %r11
	add %r14, %r11
	add %r10, %r11
	movsd (%r11), %xmm0
	
	# s1: cell i-1, var esi => r14 + 56*(i+1) + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r12
	lea 7(%r12), %r12
	imul $8, %r12, %r12
	add %r14, %r12
	add %r10, %r12
	movsd (%r12), %xmm1
	
	# s2: cell i, var esi => r14 + 56*(i+2) + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r13
	lea 14(%r13), %r13
	imul $8, %r13, %r13
	add %r14, %r13
	add %r10, %r13
	movsd (%r13), %xmm2
	
	# s3: cell i+1, var esi => r14 + 56*(i+3) + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r15
	lea 21(%r15), %r15
	imul $8, %r15, %r15
	add %r14, %r15
	add %r10, %r15
	movsd (%r15), %xmm3
	
	# s4: cell i+2, var esi => r14 + 56*(i+4) + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r14
	lea 28(%r14), %r14
	imul $8, %r14, %r14
	add %r15, %r14
	# Wait, r15 was overwritten. Let me use a different approach.
	
	# Let me restructure. I'll store s0-s4 in xmm registers.
	
	# Recompute s4 properly
	mov %ecx, %eax
	lea (,%rax,7), %r14
	lea 28(%r14), %r14
	imul $8, %r14, %r14
	add %r15, %r14  # r15 was overwritten, this is wrong
	# Let me save r14 (original q pointer) somewhere.
	
	# This is getting messy. Let me restart with a cleaner approach.
	# I'll use %r9 as a temp.
	
	# Save original q pointer
	mov -16(%rbp), %r9
	
	# s0: q + 56*i + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r11
	imul $8, %r11, %r11
	add %r9, %r11
	add %r10, %r11
	movsd (%r11), %xmm0
	
	# s1: q + 56*(i+1) + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r12
	lea 7(%r12), %r12
	imul $8, %r12, %r12
	add %r9, %r12
	add %r10, %r12
	movsd (%r12), %xmm1
	
	# s2: q + 56*(i+2) + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r13
	lea 14(%r13), %r13
	imul $8, %r13, %r13
	add %r9, %r13
	add %r10, %r13
	movsd (%r13), %xmm2
	
	# s3: q + 56*(i+3) + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r14
	lea 21(%r14), %r14
	imul $8, %r14, %r14
	add %r9, %r14
	add %r10, %r14
	movsd (%r14), %xmm3
	
	# s4: q + 56*(i+4) + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r15
	lea 28(%r15), %r15
	imul $8, %r15, %r15
	add %r9, %r15
	add %r10, %r15
	movsd (%r15), %xmm4
	
	# Store s0-s4 to stack for repeated use
	movsd %xmm0, 0(%rsp)    # s0
	movsd %xmm1, 8(%rsp)    # s1
	movsd %xmm2, 16(%rsp)   # s2
	movsd %xmm3, 24(%rsp)   # s3
	movsd %xmm4, 32(%rsp)   # s4
	
	# Compute b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
	# t1 = s0 - 2*s1 + s2
	movsd 0(%rsp), %xmm5
	movsd 8(%rsp), %xmm6
	mulsd $2.0, %xmm6
	subsd %xmm6, %xmm5
	addsd 16(%rsp), %xmm5
	# t1 = %xmm5
	mulsd %xmm5, %xmm5
	# t1^2
	movsd $1.0833333333333333, %xmm6
	mulsd %xmm6, %xmm5
	# 13/12 * t1^2
	
	# t2 = s0 - 4*s1 + 3*s2
	movsd 0(%rsp), %xmm6
	movsd 8(%rsp), %xmm7
	mulsd $4.0, %xmm7
	subsd %xmm7, %xmm6
	movsd 16(%rsp), %xmm7
	mulsd $3.0, %xmm7
	addsd %xmm7, %xmm6
	mulsd %xmm6, %xmm6
	movsd $0.25, %xmm7
	mulsd %xmm7, %xmm6
	addsd %xmm6, %xmm5
	# b1 = %xmm5
	movsd %xmm5, 40(%rsp)
	
	# Compute b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
	movsd 8(%rsp), %xmm6
	movsd 16(%rsp), %xmm7
	mulsd $2.0, %xmm7
	subsd %xmm7, %xmm6
	addsd 24(%rsp), %xmm6
	mulsd %xmm6, %xmm6
	movsd $1.0833333333333333, %xmm7
	mulsd %xmm7, %xmm6
	
	movsd 8(%rsp), %xmm7
	movsd 24(%rsp), %xmm0
	subsd %xmm0, %xmm7
	mulsd %xmm7, %xmm7
	movsd $0.25, %xmm0
	mulsd %xmm0, %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, 48(%rsp)
	
	# Compute b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
	movsd 16(%rsp), %xmm7
	movsd 24(%rsp), %xmm0
	mulsd $2.0, %xmm0
	subsd %xmm0, %xmm7
	addsd 32(%rsp), %xmm7
	mulsd %xmm7, %xmm7
	movsd $1.0833333333333333, %xmm0
	mulsd %xmm0, %xmm7
	
	movsd 16(%rsp), %xmm0
	mulsd $3.0, %xmm0
	movsd 24(%rsp), %xmm1
	mulsd $4.0, %xmm1
	subsd %xmm1, %xmm0
	addsd 32(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd $0.25, %xmm1
	mulsd %xmm1, %xmm0
	addsd %xmm0, %xmm7
	movsd %xmm7, 56(%rsp)
	
	# tau = |b1 - b3|
	movsd 40(%rsp), %xmm0
	movsd 56(%rsp), %xmm1
	subsd %xmm1, %xmm0
	# Absolute value
	movq $0x7FFFFFFFFFFFFFFF, %xmm1
	andpd %xmm1, %xmm0
	movsd %xmm0, 64(%rsp)
	
	# c1 = 1 + tau / (b1 + 1e-36)
	movsd 64(%rsp), %xmm0
	movsd 40(%rsp), %xmm1
	movsd $1e-36, %xmm2
	addsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd $1.0, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 72(%rsp)
	
	# c2 = 1 + tau / (b2 + 1e-36)
	movsd 64(%rsp), %xmm0
	movsd 48(%rsp), %xmm1
	movsd $1e-36, %xmm2
	addsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd $1.0, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 80(%rsp)
	
	# c3 = 1 + tau / (b3 + 1e-36)
	movsd 64(%rsp), %xmm0
	movsd 56(%rsp), %xmm1
	movsd $1e-36, %xmm2
	addsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd $1.0, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 88(%rsp)
	
	# Right face weights: proportional to 0.1*c1, 0.6*c2, 0.3*c3
	movsd 72(%rsp), %xmm0
	mulsd $0.1, %xmm0
	movsd %xmm0, 96(%rsp)
	
	movsd 80(%rsp), %xmm0
	mulsd $0.6, %xmm0
	movsd %xmm0, 104(%rsp)
	
	movsd 88(%rsp), %xmm0
	mulsd $0.3, %xmm0
	movsd %xmm0, 112(%rsp)
	
	# Sum of right weights
	movsd 96(%rsp), %xmm0
	addsd 104(%rsp), %xmm0
	addsd 112(%rsp), %xmm0
	movsd %xmm0, 120(%rsp)
	
	# Normalize right weights
	movsd 96(%rsp), %xmm0
	movsd 120(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 128(%rsp)
	
	movsd 104(%rsp), %xmm0
	movsd 120(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 136(%rsp)
	
	movsd 112(%rsp), %xmm0
	movsd 120(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 144(%rsp)
	
	# Right face candidates:
	# r1 = (2*s0 - 7*s1 + 11*s2)/6
	movsd 0(%rsp), %xmm0
	mulsd $2.0, %xmm0
	movsd 8(%rsp), %xmm1
	mulsd $-7.0, %xmm1
	addsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	mulsd $11.0, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 152(%rsp)
	
	# r2 = (-s1 + 5*s2 + 2*s3)/6
	movsd 8(%rsp), %xmm0
	mulsd $-1.0, %xmm0
	movsd 16(%rsp), %xmm1
	mulsd $5.0, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	mulsd $2.0, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 160(%rsp)
	
	# r3 = (2*s2 + 5*s3 - s4)/6
	movsd 16(%rsp), %xmm0
	mulsd $2.0, %xmm0
	movsd 24(%rsp), %xmm1
	mulsd $5.0, %xmm1
	addsd %xmm1, %xmm0
	movsd 32(%rsp), %xmm1
	mulsd $-1.0, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 168(%rsp)
	
	# Left face weights: proportional to 0.3*c1, 0.6*c2, 0.1*c3
	movsd 72(%rsp), %xmm0
	mulsd $0.3, %xmm0
	movsd %xmm0, 200(%rsp)
	
	movsd 80(%rsp), %xmm0
	mulsd $0.6, %xmm0
	movsd %xmm0, 208(%rsp)
	
	movsd 88(%rsp), %xmm0
	mulsd $0.1, %xmm0
	movsd %xmm0, 216(%rsp)
	
	# Sum of left weights
	movsd 200(%rsp), %xmm0
	addsd 208(%rsp), %xmm0
	addsd 216(%rsp), %xmm0
	movsd %xmm0, 224(%rsp)
	
	# Normalize left weights
	movsd 200(%rsp), %xmm0
	movsd 224(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 232(%rsp)
	
	movsd 208(%rsp), %xmm0
	movsd 224(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 240(%rsp)
	
	movsd 216(%rsp), %xmm0
	movsd 224(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 248(%rsp)
	
	# Left face candidates:
	# l1 = (-s0 + 5*s1 + 2*s2)/6
	movsd 0(%rsp), %xmm0
	mulsd $-1.0, %xmm0
	movsd 8(%rsp), %xmm1
	mulsd $5.0, %xmm1
	addsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	mulsd $2.0, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 176(%rsp)
	
	# l2 = (2*s1 + 5*s2 - s3)/6
	movsd 8(%rsp), %xmm0
	mulsd $2.0, %xmm0
	movsd 16(%rsp), %xmm1
	mulsd $5.0, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	mulsd $-1.0, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 184(%rsp)
	
	# l3 = (11*s2 - 7*s3 + 2*s4)/6
	movsd 16(%rsp), %xmm0
	mulsd $11.0, %xmm0
	movsd 24(%rsp), %xmm1
	mulsd $-7.0, %xmm1
	addsd %xmm1, %xmm0
	movsd 32(%rsp), %xmm1
	mulsd $2.0, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 192(%rsp)
	
	# Compute right face = w1*r1 + w2*r2 + w3*r3
	movsd 128(%rsp), %xmm0
	movsd 152(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 136(%rsp), %xmm1
	movsd 160(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 144(%rsp), %xmm1
	movsd 168(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 256(%rsp)
	
	# Compute left face = w1*l1 + w2*l2 + w3*l3
	movsd 232(%rsp), %xmm0
	movsd 176(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 240(%rsp), %xmm1
	movsd 184(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 248(%rsp), %xmm1
	movsd 192(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 264(%rsp)
	
	# Mix with cell value: face = flat[i] * face + (1 - flat[i]) * s2
	# Get flat[i]
	mov %ecx, %eax
	lea (,%rax,8), %r10
	movsd (%r15,%r10), %xmm0
	# r15 was overwritten, so let me use the original flat pointer
	mov -24(%rbp), %r9
	mov %ecx, %eax
	lea (,%rax,8), %r10
	movsd (%r9,%r10), %xmm0
	# flat = %xmm0
	
	# right_face = flat * right_face + (1 - flat) * s2
	movsd 256(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd $1.0, %xmm2
	subsd %xmm0, %xmm2
	movsd 16(%rsp), %xmm3  # s2
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1
	movsd %xmm1, 256(%rsp)
	
	# left_face = flat * left_face + (1 - flat) * s2
	movsd 264(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd $1.0, %xmm2
	subsd %xmm0, %xmm2
	movsd 16(%rsp), %xmm3  # s2
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1
	movsd %xmm1, 264(%rsp)
	
	# Check if (right - s2) * (s2 - left) <= 0
	# right - s2
	movsd 256(%rsp), %xmm0
	subsd 16(%rsp), %xmm0
	# s2 - left
	movsd 16(%rsp), %xmm1
	subsd 264(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	# If <= 0, set both to s2
	comisd $0.0, %xmm0
	jle .Lset_both_s2
	jmp .Lstore_faces
	
.Lset_both_s2:
	movsd 16(%rsp), %xmm0
	movsd %xmm0, 256(%rsp)
	movsd %xmm0, 264(%rsp)
	
.Lstore_faces:
	# Store to qm[7*i + esi] and qp[7*i + esi]
	# qm base = r12, offset = 8*7*i + 8*esi = 56*i + 8*esi
	mov %ecx, %eax
	lea (,%rax,7), %r10
	imul $8, %r10, %r10
	lea 8(%r10), %r10  # Wait, 7*i*8 = 56*i
	# Let me redo: 56*i
	mov %ecx, %eax
	imul $56, %eax, %eax
	lea (%rax,%esi,8), %r10
	movsd 256(%rsp), %xmm0
	movsd %xmm0, (%r12,%r10)
	
	# qp base = r8, offset = 56*i + 8*esi
	movsd 264(%rsp), %xmm0
	movsd %xmm0, (%r8,%r10)
	
	add $1, %esi
	cmp $7, %esi
	jl .Lvar_loop
	
	# After all 7 variables, raise density and pressure floors
	# qm: density at offset 0, pressure at offset 4*8 = 32
	mov %ecx, %eax
	imul $56, %eax, %eax
	
	# qm density floor
	movsd (%r12,%rax), %xmm0
	comisd %xmm13, %xmm0
	jbe .Lqm_dens_ok
	movsd %xmm13, %xmm0
	movsd %xmm0, (%r12,%rax)
.Lqm_dens_ok:
	# qm pressure floor
	lea 32(%rax), %r10
	movsd (%r12,%r10), %xmm0
	comisd %xmm14, %xmm0
	jbe .Lqm_pres_ok
	movsd %xmm14, %xmm0
	movsd %xmm0, (%r12,%r10)
.Lqm_pres_ok:
	
	# qp density floor
	movsd (%r8,%rax), %xmm0
	comisd %xmm13, %xmm0
	jbe .Lqp_dens_ok
	movsd %xmm13, %xmm0
	movsd %xmm0, (%r8,%rax)
.Lqp_dens_ok:
	# qp pressure floor
	lea 32(%rax), %r10
	movsd (%r8,%r10), %xmm0
	comisd %xmm14, %xmm0
	jbe .Lqp_pres_ok
	movsd %xmm14, %xmm0
	movsd %xmm0, (%r8,%r10)
.Lqp_pres_ok:
	
	inc %ecx
	cmp %r13, %ecx
	jl .Lcell_loop

.Ldone:
	add $64, %rsp
	and $-32, %rsp
	pop %r8
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	.size spark_weno, .-spark_weno
