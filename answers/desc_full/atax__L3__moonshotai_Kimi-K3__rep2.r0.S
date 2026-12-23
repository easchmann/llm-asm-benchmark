	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
#   Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]        (i = 0 .. m-1)
#   Phase 2: y[j]   = sum_i A[i*n+j] * tmp[i]      (j = 0 .. n-1)
#
#   r10 = i, r11 = j, rax = &A[i*n], r12 = n rounded down to a multiple of 4

atax:
	pushq	%r12
	movq	%rsi, %r12
	andq	$-4, %r12		# r12 = n & ~3 (vector loop bound)

# ---------------- Phase 1: tmp = A * x ----------------
	xorq	%r10, %r10		# i = 0
.Lp1_row:
	cmpq	%rdi, %r10
	jge	.Lp1_done
	movq	%r10, %rax
	imulq	%rsi, %rax		# rax = i*n
	leaq	(%rdx,%rax,8), %rax	# rax = &A[i*n]
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator
	xorq	%r11, %r11		# j = 0
.Lp1_vec:
	cmpq	%r12, %r11
	jge	.Lp1_tail
	vmovupd	(%rax,%r11,8), %ymm1
	vmulpd	(%rcx,%r11,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Lp1_vec
.Lp1_tail:
	# horizontal sum of ymm0 into xmm0[0]
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Lp1_scalar:				# remaining n % 4 columns
	cmpq	%rsi, %r11
	jge	.Lp1_store
	vmovsd	(%rax,%r11,8), %xmm1
	vmulsd	(%rcx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	jmp	.Lp1_scalar
.Lp1_store:
	vmovsd	%xmm0, (%r9,%r10,8)	# tmp[i] = result
	incq	%r10
	jmp	.Lp1_row
.Lp1_done:

# ---------------- Phase 2a: y[:] = 0 ----------------
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%r11, %r11
.Lzero_vec:
	cmpq	%r12, %r11
	jge	.Lzero_scalar
	vmovupd	%ymm0, (%r8,%r11,8)
	addq	$4, %r11
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%rsi, %r11
	jge	.Lzero_done
	vmovsd	%xmm0, (%r8,%r11,8)
	incq	%r11
	jmp	.Lzero_scalar
.Lzero_done:

# ---------------- Phase 2b: y = A^T * tmp ----------------
	xorq	%r10, %r10		# i = 0
.Lp2_row:
	cmpq	%rdi, %r10
	jge	.Ldone
	movq	%r10, %rax
	imulq	%rsi, %rax		# rax = i*n
	leaq	(%rdx,%rax,8), %rax	# rax = &A[i*n]
	vbroadcastsd	(%r9,%r10,8), %ymm1	# ymm1 = tmp[i] x 4
	xorq	%r11, %r11		# j = 0
.Lp2_vec:
	cmpq	%r12, %r11
	jge	.Lp2_scalar
	vmovupd	(%rax,%r11,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r8,%r11,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%r11,8)	# y[j..j+3] += A[i*n+j..j+3]*tmp[i]
	addq	$4, %r11
	jmp	.Lp2_vec
.Lp2_scalar:				# remaining n % 4 columns
	cmpq	%rsi, %r11
	jge	.Lp2_next
	vmovsd	(%rax,%r11,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r8,%r11,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r11,8)
	incq	%r11
	jmp	.Lp2_scalar
.Lp2_next:
	incq	%r10
	jmp	.Lp2_row

.Ldone:
	vzeroupper
	popq	%r12
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
