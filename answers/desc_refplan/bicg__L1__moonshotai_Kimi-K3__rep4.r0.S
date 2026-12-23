	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

bicg:
	movq	8(%rsp), %r10		# r10 = r

	movq	%rdi, %r11		# r11 = m & -4 (vector column bound)
	andq	$-4, %r11

	# ---- clear s[0..m-1] ----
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
	jge	.Lrow_loop
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar

	# ---- row loop: rsi rows remaining, rdx = row pointer ----
.Lrow_loop:
	testq	%rsi, %rsi
	jle	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	# q accumulator = 0
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] broadcast

	xorl	%eax, %eax		# j = 0

	# vector part: 4 columns at a time
.Lcol_vec:
	cmpq	%r11, %rax
	jge	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm4	# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# q_acc += A * p
	vmulpd	%ymm3, %ymm4, %ymm4	# A * r[i]
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)	# s[j..j+3] += A * r[i]
	addq	$4, %rax
	jmp	.Lcol_vec

	# reduce ymm2 to scalar in xmm2
.Lreduce:
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# scalar part: remaining columns
.Lcol_scalar:
	cmpq	%rdi, %rax
	jge	.Lstore_q
	vmovsd	(%rdx,%rax,8), %xmm4	# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# q_acc += A[i][j] * p[j]
	vmulsd	%xmm3, %xmm4, %xmm4	# A[i][j] * r[i]
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)	# s[j] += A[i][j] * r[i]
	incq	%rax
	jmp	.Lcol_scalar

.Lstore_q:
	vmovsd	%xmm2, (%r8)		# q[i] = sum
	leaq	(%rdx,%rdi,8), %rdx	# advance A by one row (8*m bytes)
	addq	$8, %r10		# advance r
	addq	$8, %r8			# advance q
	decq	%rsi
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
