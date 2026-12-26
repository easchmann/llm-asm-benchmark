	.text
	.globl scal
	.type scal, @function

scal:
	# System V AMD64:
	# %rdi = n
	# %xmm0 = a
	# %rcx = x

	cmpq	$0, %rdi
	jle	.Ldone

	# Save a in xmm1
	movapd	%xmm0, %xmm1

	# Save n
	movq	%rdi, %r10

	# Number of 4-element chunks
	movq	%r10, %rax
	shrq	$2, %rax

	jz	.Lskip_chunks

.Lchunk_loop:
	movdqa	(%rcx), %xmm2
	movdqa	16(%rcx), %xmm3
	mulpd	%xmm1, %xmm2
	mulpd	%xmm1, %xmm3
	movdqa	%xmm2, (%rcx)
	movdqa	%xmm3, 16(%rcx)
	addq	$32, %rcx
	decq	%rax
	jnz	.Lchunk_loop

.Lskip_chunks:
	# Remainder: n % 4
	movq	%r10, %rax
	andq	$3, %rax

	jz	.Ldone

.Lrem_loop:
	movsd	(%rcx), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%rcx)
	addq	$8, %rcx
	decq	%rax
	jnz	.Lrem_loop

.Ldone:
	ret

	.size scal, .-scal
