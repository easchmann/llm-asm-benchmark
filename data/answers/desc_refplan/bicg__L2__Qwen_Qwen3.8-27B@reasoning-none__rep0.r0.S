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
	jmp	.Lzvec
.Lzvec_loop:
	vpxor	%ymm0, %ymm0
	vmovupd	%ymm0, (%rcx)
	vmovupd	%ymm0, 32(%rcx)
	vmovupd	%ymm0, 64(%rcx)
	vmovupd	%ymm0, 96(%rcx)
	addq	$128, %rcx
	subq	$16, %rax
.Lzvec:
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

	# Main loop: for i = 0 to n-1
	movq	%r13, %rcx      # rcx = row count remaining
	jmp	.Lrowtest
.Lrow:
	# Process row i
	# A row pointer: r14 + i*8*m. We'll compute via increment.
	# Actually, let's maintain r14 as current row pointer, incrementing by 8*m each row.
	
	# But r14 is A base initially. Let me set it up before the loop.
	# I need to restructure: r14 should start at A and advance.
	
	# Let me use rdx as the row pointer (it's free now since A is in r14).
	# Wait, rdx was A. Let me use rdx as the running row pointer.
	
	# Actually, let me just do it all in the loop body with r14 as base and compute offset,
	# or better: pre-load rdx = A base, and advance rdx by 8*m each iteration.
	
	# Let me restructure: before the row loop, set rdx = A (r14).
	movq	%r14, %rdx      # rdx = current row pointer = A + i*8*m

	# r10 points to r[i], rbx points to q[i]
	# p is at r11, s is at r15

	# ymm1 = accumulator for q[i]
	vxorps	%ymm1, %ymm1

	# ymm0 = r[i] broadcast
	movsd	(%r10), %xmm2
	vbroadcastsd	%xmm2, %ymm0

	# s_ptr = r15 (will be advanced through the row)
	# p_ptr = r11 (base, we'll index into it)
	# row_ptr = rdx

	# m elements to process. Use rax as column counter.
	movq	%r12, %rax      # rax = m, columns remaining
	movq	%r11, %rdi      # rdi = p pointer (we'll advance it)
	movq	%r15, %rsi      # rsi = s pointer (we'll advance it)
	movq	%rdx, %r8       # r8 = row pointer (A[i][j])

	# Vector loop: process 4 doubles at a time
	jmp	.Linnervec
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
.Linnervec:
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
	movlpd	%xmm1, %xmm3
	haddpd	%xmm3, %xmm3
	movsd	%xmm3, (%rbx)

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
