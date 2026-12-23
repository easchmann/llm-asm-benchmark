	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
.LC3:
	.long	1065353216		# 3.0 packed as 4 doubles (0x4008000000000000)
	.size	.LC3, 32

	.text
	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# We will use:
	#   rdi: remaining half-steps (2*tsteps)
	#   rdx: source pointer
	#   rcx: destination pointer
	#   rsi: n (keep for bounds)
	#   r8: end of vector part index: 1 + ((n-2) & -4)
	#   r9: n - 1 (last interior index exclusive bound, i < n-1)
	#   rax: loop index i
	#   ymm2: broadcast 3.0
	#   ymm0, ymm1: temporaries

	# Compute 2*tsteps
	movq	%rdi, %r8
	addq	%rdi, %r8		# r8 = 2*tsteps

	# Compute n-1
	leaq	-1(%rsi), %r9		# r9 = n - 1

	# Compute vector end: 1 + ((n-2) & -4)
	# n-2 = rsi - 2
	movq	%rsi, %rax
	subq	$2, %rax		# rax = n-2
	andq	$-4, %rax		# rax = (n-2) & -4
	addq	$1, %rax		# rax = 1 + ((n-2) & -4)
	movq	%rax, %r8		# wait, r8 already has 2*tsteps
	# Let's use different registers. Let me reorganize.

	# Actually, let me restructure. I need:
	# rdi: half-steps remaining
	# rdx: source
	# rcx: dest
	# rsi: n
	# r9: n-1 (scalar loop bound, i < n-1)
	# r10: vector end index
	# rax: loop counter i
	# ymm2: 3.0 broadcast

	movq	%rdi, %r10
	addq	%rdi, %r10		# r10 = 2*tsteps

	leaq	-1(%rsi), %r9		# r9 = n - 1

	# r8 = 1 + ((n-2) & -4)
	movq	%rsi, %rax
	subq	$2, %rax
	andq	$-4, %rax
	addq	$1, %rax
	movq	%rax, %r8

	# Broadcast 3.0 to ymm2
	movddup	.LC3(%rip), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# Outer loop: r10 half-steps
	# r10 is the counter
	# At each half-step: src=rdx, dst=rcx, then swap

.Louter:
	testq	%r10, %r10
	jle	.Ldone

	# Vector part: i from 1 to r8-1 step 4
	# Only if r8 > 1 (i.e., at least 4 interior elements... actually i=1 and r8 > 1)
	# Interior is i=1 to n-2. Vector does i=1,5,9,... while i < r8
	movq	$1, %rax

.Lvec_loop:
	cmpq	%r8, %rax
	jge	.Lvec_done

	# src[i-1..i+2] is at src + 8*(i-1) = src + 8*i - 8
	# src[i..i+3] is at src + 8*i
	# src[i+1..i+4] is at src + 8*i + 8
	# Using rdx as src, rax as i

	# Load 3 vectors
	vmovupd	-8(%rdx,%rax,8), %ymm0		# src[i-1 .. i+2]
	vmovupd	(%rdx,%rax,8), %ymm1			# src[i .. i+3]
	vmovupd	8(%rdx,%rax,8), %ymm3			# src[i+1 .. i+4]

	# Add them
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0

	# Store to dst[i..i+3]
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lvec_loop

.Lvec_done:
	# Scalar part: i from current rax to n-2 (i.e., i < n-1)
	# rax is already at the next i after vector part
.Lscalar_loop:
	cmpq	%r9, %rax
	jge	.Lscalar_done

	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
	movsd	-8(%rdx,%rax,8), %xmm0
	addsd	(%rdx,%rax,8), %xmm0
	addsd	8(%rdx,%rax,8), %xmm0
	divsd	%xmm2, %xmm0
	movsd	%xmm0, (%rcx,%rax,8)

	addq	$1, %rax
	jmp	.Lscalar_loop

.Lscalar_done:
	# Swap src and dst
	xchgq	%rdx, %rcx
	decq	%r10
	jmp	.Louter

.Ldone:
	vzeroupper
	ret

	.size	jacobi1d, .-jacobi1d
	.section .note.GNU-stack,"",@progbits
