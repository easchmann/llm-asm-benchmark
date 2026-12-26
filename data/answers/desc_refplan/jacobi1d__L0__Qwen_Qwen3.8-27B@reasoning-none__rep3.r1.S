	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
.LC3:
	.long	1065353216		# 3.0 (lower 32 bits of 0x4008000000000000)
	.size	.LC3, 4

	.text
	.p2align 4
jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# rdi = tsteps, rsi = n, rdx = A, rcx = B

	# r10 = 2 * tsteps (half-steps remaining)
	movq	%rdi, %r10
	addq	%rdi, %r10

	# r9 = n - 1 (scalar loop exclusive bound)
	leaq	-1(%rsi), %r9

	# r8 = 1 + ((n-2) & -4)  -- end of vector part
	movq	%rsi, %rax
	subq	$2, %rax
	andq	$-4, %rax
	addq	$1, %rax
	movq	%rax, %r8

	# Broadcast 3.0 to ymm2
	movsd	.LC3(%rip), %xmm2
	vbroadcastsd	%xmm2, %ymm2

.Louter:
	testq	%r10, %r10
	jle	.Ldone

	# Vector part: i from 1, step 4, while i < r8
	movq	$1, %rax
	cmpq	%r8, %rax
	jge	.Lvec_done

.Lvec_loop:
	# ymm0 = src[i-1..i+2], ymm1 = src[i..i+3], ymm3 = src[i+1..i+4]
	vmovupd	-8(%rdx,%rax,8), %ymm0
	vmovupd	(%rdx,%rax,8), %ymm1
	vmovupd	8(%rdx,%rax,8), %ymm3

	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lvec_loop

.Lvec_done:
	# Scalar part: i from rax to n-2 (i < n-1 = r9)
	cmpq	%r9, %rax
	jge	.Lscalar_done

.Lscalar_loop:
	movsd	-8(%rdx,%rax,8), %xmm0
	addsd	(%rdx,%rax,8), %xmm0
	addsd	8(%rdx,%rax,8), %xmm0
	divsd	%xmm2, %xmm0
	movsd	%xmm0, (%rcx,%rax,8)

	addq	$1, %rax
	cmpq	%r9, %rax
	jl	.Lscalar_loop

.Lscalar_done:
	# Swap source and destination
	xchgq	%rdx, %rcx

	decq	%r10
	jmp	.Louter

.Ldone:
	vzeroupper
	ret

	.size	jacobi1d, .-jacobi1d
	.section .note.GNU-stack,"",@progbits
