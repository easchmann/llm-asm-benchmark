	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	# running sum in rax
	xor	%eax, %eax

	mov	%rdi, %rcx			# rcx = n
	and	$-4, %rcx			# rcx = count vectorizable (multiple of 4)
	sub	%rcx, %rdi			# rdi = scalar remainder

	test	%rcx, %rcx
	jz	.Lscalar_tail

	vpxor	%xmm1, %xmm1, %xmm1		# xmm1 = [0,0,0,0] running sum broadcast

.Lvloop:
	vmovdqu	(%rsi), %xmm0			# xmm0 = [d0,d1,d2,d3]

	# Intra-vector prefix sum (two steps)
	vpslldq	$8, %xmm0, %xmm2		# shift left 8 bytes (1 lane)
	vpaddq	%xmm2, %xmm0, %xmm0
	vpslldq	$16, %xmm0, %xmm2		# shift left 16 bytes (2 lanes)
	vpaddq	%xmm2, %xmm0, %xmm0

	# Add running sum
	vpaddq	%xmm1, %xmm0, %xmm0		# add [s,s,s,s]

	# Store and advance
	vmovdqu	%xmm0, (%rdx)
	add	$32, %rsi
	add	$32, %rdx

	# Broadcast last lane of xmm0 (the running sum) to all lanes of xmm1
	vpextrq	$1, %xmm0, %rax			# rax = running sum (lane 3)
	vpbroadcastq	%rax, %xmm1		# AVX broadcast

	sub	$4, %rcx
	jnz	.Lvloop

.Lscalar_tail:
	test	%rdi, %rdi
	jz	.Ldone

.Lsloop:
	add	(%rsi), %rax
	mov	%rax, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lsloop

.Ldone:
	ret

	.size	prefix_sum, .-prefix_sum
