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

	# Vector loop
	vxorps	%ymm0, %ymm0, %ymm0

vec_loop:
	cmpq	$4, %rcx
	jl	vec_done

	vmovupd	(%r10), %ymm1
	vmovupd	(%r11), %ymm2
	vmulps	%ymm2, %ymm1, %ymm1
	vaddps	%ymm1, %ymm0, %ymm0

	addq	$32, %r10
	addq	$32, %r11
	subq	$4, %rcx
	jmp	vec_loop

vec_done:
	# Reduce ymm0 to scalar in xmm1
	# Horizontal sum of 4 doubles in ymm0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %ymm0, %ymm0  # ymm0 now has pairs summed in lanes 0,1
	# Now sum the two elements in the low 128 bits
	vextractf128	$0, %ymm0, %xmm1  # low 128 bits
	vextractf128	$1, %ymm0, %xmm2  # This won't work, let me redo

	# Actually, let's use a different approach
	# ymm0 has [s0, s1, s2, s3]
	# We want s0+s1+s2+s3
	# Move upper 128 to xmm2
	vextractf128	$1, %ymm0, %xmm2
	# Add: xmm1 = lower 128, xmm2 = upper 128
	movdqa	%xmm0, %xmm1  # This is wrong, xmm0 is 128-bit view of ymm0
	# Let me use a cleaner approach:
	# 
	# After vector loop, ymm0 contains the 4 partial sums.
	# We need to reduce to a single scalar.
	# 
	# Step 1: Add upper 128 bits to lower 128 bits
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0  # xmm0 = [s0+s2, s1+s3]
	# Step 2: Add the two elements in xmm0
	# Move upper element of xmm0 to a temp
	vextractps	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0  # xmm0 = s0+s1+s2+s3

	# rdx = remaining count = (i+1) - vec_limit
	movq	%r8, %rdx  # We need to reload i+1, but r8 is n not i+1
	# Actually, we can compute: remaining = (i+1) - vec_limit
	# We have r9 = i, so i+1 = r9 + 1
	# vec_limit was stored in rcx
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
