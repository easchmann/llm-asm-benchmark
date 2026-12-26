	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		# r (7th argument)
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m & -4 (vector loop bound)

	# for (j = 0; j < m; j++) s[j] = 0.0;
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm0, %ymm0, %ymm0
.Lclear_vec:
	cmpq	%r11, %rax
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rdi, %rax
	jge	.Lrow_start
	movq	$0, (%rcx,%rax,8)	# 0.0
	addq	$1, %rax
	jmp	.Lclear_scalar

	# outer loop over rows i: rsi = n (row count), rdx = &A[i][0],
	# r10 = &r[i], r8 = &q[i]
.Lrow_start:
	vxorpd	%ymm2, %ymm2, %ymm2	# q[i] partial sums (4 lanes)
	vbroadcastsd (%r10), %ymm3	# r[i] in all lanes
	xorl	%eax, %eax		# j = 0
.Lrow_vec:
	cmpq	%r11, %rax
	jge	.Lrow_reduce
	vmovupd	(%rdx,%rax,8), %ymm4	# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# q[i] += A[i][j] * p[j]
	vmulpd	%ymm3, %ymm4, %ymm5	# A[i][j] * r[i]
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[j] += A[i][j] * r[i]
	addq	$4, %rax
	jmp	.Lrow_vec
.Lrow_reduce:
	# horizontal sum of ymm2 into low double of xmm2
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
.Lrow_scalar:
	cmpq	%rdi, %rax
	jge	.Lrow_store
	vmovsd	(%rdx,%rax,8), %xmm4	# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# q[i] += A[i][j] * p[j]
	vmulsd	%xmm3, %xmm4, %xmm5	# A[i][j] * r[i]
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] += A[i][j] * r[i]
	addq	$1, %rax
	jmp	.Lrow_scalar
.Lrow_store:
	vmovsd	%xmm2, (%r8)		# store q[i]
	leaq	(%rdx,%rdi,8), %rdx	# advance to next row of A
	addq	$8, %r10		# next r[i]
	addq	$8, %r8			# next q[i]
	subq	$1, %rsi
	jne	.Lrow_start

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
