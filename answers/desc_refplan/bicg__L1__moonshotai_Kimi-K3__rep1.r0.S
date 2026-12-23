	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# rdi = m, rsi = n (row count), rdx = A (current row),
	# rcx = s, r8 = q, r9 = p
	movq	8(%rsp), %r10		# r10 = r (7th argument, on stack)
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = m & -4 (vector column limit)

	# ---- clear s[0..m-1] ----
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm0, %ymm0, %ymm0
.Lclear_vec:
	cmpq	%r11, %rax
	jae	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rdi, %rax
	jae	.Lrows
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar

	# ---- main loop over rows (rsi = remaining rows, n >= 1) ----
.Lrows:
	vxorpd	%ymm2, %ymm2, %ymm2	# q accumulator = 0
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] in all lanes
	xorl	%eax, %eax		# j = 0

	# vector part: 4 columns at a time
.Lrow_vec:
	cmpq	%r11, %rax
	jae	.Lrow_vec_done
	vmovupd	(%rdx,%rax,8), %ymm4	# ymm4 = A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# sum += A[i][j..j+3] * p[j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm4	# ymm4 = A[i][j..j+3] * r[i]
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)	# s[j..j+3] += A[i][j..j+3] * r[i]
	addq	$4, %rax
	jmp	.Lrow_vec
.Lrow_vec_done:

	# horizontal reduction of ymm2 into scalar xmm2
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	# scalar tail: remaining columns
.Lrow_scalar:
	cmpq	%rdi, %rax
	jae	.Lrow_done
	vmovsd	(%rdx,%rax,8), %xmm4	# xmm4 = A[i][j]
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# sum += A[i][j] * p[j]
	vmulsd	%xmm3, %xmm4, %xmm4	# xmm4 = A[i][j] * r[i]
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)	# s[j] += A[i][j] * r[i]
	incq	%rax
	jmp	.Lrow_scalar
.Lrow_done:

	vmovsd	%xmm2, (%r8)		# q[i] = sum
	leaq	(%rdx,%rdi,8), %rdx	# advance A to next row (8*m bytes)
	addq	$8, %r10		# advance r
	addq	$8, %r8			# advance q
	decq	%rsi
	jnz	.Lrows
	vzeroupper
	ret
	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
