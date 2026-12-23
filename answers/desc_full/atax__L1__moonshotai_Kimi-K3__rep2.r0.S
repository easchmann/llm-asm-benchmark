	.text
	.globl	atax
	.type	atax, @function
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# A is m x n row-major: A[i][j] == A[i*n + j]
atax:
	pushq	%rbx
	movq	%rdx, %rbx		# rbx = pointer to current row of A
	movq	%rsi, %r10
	andq	$-4, %r10		# n4 = n rounded down to multiple of 4
	movq	%rsi, %rdx
	andq	$-8, %rdx		# n8 = n rounded down to multiple of 8

	# ---- y[0..n) = 0 ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# j = 0
.Lz8:
	cmpq	%rdx, %rax
	jae	.Lz4
	vmovupd	%ymm0, (%r8,%rax,8)
	vmovupd	%ymm0, 32(%r8,%rax,8)
	addq	$8, %rax
	jmp	.Lz8
.Lz4:
	cmpq	%r10, %rax
	jae	.Lz1
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
.Lz1:					# scalar tail (0..3 elements)
	cmpq	%rsi, %rax
	jae	.Lzdone
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lz1
.Lzdone:

	xorl	%r11d, %r11d		# i = 0
.Lrow:
	cmpq	%rdi, %r11
	jae	.Lret

	# ---- tmp[i] = dot(A[i][0..n), x[0..n)) ----
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator 0
	vxorpd	%ymm3, %ymm3, %ymm3	# accumulator 1
	xorl	%eax, %eax		# j = 0
.Ld8:
	cmpq	%rdx, %rax
	jae	.Ld4
	vmovupd	(%rbx,%rax,8), %ymm2
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	32(%rbx,%rax,8), %ymm4
	vmulpd	32(%rcx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	$8, %rax
	jmp	.Ld8
.Ld4:
	cmpq	%r10, %rax
	jae	.Ldh
	vmovupd	(%rbx,%rax,8), %ymm2
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$4, %rax
.Ldh:					# horizontal sum of ymm1 + ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1	# xmm1[0] = partial sum
.Ld1:					# scalar tail
	cmpq	%rsi, %rax
	jae	.Lddone
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	incq	%rax
	jmp	.Ld1
.Lddone:
	vmovsd	%xmm1, (%r9,%r11,8)	# tmp[i] = sum
	vbroadcastsd	%xmm1, %ymm1	# ymm1 = tmp[i] in all 4 lanes

	# ---- y[j] += A[i][j] * tmp[i] for j in [0,n) ----
	xorl	%eax, %eax		# j = 0
.Ly8:
	cmpq	%rdx, %rax
	jae	.Ly4
	vmovupd	(%rbx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r8,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%rax,8)
	vmovupd	32(%rbx,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	32(%r8,%rax,8), %ymm3, %ymm3
	vmovupd	%ymm3, 32(%r8,%rax,8)
	addq	$8, %rax
	jmp	.Ly8
.Ly4:
	cmpq	%r10, %rax
	jae	.Ly1
	vmovupd	(%rbx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r8,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%rax,8)
	addq	$4, %rax
.Ly1:					# scalar tail (0..3 elements)
	cmpq	%rsi, %rax
	jae	.Lydone
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r8,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%rax,8)
	incq	%rax
	jmp	.Ly1
.Lydone:
	incq	%r11			# i++
	leaq	(%rbx,%rsi,8), %rbx	# advance to next row of A
	jmp	.Lrow

.Lret:
	vzeroupper
	popq	%rbx
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
