	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r
	movq	%rdi, %r12      # m
	movq	%rsi, %r13      # n
	movq	%rdx, %r14      # A base
	movq	%rcx, %r15      # s base
	movq	%r8,  %rbx      # q base
	movq	%r9,  %r11      # p base
	movq	8(%rsp), %r10   # r base

	# Zero s: use a temp pointer
	movq	%r15, %rcx      # rcx = current s pointer
	movq	%r12, %rax      # rax = remaining count
	cmpq	$16, %rax
	jae	.Lzvec_loop
	jmp	.Lzscalar
.Lzvec_loop:
	vpxor	%ymm0, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx)
	vmovupd	%ymm0, 32(%rcx)
	vmovupd	%ymm0, 64(%rcx)
	vmovupd	%ymm0, 96(%rcx)
	addq	$128, %rcx
	subq	$16, %rax
	cmpq	$16, %rax
	jge	.Lzvec_loop
.Lzscalar:
	testq	%rax, %rax
	je	.Lzd
	movq	$0, (%rcx)
	addq	$8, %rcx
	subq	$1, %rax
	jmp	.Lzscalar
.Lzd:
	# r15 still holds s base (we used rcx as temp)

	# Set up row pointer
	movq	%r14, %rdx      # rdx = current row pointer = A + i*8*m
	movq	%r13, %rcx      # rcx = row count remaining

	jmp	.Lrowtest
.Lrow:
	# Process row i
	# rdx = current row pointer (A[i][0])
	# r10 points to r[i], rbx points to q[i]
	# r11 = p base, r15 = s base

	# ymm1 = accumulator for q[i]
	vpxor	%ymm1, %ymm1, %ymm1

	# ymm0 = r[i] broadcast
	movsd	(%r10), %xmm2
	vbroadcastsd	%xmm2, %ymm0

	# Set up pointers for inner loop
	movq	%r12, %rax      # rax = m, columns remaining
	movq	%r11, %rdi      # rdi = p pointer (we'll advance it)
	movq	%r15, %rsi      # rsi = s pointer (we'll advance it)
	movq	%rdx, %r8       # r8 = row pointer (A[i][j])

	# Vector loop: process 4 doubles at a time
	cmpq	$4, %rax
	jae	.Linnervec_loop
	jmp	.Linnerscalar
.Linnervec_loop:
	# Load 4 doubles from row
	vmovupd	(%r8), %ymm3       # A[i][j..j+3]
	vmovupd	(%rdi), %ymm4     # p[j..j+3]

	# ymm1 += ymm3 * ymm4
	vmulpd	%ymm4, %ymm3, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	# s[j..j+3] += A[i][j..j+3] * r[i]
	# ymm0 is r[i] broadcast
	vmulpd	%ymm0, %ymm3, %ymm5
	vmovupd	(%rsi), %ymm6
	vaddpd	%ymm6, %ymm5, %ymm6
	vmovupd	%ymm6, (%rsi)

	addq	$32, %r8
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rax
	cmpq	$4, %rax
	jge	.Linnervec_loop

	# Scalar tail
.Linnerscalar:
	testq	%rax, %rax
	je	.Linnerdone
	# One element
	movsd	(%r8), %xmm3
	movsd	(%rdi), %xmm4
	mulsd	%xmm4, %xmm3
	movsd	%xmm3, %xmm5
	mulsd	%xmm0, %xmm3       # A[i][j] * r[i] (xmm0 low = r[i])
	addsd	(%rsi), %xmm3
	movsd	%xmm3, (%rsi)
	addsd	%xmm5, %xmm1
	addq	$8, %r8
	addq	$8, %rdi
	addq	$8, %rsi
	subq	$1, %rax
	jmp	.Linnerscalar
.Linnerdone:

	# Reduce ymm1 to scalar
	vextractf128	$1, %ymm1, %xmm3
	addpd	%xmm3, %xmm1
	unpcklpd	%xmm1, %xmm1
	# xmm1 = [sum_low, sum_low, sum_high, sum_high]
	# We want sum_low + sum_high, which is in the low 64 bits now
	# Actually after unpcklpd: [a0, a1, a0, a1] where a0=xmm1[0], a1=xmm1[1]
	# Then haddpd with itself: [a0+a1, a0+a1, a0+a1, a0+a1]
	haddpd	%xmm1, %xmm1
	# Now xmm1 has the scalar sum in all positions
	movsd	%xmm1, (%rbx)

	# Advance pointers
	movq	%r12, %rax
	imulq	$8, %rax
	addq	%rax, %rdx        # rdx += 8*m
	addq	$8, %r10
	addq	$8, %rbx
	subq	$1, %rcx
.Lrowtest:
	testq	%rcx, %rcx
	jne	.Lrow

	vzeroupper
	ret

	.size bicg, . - bicg
