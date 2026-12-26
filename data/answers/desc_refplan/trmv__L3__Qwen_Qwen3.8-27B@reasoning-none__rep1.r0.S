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
	movq	%ymm0, %xmm1
	vextractf128	$1, %ymm0, %xmm2
	vaddps	%xmm2, %xmm1, %xmm1
	vextractps	$1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	
	# Scalar loop: remaining = rdx - vec_limit
	# But I need to recompute vec_limit. Let me save it.
	# Actually, remaining entries = (i+1) - vec_limit
	# I can compute: movq %rdx, %rcx; andq $-4, %rcx; subq %rcx, %rdx
	# But rdx = i+1 still
	movq	%rdx, %rcx
	andq	$-4, %rcx
	subq	%rcx, %rdx	# rdx = remaining count
	
scalar_loop:
	testq	%rdx, %rdx
	jle	scalar_done
	
	movsd	(%r10), %xmm3
	movsd	(%r11), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	
	addq	$8, %r10
	addq	$8, %r11
	decq	%rdx
	jmp	scalar_loop
	
scalar_done:
	# Store to y[i]
	# y[i] = rax + 8 * i = rax + 8 * r9
	movq	%r9, %rcx
	shlq	$3, %rcx
	addq	%rax, %rcx
	movsd	%xmm1, (%rcx)
	
	# Next row
	incq	%r9
	jmp	row_loop

done:
	vzeroupper
	ret
	.size trmv, .-trmv
