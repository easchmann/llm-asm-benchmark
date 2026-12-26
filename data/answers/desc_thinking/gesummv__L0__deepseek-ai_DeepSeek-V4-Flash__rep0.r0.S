	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# Register usage:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = B
	# rcx = tmp
	# r8  = x
	# r9  = y

	pushq	%rbp
	movq	%rsp, %rbp

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Broadcast alpha and beta to ymm registers
	vbroadcastsd	%xmm0, %ymm8	# ymm8 = [alpha, alpha, alpha, alpha]
	vbroadcastsd	%xmm1, %ymm9	# ymm9 = [beta, beta, beta, beta]

	# Initialize loop counters
	xorl	%r10d, %r10d		# i = 0 (row index)

	# Compute n*n in a register for stride calculations
	movq	%rdi, %r11
	imulq	%rdi, %r11		# r11 = n*n

	# Main i loop
.Li_loop:
	cmpl	%edi, %r10d
	jge	.Ldone

	# pointer arithmetic for current row
	movq	%r10, %rax
	imulq	%rdi, %rax		# rax = i*n
	leaq	(%rsi,%rax,8), %r12	# r12 = &A[i*n]
	leaq	(%rdx,%rax,8), %r13	# r13 = &B[i*n]

	# Initialize accumulators to zero
	vxorpd	%ymm10, %ymm10, %ymm10	# tmp_acc = 0
	vxorpd	%ymm11, %ymm11, %ymm11	# y_acc = 0

	# j = 0
	xorl	%r14d, %r14d

	# Inner j loop, processing 4 elements at a time
	.Lj_loop:
		cmpl	%edi, %r14d
		jge	.Lj_done

		# Check if we can do 4 elements at once
		leal	3(%r14), %eax
		cmpl	%edi, %eax
		jge	.Lscalar_loop

		# Process 4 elements
		vmovupd	(%r12,%r14,8), %ymm0	# load A[i*n + j..j+3]
		vmovupd	(%r13,%r14,8), %ymm2	# load B[i*n + j..j+3]
		vmovupd	(%r8,%r14,8), %ymm4	# load x[j..j+3]

		vmulpd	%ymm0, %ymm4, %ymm1	# A * x
		vaddpd	%ymm1, %ymm10, %ymm10	# tmp_acc += A*x

		vmulpd	%ymm2, %ymm4, %ymm3	# B * x
		vaddpd	%ymm3, %ymm11, %ymm11	# y_acc += B*x

		addl	$4, %r14d
		jmp	.Lj_loop

	.Lscalar_loop:
		# Process remaining elements one at a time
		cmpl	%edi, %r14d
		jge	.Lj_done

		vmovsd	(%r12,%r14,8), %xmm0	# load A[i*n + j]
		vmovsd	(%r13,%r14,8), %xmm2	# load B[i*n + j]
		vmovsd	(%r8,%r14,8), %xmm4	# load x[j]

		vmulsd	%xmm0, %xmm4, %xmm1	# A * x
		vaddsd	%xmm1, %xmm10, %xmm10	# tmp_acc scalar low

		vmulsd	%xmm2, %xmm4, %xmm3	# B * x
		vaddsd	%xmm3, %xmm11, %xmm11	# y_acc scalar low

		incl	%r14d
		jmp	.Lscalar_loop

	.Lj_done:
		# Combine the 4-lane accumulator to scalar
		# Sum lanes of ymm10 and ymm11
		vhaddpd	%ymm10, %ymm10, %ymm0
		vhaddpd	%ymm10, %ymm0, %ymm0
		vextractf128	$1, %ymm0, %xmm1
		vaddsd	%xmm1, %xmm0, %xmm0	# ymm0[0] = sum of tmp accumulator

		vhaddpd	%ymm11, %ymm11, %ymm2
		vhaddpd	%ymm11, %ymm2, %ymm2
		vextractf128	$1, %ymm2, %xmm3
		vaddsd	%xmm3, %xmm2, %xmm2	# ymm2[0] = sum of y accumulator

		# tmp[i] = alpha * tmp_acc + beta * y_acc
		vmulsd	%xmm0, %xmm8, %xmm4	# alpha * tmp_acc
		vmulsd	%xmm2, %xmm9, %xmm5	# beta * y_acc
		vaddsd	%xmm5, %xmm4, %xmm6	# final y[i]

		# Store results
		movq	%r10, %rax
		imulq	%rdi, %rax		# rax = i*n (already have this, but recalc for clarity)
		# Actually we already have rax from earlier, but let's recompute
		movq	%r10, %rax
		imulq	%rdi, %rax
		vmovsd	%xmm6, (%rcx,%rax,8)	# tmp[i] = result (not needed, but store anyway)
		vmovsd	%xmm6, (%r9,%r10,8)	# y[i] = final

		incl	%r10d
		jmp	.Li_loop

.Ldone:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gesummv, .-gesummv
