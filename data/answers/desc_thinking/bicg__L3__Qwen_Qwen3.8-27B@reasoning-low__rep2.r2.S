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
	andq	$-4, %rax		# rax = m & ~3
	movq	%rax, %rcx
	shrq	$2, %rcx		# rcx = m/4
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
	andq	$3, %rcx		# rcx = m % 4

.Lzero_s:
	testq	%rcx, %rcx
	jz	.Lp1_accum
	vpxor	%xmm0, %xmm0, %xmm0
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jmp	.Lzero_s

.Lp1_accum:
	# For each row i: s[j..] += A[i*m+j..] * r[i]
	movq	$0, %rax		# rax = row index i = 0
	movq	%r13, %r11		# r11 = n (loop limit)
	testq	%r11, %r11
	jz	.Lpart2
	movq	%r14, %rdi		# rdi = A (start of row 0)

.Lp1_outer:
	movsd	(%r10, %rax, 8), %xmm0	# xmm0 = r[i]
	vbroadcastsd %xmm0, %ymm0		# ymm0 = [r[i], r[i], r[i], r[i]]
	movq	%r15, %rsi		# rsi = s (start)
	movq	%r12, %rcx
	shrq	$2, %rcx		# rcx = m/4

.Lp1_inner:
	testq	%rcx, %rcx
	jz	.Lp1_tail
	vmovupd (%rdi), %ymm1	# ymm1 = A[i*m+j .. j+3]
	addq	$32, %rdi
	vmulpd  %ymm0, %ymm1, %ymm1	# ymm1 = A * r[i]
	vmovupd (%rsi), %ymm2	# ymm2 = s[j..j+3]
	vaddpd  %ymm2, %ymm1, %ymm1	# ymm1 += s
	vmovupd %ymm1, (%rsi)
	addq	$32, %rsi
	decq	%rcx
	jmp	.Lp1_inner

.Lp1_tail:
	movq	%r12, %rcx
	andq	$3, %rcx		# rcx = m % 4

.Lp1_scalar:
	testq	%rcx, %rcx
	jz	.Lp1_next_row
	movsd	(%rdi), %xmm1
	addq	$8, %rdi
	mulsd	(%r10, %rax, 8), %xmm1	# xmm1 = A * r[i]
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
	movq	$0, %rax		# rax = row index i = 0
	testq	%r13, %r13
	jz	.Ldone
	movq	%r14, %rdi		# rdi = A

.Lp2_outer:
	vpxor	%ymm1, %ymm1, %ymm1	# ymm1 = 0.0 (dot product accumulator)
	movq	%rbp, %rsi		# rsi = p (start)
	movq	%r12, %rcx
	shrq	$2, %rcx		# rcx = m/4

.Lp2_inner:
	testq	%rcx, %rcx
	jz	.Lp2_tail
	vmovupd (%rdi), %ymm0	# ymm0 = A[i*m+j .. j+3]
	addq	$32, %rdi
	vmovupd (%rsi), %ymm3	# ymm3 = p[j..j+3]
	addq	$32, %rsi
	vmulpd  %ymm3, %ymm0, %ymm0	# ymm0 = A * p
	vaddpd  %ymm0, %ymm1, %ymm1	# acc += A*p
	decq	%rcx
	jmp	.Lp2_inner

.Lp2_tail:
	movq	%r12, %rcx
	andq	$3, %rcx

.Lp2_scalar:
	testq	%rcx, %rcx
	jz	.Lp2_store
	movsd	(%rdi), %xmm0
	addq	$8, %rdi
	mulsd	(%rsi), %xmm0
	addq	$8, %rsi
	addsd	%xmm0, %xmm1
	decq	%rcx
	jmp	.Lp2_scalar

.Lp2_store:
	movsd	%xmm1, (%rbx)	# q[i] = dot product
	addq	$8, %rbx
	incq	%rax
	cmpq	%r13, %rax
	jb	.Lp2_outer

.Ldone:
	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size bicg, .-bicg
