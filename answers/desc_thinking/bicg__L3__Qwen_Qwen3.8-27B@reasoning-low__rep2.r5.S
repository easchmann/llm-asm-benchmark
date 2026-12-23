	.text
	.globl bicg
	.type bicg, @function

bicg:
	# System V ABI:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

	movq	8(%rsp), %r10		# r10 = r (7th arg on stack)
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = s
	movq	%r8,  %rbx		# rbx = q
	movq	%r9,  %rbp		# rbp = p
	# r10 = r

	# ========== Part 1: s = A^T * r ==========
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]

	# Zero out s[0..m-1]
	movq	%r12, %rax
	andq	$-4, %rax
	movq	%rax, %rcx
	shrq	$2, %rcx
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r15, %rdi

.Lzero_vec:
	testq	%rcx, %rcx
	jz	.Lzero_tail
	vmovupd %ymm0, (%rdi)
	addq	$32, %rdi
	decq	%rcx
	jmp	.Lzero_vec

.Lzero_tail:
	movq	%r12, %rcx
	andq	$3, %rcx

.Lzero_s:
	testq	%rcx, %rcx
	jz	.Lp1_accum
	vpxor	%xmm0, %xmm0, %xmm0
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jmp	.Lzero_s

.Lp1_accum:
	movq	$0, %rax
	movq	%r13, %r11
	testq	%r11, %r11
	jz	.Lpart2
	movq	%r14, %rdi

.Lp1_outer:
	movsd	(%r10, %rax, 8), %xmm0
	vbroadcastsd %xmm0, %ymm0
	movq	%r15, %rsi
	movq	%r12, %rcx
	shrq	$2, %rcx

.Lp1_inner:
	testq	%rcx, %rcx
	jz	.Lp1_tail
	vmovupd (%rdi), %ymm1
	addq	$32, %rdi
	vmulpd  %ymm0, %ymm1, %ymm1
	vmovupd (%rsi), %ymm2
	vaddpd  %ymm2, %ymm1, %ymm1
	vmovupd %ymm1, (%rsi)
	addq	$32, %rsi
	decq	%rcx
	jmp	.Lp1_inner

.Lp1_tail:
	movq	%r12, %rcx
	andq	$3, %rcx

.Lp1_scalar:
	testq	%rcx, %rcx
	jz	.Lp1_next_row
	movsd	(%rdi), %xmm1
	addq	$8, %rdi
	mulsd	(%r10, %rax, 8), %xmm1
	addsd	(%rsi), %xmm1
	movsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jmp	.Lp1_scalar

.Lp1_next_row:
	incq	%rax
	cmpq	%r11, %rax
	jb	.Lp1_outer

	# ========== Part 2: q = A * p ==========
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]

.Lpart2:
	movq	$0, %rax
	testq	%r13, %r13
	jz	.Ldone
	movq	%r14, %rdi

.Lp2_outer:
	vpxor	%ymm1, %ymm1, %ymm1
	movq	%rbp, %rsi
	movq	%r12, %rcx
	shrq	$2, %rcx

.Lp2_inner:
	testq	%rcx, %rcx
	jz	.Lp2_tail
	vmovupd (%rdi), %ymm0
	addq	$32, %rdi
	vmovupd (%rsi), %ymm3
	addq	$32, %rsi
	vmulpd  %ymm3, %ymm0, %ymm0
	vaddpd  %ymm0, %ymm1, %ymm1
	decq	%rcx
	jmp	.Lp2_inner

.Lp2_tail:
	movq	%r12, %rcx
	andq	$3, %rcx

.Lp2_scalar:
	testq	%rcx, %rcx
	jz	.Lp2_reduce
	movsd	(%rdi), %xmm0
	addq	$8, %rdi
	mulsd	(%rsi), %xmm0
	addq	$8, %rsi
	vaddpd  %xmm0, %xmm1, %xmm1
	decq	%rcx
	jmp	.Lp2_scalar

.Lp2_reduce:
	# Horizontal sum of ymm1 = [d0, d1, d2, d3]
	vextractf128 $1, %ymm1, %xmm2
	vaddpd %xmm2, %xmm1, %xmm1
	shufpd $1, %xmm1, %xmm2
	addsd  %xmm2, %xmm1

	movsd	%xmm1, (%rbx)
	addq	$8, %rbx
	incq	%rax
	cmpq	%r13, %rax
	jb	.Lp2_outer

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size bicg, .-bicg
