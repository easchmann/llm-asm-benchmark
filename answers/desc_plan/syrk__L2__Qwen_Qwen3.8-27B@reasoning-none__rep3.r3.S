	.text
	.globl syrk
	.type syrk, @function
	.code32
	.section .note.GNU-stack,"",@progbits

	.text
	.globl syrk
	.type syrk, @function

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	pushq	%r9
	subq	$8, %rsp

	# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, r8 = C, r9 = A
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# m
	movq	%r9, %r14		# A base
	movq	%r8, %r15		# C base
	vmovsd	%xmm0, 16(%rsp)	# alpha
	vmovsd	%xmm1, 24(%rsp)	# beta

	movq	$0, %rax		# i = 0
.Louter_loop:
	cmpq	%r12, %rax
	jge	.Louter_done

	# row_i_A = A + i * m * 8
	movq	%rax, %rcx
	imulq	%r13, %rcx
	shlq	$3, %rcx
	leaq	(%r14, %rcx), %r8	# r8 = row_i_A pointer

	# row_i_C = C + i * n * 8
	movq	%rax, %rcx
	imulq	%r12, %rcx
	shlq	$3, %rcx
	leaq	(%r15, %rcx), %r9	# r9 = row_i_C pointer (C[i][0])

	movq	$0, %rcx		# j = 0
.Linner_loop:
	cmpq	%rax, %rcx
	jg	.Linner_done

	# row_j_A = A + j * m * 8
	movq	%rcx, %rdx
	imulq	%r13, %rdx
	shlq	$3, %rdx
	leaq	(%r14, %rdx), %r10	# r10 = row_j_A pointer

	# C_ij = r9 + j*8
	leaq	(%r9, %rcx, 8), %r11	# r11 = &C[i][j]

	# Dot product of row_i_A (r8) and row_j_A (r10), length m (r13)
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	vxorpd	%xmm2, %xmm2, %xmm2	# scalar remainder acc = 0

	# Vector part: m/4 iterations
	movq	%r13, %rdx
	shrq	$2, %rdx		# rdx = m / 4
	movq	%r8, %rax		# pointer to row_i_A
	movq	%r10, %rbx		# pointer to row_j_A

.Lvec_loop:
	testq	%rdx, %rdx
	jle	.Lvec_done
	vmovupd	%ymm1, (%rax)
	vmovupd	%ymm2, (%rbx)
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %rbx
	decq	%rdx
	jmp	.Lvec_loop
.Lvec_done:

	# Scalar remainder: m % 4
	movq	%r13, %rdx
	andq	$3, %rdx		# rdx = m % 4
.Lrem_loop:
	testq	%rdx, %rdx
	jle	.Lrem_done
	vmovsd	%xmm3, (%rax)
	vmovsd	%xmm4, (%rbx)
	vmulpd	%xmm3, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	addq	$8, %rax
	addq	$8, %rbx
	decq	%rdx
	jmp	.Lrem_loop
.Lrem_done:

	# Horizontal sum of ymm0 into xmm3 (scalar dot product)
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vshufpd	$0x01, %xmm0, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vextractpd	%xmm3, %xmm0, $0
	vaddsd	%xmm2, %xmm3, %xmm3	# xmm3 = total dot product

	# Load alpha and beta
	vmovsd	%xmm5, 16(%rsp)	# alpha
	vmovsd	%xmm4, 24(%rsp)	# beta

	# Compute C[i][j] = alpha * dot + beta * C_old
	vmovsd	%xmm6, (%r11)		# C_old
	vmulsd	%xmm3, %xmm5, %xmm5	# alpha * dot
	vmulsd	%xmm6, %xmm4, %xmm6	# beta * C_old
	vaddsd	%xmm5, %xmm6, %xmm6	# new value
	vmovsd	%xmm6, (%r11)		# store

	# Next j
	incq	%rcx
	jmp	.Linner_loop
.Linner_done:

	incq	%rax
	jmp	.Louter_loop
.Louter_done:

	addq	$8, %rsp
	popq	%r9
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
