	.text
	.globl scal
	.type scal, @function
scal:
	movq	%rdi, %rcx		# rcx = n
	movsd	%xmm0, %xmm1		# save scalar a
	# replicate a across all lanes of xmm0 for vector ops
	unpcklpd %xmm0, %xmm0
	shufpd	$0, %xmm0, %xmm0
	vzeroupper			# keep AVX transitions cheap (no-op pre-AVX)

	movq	%rsi, %rdx		# rdx = x
	leaq	(%rsi,%rcx,8), %rdi	# rdi = x + n (end pointer)

	cmpq	$2, %rcx
	jb	.L_scalar

	# Check for 16-byte alignment
	testq	$15, %rsi
	jnz	.L_unaligned2

.L_loop4:
	cmpq	$4, %rcx
	jb	.L_loop2
	movupd	(%rdx), %xmm2
	movupd	16(%rdx), %xmm3
	mulpd	%xmm0, %xmm2
	mulpd	%xmm0, %xmm3
	movaps	%xmm2, (%rdx)
	movaps	%xmm3, 16(%rdx)
	addq	$4, %rdx
	subq	$4, %rcx
	jmp	.L_loop4

.L_loop2:
	cmpq	$2, %rcx
	jb	.L_scalar
	movupd	(%rdx), %xmm2
	mulpd	%xmm0, %xmm2
	movaps	%xmm2, (%rdx)
	addq	$2, %rdx
	subq	$2, %rcx
	jmp	.L_scalar

.L_unaligned2:
	# Process pairs with movupd (unaligned-capable)
.L_unaligned_loop:
	cmpq	$2, %rcx
	jb	.L_scalar
	movupd	(%rdx), %xmm2
	mulpd	%xmm0, %xmm2
	movupd	%xmm2, (%rdx)
	addq	$2, %rdx
	subq	$2, %rcx
	jmp	.L_unaligned_loop

.L_scalar:
	# Tail: any remaining elements (0 or 1, since we process in pairs)
	cmpq	$1, %rcx
	jne	.L_done
	movsd	(%rdx), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdx)

.L_done:
	ret
	.size scal, .-scal
	.section	.note.GNU-stack,"",@progbits
