	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	48(%rsp), %r10		# r10 = w
	movq	56(%rsp), %r11		# r11 = x
	movq	64(%rsp), %rbx		# rbx = y
	movq	72(%rsp), %r12		# r12 = z
	# rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# xmm0 = alpha, xmm1 = beta
	movq	%rdi, %r15
	andq	$-4, %r15		# r15 = n & -4 (vector loop bound)

	# ---- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----
	movq	%rsi, %r13		# r13 = current row of A
	xorl	%r14d, %r14d		# i = 0
.L1_row:
	cmpq	%rdi, %r14
	jge	.L1_done
	vbroadcastsd (%rdx,%r14,8), %ymm4	# u1[i]
	vbroadcastsd (%r8,%r14,8), %ymm5	# u2[i]
	xorl	%eax, %eax		# j = 0
.L1_vec:
	cmpq	%r15, %rax
	jge	.L1_tail
	vmovupd	(%r13,%rax,8), %ymm6
	vmulpd	(%rcx,%rax,8), %ymm4, %ymm7	# u1[i]*v1[j..j+3]
	vaddpd	%ymm7, %ymm6, %ymm6
	vmulpd	(%r9,%rax,8), %ymm5, %ymm7	# u2[i]*v2[j..j+3]
	vaddpd	%ymm7, %ymm6, %ymm6
	vmovupd	%ymm6, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_vec
.L1_tail:
	cmpq	%rdi, %rax
	jge	.L1_next
	vmovsd	(%r13,%rax,8), %xmm6
	vmulsd	(%rcx,%rax,8), %xmm4, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	(%r9,%rax,8), %xmm5, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_tail
.L1_next:
	leaq	(%r13,%rdi,8), %r13	# advance row by n doubles
	incq	%r14
	jmp	.L1_row
.L1_done:

	# ---- Step 2: x[c] += beta * A[r][c] * y[r] (uses updated A) ----
	vbroadcastsd %xmm1, %ymm3		# ymm3 = beta (all lanes)
	movq	%rsi, %r13
	xorl	%r14d, %r14d		# r = 0
.L2_row:
	cmpq	%rdi, %r14
	jge	.L2_done
	vbroadcastsd (%rbx,%r14,8), %ymm4	# y[r]
	xorl	%eax, %eax		# c = 0
.L2_vec:
	cmpq	%r15, %rax
	jge	.L2_tail
	vmulpd	(%r13,%rax,8), %ymm3, %ymm7	# beta * A[r][c..c+3]
	vmulpd	%ymm4, %ymm7, %ymm7		# * y[r]
	vaddpd	(%r11,%rax,8), %ymm7, %ymm7
	vmovupd	%ymm7, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L2_vec
.L2_tail:
	cmpq	%rdi, %rax
	jge	.L2_next
	vmulsd	(%r13,%rax,8), %xmm1, %xmm7	# beta * A[r][c]
	vmulsd	%xmm4, %xmm7, %xmm7		# * y[r]
	vaddsd	(%r11,%rax,8), %xmm7, %xmm7
	vmovsd	%xmm7, (%r11,%rax,8)
	incq	%rax
	jmp	.L2_tail
.L2_next:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L2_row
.L2_done:

	# ---- Step 3: x[c] += z[c] ----
	xorl	%eax, %eax
.L3_vec:
	cmpq	%r15, %rax
	jge	.L3_tail
	vmovupd	(%r11,%rax,8), %ymm6
	vaddpd	(%r12,%rax,8), %ymm6, %ymm6
	vmovupd	%ymm6, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L3_vec
.L3_tail:
	cmpq	%rdi, %rax
	jge	.L3_done
	vmovsd	(%r11,%rax,8), %xmm6
	vaddsd	(%r12,%rax,8), %xmm6, %xmm6
	vmovsd	%xmm6, (%r11,%rax,8)
	incq	%rax
	jmp	.L3_tail
.L3_done:

	# ---- Step 4: w[i] += alpha * A[i][j] * x[j] (uses updated x) ----
	vbroadcastsd %xmm0, %ymm3		# ymm3 = alpha (all lanes)
	movq	%rsi, %r13
	xorl	%r14d, %r14d		# i = 0
.L4_row:
	cmpq	%rdi, %r14
	jge	.L4_done
	vxorpd	%ymm5, %ymm5, %ymm5	# accumulator
	xorl	%eax, %eax		# j = 0
.L4_vec:
	cmpq	%r15, %rax
	jge	.L4_reduce
	vmovupd	(%r13,%rax,8), %ymm6
	vmulpd	%ymm3, %ymm6, %ymm6		# alpha * A[i][j..j+3]
	vmulpd	(%r11,%rax,8), %ymm6, %ymm6	# * x[j..j+3]
	vaddpd	%ymm6, %ymm5, %ymm5
	addq	$4, %rax
	jmp	.L4_vec
.L4_reduce:
	vextractf128 $1, %ymm5, %xmm6
	vaddpd	%xmm6, %xmm5, %xmm5
	vunpckhpd %xmm5, %xmm5, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5	# low lane = partial dot
.L4_tail:
	cmpq	%rdi, %rax
	jge	.L4_store
	vmulsd	(%r13,%rax,8), %xmm0, %xmm6	# alpha * A[i][j]
	vmulsd	(%r11,%rax,8), %xmm6, %xmm6	# * x[j]
	vaddsd	%xmm6, %xmm5, %xmm5
	incq	%rax
	jmp	.L4_tail
.L4_store:
	vaddsd	(%r10,%r14,8), %xmm5, %xmm6
	vmovsd	%xmm6, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L4_row
.L4_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
