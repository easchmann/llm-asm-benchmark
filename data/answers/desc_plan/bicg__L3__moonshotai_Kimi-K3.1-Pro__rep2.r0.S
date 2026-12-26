	.text
	.globl	bicg
	.type	bicg, @function
	.p2align	4

bicg:
	# Load the seventh argument before changing the stack pointer.
	movq	8(%rsp), %r10		# r

	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n

	movq	%r12, %rax
	andq	$-4, %rax		# rax = V = m rounded down to a multiple of 4

	movq	%r12, %rsi
	shlq	$3, %rsi		# rsi = row stride in bytes (8*m)

	movq	%rdx, %r11		# r11 = current row of A

	# Initialize s[0:m] to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%edi, %edi		# j = 0

.Linit_vector:
	cmpq	%rax, %rdi
	jge	.Linit_scalar
	vmovupd	%ymm0, (%rcx,%rdi,8)
	addq	$4, %rdi
	jmp	.Linit_vector

.Linit_scalar:
	cmpq	%r12, %rdi
	jge	.Linit_done
	vmovsd	%xmm0, (%rcx,%rdi,8)
	incq	%rdi
	jmp	.Linit_scalar

.Linit_done:
	xorl	%ebx, %ebx		# i = 0

.Lrow_loop:
	cmpq	%r13, %rbx
	jge	.Lfinish

	vbroadcastsd	(%r10,%rbx,8), %ymm3	# r[i] in all four lanes
	vxorpd	%ymm0, %ymm0, %ymm0		# four-lane q accumulator
	xorl	%edi, %edi			# j = 0

.Lcolumn_vector:
	cmpq	%rax, %rdi
	jge	.Lreduce_q

	# Load four A elements and reuse them for both output vectors.
	vmovupd	(%r11,%rdi,8), %ymm1
	vmovupd	(%r9,%rdi,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2		# A[i,j:j+4] * p[j:j+4]
	vaddpd	%ymm2, %ymm0, %ymm0

	vmulpd	%ymm3, %ymm1, %ymm1		# A[i,j:j+4] * r[i]
	vmovupd	(%rcx,%rdi,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rdi,8)

	addq	$4, %rdi
	jmp	.Lcolumn_vector

.Lreduce_q:
	# Reduce the four q lanes to one scalar in xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lcolumn_scalar:
	cmpq	%r12, %rdi
	jge	.Lstore_q

	vmovsd	(%r11,%rdi,8), %xmm1		# A[i,j]
	vmulsd	(%r9,%rdi,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0		# q sum += A[i,j] * p[j]

	vmulsd	%xmm3, %xmm1, %xmm1		# A[i,j] * r[i]
	vmovsd	(%rcx,%rdi,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rdi,8)

	incq	%rdi
	jmp	.Lcolumn_scalar

.Lstore_q:
	vmovsd	%xmm0, (%r8,%rbx,8)
	addq	%rsi, %r11			# advance to the next row of A
	incq	%rbx
	jmp	.Lrow_loop

.Lfinish:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
