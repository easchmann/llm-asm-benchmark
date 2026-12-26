	.text
	.globl syrk
	.p2align 4

syrk:
	# System V x86-64 calling convention:
	# rdi = n, rsi = m, rdx = C, rcx = A
	# xmm0 = alpha, xmm1 = beta

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save alpha and beta on stack to preserve across vector operations
	movsd	%xmm0, 0(%rsp)       # save alpha at [rsp]
	movsd	%xmm1, 8(%rsp)       # save beta at [rsp+8]

	movq	%rdi, %r14           # r14 = n
	movq	%rsi, %r13           # r13 = m
	movq	%rdx, %r12           # r12 = C
	movq	%rcx, %rbx           # rbx = A

	# r15 will be used as i (outer loop index)
	xorq	%r15, %r15           # i = 0

.Louter:
	cmpq	%r14, %r15
	jge	.Ldone               # if i >= n, done

	# Compute base pointers for row i
	# C[i] is at C + i * n * 8
	movq	%r15, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%r12, %rax, 1), %r10   # r10 = &C[i][0]

	# A[i] is at A + i * m * 8
	movq	%r15, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax, 1), %r11   # r11 = &A[i][0]

	# Inner loop: j from 0 to i (inclusive)
	xorq	%r9, %r9             # j = 0

.Linner:
	cmpq	%r15, %r9
	ja	.Lnext_i             # if j > i, next i

	# A[j] is at A + j * m * 8
	movq	%r9, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax, 1), %r8   # r8 = &A[j][0]

	# Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
	# r11 = &A[i][0], r8 = &A[j][0], r13 = m

	vxorpd	%ymm2, %ymm2, %ymm2   # ymm2 = 0 (vector accumulator)

	# Vectorized part: process 4 doubles at a time
	movq	%r13, %rax             # rax = m
	andq	$~3, %rax              # rax = m & ~3 (largest multiple of 4 <= m)

	xorq	%rcx, %rcx             # rcx = 0 (offset in elements for vector)

.Lvec_loop:
	testq	%rax, %rax
	jle	.Lvec_done

	vmovupd	(%r11, %rcx, 8), %ymm0
	vmovupd	(%r8, %rcx, 8), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2

	addq	$4, %rcx
	subq	$4, %rax
	jmp	.Lvec_loop

.Lvec_done:
	# Reduce ymm2 to scalar
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vshufpd	$0x55, %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2   # xmm2 = vector part sum

	# Scalar tail: from k = (m & ~3) to m-1
	# rax currently holds m & ~3
	movq	%r13, %rcx             # rcx = m (limit)
	cmpq	%rax, %rcx
	jge	.Lupdate_c             # if no scalar tail, skip

.Lscalar_loop:
	movsd	(%r11, %rax, 8), %xmm0
	movsd	(%r8, %rax, 8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	addq	$1, %rax
	cmpq	%rcx, %rax
	jb	.Lscalar_loop

.Lupdate_c:
	# C[i][j] = beta * C[i][j] + alpha * dot
	# C[i][j] is at r10 + j * 8
	# r10 = &C[i][0], r9 = j

	movsd	8(%rsp), %xmm3       # beta
	movsd	(%r10, %r9, 8), %xmm4  # C[i][j]
	vmulsd	%xmm3, %xmm4, %xmm4   # beta * C[i][j]

	movsd	0(%rsp), %xmm3       # alpha
	vmulsd	%xmm3, %xmm2, %xmm3   # alpha * dot

	vaddsd	%xmm3, %xmm4, %xmm4   # beta * C[i][j] + alpha * dot
	movsd	%xmm4, (%r10, %r9, 8) # store back

	incq	%r9
	jmp	.Linner

.Lnext_i:
	incq	%r15
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
