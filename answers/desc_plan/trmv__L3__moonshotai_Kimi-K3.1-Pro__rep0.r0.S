	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# R9 = matrix row stride in bytes (8 * n).
	movq	%rdi, %r9
	shlq	$3, %r9

	# R8 = current row pointer, R10 = current row length (i + 1).
	movq	%rsi, %r8
	movl	$1, %r10d

.Lrow_loop:
	# R11 = row length rounded down to a multiple of four.
	movq	%r10, %r11
	andq	$-4, %r11

	xorl	%eax, %eax		# RAX = column index j
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator

	cmpq	%r11, %rax
	jge	.Lreduce

.Lvector_loop:
	vmovupd	(%r8,%rax,8), %ymm1
	vmovupd	(%rdx,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%r11, %rax
	jl	.Lvector_loop

.Lreduce:
	# Sum the four vector lanes into the low double of XMM0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Process the remaining zero to three elements.
	cmpq	%r10, %rax
	jge	.Lstore

.Lscalar_loop:
	vmovsd	(%r8,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%r10, %rax
	jl	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%rcx)

	addq	%r9, %r8		# next matrix row
	addq	$8, %rcx		# next output element
	incq	%r10			# next row has one more element
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
