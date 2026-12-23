	.text
	.globl mvt
	.type mvt, @function
	.p2align 4

mvt:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Argument mapping:
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,  %rbx		# rbx = y_2
	movq	%r9,  %rbp		# rbp = A

	cmpq	$1, %r12
	jl		.Ldone		# n must be at least 1, but handle gracefully

	movq	$0, %rax		# i = 0

.Louter_loop:
	# i is in rax
	# Compute row offset for A: i * n * 8
	movq	%r12, %rcx		# rcx = n
	imulq	%rax, %rcx		# rcx = i * n
	salq	$3, %rcx		# rcx = i * n * 8

	# Pointers for this iteration
	leaq	(%rbp, %rcx), %rdi	# rdi = &A[i*n] (start of row i)
	leaq	(%r15), %rsi		# rsi = y_1 (will be incremented)
	leaq	(%rbx), %r8		# r8 = y_2 (will be incremented)

	# j counter (remaining)
	movq	%r12, %r9		# r9 = n (remaining elements in row)

	# Accumulators
	vxorpd	%ymm4, %ymm4, %ymm4	# acc1 for x1 (dot product)
	vxorpd	%ymm5, %ymm5, %ymm5	# acc2 for x2 (dot product)
	vxorpd	%xmm0, %xmm0, %xmm0	# rem1 scalar remainder
	vxorpd	%xmm1, %xmm1, %xmm1	# rem2 scalar remainder

	# --- Inner Vector Loop (process 8 doubles at a time) ---
.Lvec_loop:
	cmpq	$8, %r9
	jb		.Lscalar_loop

	# Load 8 doubles from A row: A[i*n + j ... j+7]
	# rdi points to current A element
	vmovupd	(%rdi), %ymm2

	# Load 8 doubles from y_1: y_1[j ... j+7]
	vmovupd	(%rsi), %ymm3

	# Multiply and add to acc1
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm4

	# Load 8 doubles from y_2: y_2[j ... j+7]
	vmovupd	(%r8), %ymm6

	# Load 8 doubles from A column: A[j*n + i ... (j+7)*n + i]
	# We will do this with 8 scalar loads and unrolled scalar FMA-like ops
	# to avoid complexity of gather or incorrect vectorized column loads.
	
	# Stride for A column access: n * 8 bytes
	movq	%r12, %rdx
	salq	$3, %rdx		# rdx = n * 8

	# j = n - r9
	movq	%r12, %rcx
	subq	%r9, %rcx		# rcx = j
	movq	%rcx, %r10		# r10 = j

	# y_2 pointer for this chunk is at r8
	# We will load y_2 scalars and A column scalars and accumulate in xmm3
	
	vxorpd	%xmm3, %xmm3, %xmm3	# Clear temp for column dot product
	
	# Unroll 8 iterations for column dot product
	# k=0
	imulq	%r12, %r10, %rdx	# rdx = j*n
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	leaq	1(%rcx), %rcx

	# k=1
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	leaq	1(%rcx), %rcx

	# k=2
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	leaq	1(%rcx), %rcx

	# k=3
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	leaq	1(%rcx), %rcx

	# k=4
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	leaq	1(%rcx), %rcx

	# k=5
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	leaq	1(%rcx), %rcx

	# k=6
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	leaq	1(%rcx), %rcx

	# k=7
	leaq	1(%r10), %r10
	imulq	%r12, %r10, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm0
	vmovupd	(%rbx, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3

	# Add column dot product (in xmm3 lane 0) to ymm5 lane 0
	vextractf128	$0, %ymm5, %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vinsertf128	$0, %xmm4, %ymm5, %ymm5

	# Update pointers
	addq	$64, %rdi		# A row pointer += 64
	addq	$64, %rsi		# y_1 pointer += 64
	addq	$64, %r8		# y_2 pointer += 64
	subq	$8, %r9		# remaining -= 8

	jmp	.Lvec_loop

.Lscalar_loop:
	cmpq	$0, %r9
	jle		.Lreduce

.Lscalar_body:
	# Process one element
	# j = n - r9
	movq	%r12, %rcx
	subq	%r9, %rcx		# j

	# x1 part: A[i*n + j] * y_1[j]
	imulq	%r12, %rcx, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm2
	vmovupd	(%r15, %rcx, 8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# x2 part: A[j*n + i] * y_2[j]
	imulq	%r12, %rcx, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%rbp, %rdx), %xmm2
	vmovupd	(%rbx, %rcx, 8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	decq	%r9
	jne		.Lscalar_body

.Lreduce:
	# Reduce ymm4 (x1 vector accumulator)
	vextractf128	$1, %ymm4, %xmm2
	vaddpd	%xmm4, %xmm2, %xmm4
	vpermilpd	$0x5, %xmm4, %xmm2
	vaddpd	%xmm4, %xmm2, %xmm4
	vpermilpd	$0x1, %xmm4, %xmm2
	vaddpd	%xmm4, %xmm2, %xmm4
	# Add remainder
	vaddsd	%xmm0, %xmm4, %xmm4

	# Update x1[i]
	movq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%r13, %rdx), %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovupd	%xmm2, (%r13, %rdx)

	# Reduce ymm5 (x2 vector accumulator)
	# ymm5 has meaningful value only in lane 0 (from scalar column accumulation)
	# So we just use lane 0 directly
	vextractf128	$0, %ymm5, %xmm5
	vaddsd	%xmm1, %xmm5, %xmm5

	# Update x2[i]
	movq	%rax, %rdx
	salq	$3, %rdx
	vmovupd	(%r14, %rdx), %xmm2
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovupd	%xmm2, (%r14, %rdx)

	# Next i
	incq	%rax
	cmpq	%r12, %rax
	jl		.Louter_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.note.GNU-stack, "", @progbits
