	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Argument registers: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p
	movq	8(%rsp), %r10		# r10 = r (7th argument)

	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m & -4 (vector column count)

	# Clear s (initial contents are undefined)
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm0, %ymm0, %ymm0
.Lclear4:
	cmpq	%r11, %rax
	jge	.Lclear1
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear4
.Lclear1:
	cmpq	%rdi, %rax
	jge	.Lrow
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear1

	# Row loop: for i = 0 .. n-1
	#   rdx = &A[i][0], r10 = &r[i], r8 = &q[i], rsi = rows remaining
.Lrow:
	testq	%rsi, %rsi
	jle	.Lret

	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator for q[i] = A[i][:] . p
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] broadcast
	xorl	%eax, %eax		# j = 0

.Lcol4:
	cmpq	%r11, %rax
	jge	.Lcol4_done
	vmovupd	(%rdx,%rax,8), %ymm0	# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2	# q accumulator += A*p
	vmulpd	%ymm3, %ymm0, %ymm4	# A[i][j..j+3] * r[i]
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[j..j+3] += A*r[i]
	addq	$4, %rax
	jmp	.Lcol4
.Lcol4_done:

	# Horizontal reduction of ymm2 into scalar in xmm2
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2	# xmm2[0] = sum of all four lanes

	# Scalar tail over remaining columns
.Lcol1:
	cmpq	%rdi, %rax
	jge	.Lstore_q
	vmovsd	(%rdx,%rax,8), %xmm0	# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2	# sum += A[i][j]*p[j]
	vmulsd	%xmm3, %xmm0, %xmm4	# A[i][j]*r[i]
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] += A[i][j]*r[i]
	incq	%rax
	jmp	.Lcol1
.Lstore_q:

	vmovsd	%xmm2, (%r8)		# q[i] = sum

	leaq	(%rdx,%rdi,8), %rdx	# next row of A (+8*m bytes)
	addq	$8, %r10		# next r[i]
	addq	$8, %r8			# next q[i]
	decq	%rsi
	jmp	.Lrow

.Lret:
	vzeroupper
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
