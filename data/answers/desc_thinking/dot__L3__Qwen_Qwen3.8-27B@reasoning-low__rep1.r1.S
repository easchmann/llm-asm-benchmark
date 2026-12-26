	.text
	.globl dot

dot:
	# %rdi = n, %rsi = x, %rdx = y
	# Return value in %xmm0

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# Main loop: 16 doubles per iteration
	movq	%rdi, %rcx
	shrq	$4, %rcx
	cmpq	$0, %rcx
	jle	.Ltail_start

.Lmain_loop:
	vmovapd	(%rsi), %ymm5
	vmulpd	(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovapd	32(%rsi), %ymm5
	vmulpd	32(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovapd	64(%rsi), %ymm5
	vmulpd	64(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovapd	96(%rsi), %ymm5
	vmulpd	96(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	leaq	128(%rsi), %rsi
	leaq	128(%rdx), %rdx
	decq	%rcx
	jnz	.Lmain_loop

.Ltail_start:
	# Reduce the four accumulators into ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# Handle remaining n % 16 elements (0..15)
	movq	%rdi, %rcx
	andq	$15, %rcx

	# Process up to 3 groups of 4
	cmpq	$4, %rcx
	jb	.Ltail_scalar
	vmovapd	(%rsi), %ymm5
	vmulpd	(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jb	.Ltail_scalar
	vmovapd	(%rsi), %ymm5
	vmulpd	(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jb	.Ltail_scalar
	vmovapd	(%rsi), %ymm5
	vmulpd	(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx

.Ltail_scalar:
	# Handle remaining 0..3 elements with scalar ops into xmm0
	cmpq	$0, %rcx
	je	.Lfinal_reduce

.Ltail_loop:
	vmovsd	(%rdx), %xmm1
	vmulsd	(%rsi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ltail_loop

.Lfinal_reduce:
	# Horizontal sum of 4 doubles in ymm0
	# ymm0 = [a, b, c, d]
	vextractf128	$1, %ymm0, %xmm1    # xmm1 = [c, d]
	vaddpd	%xmm1, %xmm0, %xmm0    # xmm0 = [a+c, b+d]
	movhlps	%xmm0, %xmm1          # xmm1 = [b+d]
	vaddsd	%xmm1, %xmm0, %xmm0    # xmm0[0] = (a+c) + (b+d)

	vzeroupper
	ret
