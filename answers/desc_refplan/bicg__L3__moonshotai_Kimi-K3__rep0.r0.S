	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		# r = 7th argument (stack)
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m & -4 (vector limit)

	# ---- clear s[0..m-1] (undefined on entry) ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax		# j = 0
.Lclear_vec:
	cmpq	%r11, %rax
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rdi, %rax
	jge	.Lrow_loop
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar

	# ---- main loop over the n rows of A ----
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulates dot(row, p) for q[i]
	vbroadcastsd (%r10), %ymm3	# r[i] in all four lanes
	xorq	%rax, %rax		# j = 0
.Lrow_vec:
	cmpq	%r11, %rax
	jge	.Lrow_reduce
	vmovupd	(%rdx,%rax,8), %ymm4	# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# q[i] += A[i][k] * p[k]
	vmulpd	%ymm3, %ymm4, %ymm5	# A[i][k] * r[i]
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[k] += A[i][k] * r[i]
	addq	$4, %rax
	jmp	.Lrow_vec
.Lrow_reduce:
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2	# low lane of xmm2 = total sum
.Lrow_scalar:
	cmpq	%rdi, %rax
	jge	.Lrow_done
	vmovsd	(%rdx,%rax,8), %xmm4	# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# q[i] += A[i][j] * p[j]
	vmulsd	%xmm3, %xmm4, %xmm5	# A[i][j] * r[i]
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] += A[i][j] * r[i]
	incq	%rax
	jmp	.Lrow_scalar
.Lrow_done:
	vmovsd	%xmm2, (%r8)		# store q[i]
	leaq	(%rdx,%rdi,8), %rdx	# advance A to next row (8*m bytes)
	addq	$8, %r10		# next r[i]
	addq	$8, %r8			# next q[i]
	decq	%rsi			# rows remaining
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg
