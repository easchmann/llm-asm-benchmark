	.text
	.globl gemver
	.type gemver, @function
gemver:
	# System V ABI args:
	#   rdi = n
	#   xmm0 = alpha, xmm1 = beta
	#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	#   16(%rsp)=w, 24(%rsp)=x, 32(%rsp)=y, 40(%rsp)=z
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# After 6 pushes (48 bytes), stack args are at:
	#   56(%rsp)=w, 64(%rsp)=x, 72(%rsp)=y, 80(%rsp)=z

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = A
	movq	%rdx, %rbx		# rbx = u1
	movq	%rcx, %r15		# r15 = v1
	movq	%r8,  %rbp		# rbp = u2
	movq	%r9,  %r14		# r14 = v2

	movsd	%xmm0, %xmm14		# alpha
	movsd	%xmm1, %xmm15		# beta

	# -----------------------------------------------------------------
	# Part 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
	# -----------------------------------------------------------------
	xorq	%r10, %r10		# i = 0
.Li1:
	cmpq	%r12, %r10
	jge	.Lpart2

	movsd	(%rbx, %r10, 8), %xmm4	# u1[i]  (scalar, kept for tail)
	movsd	(%rbp, %r10, 8), %xmm5	# u2[i]  (scalar, kept for tail)
	vbroadcastsd	%xmm4, %ymm2	# broadcast u1[i]
	vbroadcastsd	%xmm5, %ymm3	# broadcast u2[i]

	movq	%r10, %rax
	imulq	%r12, %rax
	leaq	(%r13, %rax, 8), %rsi	# rsi = &A[i*n]

	xorq	%r11, %r11		# j = 0
.Lj1:
	movq	%r12, %rdi
	subq	%r11, %rdi
	cmpq	$4, %rdi
	jl	.Lj1_tail

	vmovupd	(%r15, %r11, 8), %ymm0	# v1[j..j+3]
	vmulpd	%ymm2, %ymm0, %ymm0	# u1[i]*v1[j..]
	vmovupd	(%r14, %r11, 8), %ymm1	# v2[j..j+3]
	vmulpd	%ymm3, %ymm1, %ymm1	# u2[i]*v2[j..]
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	(%rsi, %r11, 8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi, %r11, 8)

	addq	$4, %r11
	jmp	.Lj1

.Lj1_tail:
	cmpq	%r12, %r11
	jge	.Li1_next

	movsd	(%r15, %r11, 8), %xmm0
	mulsd	%xmm4, %xmm0		# u1[i]*v1[j]
	movsd	(%r14, %r11, 8), %xmm1
	mulsd	%xmm5, %xmm1		# u2[i]*v2[j]
	addsd	%xmm1, %xmm0
	addsd	(%rsi, %r11, 8), %xmm0
	movsd	%xmm0, (%rsi, %r11, 8)

	addq	$1, %r11
	jmp	.Lj1_tail

.Li1_next:
	addq	$1, %r10
	jmp	.Li1

	# -----------------------------------------------------------------
	# Part 2: x += beta*A^T*y + z
	# -----------------------------------------------------------------
.Lpart2:
	movq	64(%rsp), %r15		# r15 = x
	movq	72(%rsp), %rbp		# rbp = y
	movq	80(%rsp), %r9		# r9  = z

	# Step 2a: x[j] += z[j]
	xorq	%r10, %r10
.Lxz:
	cmpq	%r12, %r10
	jge	.Lp2main

	movsd	(%r15, %r10, 8), %xmm0
	addsd	(%r9, %r10, 8), %xmm0
	movsd	%xmm0, (%r15, %r10, 8)

	addq	$1, %r10
	jmp	.Lxz

	# Step 2b: x[j] += beta * sum_i A[i*n+j]*y[i]
.Lp2main:
	xorq	%r10, %r10		# i = 0
.Li2:
	cmpq	%r12, %r10
	jge	.Lpart3

	movsd	(%rbp, %r10, 8), %xmm6	# y[i] (scalar kept in xmm6)
	mulsd	%xmm15, %xmm6		# beta*y[i]
	vbroadcastsd	%xmm6, %ymm4	# broadcast beta*y[i]

	movq	%r10, %rax
	imulq	%r12, %rax
	leaq	(%r13, %rax, 8), %rsi	# rsi = &A[i*n]

	xorq	%r11, %r11		# j = 0
.Lj2:
	movq	%r12, %rdi
	subq	%r11, %rdi
	cmpq	$4, %rdi
	jl	.Lj2_tail

	vmovupd	(%rsi, %r11, 8), %ymm0	# A[i*n+j..]
	vmulpd	%ymm4, %ymm0, %ymm0
	vaddpd	(%r15, %r11, 8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r15, %r11, 8)

	addq	$4, %r11
	jmp	.Lj2

.Lj2_tail:
	cmpq	%r12, %r11
	jge	.Li2_next

	movsd	(%rsi, %r11, 8), %xmm0
	mulsd	%xmm6, %xmm0		# beta*y[i]*A[i*n+j]
	addsd	(%r15, %r11, 8), %xmm0
	movsd	%xmm0, (%r15, %r11, 8)

	addq	$1, %r11
	jmp	.Lj2_tail

.Li2_next:
	addq	$1, %r10
	jmp	.Li2

	# -----------------------------------------------------------------
	# Part 3: w += alpha*A*x  (dot products along rows of A)
	# -----------------------------------------------------------------
.Lpart3:
	movq	56(%rsp), %rbx		# rbx = w
	# r15 still = x, r13 still = A, r12 = n

	xorq	%r10, %r10		# i = 0
.Li3:
	cmpq	%r12, %r10
	jge	.Ldone

	movq	%r10, %rax
	imulq	%r12, %rax
	leaq	(%r13, %rax, 8), %rsi	# rsi = &A[i*n]

	vxorpd	%ymm0, %ymm0, %ymm0	# acc0
	vxorpd	%ymm1, %ymm1, %ymm1	# acc1

	xorq	%r11, %r11		# j = 0
.Lj3:
	movq	%r12, %rdi
	subq	%r11, %rdi
	cmpq	$8, %rdi
	jl	.Lj3_4

	vmovupd	(%rsi, %r11, 8), %ymm2
	vmovupd	(%r15, %r11, 8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	32(%rsi, %r11, 8), %ymm2
	vmovupd	32(%r15, %r11, 8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	addq	$8, %r11
	jmp	.Lj3

.Lj3_4:
	cmpq	$4, %rdi
	jl	.Lj3_1

	vmovupd	(%rsi, %r11, 8), %ymm2
	vmovupd	(%r15, %r11, 8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	$4, %r11

.Lj3_1:
	cmpq	%r12, %r11
	jge	.Li3_reduce

	movsd	(%rsi, %r11, 8), %xmm4
	mulsd	(%r15, %r11, 8), %xmm4
	addsd	%xmm4, %xmm0		# accumulate into lane 0 of ymm0

	addq	$1, %r11
	jmp	.Lj3_1

.Li3_reduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	# sum in xmm0 low
	mulsd	%xmm14, %xmm0		# alpha * sum
	addsd	(%rbx, %r10, 8), %xmm0
	movsd	%xmm0, (%rbx, %r10, 8)

	addq	$1, %r10
	jmp	.Li3

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
