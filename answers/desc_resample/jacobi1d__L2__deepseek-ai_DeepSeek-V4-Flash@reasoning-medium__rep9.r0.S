	.section .rodata
.Linv3:
	.double 0.3333333333333333

	.text
	.globl jacobi1d
	.type jacobi1d, @function
jacobi1d:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	leaq	-2(%rsi), %r8		# r8 = n - 2 (number of interior points)
	movq	%r8, %r9
	andq	$-4, %r9		# r9 = vector_count (largest multiple of 4 <= len)
	subq	%r9, %r8		# r8 = remainder (len % 4)
	movq	%r8, %rbx		# keep remainder in rbx

	# ymm4 = broadcast(1/3)
	vbroadcastsd .Linv3(%rip), %ymm4

	# Outer loop counter
	movq	%rdi, %r11

.Louter:
	testq	%r11, %r11
	jz	.Ldone

	# ---------- B phase: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
	movq	$1, %r10		# i = 1
	leaq	1(%r9), %r12		# r12 = 1 + vector_count = vector_end
	cmpq	%r12, %r10
	jge	.LskipBvec

.LBvec_loop:
	# Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
	leaq	-8(%rdx,%r10,8), %rax
	vmovupd	(%rax), %ymm0		# ymm0 = A[i-1 .. i+2]
	leaq	(%rdx,%r10,8), %rax
	vmovupd	(%rax), %ymm1		# ymm1 = A[i   .. i+3]
	leaq	8(%rdx,%r10,8), %rax
	vmovupd	(%rax), %ymm2		# ymm2 = A[i+1 .. i+4]

	vaddpd	%ymm1, %ymm0, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm4, %ymm3, %ymm3

	# Store B[i..i+3]
	leaq	(%rcx,%r10,8), %rax
	vmovupd	%ymm3, (%rax)

	addq	$4, %r10
	cmpq	%r12, %r10
	jl	.LBvec_loop

.LskipBvec:
	# Scalar remainder for B
	movq	%rbx, %r8
	testq	%r8, %r8
	jz	.LskipBscalar
.LBscalar_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	leaq	-8(%rdx,%r10,8), %rax
	vmovsd	(%rax), %xmm0		# A[i-1]
	leaq	(%rdx,%r10,8), %rax
	vmovsd	(%rax), %xmm1		# A[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	8(%rdx,%r10,8), %rax
	vmovsd	(%rax), %xmm2		# A[i+1]
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	.Linv3(%rip), %xmm0, %xmm0

	leaq	(%rcx,%r10,8), %rax
	vmovsd	%xmm0, (%rax)

	incq	%r10
	decq	%r8
	jnz	.LBscalar_loop
.LskipBscalar:

	# ---------- A phase: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
	movq	$1, %r10		# i = 1
	leaq	1(%r9), %r12		# vector_end
	cmpq	%r12, %r10
	jge	.LskipAvec

.LAvec_loop:
	# Load B[i-1..i+2], B[i..i+3], B[i+1..i+4]
	leaq	-8(%rcx,%r10,8), %rax
	vmovupd	(%rax), %ymm0
	leaq	(%rcx,%r10,8), %rax
	vmovupd	(%rax), %ymm1
	leaq	8(%rcx,%r10,8), %rax
	vmovupd	(%rax), %ymm2

	vaddpd	%ymm1, %ymm0, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm4, %ymm3, %ymm3

	# Store A[i..i+3]
	leaq	(%rdx,%r10,8), %rax
	vmovupd	%ymm3, (%rax)

	addq	$4, %r10
	cmpq	%r12, %r10
	jl	.LAvec_loop

.LskipAvec:
	# Scalar remainder for A
	movq	%rbx, %r8
	testq	%r8, %r8
	jz	.LskipAscalar
.LAscalar_loop:
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	leaq	-8(%rcx,%r10,8), %rax
	vmovsd	(%rax), %xmm0		# B[i-1]
	leaq	(%rcx,%r10,8), %rax
	vmovsd	(%rax), %xmm1		# B[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	8(%rcx,%r10,8), %rax
	vmovsd	(%rax), %xmm2		# B[i+1]
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	.Linv3(%rip), %xmm0, %xmm0

	leaq	(%rdx,%r10,8), %rax
	vmovsd	%xmm0, (%rax)

	incq	%r10
	decq	%r8
	jnz	.LAscalar_loop
.LskipAscalar:

	decq	%r11
	jmp	.Louter

.Ldone:
	# Restore callee-saved registers
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi1d, .-jacobi1d

	.section .note.GNU-stack,"",@progbits
