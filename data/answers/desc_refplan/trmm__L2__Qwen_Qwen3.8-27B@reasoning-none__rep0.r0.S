	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments: m in rdi, n in rsi, alpha in xmm0, A in rdx, B in rcx
	# Save to callee-saved
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# Broadcast alpha
	vbroadcastsd	%xmm0, %ymm0

	# r11 = n & -4 (vector limit)
	movq	%r13, %r11
	andq	$-4, %r11

	# i = 0
	movq	$0, %rax		# rax = i

.Louter:
	cmpq	%r12, %rax
	ja	.Lfinish

	# rax = i
	# &B[i][0] = r15 + 8 * n * i
	movq	%rax, %rbx
	imulq	%r13, %rbx
	salq	$3, %rbx
	addq	%r15, %rbx		# rbx = &B[i][0]

	# k = i + 1
	movq	%rax, %rcx
	addq	$1, %rcx

.Linner:
	cmpq	%r12, %rcx
	ja	.Lscale

	# rcx = k, rax = i
	# &A[k][i] = r14 + 8 * (k * m + i)
	movq	%rcx, %rdx
	imulq	%r12, %rdx
	addq	%rax, %rdx
	salq	$3, %rdx
	addq	%r14, %rdx		# rdx = &A[k][i]

	# Load A[k][i] and broadcast
	movsd	(%rdx), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	# &B[k][0] = r15 + 8 * n * k
	movq	%rcx, %rsi
	imulq	%r13, %rsi
	salq	$3, %rsi
	addq	%r15, %rsi		# rsi = &B[k][0]

	# Vector part: j = 0 to r11-1, step 4
	movq	$0, %rdi
	movq	%r11, %r8		# r8 = vector limit

.Lvec_loop:
	cmpq	%r11, %rdi
	jge	.Lscalar_tail

	# Load B[i][j..j+3] from rbx + rdi
	vmovupd	16(%rbx,%rdi), %ymm2
	# Load B[k][j..j+3] from rsi + rdi
	vmovupd	16(%rsi,%rdi), %ymm3
	# ymm4 = ymm3 * ymm1
	vmulpd	%ymm1, %ymm3, %ymm4
	# ymm2 += ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	# Store back
	vmovupd	%ymm2, 16(%rbx,%rdi)
	addq	$16, %rdi
	jmp	.Lvec_loop

.Lscalar_tail:
	# Scalar part: j = r11 to n-1
	cmpq	%r13, %rdi
	jge	.Lnext_k

.Lscalar_loop:
	# rdi = j
	# B[i][j] += A[k][i] * B[k][j]
	movsd	8(%rsi,%rdi), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	8(%rbx,%rdi), %xmm2
	movsd	%xmm2, 8(%rbx,%rdi)
	addq	$8, %rdi
	cmpq	%r13, %rdi
	jl	.Lscalar_loop

.Lnext_k:
	addq	$1, %rcx
	jmp	.Linner

.Lscale:
	# Scale row i by alpha
	# Vector part
	movq	$0, %rdi
.Lscale_vec:
	cmpq	%r11, %rdi
	jge	.Lscale_scalar
	vmovupd	16(%rbx,%rdi), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, 16(%rbx,%rdi)
	addq	$16, %rdi
	jmp	.Lscale_vec

.Lscale_scalar:
	cmpq	%r13, %rdi
	jge	.Lnext_row

.Lscale_scalar_loop:
	movsd	8(%rbx,%rdi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 8(%rbx,%rdi)
	addq	$8, %rdi
	cmpq	%r13, %rdi
	jl	.Lscale_scalar_loop

.Lnext_row:
	addq	$1, %rax
	jmp	.Louter

.Lfinish:
	vzeroupper
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	ret

	.size trmm, .-trmm
	.section .note.GNU-stack, "", @progbits
