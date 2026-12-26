	.text
	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	leaq	-2(%rsi), %r9			# r9  = n - 2        (interior count)
	movq	%r9, %r10
	andq	$-4, %r10			# r10 = (n-2) & ~3   (vectorized count)
	vbroadcastsd	.LC0(%rip), %ymm4	# ymm4 = {3.0, 3.0, 3.0, 3.0}
	testq	%rdi, %rdi
	je	.Ldone				# nothing to do if tsteps == 0

	.p2align 4
.Louter:
	# ---- Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0, i = 1..n-2 ----
	# r8 = k, element index i = k + 1 (+1 folded into displacements)
	xorl	%r8d, %r8d
	cmpq	%r10, %r8
	jge	.Ls1tail
	.p2align 4
.Ls1vec:
	vmovupd	(%rdx,%r8,8), %ymm0		# A[k  ..k+3] = A[i-1..]
	vmovupd	8(%rdx,%r8,8), %ymm1		# A[k+1..k+4] = A[i..]
	vaddpd	%ymm1, %ymm0, %ymm0		# A[i-1] + A[i]
	vmovupd	16(%rdx,%r8,8), %ymm2		# A[k+2..k+5] = A[i+1..]
	vaddpd	%ymm2, %ymm0, %ymm0		# ... + A[i+1]
	vdivpd	%ymm4, %ymm0, %ymm0		# / 3.0
	vmovupd	%ymm0, 8(%rcx,%r8,8)		# B[i..i+3]
	addq	$4, %r8
	cmpq	%r10, %r8
	jl	.Ls1vec
.Ls1tail:
	cmpq	%r9, %r8
	jge	.Ls2
.Ls1sc:
	vmovsd	(%rdx,%r8,8), %xmm0		# A[i-1]
	vmovsd	8(%rdx,%r8,8), %xmm1		# A[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	16(%rdx,%r8,8), %xmm2		# A[i+1]
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rcx,%r8,8)		# B[i]
	addq	$1, %r8
	cmpq	%r9, %r8
	jl	.Ls1sc

.Ls2:
	# ---- Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0, i = 1..n-2 ----
	xorl	%r8d, %r8d
	cmpq	%r10, %r8
	jge	.Ls2tail
	.p2align 4
.Ls2vec:
	vmovupd	(%rcx,%r8,8), %ymm0		# B[i-1..]
	vmovupd	8(%rcx,%r8,8), %ymm1		# B[i..]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	16(%rcx,%r8,8), %ymm2		# B[i+1..]
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, 8(%rdx,%r8,8)		# A[i..i+3]
	addq	$4, %r8
	cmpq	%r10, %r8
	jl	.Ls2vec
.Ls2tail:
	cmpq	%r9, %r8
	jge	.Lstep
.Ls2sc:
	vmovsd	(%rcx,%r8,8), %xmm0		# B[i-1]
	vmovsd	8(%rcx,%r8,8), %xmm1		# B[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	16(%rcx,%r8,8), %xmm2		# B[i+1]
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rdx,%r8,8)		# A[i]
	addq	$1, %r8
	cmpq	%r9, %r8
	jl	.Ls2sc

.Lstep:
	decq	%rdi
	jne	.Louter

.Ldone:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.align 8
.LC0:
	.double	3.0
