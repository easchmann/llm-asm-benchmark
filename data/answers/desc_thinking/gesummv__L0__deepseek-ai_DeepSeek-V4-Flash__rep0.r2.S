	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	movq	%rsp, %rbp

	# Broadcast alpha and beta to ymm registers
	vbroadcastsd	%xmm0, %ymm8	# ymm8 = [alpha, alpha, alpha, alpha]
	vbroadcastsd	%xmm1, %ymm9	# ymm9 = [beta, beta, beta, beta]

	# Initialize i counter
	xorl	%r10d, %r10d		# i = 0

.Li_loop:
	cmpl	%edi, %r10d
	jge	.Ldone

	# Compute i*n for row offsets
	movq	%r10, %rax
	imulq	%rdi, %rax		# rax = i*n

	# Pointers to current row of A, B, and tmp
	leaq	(%rsi,%rax,8), %r12	# r12 = &A[i*n]
	leaq	(%rdx,%rax,8), %r13	# r13 = &B[i*n]
	leaq	(%rcx,%rax,8), %r14	# r14 = &tmp[i]  (but we won't store tmp, just use as scratch if needed)
	
	# Initialize accumulators to zero
	vxorpd	%ymm10, %ymm10, %ymm10	# tmp_acc = 0
	vxorpd	%ymm11, %ymm11, %ymm11	# y_acc = 0

	# j counter
	xorl	%r15d, %r15d

	# Inner loop - process 4 elements at a time
.Lj_loop:
	cmpl	%edi, %r15d
	jge	.Lj_done

	# Check if we can process 4 elements
	leal	3(%r15), %eax
	cmpl	%edi, %eax
	jge	.Lvector_done

	# Process 4 elements
	vmovupd	(%r12,%r15,8), %ymm0	# load A[i*n + j..j+3]
	vmovupd	(%r13,%r15,8), %ymm2	# load B[i*n + j..j+3]
	vmovupd	(%r8,%r15,8), %ymm4	# load x[j..j+3]

	vmulpd	%ymm0, %ymm4, %ymm1	# A*x
	vaddpd	%ymm1, %ymm10, %ymm10	# tmp_acc += A*x

	vmulpd	%ymm2, %ymm4, %ymm3	# B*x
	vaddpd	%ymm3, %ymm11, %ymm11	# y_acc += B*x

	addl	$4, %r15d
	jmp	.Lj_loop

.Lvector_done:
	# Process remaining elements scalar
	cmpl	%edi, %r15d
	jge	.Lj_done

	movl	%r15d, %eax
	imulq	$8, %rax, %rax		# byte offset for scalar

	vmovsd	(%r12,%rax), %xmm0	# load A[i*n+j]
	vmovsd	(%r13,%rax), %xmm2	# load B[i*n+j]
	vmovsd	(%r8,%rax), %xmm4	# load x[j]

	vmulsd	%xmm0, %xmm4, %xmm1	# A*x
	vaddsd	%xmm1, %xmm10, %xmm10	# add to low quad of tmp_acc

	vmulsd	%xmm2, %xmm4, %xmm3	# B*x
	vaddsd	%xmm3, %xmm11, %xmm11	# add to low quad of y_acc

	incl	%r15d
	jmp	.Lvector_done

.Lj_done:
	# Horizontally sum the ymm10 accumulator (4 doubles)
	vextractf128	$1, %ymm10, %xmm0	# upper 2 doubles
	vaddpd	%xmm0, %xmm10, %xmm0	# add lower 2 + upper 2
	vpermilpd	$1, %xmm0, %xmm1	# swap low/high
	vaddsd	%xmm1, %xmm0, %xmm0	# sum all 4, result in xmm0[0]

	# Horizontally sum the ymm11 accumulator
	vextractf128	$1, %ymm11, %xmm2	# upper 2 doubles
	vaddpd	%xmm2, %xmm11, %xmm2	# add lower 2 + upper 2
	vpermilpd	$1, %xmm2, %xmm3	# swap
	vaddsd	%xmm3, %xmm2, %xmm2	# sum all 4, result in xmm2[0]

	# Now compute: y[i] = alpha * tmp_acc + beta * y_acc
	vmulsd	%xmm0, %xmm8, %xmm4	# alpha * tmp_acc
	vmulsd	%xmm2, %xmm9, %xmm5	# beta * y_acc
	vaddsd	%xmm5, %xmm4, %xmm6	# final result

	# Store to y[i]
	movq	%r10, %rax
	shlq	$3, %rax
	vmovsd	%xmm6, (%r9,%rax)	# y[i] = result

	incl	%r10d
	jmp	.Li_loop

.Ldone:
	# Restore registers
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gesummv, .-gesummv
