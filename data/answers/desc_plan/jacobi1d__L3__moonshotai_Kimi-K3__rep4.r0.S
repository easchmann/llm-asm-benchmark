	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
	# %r8 = n-1 (scalar limit), %r9 = n-4 (vector limit)
	# %rax = i, %ymm3 = broadcast 3.0 (loop invariant)
	leaq	-1(%rsi), %r8			# r8 = n - 1
	leaq	-4(%rsi), %r9			# r9 = n - 4
	vmovapd	.LC3(%rip), %ymm3		# ymm3 = {3.0, 3.0, 3.0, 3.0}

.Louter:
	# ---------------- Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----------------
	movl	$1, %eax			# i = 1
	cmpq	%r9, %rax
	jge	.Ltail1				# skip vector part if 1 >= n-4 (signed!)
.Lvec1:
	vmovupd	-8(%rdx,%rax,8), %ymm0		# ymm0 = A[i-1..i+2]  (left)
	vmovupd	0(%rdx,%rax,8), %ymm1		# ymm1 = A[i..i+3]    (centre)
	vaddpd	%ymm1, %ymm0, %ymm0		# ymm0 = left + centre
	vmovupd	8(%rdx,%rax,8), %ymm2		# ymm2 = A[i+1..i+4]  (right)
	vaddpd	%ymm2, %ymm0, %ymm0		# ymm0 = (left+centre) + right, C order
	vdivpd	%ymm3, %ymm0, %ymm0		# ymm0 /= 3.0
	vmovupd	%ymm0, 0(%rcx,%rax,8)		# B[i..i+3] = result
	addq	$4, %rax
	cmpq	%r9, %rax
	jl	.Lvec1				# while i < n-4

.Ltail1:
	cmpq	%r8, %rax
	jge	.Lsweep2			# while i < n-1
	vmovsd	-8(%rdx,%rax,8), %xmm0		# xmm0 = A[i-1]
	vaddsd	0(%rdx,%rax,8), %xmm0, %xmm0	# += A[i]
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0	# += A[i+1]
	vdivsd	%xmm3, %xmm0, %xmm0		# /= 3.0
	vmovsd	%xmm0, 0(%rcx,%rax,8)		# B[i] = result
	addq	$1, %rax
	jmp	.Ltail1

.Lsweep2:
	# ---------------- Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----------------
	movl	$1, %eax			# i = 1
	cmpq	%r9, %rax
	jge	.Ltail2
.Lvec2:
	vmovupd	-8(%rcx,%rax,8), %ymm0		# ymm0 = B[i-1..i+2]  (left)
	vmovupd	0(%rcx,%rax,8), %ymm1		# ymm1 = B[i..i+3]    (centre)
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rcx,%rax,8), %ymm2		# ymm2 = B[i+1..i+4]  (right)
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%rdx,%rax,8)		# A[i..i+3] = result
	addq	$4, %rax
	cmpq	%r9, %rax
	jl	.Lvec2

.Ltail2:
	cmpq	%r8, %rax
	jge	.Lend_outer
	vmovsd	-8(%rcx,%rax,8), %xmm0		# xmm0 = B[i-1]
	vaddsd	0(%rcx,%rax,8), %xmm0, %xmm0	# += B[i]
	vaddsd	8(%rcx,%rax,8), %xmm0, %xmm0	# += B[i+1]
	vdivsd	%xmm3, %xmm0, %xmm0		# /= 3.0
	vmovsd	%xmm0, 0(%rdx,%rax,8)		# A[i] = result
	addq	$1, %rax
	jmp	.Ltail2

.Lend_outer:
	decq	%rdi				# --tsteps
	jne	.Louter				# repeat while tsteps != 0

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata.cst32,"aM",@progbits,32
	.align 32
.LC3:
	.double	3.0
	.double	3.0
	.double	3.0
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
