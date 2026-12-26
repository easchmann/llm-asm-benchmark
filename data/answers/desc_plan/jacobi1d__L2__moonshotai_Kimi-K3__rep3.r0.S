	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
# void jacobi1d(long tsteps /* rdi */, long n /* rsi */,
#               double *A /* rdx */, double *B /* rcx */)
jacobi1d:
	testq	%rdi, %rdi
	jle	.Ldone			# nothing to do if tsteps <= 0
	vbroadcastsd	.LC0(%rip), %ymm7	# ymm7 = {3.0,3.0,3.0,3.0}
	leaq	-5(%rsi), %r10		# r10 = n-5  (largest legal vector start, signed)
	leaq	-2(%rsi), %r11		# r11 = n-2  (last interior index)
.Louter:
	# -------------------------------------------------------
	# Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  i = 1..n-2
	# -------------------------------------------------------
	movl	$1, %r8d		# i = 1
	jmp	.Lv1test
.Lv1loop:				# vector: i <= n-5  =>  outputs i..i+3 in bounds
	vmovupd	-8(%rdx,%r8,8), %ymm0	# A[i-1 .. i+2]
	vaddpd	(%rdx,%r8,8), %ymm0, %ymm0	# + A[i .. i+3]
	vaddpd	8(%rdx,%r8,8), %ymm0, %ymm0	# + A[i+1 .. i+4]
	vdivpd	%ymm7, %ymm0, %ymm0	# / 3.0  (exact IEEE division)
	vmovupd	%ymm0, (%rcx,%r8,8)	# B[i .. i+3]
	addq	$4, %r8
.Lv1test:
	cmpq	%r10, %r8
	jle	.Lv1loop
	jmp	.Ls1test
.Ls1loop:				# scalar tail: i <= n-2
	vmovsd	-8(%rdx,%r8,8), %xmm0	# A[i-1]
	vaddsd	(%rdx,%r8,8), %xmm0, %xmm0	# + A[i]
	vaddsd	8(%rdx,%r8,8), %xmm0, %xmm0	# + A[i+1]
	vdivsd	%xmm7, %xmm0, %xmm0	# / 3.0
	vmovsd	%xmm0, (%rcx,%r8,8)	# B[i]
	incq	%r8
.Ls1test:
	cmpq	%r11, %r8
	jle	.Ls1loop
	# -------------------------------------------------------
	# Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  i = 1..n-2
	# (must be a separate sweep: pass 2 reads B[i+1] which
	#  pass 1 produces at i+1, so the passes cannot be fused)
	# -------------------------------------------------------
	movl	$1, %r8d		# i = 1
	jmp	.Lv2test
.Lv2loop:
	vmovupd	-8(%rcx,%r8,8), %ymm0	# B[i-1 .. i+2]
	vaddpd	(%rcx,%r8,8), %ymm0, %ymm0	# + B[i .. i+3]
	vaddpd	8(%rcx,%r8,8), %ymm0, %ymm0	# + B[i+1 .. i+4]
	vdivpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r8,8)	# A[i .. i+3]
	addq	$4, %r8
.Lv2test:
	cmpq	%r10, %r8
	jle	.Lv2loop
	jmp	.Ls2test
.Ls2loop:
	vmovsd	-8(%rcx,%r8,8), %xmm0	# B[i-1]
	vaddsd	(%rcx,%r8,8), %xmm0, %xmm0	# + B[i]
	vaddsd	8(%rcx,%r8,8), %xmm0, %xmm0	# + B[i+1]
	vdivsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%r8,8)	# A[i]
	incq	%r8
.Ls2test:
	cmpq	%r11, %r8
	jle	.Ls2loop
	# -------------------------------------------------------
	decq	%rdi
	jnz	.Louter			# next time step
.Ldone:
	vzeroupper			# avoid AVX/SSE transition penalty
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align 8
.LC0:
	.double	3.0
