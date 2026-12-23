	.text
	.globl trmv
	.type trmv, @function

trmv:
	movq	%rdi, %r8		# r8 = n
	movq	%rcx, %rax		# rax = base_y
	xorl	%r9d, %r9d		# r9 = i = 0

row_loop:
	cmpq	%r9, %r8
	je	done

	# r10 = &L[i][0]
	movq	%r8, %r10
	imulq	%r9, %r10
	shlq	$3, %r10
	addq	%rsi, %r10

	# r11 = x pointer
	movq	%rdx, %r11

	# rdx = i + 1
	movq	%r9, %rdx
	incq	%rdx

	# rcx = vec_limit = rdx & -4
	movq	%rdx, %rcx
	andq	$-4, %rcx

	# Vector loop: process 4 doubles at a time
	vxorps	%ymm0, %ymm0, %ymm0

vec_loop:
	cmpq	$4, %rcx
	jl	vec_done

	vmovupd	(%r10), %ymm1
	vmovupd	(%r11), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %r10
	addq	$32, %r11
	subq	$4, %rcx
	jmp	vec_loop

vec_done:
	# Reduce ymm0 to scalar in xmm0
	# ymm0 contains [s0, s1, s2, s3] (in 256-bit)
	# Step 1: Add upper 128 bits to lower 128 bits
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0  # xmm0 = [s0+s2, s1+s3]
	# Step 2: Add the two elements in xmm0
	vmovshdup	%xmm0, %xmm1  # xmm1 = [s1+s3, s1+s3, s0+s2, s0+s2]
	vaddpd	%xmm1, %xmm0, %xmm0  # xmm0 = [s0+s2+s1+s3, ...]

	# rdx = remaining count = (i+1) - vec_limit
	movq	%r9, %rdx
	incq	%rdx
	subq	%rcx, %rdx

scalar_loop:
	testq	%rdx, %rdx
	jle	scalar_done

	movsd	(%r10), %xmm1
	movsd	(%r11), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %r10
	addq	$8, %r11
	decq	%rdx
	jmp	scalar_loop

scalar_done:
	# Store to y[i]
	movq	%r9, %rcx
	shlq	$3, %rcx
	addq	%rax, %rcx
	movsd	%xmm0, (%rcx)

	# Next row
	incq	%r9
	jmp	row_loop

done:
	vzeroupper
	ret
	.size trmv, .-trmv
